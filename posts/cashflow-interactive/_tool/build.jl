# Build cashflow.wasm from model.jl: julia +1.13 --project=. build.jl
using WasmCodegen
include("model.jl")

# patches.jl: two methods of the packages that are not code a Wasm module can have
config = WasmCodegen.Config(extra_patches = [joinpath(@__DIR__, "patches.jl")],
                            patch_bindings = [:FinanceCore => FinanceCore,
                                              :DataInterpolations => FinanceModels.DataInterpolations])
c = WasmCodegen.compile([WasmCodegen.Entry(f, at) for (f, at) in ENTRIES]; config)
write(joinpath(@__DIR__, "cashflow.wasm"), c.bytes)
println("cashflow.wasm: $(length(c.bytes)) bytes, $(length(c.cgm.funcs)) functions, ",
        "$(length(c.cgm.image.globals)) serialized objects")
write(joinpath(@__DIR__, "stats.txt"),
      "functions=$(length(c.cgm.funcs))\nobjects=$(length(c.cgm.image.globals))\n")
