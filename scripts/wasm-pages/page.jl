# What the compiled tools' page.jl share: the style and the chart code of this folder, put in a template.
using Base64

"`stats.txt` of a build.jl, as a Dict."
build_stats(dir) = Dict(String(k) => String(v) for (k, v) in split.(readlines(joinpath(dir, "stats.txt")), "="))

"""
    build_page(template, out, "__NAME__" => text, ...)

Write the page `out`: `template` with page.css and charts.js of this folder in the place of
`/*__SHARED_CSS__*/` and `/*__SHARED_JS__*/`, and each `__NAME__` replaced by its text. The page is
one file with everything in it, to open as it is or to put on any static host.
"""
function build_page(template, out, replacements::Pair...)
    html = replace(read(template, String),
                   "/*__SHARED_CSS__*/" => read(joinpath(@__DIR__, "page.css"), String),
                   "/*__SHARED_JS__*/" => read(joinpath(@__DIR__, "charts.js"), String))
    html = replace(html, replacements...)
    left = match(r"__[A-Z][A-Z0-9_]*__", html)
    left === nothing || error("$(basename(template)) has $(left.match), which page.jl gives no text for")
    write(out, html)
    println(basename(out), ": ", length(html), " bytes")
    return out
end

"A module's bytes for a page: base64, and its size in KB."
wasm_text(path) = (bytes = read(path); (base64encode(bytes), string(round(Int, length(bytes) / 1024))))
