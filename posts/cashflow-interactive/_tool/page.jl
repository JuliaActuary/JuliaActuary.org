# Build the page: julia +1.13 --project=. page.jl (after build.jl)
# ../tool.html, the page in the post's frame, has the module embedded: one file.
include("model.jl")
include(joinpath(@__DIR__, "..", "..", "..", "scripts", "wasm-pages", "page.jl"))

# native time of the bond's metrics and its market yield, for the page to compare its own with
run() = (bond(Int32(20), 0.12, 0.05); market_yield(100.0))
run()
native = minimum(@elapsed(run()) for _ in 1:2000) * 1000

wasm, kb = wasm_text(joinpath(@__DIR__, "cashflow.wasm"))
build_page(joinpath(@__DIR__, "page.template.html"), joinpath(@__DIR__, "..", "tool.html"),
           "__WASM_BASE64__" => wasm, "__SIZE__" => kb, "__FUNCS__" => build_stats(@__DIR__)["functions"],
           "__NATIVE__" => string(round(native, digits=3)))
