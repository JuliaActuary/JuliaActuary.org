# The mortality table comparison tool

The source of `../tool.html`, the page in the frame of this post. It is the Pluto notebook
[`MortalityTableComparison.jl`](https://github.com/JuliaActuary/Learn/blob/master/interactive_notebooks/MortalityTableComparison.jl)
of JuliaActuary/Learn as one static page: the notebook's comparison of two tables, with
MortalityTables' life expectancy, compiled to WebAssembly by
[WasmCodegen.jl](https://github.com/JuliaWASM/WasmCodegen.jl). The notebook stays in Learn, and the
post links to it.

Quarto does not render or copy a folder whose name starts with `_`. `tool.html` is a built file that
is committed, and a resource of the post.

```
julia +1.13 --project=. -e 'using Pkg; Pkg.instantiate()'
julia +1.13 --project=. build.jl     # mortality.wasm
julia +1.13 --project=. tables.jl    # tables.json.gz: the rates of the package's tables
julia +1.13 --project=. page.jl      # ../tool.html, with the module and the tables embedded
julia +1.13 --project=. check.jl     # expected.json: native results
node check.mjs                       # the module's results against them (Node 24 or later)
node contour.test.mjs                # the contour plots' geometry against areas known another way
```

| File | What it is |
|---|---|
| `model.jl` | The notebook's cells as functions, and the entry points the page calls |
| `page.template.html`, `page.jl` | The page, and what puts the module, the tables and the common style and chart code (`scripts/wasm-pages`) in it |
| `tables.jl` | Writes the tables' rates in a compact form, and checks that each table comes back from it |
| `loader.js` | Gives the module a table of that form; in the page, and used by `check.mjs` |
| `contour.js` | The filled contours of the ratio plots (marching squares), and their colour maps; in the page, and tested by `contour.test.mjs` |
| `check.jl`, `check.mjs` | Compare the module's results with the notebook's expressions on the package's tables |

## The tables

`MortalityTables.table` reads a table from the package's files, and from mort.soa.org for an ID. A
page can do neither, and the compiler has no file or XML reading for it. So the tables are data of
the page: `tables.jl` writes the rates of every table the package reads (2178 of the 2923 names of
its list; it has no table for the others), 1.5 MB compressed, and the page gives the module the two
tables it compares, a number at a time. A select row is stored without the ultimate rates it ends
with, which is most of it.

An ID works for the tables in the page, not for other tables of mort.soa.org.

## What changed from the notebook

- `life_expectancy` is `curtate_life_expectancy`, its name from MortalityTables 3 (the notebook has 2.6).
- A table without select rates has an empty `select`, and a rate that a table does not have is `NaN`
  (`missing` in the package), so that every table has one type. A life expectancy that cannot be
  calculated is `NaN` too.
- Where the notebook's cells throw, such as an issue age the select table does not have, the page
  leaves a gap.
- Plots is not compiled. The plots are SVG drawn by JavaScript, one for each of the notebook's: the
  two rate plots, the life expectancy as markers with the grey bar at the issue age, and the two
  filled contour plots of the ratio with labels on their levels, a colour bar and the grey bar.
  Each reads its values under the pointer and with the arrow keys.
- The first contour plot has Makie's `viridis` where the notebook has Plots' default colours, in
  bands at round values of the ratio. If a few extreme ratios would take most of the colours, the
  bands cover the middle 98% of the ratios and the colour bar's ends say so (≤, ≥). The second keeps
  the notebook's `turbo` from -3 to 3.
- A contour plot is drawn only in the cells that have a ratio. Two tables that have rates in common
  at separate issue ages only give rows of cells, with no lines.
- The table's name and its ID are one field.

## In the post

In the post's frame the page hides its title and footer, is light as the site is, sets the frame's
height to its content's, and keeps its state in the post's address (`HOST` in
`scripts/wasm-pages/charts.js`). Opened on its own it has all of them, and follows the system's
light or dark setting.

WasmCodegen.jl is experimental and not registered: `Project.toml` takes it and WasmBuilder.jl from
their main branches, and `Manifest.toml` holds the commits the page was built with. The module needs
a browser with WebAssembly GC and exception references.

## Results

For nine pairs of tables, with and without select rates, with missing rates and rows, the module's
results are native Julia's (`check.mjs`). A comparison takes about 0.04 ms in the browser and 0.006 ms
in native Julia.
