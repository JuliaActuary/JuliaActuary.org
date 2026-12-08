# The computation of CashflowAnalysis.jl (JuliaActuary/Learn), compiled to WebAssembly.
#
# The notebook's cells are kept as they are where that is possible: each is under its cell's
# first words. What differs:
# - a cell that reads a slider is a function of the slider's value (an untyped global is a
#   dynamic dispatch, which the compiler refuses, as `juliac --trim` does);
# - the results are kept in `STATE`, which the page reads one number at a time;
# - `nothing` (no rate of return, no breakeven) is `NaN` or `-1` for the page.

using ActuaryUtilities, FinanceModels, FinanceCore

# ---------- Example 1: bond metrics ----------

# ╔═╡ par = 100
const par = 100.0

# ╔═╡ times = collect(0.5:0.5:maturity)
bond_times(maturity) = collect(0.5:0.5:maturity)

# ╔═╡ bond_cfs = map(times) do t
function bond_cashflows(yield_to_maturity, times, maturity)
    map(times) do t
        if t == maturity
            par * (1 + rate(yield_to_maturity) / 2)
        else
            par * rate(yield_to_maturity) / 2
        end
    end
end

# ╔═╡ the named tuple of metrics, as a column of the page's table
function metrics!(out, y, bond_cfs, times)
    s = sensitivities(SecondOrder(), y, bond_cfs, times)
    out[1] = present_value(y, bond_cfs, times)
    out[2] = duration(y, bond_cfs, times)
    out[3] = duration(Macaulay(), y, bond_cfs, times)
    out[4] = duration(DV01(), y, bond_cfs, times)
    out[5] = convexity(y, bond_cfs, times)
    # the same numbers, all at once
    (s.value ≈ out[1] && s.duration ≈ out[2] && s.dv01 ≈ out[4] && s.convexity ≈ out[5]) || (out[1] = NaN)
    return out
end

# ╔═╡ returns = (book = ..., market = ...)
"The bond-equivalent yield of the bond's cashflows bought for `price`; `NaN` where there is none."
function yield_at_price(price, bond_cfs, times)
    r = irr([-price; bond_cfs], [0; times])
    return r === nothing ? NaN : rate(convert(Periodic(2), r))
end

# ╔═╡ estimate the market yield from the duration and convexity
"""
The yield at which the bond is worth `new_bond_mv`, estimated from its duration and convexity at
`yield_to_maturity`: the first-order estimate, and the second-order one (`NaN` where the
quadratic has no root: a fall in value larger than the quadratic can reach).
"""
function yield_estimates(new_bond_mv, yield_to_maturity, bond_cfs, times)
    y = rate(yield_to_maturity)
    p = present_value(yield_to_maturity, bond_cfs, times)
    d = duration(yield_to_maturity, bond_cfs, times)
    c = convexity(yield_to_maturity, bond_cfs, times)
    Δp = new_bond_mv / p - 1                 # Δp ≈ -d * Δy + c / 2 * Δy^2
    first_order = y - Δp / d
    disc = d^2 + 2 * c * Δp
    second_order = disc < 0 ? NaN : y + (d - sqrt(disc)) / c
    return (first_order, second_order)
end

# ---------- Example 2: investment cashflows ----------

# ╔═╡ project_A = [-10, 4, 3, 3, 2, 1, 1]
const project_A = [-10, 4, 3, 3, 2, 1, 1]
# ╔═╡ project_B = [-20, 5, 5, 5, 5, 5]
const project_B = [-20, 5, 5, 5, 5, 5]
# the time of each cashflow: the investment is now, and the inflows are at the ends of the years
project_times(project) = 0:length(project)-1

# ╔═╡ curve = let
const spot_rates = [0.06, 0.08, 0.0975, 0.1085, 0.1145, 0.1168, 0.1178, 0.1187, 0.1187]
const maturities = 1:9
function fit_curve()
    quotes = ZCBYield.(spot_rates, maturities)
    fit(Spline.Linear(), quotes, Fit.Bootstrap())
end
const curve = fit_curve()

"The value of the cashflows up to each time: the breakeven is where it is first not negative."
cumulative_value(yield, project) = cumsum(project .* discount.(yield, project_times(project)))

# ---------- what the page calls ----------

const MAX_PERIODS = 60        # of a bond of 30 years
const N_PROJECT = 7

mutable struct State
    yield_to_maturity::Rate{Float64,Periodic}
    times::Vector{Float64}
    bond_cfs::Vector{Float64}
    const metrics::Matrix{Float64}      # a row per metric; column 1 at the yield to maturity, 2 at the discount rate
    const cumulative::Matrix{Float64}   # a row per year 0:6, a column per project
end
const STATE = State(Periodic(0.12, 2), Float64[], Float64[], zeros(5, 2), fill(NaN, N_PROJECT, 2))

project(p::Int32) = p == 1 ? project_A : project_B

"The bond of the three sliders. Returns the number of its cashflows."
function bond(maturity::Int32, yield_to_maturity_rate::Float64, disc_rate::Float64)::Int32
    # ╔═╡ yield_to_maturity = Periodic(yield_to_maturity_rate, 2)
    yield_to_maturity = Periodic(yield_to_maturity_rate, 2)
    # ╔═╡ discount_rate = Periodic(disc_rate, 2)
    discount_rate = Periodic(disc_rate, 2)
    times = bond_times(Int(maturity))
    bond_cfs = bond_cashflows(yield_to_maturity, times, Int(maturity))
    STATE.yield_to_maturity = yield_to_maturity
    STATE.times = times
    STATE.bond_cfs = bond_cfs
    metrics!(view(STATE.metrics, :, 1), yield_to_maturity, bond_cfs, times)
    metrics!(view(STATE.metrics, :, 2), discount_rate, bond_cfs, times)
    return Int32(length(times))
end
bond_time(i::Int32)::Float64 = STATE.times[i]
bond_cf(i::Int32)::Float64 = STATE.bond_cfs[i]
metric(k::Int32, column::Int32)::Float64 = STATE.metrics[k, column]

"The bond's value at the bond-equivalent yield `y`: the points of the price and yield plot."
price(y::Float64)::Float64 = present_value(Periodic(y, 2), STATE.bond_cfs, STATE.times)
market_yield(new_bond_mv::Float64)::Float64 = yield_at_price(new_bond_mv, STATE.bond_cfs, STATE.times)
"`order` 1 or 2 of `yield_estimates`."
yield_estimate(order::Int32, new_bond_mv::Float64)::Float64 =
    yield_estimates(new_bond_mv, STATE.yield_to_maturity, STATE.bond_cfs, STATE.times)[order]

project_length(p::Int32)::Int32 = length(project(p))
project_cf(p::Int32, i::Int32)::Float64 = project(p)[i]
function project_irr(p::Int32)::Float64
    r = irr(project(p))
    return r === nothing ? NaN : rate(r)
end
"The projects at a borrowing cost: fills the values to date. Returns the number of years in them."
function projects(borrowing_cost::Float64)::Int32
    fill!(STATE.cumulative, NaN)
    for p in 1:2
        v = cumulative_value(borrowing_cost, project(Int32(p)))
        STATE.cumulative[1:length(v), p] = v
    end
    return Int32(N_PROJECT)
end
cumulative(p::Int32, i::Int32)::Float64 = STATE.cumulative[i, p]
project_pv(p::Int32, borrowing_cost::Float64)::Float64 =
    present_value(borrowing_cost, project(p), project_times(project(p)))
function project_breakeven(p::Int32, borrowing_cost::Float64)::Int32
    b = breakeven(borrowing_cost, project(p), project_times(project(p)))
    return b === nothing ? Int32(-1) : Int32(b)
end

n_quotes()::Int32 = length(spot_rates)
quote_rate(i::Int32)::Float64 = spot_rates[i]
"The fitted curve's zero rate for the time `t`, as an annual effective rate like the quotes."
curve_zero(t::Float64)::Float64 = rate(convert(Periodic(1), zero(curve, t)))
project_curve_pv(p::Int32)::Float64 = present_value(curve, project(p), project_times(project(p)))
"The duration of the inflows after the initial investment, on the curve."
function project_curve_duration(p::Int32)::Float64
    cfs = project(p)
    return duration(curve, cfs[2:end], 1:length(cfs)-1)
end

const ENTRIES = [(bond, (Int32, Float64, Float64)), (bond_time, (Int32,)), (bond_cf, (Int32,)),
                 (metric, (Int32, Int32)), (price, (Float64,)), (market_yield, (Float64,)),
                 (yield_estimate, (Int32, Float64)),
                 (project_length, (Int32,)), (project_cf, (Int32, Int32)), (project_irr, (Int32,)),
                 (projects, (Float64,)), (cumulative, (Int32, Int32)), (project_pv, (Int32, Float64)),
                 (project_breakeven, (Int32, Float64)),
                 (n_quotes, ()), (quote_rate, (Int32,)), (curve_zero, (Float64,)),
                 (project_curve_pv, (Int32,)), (project_curve_duration, (Int32,))]
