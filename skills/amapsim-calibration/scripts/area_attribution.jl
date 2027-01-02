module CalibrationArea

export area_attribution

function factors(row)
    all(k -> hasproperty(row, k), (:L, :W, :A)) ||
        throw(ArgumentError("Each observation requires L, W and A"))
    all(x -> x isa Real && !(x isa Bool) && isfinite(x), (row.L, row.W, row.A)) ||
        throw(ArgumentError("Expected finite numeric measurements"))
    L, W, A = promote(float(row.L), float(row.W), float(row.A))
    L > 0 && W > 0 && A >= 0 ||
        throw(ArgumentError("Expected positive length and width and nonnegative area"))
    K = A / (L * W)
    isfinite(K) && isfinite(L * W) || throw(ArgumentError("Rescale the measurements"))
    (; L, W, K)
end

"""
    area_attribution(observed, simulated)

Split simulated minus observed one-sided area into additive contributions
`(; L, W, K)` from length, maximum width and the effective shape factor.
Supply matched records such as `(L=50.0, W=4.0, A=140.0)` in consistent
length and squared-length units. Both dimensions must be strictly positive.

For each record compute `K = A / (L * W)`. Average each contribution over
all six orders of replacing the observed factors with simulated factors.
All three outputs have units of area. They describe the discrepancy on
the given support and do not establish causal effects.
"""
function area_attribution(observed, simulated)
    o, s = factors(observed), factors(simulated)
    # First and last substitutions occur twice, each middle case once.
    delta(a,b,c,x,y,z) = (x-a) * (2b*c + y*c + b*z + 2y*z) / 6
    L = delta(o.L,o.W,o.K,s.L,s.W,s.K)
    W = delta(o.W,o.L,o.K,s.W,s.L,s.K)
    K = delta(o.K,o.L,o.W,s.K,s.L,s.W)
    all(isfinite, (L, W, K)) || throw(ArgumentError("Rescale the measurements"))
    (; L, W, K)
end

end
