# Build the page: julia +1.13 --project=. page.jl (after build.jl)
# ../tool.html, the page in the post's frame, has the module embedded: one file.
include("model.jl")
include(joinpath(@__DIR__, "..", "..", "..", "scripts", "wasm-pages", "page.jl"))

# native time of the notebook's default run, for the page to compare its own with
simulate(Int32(200), 0.035, 0.11489, Int64(2020))
native = minimum(@elapsed(simulate(Int32(200), 0.035, 0.11489, Int64(2020))) for _ in 1:50) * 1000

wasm, kb = wasm_text(joinpath(@__DIR__, "esg.wasm"))
build_page(joinpath(@__DIR__, "page.template.html"), joinpath(@__DIR__, "..", "tool.html"),
           "__WASM_BASE64__" => wasm, "__SIZE__" => kb, "__FUNCS__" => build_stats(@__DIR__)["functions"],
           "__NATIVE__" => string(round(native, digits=1)))
