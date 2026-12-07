# Build the page: julia +1.13 --project=. page.jl (after build.jl and tables.jl)
# ../tool.html, the page in the post's frame, has the module and the tables embedded: one file.
include("model.jl")
include("tables.jl")
include(joinpath(@__DIR__, "..", "..", "..", "scripts", "wasm-pages", "page.jl"))

"What loader.js does, natively: give the module a table in tables.jl's compact form."
function load_table(slot, (u0, ultimate, s0, rows, tail))
    nan(x) = coalesce(x, NaN)
    slot = Int32(slot)
    n_rows = rows === nothing ? 0 : length(rows)
    load_begin(slot, Int32(u0), Int32(length(ultimate)), Int32(s0), Int32(n_rows))
    for (i, x) in enumerate(ultimate)
        load_ultimate(slot, Int32(i), nan(x))
    end
    for k in 1:n_rows
        row = rows[k]
        ismissing(row) && continue
        load_row(slot, Int32(k), Int32(length(row)), Int32(tail))
        for (j, x) in enumerate(row)
            load_rate(slot, Int32(k), Int32(j), nan(x))
        end
    end
    load_end(slot)
end

# native time of a comparison of the notebook's default tables, for the page to compare its own with
load_table(1, compact(MortalityTables.table("1975-80 Modified Basic Table with Milliman Extension - Male, ALB")))
load_table(2, compact(MortalityTables.table("2015 VBT Male Non-Smoker RR100 ALB")))
compare(Int32(1), Int32(1), Int32(50))
native = minimum(@elapsed(compare(Int32(1), Int32(1), Int32(50))) for _ in 1:200) * 1000

tables = read(joinpath(@__DIR__, "tables.json.gz"))
ids = match(r"\"ids\":\[([0-9,]*)\]", String(transcode(GzipDecompressor, tables))).captures[1]
n_tables = replace(string(count(==(','), ids) + 1), r"(?<=\d)(?=(\d{3})+$)" => ",")

wasm, kb = wasm_text(joinpath(@__DIR__, "mortality.wasm"))
build_page(joinpath(@__DIR__, "page.template.html"), joinpath(@__DIR__, "..", "tool.html"),
           "__WASM_BASE64__" => wasm, "__SIZE__" => kb, "__FUNCS__" => build_stats(@__DIR__)["functions"],
           "__TABLES_BASE64__" => base64encode(tables), "__TABLES__" => n_tables,
           "__TABLES_SIZE__" => string(round(length(tables) / 1e6, digits=1)),
           "__NATIVE__" => string(round(native, digits=3)),
           "/*__LOADER_JS__*/" => read(joinpath(@__DIR__, "loader.js"), String),
           "/*__CONTOUR_JS__*/" => read(joinpath(@__DIR__, "contour.js"), String))
