# The computation of interactive_notebooks/RiskMeasuresDemo.jl, compiled to WebAssembly.
#
# The notebook's cells are kept as they are where that is possible. What differs:
# - `cumsum(A; dims=1)` is `cumsum_dims1(A)`, as Base's is not inferred;
# - `gtd_rate` is an argument of `lapse_rate` and `product_cf`; the notebook's read it as a global
#   (an untyped global is a dynamic dispatch, which the compiler refuses, as `juliac --trim` does);
# - the measures are computed at nine levels of α: the notebook's six, and 0.8, 0.925 and 0.975;
# - VaR, CTE and WangTransform are also computed at the 62 levels of `CURVE_ALPHAS`, for the plot's lines;
# - `product_detail!` records the account value, the share in force and the lapse rate of each year, for the page;
# - the results are kept in `STATE`, which the page reads one number at a time;
# - Makie's `density` is replaced by the kernel density estimate it plots, computed here
#   (Makie's goes through KernelDensity.jl and FFTW, a C library).

using ActuaryUtilities, Random, Statistics

const N_YEARS = 10
const N_SCENARIOS = 100
# the notebook's six levels and three between them (0.8, 0.925, 0.975), for smoother lines in the tail
const ALPHAS = [0.0, 0.5, 0.7, 0.8, 0.9, 0.925, 0.95, 0.975, 0.99]
const N_GRID = 200
# the levels of the plot's lines of VaR, CTE and WangTransform: every 0.05 up to 0.5, every 0.01 from
# there to 0.99, and the table's (ALPHAS)
const CURVE_ALPHAS = sort!(unique!(vcat([i / 20 for i in 0:10], [i / 100 for i in 51:99], ALPHAS)))

# ╔═╡ 5d0c3a1e (notebook cell)
# The share of the policies in force that lapse in a year: 2% in any year, and twice the excess of the
# market's interest rate over the guaranteed rate
lapse_rate(rate, gtd_rate) = min(1.0, 0.02 + 2 * max(0.0, rate - gtd_rate))

# ╔═╡ 92b8a107 (notebook cell)
function product_cf(rate_paths, gtd_rate)
    out = similar(rate_paths)
    for (i, path) in enumerate(eachcol(rate_paths))
        av = 100.0
        inforce = 1.0
        for (j, rate) in enumerate(path)
            av *= exp(gtd_rate) # gtd rate
            lapse = lapse_rate(rate, gtd_rate) * inforce
            out[j, i] = lapse * av # those who lapse take their account value
            inforce -= lapse
        end
        out[end, i] += inforce * av # maturity: the rest take theirs
    end
    out
end

"""
The account value at the end of each year, the share in force at its start and its lapse rate, for
each path: what `product_cf` has in `av` and `inforce` when it computes a year's cash flow. They are
for the page's table of one scenario; check.jl checks that `product_cf`'s cash flows follow from them.
"""
function product_detail!(avs, inforces, lapses, rate_paths, gtd_rate)
    for (i, path) in enumerate(eachcol(rate_paths))
        av = 100.0
        inforce = 1.0
        for (j, rate) in enumerate(path)
            av *= exp(gtd_rate)
            avs[j, i] = av
            inforces[j, i] = inforce
            lapses[j, i] = lapse_rate(rate, gtd_rate)
            inforce -= lapses[j, i] * inforce
        end
    end
    return nothing
end

"`cumsum(A; dims=1)`, which Base infers as `Any` (it builds index ranges from the value of `dims`)."
function cumsum_dims1(A)
    B = similar(A)
    for j in axes(A, 2)
        cumsum!(view(B, :, j), view(A, :, j))
    end
    return B
end

"""
The Gaussian kernel density estimate that Makie's `density` draws: KernelDensity.jl's default
bandwidth (Silverman's rule) and range (4 bandwidths past the data), summed directly on `xs`.
"""
function kde!(xs, ys, data)
    n = length(data)
    width = min(std(data), (quantile(data, 0.75) - quantile(data, 0.25)) / 1.34)
    bw = width > 0 ? 0.9 * width * n^(-0.2) : 1.0
    lo = minimum(data) - 4bw
    hi = maximum(data) + 4bw
    for k in eachindex(xs)
        x = lo + (hi - lo) * (k - 1) / (length(xs) - 1)
        xs[k] = x
        ys[k] = sum(d -> exp(-0.5 * ((x - d) / bw)^2), data) / (n * bw * sqrt(2π))
    end
    return nothing
end

mutable struct State
    const rng::Xoshiro
    const normals::Matrix{Float64}      # the notebook's randn(10,100)
    liab_values::Vector{Float64}
    rate_paths::Matrix{Float64}         # a column per scenario, a row per year: these four and the next
    discount_factors::Matrix{Float64}
    cfs::Matrix{Float64}
    const account_values::Matrix{Float64}
    const in_force::Matrix{Float64}
    const lapse_rates::Matrix{Float64}
    const density_x::Vector{Float64}
    const density_y::Vector{Float64}
    const measures::Matrix{Float64}     # a row per line of the comparison plot, a column per α
    const curves::Matrix{Float64}       # VaR, CTE and WangTransform, a column per level of CURVE_ALPHAS
end

const STATE = State(Xoshiro(1), randn(Xoshiro(0), N_YEARS, N_SCENARIOS), zeros(N_SCENARIOS),
                    zeros(N_YEARS, N_SCENARIOS), zeros(N_YEARS, N_SCENARIOS), zeros(N_YEARS, N_SCENARIOS),
                    zeros(N_YEARS, N_SCENARIOS), zeros(N_YEARS, N_SCENARIOS), zeros(N_YEARS, N_SCENARIOS),
                    zeros(N_GRID), zeros(N_GRID), zeros(7, length(ALPHAS)),
                    zeros(3, length(CURVE_ALPHAS)))

"Start the random stream from `s` (the page gives the time), and draw the normals."
function seed(s::Int64)::Int32
    Random.seed!(STATE.rng, s)
    return resample()
end

"New normals: what the notebook's `randn(10,100)` cell does when it runs again."
function resample()::Int32
    randn!(STATE.rng, STATE.normals)
    return Int32(length(STATE.normals))
end

"Run the notebook's cells for the three sliders' values; returns the best estimate liability."
function simulate(gtd_rate::Float64, mean_rate::Float64, volatility::Float64)::Float64
    # ╔═╡ ec21cd25
    # a random walk from the mean rate: each year's rate is the last one's and a normal step
    rate_paths = mean_rate .+ cumsum_dims1(STATE.normals .* volatility)
    # ╔═╡ 4f7b614a
    discount_factors = exp.(-cumsum_dims1(rate_paths))
    # ╔═╡ 02641dcd
    cfs = product_cf(rate_paths, gtd_rate)
    # ╔═╡ 2739fb88
    liab_values = vec(sum(discount_factors .* cfs; dims=1))
    STATE.liab_values = liab_values
    # one scenario's years, for the page
    STATE.rate_paths = rate_paths
    STATE.discount_factors = discount_factors
    STATE.cfs = cfs
    product_detail!(STATE.account_values, STATE.in_force, STATE.lapse_rates, rate_paths, gtd_rate)

    # ╔═╡ b14441cb
    kde!(STATE.density_x, STATE.density_y, liab_values)

    # ╔═╡ 2e83950f
    αs = ALPHAS
    m = STATE.measures
    m[1, :] = [quantile(liab_values, α) for α in αs]
    m[2, :] = [VaR(α)(liab_values) for α in αs]
    m[3, :] = [CTE(α)(liab_values) for α in αs]
    m[4, 1] = NaN
    m[4, 2:end] = [WangTransform(α)(liab_values) for α in αs[2:end]]
    m[5, :] = [ProportionalHazard(2)(liab_values) for α in αs]
    m[6, :] = [DualPower(2)(liab_values) for α in αs]
    m[7, :] = [RiskMeasures.Expectation()(liab_values) for α in αs]
    # the same three measures of α at more levels, for the lines of the page's plot
    c = STATE.curves
    for (i, α) in enumerate(CURVE_ALPHAS)
        c[1, i] = VaR(α)(liab_values)
        c[2, i] = CTE(α)(liab_values)
        c[3, i] = α > 0 ? WangTransform(α)(liab_values) : NaN
    end

    # ╔═╡ 79c66735
    return mean(liab_values)
end

liab_value(i::Int32)::Float64 = STATE.liab_values[i]
density_x(i::Int32)::Float64 = STATE.density_x[i]
density_y(i::Int32)::Float64 = STATE.density_y[i]
measure(k::Int32, i::Int32)::Float64 = STATE.measures[k, i]
# year j of scenario i
path_rate(j::Int32, i::Int32)::Float64 = STATE.rate_paths[j, i]
path_df(j::Int32, i::Int32)::Float64 = STATE.discount_factors[j, i]
path_cf(j::Int32, i::Int32)::Float64 = STATE.cfs[j, i]
path_av(j::Int32, i::Int32)::Float64 = STATE.account_values[j, i]
path_inforce(j::Int32, i::Int32)::Float64 = STATE.in_force[j, i]
path_lapse(j::Int32, i::Int32)::Float64 = STATE.lapse_rates[j, i]
# the rule of the lapses, for the page's plot of it
lapse_curve(rate::Float64, gtd_rate::Float64)::Float64 = lapse_rate(rate, gtd_rate)
alpha(i::Int32)::Float64 = ALPHAS[i]
curve(k::Int32, i::Int32)::Float64 = STATE.curves[k, i]
curve_alpha(i::Int32)::Float64 = CURVE_ALPHAS[i]

const ENTRIES = [(seed, (Int64,)), (resample, ()), (simulate, (Float64, Float64, Float64)),
                 (liab_value, (Int32,)), (density_x, (Int32,)), (density_y, (Int32,)),
                 (measure, (Int32, Int32)), (alpha, (Int32,)),
                 (curve, (Int32, Int32)), (curve_alpha, (Int32,)),
                 (path_rate, (Int32, Int32)), (path_df, (Int32, Int32)), (path_cf, (Int32, Int32)),
                 (path_av, (Int32, Int32)), (path_inforce, (Int32, Int32)), (path_lapse, (Int32, Int32)),
                 (lapse_curve, (Float64, Float64))]
