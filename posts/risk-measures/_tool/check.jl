# Native results for check.mjs to compare the module's with: julia +1.13 --project=. check.jl
include("model.jl")

const SCENARIOS = (1, 37, 100)
const LAPSE_RATES = (-0.05, 0.0, 0.02, 0.04, 0.0401, 0.06, 0.1, 0.6)

function case(io, name, gtd, mean_rate, vol)
    be = simulate(gtd, mean_rate, vol)
    # the years of three scenarios: rate, discount factor, cash flow, account value, share in force, lapse rate
    paths = [m[j, i] for i in SCENARIOS for m in (STATE.rate_paths, STATE.discount_factors, STATE.cfs, STATE.account_values, STATE.in_force, STATE.lapse_rates) for j in 1:N_YEARS]
    # product_detail! against product_cf: years 1 to 9 pay those who lapse, year 10 all in force at its start
    for i in 1:N_SCENARIOS, j in 1:N_YEARS
        share = j < N_YEARS ? STATE.lapse_rates[j, i] * STATE.in_force[j, i] : STATE.in_force[j, i]
        cf = share * STATE.account_values[j, i]
        isapprox(cf, STATE.cfs[j, i]; rtol=1e-12, atol=1e-12) || error("product_detail! and product_cf differ in year $j of scenario $i")
        STATE.lapse_rates[j, i] == lapse_curve(STATE.rate_paths[j, i], gtd) || error("the lapse rate of year $j of scenario $i is not the rule's")
    end
    # the rule of the lapses, at rates under and over the guaranteed rate
    rule = [lapse_curve(r, gtd) for r in LAPSE_RATES]
    sum(STATE.cfs .* STATE.discount_factors; dims=1) |> vec ≈ STATE.liab_values || error("the liability values are not the sums of the present values")
    vals = vcat(be, STATE.liab_values, STATE.density_x, STATE.density_y, vec(permutedims(STATE.measures)), paths,
                CURVE_ALPHAS, vec(permutedims(STATE.curves)), rule)
    print(io, "  \"", name, "\": [", join((isnan(v) ? "null" : repr(v) for v in vals), ","), "]")
end

open(joinpath(@__DIR__, "expected.json"), "w") do io
    println(io, "{")
    case(io, "initial", 0.04, 0.04, 0.005); println(io, ",")      # the normals of the image
    seed(12345)
    case(io, "seeded", 0.03, 0.05, 0.0075); println(io, ",")       # a new random stream
    resample()
    case(io, "resampled", 0.06, 0.01, 0.01); println(io)
    println(io, "}")
end
println("expected.json written")
