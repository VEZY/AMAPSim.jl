# Rauh's architectural model

Set **Branching** to **60%**, then change **Seed** to grow another crown.
Move **Leaf insertion** to see how the blades turn on the same branches.

```@example
using AMAPSim # hide
include(joinpath(pkgdir(AMAPSim), "docs", "historical_lab.jl")) # hide
historical_lab("rauh", "Rauh", 4, 8; show_flowers=true) # hide
```

## What changes with the seed?

At stage 4, switch to **Branches** and compare these runs. The branch
counter includes each woody side axis with at least one internode. The
axis count also includes the trunk, waiting buds and axes that carry
leaves or flowers.

| Branching | Seed | Developed branches | Leaves | Inflorescences |
|---|---|---|---|---|
| 100% | 1 | 162 | 318 | 159 |
| 100% | 2 | 162 | 318 | 157 |
| 60% | 1 | 58 | 135 | 57 |
| 60% | 2 | 67 | 165 | 54 |

**Branching** sets the probability that an eligible site produces a
woody side axis. At 60% each accepted axis can itself branch later.
Skipping one early shoot removes all its potential descendants. Press
**Grow** to follow the same seed up to **Max**. Change **Max** to jump
to the chosen stage. With the original settings and seed 1, moving
**Stage** from 4 to 8 takes the tree from 162 to 1,098 developed branches.

Switch to **Plant** and try **Leaf insertion** at 15° and 90°. The angle
is measured from the supporting stem before the model bends the blade.
The final tilt also depends on the stem's orientation. The branch count
and the sites bearing leaves stay fixed.

## Which buds produce inflorescences?

**Reset all** restores the historical settings of 100% branching and 45°
leaf insertion. At these settings all 100 seeds produce the same woody
structure and leaves at each stage. The potential flowering sites are
fixed too. Each preformed floral axis has a 90% chance of elongating.
At stage 4 the count ranges from 152 to 174 inflorescences across the
100 seeds.

Set **Stage** to **2** and **Seed** to **1**. Five inflorescences have
developed. Press **+** once. The second plant still has 150 axes, but
only four inflorescences and 194 organs instead of 195. An axis can
finish its first growth unit without producing a visible organ. The
open circles in **Skeleton** mark buds still waiting to start.

At stage 4, seed 1 has 2,129 active organs. The browser draws 1,652 stem
segments, 318 leaf blades and 159 floral symbols. Each five-petalled
symbol represents one simulated `inflo` organ. **Wind** moves the drawing
without changing the counts.

## Follow the first flush more closely

This recording uses the original parameters and seed 1 regardless of
the sliders above. Move its slider from 1 to 1.167 to see the first five
inflorescences. Each is drawn as a single flower.

```@raw html
<div id="growth-rauh" data-growth="Rauh" data-end="4" data-rows="5"><img alt="Rauh at stage 4" src="assets/rauh-final.webp"></div>
<p style="text-align:center"><a href="gallery.html?plant=rauh#plant-motion">Explore flexion and wind in 3D ↗</a></p>
```

Trace the trunk between successive groups of branches. In Rauh's model,
rhythmic growth of the main axis and upright branches produces a tiered
structure. Inspect the axis tips as well as their points of insertion.
Read [Barthélémy & Caraglio (2007)](https://doi.org/10.1093/aob/mcl260)
for the distinction between architectural strategy and species-specific form.

## Read the drawings

Open the [reference mesh library](meshes.md) and search for `mod_Rauh`
to compare the drawings.

The `inflo` production uses drawing symbol 5 (`fleu101`).
Its width scales the entire flower. The stalk spans just 7.5% of that width.
PlantGeom supplies the green blade `feulit2` (symbol 6). It spans 0.30
across the drawing, so a diameter parameter of 30 cm gives a 9 cm blade.

## Find the leaves in the graph

The [botanical profile](@ref product-symbols) names the products of
`feuille` and `inflo` in the Julia MTG. At stage 2, the public generator
gives 54 leaves and five inflorescences with seed 1. Follow the
[worked example](@ref inspecting-products) to count them before drawing
the plant and compare with the historical MTG view. Julia uses Xoshiro
by default, so the same seed can produce a different tree in the browser.

## Reproduce the browser simulation

The interactive model uses the same WebAssembly module as the
[wild cherry](cherry.md). Its growth laws come from `mod_Rauh.fpa`.
The eight whole stages and seeds 1–100 illustrate an architectural model.
They do not establish the parameters of any particular species.

To reproduce the last stage at the original settings in the historical
Julia engine, [install AMAPSim](@ref install-amapsim) and run this example.

```julia
using AMAPSim
include(joinpath(pkgdir(AMAPSim), "dev", "native", "native.jl"))
file = joinpath(pkgdir(AMAPSim), "test", "fixtures", "native_originals", "mod_Rauh.fpa")
plant = NativeAMAP.simulate(file, 8; seed=1)
NativeAMAP.observations(plant)["counts"]
```

[Calibrate a small plant step by step](calibrate.md) or compare the first
tier with the [coffee tree](coffee.md).

The `feulit2` and `fleu101` drawings come from the AMAPSim symbol library,
AMAP (CIRAD), via PlantGeom, under [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/).
The viewer converts the LineTree axes and winding, then rounds the
coordinates to four decimals. See the [compiler and source notices](https://github.com/VEZY/AMAPSim.jl/tree/main/docs/wasm).
