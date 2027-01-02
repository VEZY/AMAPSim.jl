# Vertical and oblique cover of a periodic stand

Use [stand.jl](../scripts/stand.jl) to measure the fraction of a rectangular plot covered by the union of parallel projections of aerial organs. Supply one local scene per individual in centimetres, with the stem base at `(0,0)` in the horizontal plane. Exclude ground, roots and rendering objects before projection. All supplied triangles count, including dry tissue. The calculation uses geometry alone, with no shadows or colour threshold. A green-only measurement requires matching organ selection or segmentation.

```julia
using AMAPSim
include(joinpath(pkgdir(AMAPSim),"skills","amapsim-calibration","scripts","stand.jl"))
using .CalibrationStand

function overhead_cover(plants; seed=1, ppcm=4)
    s = stand(length(plants); rows=3, density_m2=217., spacing_cm=17.5, ppcm, seed)
    for (i,p) in enumerate(plants)
        add!(s, i, profile_geometry(p; detailed=false))
    end
    @assert all(s.added)
    return cover(s)
end
```

For each observation date, recreate the plot with the same seed and plant indices. The layout generator uses a private Xoshiro stream to permute the planting positions, then draws a uniform azimuth in radians for each index. Keep this seed separate from plant generation seeds. Record the Julia version, plant order and layout seed or archive `s.positions_cm` and `s.azimuths_rad`. Use a separate stand per concurrent task. Adding a plant twice raises an error. Empty geometry contributes zero and counts as an observed individual. Use `all(s.added)` to check completeness because `cover` also works on partial stands.

## Compare the same stand at two viewing angles

The default view is vertical. Set `zenith_deg` in [0,90) and `azimuth_deg` to the observer's compass angle in the plot coordinate system. Positive X runs along the row. Positive Y runs across rows. The observer at 0° azimuth looks from +X, and at 90° from +Y. Use the same plant and placement seeds for both views.

The following synthetic example uses two 2 × 2 cm horizontal squares in a 10 × 10 cm periodic plot. Their projections coincide from above. At 45° across the row the upper square moves 3 cm along −Y. The fraction of rays hitting an organ doubles while their combined surface stays fixed.

```julia
const G = CalibrationStand.GB
function square(z)
    G.Mesh([G.Point3d(u,v,z) for (u,v) in ((0,0),(2,0),(2,2),(0,2))],
           [G.TriangleFace{Int}(1,2,3),G.TriangleFace{Int}(4,3,1)])
end
function demonstration(zenith_deg)
    p = stand(1; rows=1, density_m2=100, spacing_cm=10, zenith_deg, azimuth_deg=90)
    p.azimuths_rad[1] = 0.0  # align the synthetic squares with the plot
    add!(p, 1, [square(0),square(3)])
    cover(p)
end
@assert demonstration(0) == 0.04
@assert demonstration(45) == 0.08
```

In plot coordinates the ray through `(x,y,z)` meets the ground at `(x,y) − z tan(θ) (cos(α), sin(α))` where θ is the zenith angle and α is the observer azimuth. Apply this shift after rotating the individual and before periodic wrapping. The numerator and denominator share the same plane, so no additional cosine correction applies to the cover fraction. The gap fraction is `1 - cover(p)`. For an area perpendicular to the rays multiply the ground footprint by `cosd(zenith_deg)`. Near-horizontal rays span many periodic copies and increase computational cost.

Match the instrument's view angle, thermal time and selected tissues. A finite field of view can mix several ray directions. If published green area was inferred from gaps, compare the measured gap fraction or its published transformation once. Keep green area from destructive samples separate. Check whether each table uses fractions or percentages and whether cameras were perpendicular to the rows.

## Geometry and checks

Rows run along X and are equally spaced along Y. Each planting point is centred in a rectangle of width `10_000 / (density_m2 * spacing_cm)` cm along the row. Use a whole number of plants per row. With 54 plants and the example settings, the 18 × 3 planting grid covers 47.40 × 52.50 cm. The settings illustrate one layout and must match the experiment.

The pixel counts on X and Y are rounded independently from `s.size_cm .* ppcm`, giving 190 × 210 samples here. Pixel centres span the exact physical plot dimensions. Each triangle is translated as a whole across every periodic boundary it intersects. Overlaps count once, including overlap with periodic copies of the same plant. `cover(s)` equals `count(s.mask) / length(s.mask)`, between 0 and 1. The first index of the mask is X. Multiply the fraction by `prod(s.size_cm)` for the projected area in cm².

Report sensitivity to pixel density, orientation seed, plot size and mesh detail, especially near canopy closure. Compare a second calculation at twice the pixel density with the same plants and placement. Periodic copies remove bare margins and repeat the same neighbours. This optical union does not model competition or estimate leaf area index.

Near the horizon, projection can stretch one triangle across many periodic copies of the plot. The helper stops if a triangle's bounding box would require over 100,000 copies. Check angle units, mesh units and plot dimensions before trying a less oblique view.

Run [tests/stand.jl](../tests/stand.jl) in the AMAPSim environment to check layout, wrapping, overlaps and a bundled plant profile.
