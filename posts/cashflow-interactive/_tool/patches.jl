# Two methods of the packages, redefined for the compilation only (build.jl gives this file to
# WasmCodegen, which defines its methods for the compilation and deletes them afterwards).
# `FinanceCore` and `DataInterpolations` are the modules, bound by build.jl.

# FinanceCore 3.0.2, irr.jl: the same function without its fallback solver. `irr` solves by
# Newton's method and, when that does not converge, by a search of Roots.jl, which the package
# reaches by a dynamic call (`Base.inferencebarrier`). A compiled module has no dynamic calls, and
# Roots' `find_zeros` is not code that the compiler takes. Here a rate that Newton's method does
# not find is `nothing`. check.jl verifies that it finds the rate for every value of the page's
# sliders, so that the page's results are the package's.
function FinanceCore._irr_force(cashflows, times)
    flows = FinanceCore._flows(cashflows, times)
    nonzero = FinanceCore._nonzero(flows)
    isempty(nonzero) && return nothing
    return FinanceCore._irr_newton(cashflows, times, last(first(nonzero)))
end

# DataInterpolations 10.1.6, interpolation_utils.jl: the interval of the curve's knots that a time
# is in. The package's search (FindFirstFunctions.jl) is LLVM vector code (`llvmcall`), which is
# not Wasm. Base's binary search finds the same interval.
@inline function DataInterpolations._dispatch_search(A, tvec, t, hint, side)
    return side == :last ? searchsortedlast(tvec, t) :
           side == :first ? searchsortedfirst(tvec, t) :
           error("side must be :first or :last")
end
