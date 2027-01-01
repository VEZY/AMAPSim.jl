module HeightArea
export fraction_above

"""
    fraction_above(z1,z2,z3,cut)

One-face area fraction of a triangle at or above a horizontal cut.
All elevations must use the same vertical datum and units. Weight each
fraction by the 3D triangle area before summing. The formula clips a
similar triangle at either end of the sorted elevation range. A horizontal
face exactly on the cut belongs to the upper layer. Subtract fractions
at successive thresholds to obtain non-overlapping height bands.
"""
@inline function fraction_above(z1,z2,z3,cut)
    all(isfinite,(z1,z2,z3,cut)) || throw(ArgumentError("Expected finite elevations"))
    a,b=minmax(z1,z2)
    b,c=minmax(b,z3)
    a,b=minmax(a,b)
    cut<=a && return 1.0
    cut>=c && return 0.0
    cut>=b && return ((c-cut)/(c-b))*((c-cut)/(c-a))
    return 1.0 - ((cut-a)/(b-a))*((cut-a)/(c-a))
end
end
