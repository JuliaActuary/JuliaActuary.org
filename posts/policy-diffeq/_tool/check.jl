# Native results for check.mjs to compare the module's with: julia +1.13 --project=. check.jl
include("model.jl")

# the post's solve, which builds a problem and an integrator for each projection
post_solve(prem, int) = solve(DiscreteProblem(policy_projection, [0.0, 0.0, 0], (0, DAYS), params(prem, int)), FunctionMap())

const CASES = [(8000.0, 0.08), (3000.0, 0.04), (1000.0, 0.02), (9000.0, 0.02), (5000.0, 0.06), (6400.0, 0.0525), (8000.0, 0.08)]
const EVERY = 97   # the points compared: every 97th day, and the last

open(joinpath(@__DIR__, "expected.json"), "w") do io
    println(io, "[")
    for (c, (prem, int)) in enumerate(CASES)
        n = project(prem, int)
        sol = post_solve(prem, int)
        sol.u == INTEG.sol.u && sol.t == INTEG.sol.t || error("the kept integrator and the post's solve differ for $prem, $int")
        idx = vcat(1:EVERY:n, n)
        vals = Float64[n]
        for i in idx, k in 1:3
            push!(vals, state(Int32(i), Int32(k)))
        end
        append!(vals, day.(Int32.(idx)))
        push!(vals, end_av(), end_age(), lapse_day())
        # the post's ending_av, with the number of points as length(proj) was when the post was written
        post_av = sol.u[end][1]
        lapse_time = post_av == 0.0 ? findfirst(isequal(0.0), sol[1, 2:end]) + 1 : length(sol.t)
        (post_av, P0.issue_age + sol[3, lapse_time] - 1.0) == (end_av(), end_age()) || error("the ending values differ from the post's for $prem, $int")
        println(io, "  {\"prem\": $prem, \"int\": $int, \"values\": [", join(repr.(vals), ","), "]}", c < length(CASES) ? "," : "")
    end
    println(io, "]")
end
println("expected.json written")
