# The AAA interest rate scenario generator tool

The source of `../tool.html`, the page in the frame of this post. It is the Pluto notebook
[`AAA_ESG.jl`](https://github.com/JuliaActuary/Learn/blob/master/AAA_ESG.jl) of JuliaActuary/Learn
as one static page: the notebook's scenario generator and its statistics, compiled to WebAssembly
by [WasmCodegen.jl](https://github.com/JuliaWASM/WasmCodegen.jl). The notebook stays in Learn, and
the post links to it.

Quarto does not render or copy a folder whose name starts with `_`. `tool.html` is a built file that
is committed, and a resource of the post.

```
julia +1.13 --project=. -e 'using Pkg; Pkg.instantiate()'
julia +1.13 --project=. build.jl     # esg.wasm
julia +1.13 --project=. page.jl      # ../tool.html, with the module embedded
julia +1.13 --project=. check.jl     # expected.json: native results
node check.mjs                       # the module's results against them (Node 24 or later)
```

| File | What it is |
|---|---|
| `model.jl` | The notebook's cells, and the entry points the page calls |
| `page.template.html`, `page.jl` | The page, and what puts the module and the common style and chart code (`scripts/wasm-pages`) in it |
| `check.jl`, `check.mjs` | Compare the module's results with native Julia's, for five sets of parameters |

## What changed from the notebook

The notebook's `full_params` and `scenario` cells are in `model.jl` as they are, but for these:

- `scenario` takes its random number generator. The page seeds it before a run, so a change of a
  parameter has the same random numbers and the plots show the parameter's effect. With the same
  seed, `scenario` gives the notebook's cell's rates exactly.
- `@unpack` (UnPack.jl) is Julia's own `(; a, b) = params`.
- The scenarios are made one after another, where the notebook's `ThreadsX.map` has threads, which
  the page does not have. Only the 20-year rates are kept, which is what the notebook plots, so the
  page has no table of a scenario's full curves.
- `CTE` is in `model.jl`: the function of ActuaryUtilities 2.2.3, the notebook's version. The
  package's function has changed since.
- Plots is not compiled. The plots are SVG drawn by JavaScript:
  - The notebook draws every path of the 20-year rate, and in a second plot their mean. The page has
    one plot: the range of the middle 50% and 90% of the scenarios by month (new: `bands` in
    `model.jl`), their median and mean, and the first 40 paths. It reads its values under the pointer
    and with the arrow keys.
  - The three histograms (mean, CTE70, CTE98) are panels of one plot, on the rate axis of the plot
    beside them. Their bins are the notebook's 0.25%, to 20% where the notebook's end at 10%. A
    panel has its own scale, with its end labelled; the notebook's are cut at a twentieth of the
    scenarios.
  - The rate axis ends at the first of 5%, 10%, 15% and 20% that holds the 95% line and the
    histograms; the notebook's is fixed at 15%.
- The number of scenarios is a slider from 50 to 2,000. The volatility slider has the notebook's
  steps of 0.005, which do not have the Academy's 0.11489: the page starts with it, and "Reset the
  parameters" gives it again.
- The page has a table of the plot's values at the end of some years.

## In the post

In the post's frame the page hides its title and footer, is light as the site is, sets the frame's
height to its content's, and keeps its state (the two parameters, the number of scenarios and the
seed) in the post's address (`HOST` in `scripts/wasm-pages/charts.js`).

WasmCodegen.jl is experimental and not registered: `Project.toml` takes it and WasmBuilder.jl from
their main branches, and `Manifest.toml` holds the commits the page was built with. The module needs
a browser with WebAssembly GC and exception references.

## Results

For five sets of parameters, from 1 to 2,000 scenarios, the module's rates, statistics, histogram
counts and quantiles are native Julia's to 1e-12 (`check.mjs`). 200 scenarios take about 20 ms in
the browser and 4 ms in native Julia.
