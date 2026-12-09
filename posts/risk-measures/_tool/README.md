# The risk measures tool

The source of `../tool.html`, the page in the frame of this post. It is the Pluto notebook
[`RiskMeasuresDemo.jl`](https://github.com/JuliaActuary/Learn/blob/master/interactive_notebooks/RiskMeasuresDemo.jl)
of JuliaActuary/Learn as one static page: the notebook's calculation, with ActuaryUtilities' risk
measures, compiled to WebAssembly by [WasmCodegen.jl](https://github.com/JuliaWASM/WasmCodegen.jl).
The notebook stays in Learn, and the post links to it.

Quarto does not render or copy a folder whose name starts with `_`. `tool.html` is a built file that
is committed, and a resource of the post.

```
julia +1.13 --project=. -e 'using Pkg; Pkg.instantiate()'
julia +1.13 --project=. build.jl     # riskmeasures.wasm
julia +1.13 --project=. page.jl      # ../tool.html, with the module embedded
julia +1.13 --project=. check.jl     # expected.json: native results
node check.mjs                       # the module's results against them (Node 24 or later)
```

| File | What it is |
|---|---|
| `model.jl` | The notebook's cells as functions, and the entry points the page calls |
| `erfc.jl` | `erfc` in Julia, in place of openlibm's (a C library), for `WangTransform` |
| `build.jl` | Compiles `model.jl` to `riskmeasures.wasm` |
| `page.template.html`, `page.jl` | The page, and what puts the module and the common style and chart code (`scripts/wasm-pages`) in it |
| `check.jl`, `check.mjs` | Compare the module's results with native Julia's, for three sets of assumptions |

## What changed from the notebook

The compiler takes what `juliac --trim=safe` takes: code with no dynamic dispatch, and no C libraries.

- The package is ActuaryUtilities 6.1.0 (`Manifest.toml`). The notebook pins 5.0. The risk measures
  that it calls have the same names in both, but not exactly the same values. Version 6 computes
  the measures of a sample exactly, and its `VaR(α)` is one of the outcomes: the lowest one that has
  at least the share α of the outcomes at or under it. For a test sample of 100 values, `VaR`
  differed from 5.0's by up to 1.2%, and the other measures by less than one part in a million.
- `gtd_rate` is an argument of `lapse_rate` and `product_cf`, not a global the functions read.
- `cumsum(A; dims=1)` is a loop over the columns: Base's method is not inferred.
- `WangTransform` calls `erfc`, which SpecialFunctions takes from openlibm. `build.jl` gives the compiler
  `erfc_julia` in its place (`Config(foreign_functions)`), after checking it against openlibm's.
- Pluto, PlutoUI and CairoMakie are not compiled. The sliders and the plots are HTML and JavaScript in
  `page.template.html`; Makie's `density` is the kernel density estimate `kde!` of `model.jl`.
- The sliders keep the same random draws. Their seed is a field of the page, with a button for a random
  one. In the notebook, a change of the mean rate or the volatility draws new ones. (The page seeds the
  module with `seed`; it does not call `resample`, which `check.mjs` does.)
- The measures are computed at nine levels of α: the notebook's six (0, 0.5, 0.7, 0.9, 0.95, 0.99), and
  0.8, 0.925 and 0.975 between them, so that the lines of the plot are smoother in the tail.
- `VaR`, `CTE` and `WangTransform` are also computed at the 62 levels of `CURVE_ALPHAS` (every 0.05 up to
  0.5, every 0.01 from there to 0.99), for the lines of the plot.
- The page has a row for one scenario: its interest rates, the lapse rate against the market rate with
  the scenario's years on it, its cash flows beside the scenarios' average, and a table of its 10 years.
  For it, `model.jl` keeps the rate paths, the discount factors and the cash flows of a run, and
  `product_detail!` records the account value, the share in force and the lapse rate that `product_cf`
  has in each year. `check.jl` checks that the cash flows follow from them. The line of the lapse plot
  is `lapse_rate` itself, which the page calls as `lapse_curve`.
- The page has a table of the comparison plot's values. The plot has no line for the notebook's
  "Quantile α of outcome", which is within a pixel of `VaR(α)`: the table has it. The plot has the 100
  liability values as dots instead, each at the share of the values at or under it.

## In the post

In the post's frame the page hides its title and footer, is light as the site is, sets the frame's
height to its content's, and keeps its state (the three sliders, the seed of the random draws, and the scenario of the third row)
in the post's address (`HOST` in `scripts/wasm-pages/charts.js`).

WasmCodegen.jl is experimental and not registered: `Project.toml` takes it and WasmBuilder.jl from
their main branches, and `Manifest.toml` holds the commits the page was built with. The module needs
a browser with WebAssembly GC and exception references.

## Results

For three sets of assumptions and random draws, the module's liability values, density, risk
measures, the plot's lines, the years of three scenarios and the lapse rule are native Julia's to 1e-12 (`check.mjs`). A
run of the model takes about 2.5 ms in the browser and 0.3 ms in native Julia; most of it is the 186
measures of the plot's lines. (With ActuaryUtilities 6.0.3 it took about 4.5 ms and 0.4 ms: version
6.1.0 evaluates a distortion once per survival probability.)
