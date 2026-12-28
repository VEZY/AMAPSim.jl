# Overhead cover of a periodic stand

Use [stand.jl](../scripts/stand.jl) to measure the fraction of a rectangular plot covered by the union of vertical projections of aerial organs. Supply one local scene per individual in centimetres, with the stem base at `(0,0)` in the horizontal plane. Exclude ground, roots and rendering objects before projection. All supplied triangles count, including dry tissue. The calculation uses geometry alone, with no shadows or colour threshold. Compare against all-tissue overhead cover. A green-only measurement requires matching organ selection or segmentation.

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

## Geometry and checks

Rows run along X and are equally spaced along Y. Each planting point is centred in a rectangle of width `10_000 / (density_m2 * spacing_cm)` cm along the row. Use a whole number of plants per row. With 54 plants and the example settings, the 18 × 3 planting grid covers 47.40 × 52.50 cm. The settings illustrate one layout and must match the experiment.

The pixel counts on X and Y are rounded independently from `s.size_cm .* ppcm`, giving 190 × 210 samples here. Pixel centres span the exact physical plot dimensions. Each triangle is translated as a whole across every periodic boundary it intersects. Overlaps count once, including overlap with periodic copies of the same plant. `cover(s)` equals `count(s.mask) / length(s.mask)`, between 0 and 1. The first index of the mask is X. Multiply the fraction by `prod(s.size_cm)` for the projected area in cm².

Report sensitivity to pixel density, orientation seed, plot size and mesh detail, especially near canopy closure. Compare a second calculation at twice the pixel density with the same plants and placement. Periodic copies remove bare margins and repeat the same neighbours. This optical union does not model competition or estimate leaf area index.

Run [tests/stand.jl](../tests/stand.jl) in the AMAPSim environment to check layout, wrapping, overlaps and a bundled plant profile.
