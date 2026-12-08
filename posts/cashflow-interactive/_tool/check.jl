# Native results for check.mjs to compare the module's with: julia +1.13 --project=. check.jl
include("model.jl")

num(v) = isfinite(v) ? repr(Float64(v)) : "null"
list(vs) = "[" * join((num(v) for v in vs), ",") * "]"

# the bonds: maturity, yield to maturity, discount rate, and market values as shares of the price
const BONDS = [(20, 0.12, 0.05), (1, 0.01, 0.15), (30, 0.25, 0.01), (7, 0.045, 0.045), (30, 0.01, 0.15), (13, 0.2, 0.1)]
const SHARES = [0.5, 0.63, 0.9, 1.0, 1.1, 1.5, 2.0]
const YIELDS = 0.0:0.01:0.4
const COSTS = [0.0, 0.05, 0.075, 0.14, 0.2]
const CURVE_TIMES = 0.0:0.25:12.0

function bond_case(maturity, y, d)
    n = bond(Int32(maturity), y, d)
    p = STATE.metrics[1, 1]
    mvs = round.(p .* SHARES)
    vals = vcat(n, STATE.times, STATE.bond_cfs, vec(STATE.metrics), [price(v) for v in YIELDS],
                [market_yield(mv) for mv in mvs], [yield_estimate(Int32(1), mv) for mv in mvs],
                [yield_estimate(Int32(2), mv) for mv in mvs])
    return "{\"args\": [$maturity, $y, $d], \"mvs\": $(list(mvs)), \"values\": $(list(vals))}"
end
function project_case(cost)
    projects(cost)
    vals = vcat(vec(STATE.cumulative), [project_pv(Int32(p), cost) for p in 1:2],
                [project_breakeven(Int32(p), cost) for p in 1:2])
    return "{\"cost\": $cost, \"values\": $(list(vals))}"
end
fixed = vcat([project_length(Int32(p)) for p in 1:2], [project_cf(Int32(p), Int32(i)) for p in 1:2 for i in 1:project_length(Int32(p))],
             [project_irr(Int32(p)) for p in 1:2], n_quotes(), [quote_rate(Int32(i)) for i in 1:n_quotes()],
             [curve_zero(t) for t in CURVE_TIMES], [project_curve_pv(Int32(p)) for p in 1:2],
             [project_curve_duration(Int32(p)) for p in 1:2])

open(joinpath(@__DIR__, "expected.json"), "w") do io
    println(io, "{\"yields\": $(list(YIELDS)), \"curve_times\": $(list(CURVE_TIMES)),")
    println(io, " \"bonds\": [", join((bond_case(b...) for b in BONDS), ",\n   "), "],")
    println(io, " \"projects\": [", join((project_case(c) for c in COSTS), ",\n   "), "],")
    println(io, " \"fixed\": ", list(fixed), "}")
end
println("expected.json written")

# The module's `irr` is Newton's method alone (patches.jl). For every value of the page's sliders,
# Newton's method finds the rate, so the module has the package's result: here, the package's
# Newton step against the package's `irr`, natively.
let n = 0, worst = 0.0
    newton(cfs, ts) = FinanceCore._irr_newton(cfs, ts, 0.0)
    for maturity in 1:30, y in 0.01:0.005:0.25
        yield_to_maturity = Periodic(y, 2)
        times = bond_times(maturity)
        bond_cfs = bond_cashflows(yield_to_maturity, times, maturity)
        p = present_value(yield_to_maturity, bond_cfs, times)
        for mv in round(Int, p * 0.5):round(Int, p * 2)
            cfs, ts = [-float(mv); bond_cfs], [0; times]
            r = newton(cfs, ts)
            r === nothing && error("Newton's method finds no rate for maturity $maturity, yield $y, value $mv")
            worst = max(worst, abs(r - log1p(rate(irr(cfs, ts)))))
            n += 1
        end
    end
    for project in (project_A, project_B)
        r = newton(project, project_times(project))
        r === nothing && error("Newton's method finds no rate for $project")
        worst = max(worst, abs(r - log1p(rate(irr(project)))))
    end
    worst < 1e-12 || error("Newton's rate is off the package's by $worst")
    println("irr: Newton's method finds the rate in all $n bonds of the sliders and both projects (largest difference $worst)")
end
