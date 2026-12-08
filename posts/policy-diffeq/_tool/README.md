# The universal life projection tool

The source of `../tool.html`, the page in the frame of this post. It is the post's own code as one
static page: `policy_projection` as a `DiscreteProblem`, solved by `FunctionMap` of the SciML packages,
compiled to WebAssembly by [WasmCodegen.jl](https://github.com/JuliaWASM/WasmCodegen.jl).

Quarto does not render or copy a folder whose name starts with `_`. `tool.html` is a built file that
is committed, and a resource of the post.

```
julia +1.13 --project=. -e 'using Pkg; Pkg.instantiate()'
julia +1.13 --project=. build.jl     # policy.wasm
julia +1.13 --project=. page.jl      # ../tool.html, with the module embedded
julia +1.13 --project=. check.jl     # expected.json: native results
node check.mjs                       # the module's results against them (Node 24 or later)
```

| File | What it is |
|---|---|
| `model.jl` | The post's functions, the problem and its integrator, and the entry points the page calls |
| `build.jl` | Compiles `model.jl` to `policy.wasm` |
| `page.template.html`, `page.jl` | The page, and what puts the module and the common style and chart code (`scripts/wasm-pages`) in it |
| `check.jl`, `check.mjs` | Compare the module's results with native Julia's, for seven pairs of premium and credit rate |
| `LocalPreferences.toml` | SciMLLogging's `logging_backend = "core"`, which the solver's code needs to be compiled (as in a juliac build) |

## What changed from the post

The compiler takes what `juliac --trim=safe` takes: code with no dynamic dispatch, and no C libraries.
`policy_projection` and `params` are the post's, unchanged.

- The integrator is built when the module is built, and is a part of the module. `project` gives it the
  parameters and calls `reinit!` and `solve!`. The post calls `solve(prob, FunctionMap())` for each
  projection, which builds an integrator each time. `check.jl` checks that the two give the same solution.
- The function of the problem is `DiscreteFunction{false, SciMLBase.FullSpecialize}(policy_projection)`:
  the default wraps the function so that a call of it is not known to the compiler.
- The packages are OrdinaryDiffEqFunctionMap 2.3 and SciMLBase 3.58, the parts of DifferentialEquations
  that the solve uses. The post's last run was with DifferentialEquations 8.0 (SciMLBase 2.155,
  RecursiveArrayTools 3.54).
- The mortality table is read once, when the module is built, not in each call of `params`.
- `ending` is the post's `ending_av`, written on the solution's vector of states. The post has
  `proj[end][1]` and `length(proj)`, which with RecursiveArrayTools 4 are the last number of the solution
  and the count of all its numbers, not the last state and the count of the days. `check.jl` checks
  `ending` against the post's with those two read from `proj.u` and `proj.t`.
- CairoMakie is not compiled. The plots are HTML and JavaScript in `page.template.html`. The post's two
  filled contour plots are maps of the 81 × 25 cells, which the page computes when it opens, a few
  projections at a time.

## In the post

In the post's frame the page hides its title and footer, is light as the site is, sets the frame's
height to its content's, and keeps its state (the premium and the credit rate) in the post's address
(`HOST` in `scripts/wasm-pages/charts.js`).

WasmCodegen.jl is experimental and not registered: `Project.toml` takes it and WasmBuilder.jl from
their main branches, and `Manifest.toml` holds the commits the page was built with. The module needs
a browser with WebAssembly GC and exception references.

## Results

For seven pairs of premium and credit rate, the module's solution (every 97th day), ending values and
day of lapse equal native Julia's exactly (`check.mjs`). A projection of 27,394 days takes about 4 ms in
the browser, the same as in native Julia, and the 2,025 projections of the maps about 8 seconds.
