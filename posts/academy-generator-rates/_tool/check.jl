# Native results for check.mjs to compare the module's with: julia +1.13 --project=. check.jl
include("model.jl")

# n, τ₁, vol, seed: the notebook's defaults, the ends of the sliders, one scenario, and many
const CASES = [(200, 0.035, 0.11489, 12345), (50, 0.005, 0.05, 1), (300, 0.1, 0.3, 987654321),
               (1, 0.035, 0.11489, 7), (2000, 0.035, 0.11489, 2026)]
const KEPT = 20      # the scenarios whose every rate is compared; the statistics are of all of them

numbers(v) = "[" * join((repr(Float64(x)) for x in v), ",") * "]"
open(joinpath(@__DIR__, "expected.json"), "w") do io
    print(io, "[")
    for (i, (n, τ₁, vol, seed)) in enumerate(CASES)
        simulate(Int32(n), τ₁, vol, Int64(seed))
        r = RESULTS
        i > 1 && print(io, ",\n")
        print(io, "{\"n\":", n, ",\"tau\":", τ₁, ",\"vol\":", vol, ",\"seed\":", seed,
              ",\"long\":", numbers(r.long[:, 1:min(n, KEPT)]), ",\"stats\":", numbers(r.stats),
              ",\"counts\":", numbers(r.counts), ",\"mean\":", numbers(r.mean), ",\"bands\":", numbers(r.bands), "}")
    end
    print(io, "]")
end
println("expected.json written: ", length(CASES), " cases")
