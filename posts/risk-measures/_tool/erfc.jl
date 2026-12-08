# erfc in Julia. SpecialFunctions' `erfc(::Float64)` is a call of the C library openlibm, which
# a Wasm module does not have: build.jl gives the compiler this function in its place.

"""
    erfc_julia(x)

The complementary error function, to a few units in the last place (checked against openlibm's
in build.jl). Below 1 it is `1 - erf(x)`, with Kummer's series for `erf` (all terms positive);
from 1 on it is the continued fraction `exp(-x²)/√π / (x + (1/2)/(x + 1/(x + (3/2)/(x + …))))`.
"""
function erfc_julia(x::Float64)::Float64
    isnan(x) && return NaN
    a = abs(x)
    r = if a < 1.0
        term = a
        s = a
        n = 0
        while term > 1e-18 * s
            n += 1
            term *= 2 * a * a / (2n + 1)
            s += term
        end
        1.0 - 2 / sqrt(π) * exp(-a * a) * s
    elseif a < 27.3
        t = a
        for k in 300:-1:1
            t = a + (k / 2) / t
        end
        exp(-a * a) / (sqrt(π) * t)
    else
        0.0
    end
    return x < 0 ? 2.0 - r : r
end
