# Build riskmeasures.wasm from model.jl: julia +1.13 --project=. build.jl
using WasmCodegen
import SpecialFunctions
include("model.jl")
include("erfc.jl")

# WangTransform's normal cdf is SpecialFunctions.erfc, a call of the C library openlibm.
let xs = -6:0.001:26, rel = maximum(abs(erfc_julia(x) / SpecialFunctions.erfc(x) - 1) for x in xs)
    rel < 1e-12 || error("erfc_julia is off openlibm's erfc by $rel")
end
config = WasmCodegen.Config(foreign_functions = [(:erfc, SpecialFunctions.libopenlibm) => erfc_julia])

c = WasmCodegen.with_trim_patches() do _, _
    WasmCodegen.compile([WasmCodegen.Entry(f, at) for (f, at) in ENTRIES]; config)
end
write(joinpath(@__DIR__, "riskmeasures.wasm"), c.bytes)
println("riskmeasures.wasm: $(length(c.bytes)) bytes, $(length(c.cgm.funcs)) functions, ",
        "$(length(c.cgm.image.globals)) serialized objects")
write(joinpath(@__DIR__, "stats.txt"),
      "functions=$(length(c.cgm.funcs))\nobjects=$(length(c.cgm.image.globals))\n")
