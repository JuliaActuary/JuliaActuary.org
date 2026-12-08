# The cashflow analysis tool

The source of `../tool.html`, the page in the frame of this post. It is the Pluto notebook
[`CashflowAnalysis.jl`](https://github.com/JuliaActuary/Learn/blob/master/CashflowAnalysis.jl) of
JuliaActuary/Learn as one static page: the notebook's calculation, with ActuaryUtilities.jl,
FinanceModels.jl and FinanceCore.jl, compiled to WebAssembly by
[WasmCodegen.jl](https://github.com/JuliaWASM/WasmCodegen.jl). The notebook stays in Learn, and the
post links to it.

Quarto does not render or copy a folder whose name starts with `_`. `tool.html` is a built file that
is committed, and a resource of the post.

```
julia +1.13 --project=. -e 'using Pkg; Pkg.instantiate()'
julia +1.13 --project=. build.jl     # cashflow.wasm
julia +1.13 --project=. page.jl      # ../tool.html, with the module embedded
julia +1.13 --project=. check.jl     # expected.json: native results, and the check of irr
node check.mjs                       # the module's results against them (Node 24 or later)
```

| File | What it is |
|---|---|
| `model.jl` | The notebook's cells as functions, and the entry points the page calls |
| `patches.jl` | Two methods of the packages, redefined for the compilation (below) |
| `build.jl` | Compiles `model.jl` to `cashflow.wasm` |
| `page.template.html`, `page.jl` | The page, and what puts the module and the common style and chart code (`scripts/wasm-pages`) in it |
| `check.jl`, `check.mjs` | Compare the module's results with native Julia's |

## Versions

ActuaryUtilities 6.0.3, FinanceModels 7.4.0 and FinanceCore 3.0.2 (`Manifest.toml`), which are the
notebook's.

## What changed from the notebook

The compiler takes what `juliac --trim=safe` takes: code with no dynamic dispatch, and no C libraries.

- A cell that reads a slider is a function of the slider's value.
- `irr` has Newton's method only. The package also has a search of Roots.jl for the cashflows that
  Newton's method does not solve, which it reaches by a dynamic call; `patches.jl` leaves it out.
  `check.jl` verifies that Newton's method finds the rate for every bond and market value of the
  sliders (221,970 of them) and for both projects, so the page's rates are the package's.
- The curve's interpolation (DataInterpolations.jl) finds the interval of a time with LLVM vector
  code, which is not Wasm. `patches.jl` gives it Base's binary search, which finds the same one.
- The curve is fitted when the page is built, and is in the module as it is: `fit` is not code that
  the compiler takes (its result's type depends on the values of its arguments). The module values
  the cashflows on it.
- Pluto, PlutoUI and Plots are not compiled. The sliders, the plots and the tables are HTML and
  JavaScript in `page.template.html`:
  - The plot of the price against the yield has the yields of the whole range of the market value
    slider; the notebook's has 10% to each side of the yield to maturity. The lines of the two
    estimates are drawn by the page from the module's duration and convexity.
  - The bars of the projects' cashflows are a column of the table.
  - The page has a plot of the curve's zero rates, with the quotes and the borrowing cost.
  - The durations, the breakeven years and the yields are in the legends and the tables.

## In the post

In the post's frame the page hides its title and footer, is light as the site is, sets the frame's
height to its content's, and keeps its state (the five sliders) in the post's address (`HOST` in
`scripts/wasm-pages/charts.js`).

WasmCodegen.jl is experimental and not registered: `Project.toml` takes it and WasmBuilder.jl from
their main branches, and `Manifest.toml` holds the commits the page was built with. The module needs
a browser with WebAssembly GC and exception references.

## Results

For six bonds with seven market values each, five borrowing costs, and the curve, the module's
results are native Julia's to 1e-12 (`check.mjs`). The bond's metrics with its market yield take
about 0.01 ms in the browser and 0.002 ms in native Julia.
