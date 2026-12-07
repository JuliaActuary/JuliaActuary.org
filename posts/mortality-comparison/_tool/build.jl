# Build mortality.wasm from model.jl: julia +1.13 --project=. build.jl
using WasmCodegen
include("model.jl")

c = WasmCodegen.with_trim_patches() do _, _
    WasmCodegen.compile([WasmCodegen.Entry(f, at) for (f, at) in ENTRIES])
end
write(joinpath(@__DIR__, "mortality.wasm"), c.bytes)
println("mortality.wasm: $(length(c.bytes)) bytes, $(length(c.cgm.funcs)) functions, ",
        "$(length(c.cgm.image.globals)) serialized objects")
write(joinpath(@__DIR__, "stats.txt"),
      "functions=$(length(c.cgm.funcs))\nobjects=$(length(c.cgm.image.globals))\n")
