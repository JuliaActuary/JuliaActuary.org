# Build the page: julia +1.13 --project=. page.jl (after build.jl)
# ../tool.html, the page in the post's frame, has the module embedded: one file.
include("model.jl")
include(joinpath(@__DIR__, "..", "..", "..", "scripts", "wasm-pages", "page.jl"))

# native time of a run, for the page to compare its own with
simulate(0.04, 0.04, 0.005)
native = minimum(@elapsed(simulate(0.04, 0.04, 0.005)) for _ in 1:200) * 1000

wasm, kb = wasm_text(joinpath(@__DIR__, "riskmeasures.wasm"))
build_page(joinpath(@__DIR__, "page.template.html"), joinpath(@__DIR__, "..", "tool.html"),
           "__WASM_BASE64__" => wasm, "__SIZE__" => kb, "__FUNCS__" => build_stats(@__DIR__)["functions"],
           "__NATIVE__" => string(round(native, digits=2)))
