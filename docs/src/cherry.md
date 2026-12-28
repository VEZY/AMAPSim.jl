# Wild cherry · merisier

Press **Grow** and follow a side shoot from stage 2 to stage 3. Switch
to **Branches** to look through the leaves. At the same stage, use the
arrows beside **Seed** to grow another tree with the same species parameters.

```@example
using AMAPSim # hide
include(joinpath(pkgdir(AMAPSim), "docs", "historical_lab.jl")) # hide
historical_lab("merisier", "Wild cherry", 6, 7) # hide
```

Move **Stage** from 6 to 7 to see the next flush. With seed 1 the
tree now has 989 active axes and 830 leaves. Set **Max** to choose
the last stage of **Grow**. The duration of a stage depends on the model.

## What changes with the seed?

At stage 6, seed 1 gives 637 axes and 2,334 organs, including 534 leaves.
Try seed 2. Only 412 axes and 336 leaves remain at this stage. In
**Skeleton**, the circles mark buds that have yet to extend. The count
includes these axes and the short axes that carry leaves. It therefore
exceeds the number of woody branches you see.

The browser runs Julia code compiled to WebAssembly. It uses the growth
unit and branching laws extracted from `merisier.fpa`. At the end of each
unit the model works back from the tip. The fate of one site can change
the probability of branching at the next. A successful lateral shoot
starts extending in the following unit. New leaves appear during growth
and old leaves fall. Returning to a seed repeats the same random draws.

This example covers seven whole stages and seeds 1–100 of the historical
LP64 model. **Wind** animates the drawing only. For different growth laws
or another species, use the [Julia workshop](first-plant.md).

Compare this with [Rauh](rauh.md), where the same seed change at stage 2
affects whether an inflorescence develops. To fit branching rules to
observations, follow the [guided calibration](calibrate.md).

## Compare with the recorded growth sequence

The original Julia run shows intermediate stages for seed 1.

```@raw html
<div id="growth-merisier" data-growth="Merisier" data-end="6" data-rows="5"><img alt="Merisier at stage 6" src="assets/merisier-final.webp"></div>
<p style="text-align:center"><a href="gallery.html?plant=merisier#plant-motion">Explore flexion and wind in 3D ↗</a></p>
```

At stage 2, all 25 leaves use `feumeri2`, drawing number 4 in this model.
Search for `merisier` in the [PlantGeom library](meshes.md) to compare it
with `feumeri` and `feumeri1`. The drawing number at each growth unit's
physiological age determines which blade appears.

## Repeat a branching experiment

Open the [workshop](first-plant.md) with its default tree, **Historical
AMAPsim (LP64)**, seed 1 and stage 2. Highlight *feuilles*. The original
has 25 leaf segments. In **Lateral productions** choose that production,
**Neoformed zone**, **Immediate**, **Initial branching probability**.
At bearer age 1 and position 1 change the value to 0. Apply and simulate
with **Compare with starting model**. Look for 24 leaf segments. Follow rank
11 of the trunk to rank 6 of the short shoot to locate the difference.

The animation uses the developmental engine in `dev/native/native.jl`.
After [installing AMAPSim](@ref install-amapsim), run this example to
reproduce the last interactive stage. Use 6 for the last recorded frame.

```julia
using AMAPSim
include(joinpath(pkgdir(AMAPSim), "dev", "native", "native.jl"))
file = joinpath(pkgdir(AMAPSim), "test", "fixtures", "native_originals", "merisier.fpa")
tree = NativeAMAP.simulate(file, 7; seed=1)
NativeAMAP.observations(tree)["counts"]
```

For the public Julia model use [generate_plant](first-plant.md).
Pass `product_symbols=joinpath(pkgdir(AMAPSim), "examples", "organs", "merisier.toml")`
to label the `feuilles` program. At stage 2 with seed 1 this gives 25
`:Leaf` nodes. The mixed program `rameaux_courts_et_fleurs` keeps its
default symbol. See [how to declare mixed programs](@ref product-symbols).
Its Xoshiro stream can give a different tree at the same seed. Compare
treatments within one engine.

The `feumeri2` drawing comes from the AMAPSim symbol library, AMAP
(CIRAD), via PlantGeom, under [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/).
The viewer converts the drawing to the simulated frame and rounds its
coordinates to four decimals. The [browser kernel and build instructions](https://github.com/VEZY/AMAPSim.jl/tree/main/docs/wasm)
include the [license notices](https://github.com/VEZY/AMAPSim.jl/tree/main/dev/native)
for the historical routines.
