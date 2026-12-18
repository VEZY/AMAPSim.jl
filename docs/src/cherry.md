# Wild cherry · merisier

```@raw html
<div id="growth-merisier" data-growth="Merisier" data-end="6" data-rows="5"><img alt="Merisier at stage 6" src="assets/merisier-final.webp"></div>
<p style="text-align:center"><a href="gallery.html?plant=merisier#plant-motion">Explore flexion and wind in 3D ↗</a></p>
```

Follow the lower branches first. Move between stages 2 and 3 to find the
new lateral shoots. At stage 6 the seed-1 historical run has 637 axes and
2,334 organs. Axes also carry lateral products, so this is not a count of
woody branches.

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
Reproduce the last frame's analytical geometry from the root project.

```julia
using AMAPSim
include(joinpath(pkgdir(AMAPSim), "dev", "native", "native.jl"))
file = joinpath(pkgdir(AMAPSim), "test", "fixtures", "native_originals", "merisier.fpa")
tree = NativeAMAP.simulate(file, 6; seed=1)
NativeAMAP.observations(tree)["counts"]
```

For the public Julia model use [generate_plant](first-plant.md).
Its Xoshiro stream can give a different tree at the same seed. Compare
treatments within one engine.
