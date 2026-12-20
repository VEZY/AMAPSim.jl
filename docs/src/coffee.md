# Arabica coffee

```@raw html
<div id="growth-coffee" data-growth="Coffea arabica" data-end="3" data-rows="5"><img alt="Coffea arabica at stage 3" src="assets/coffee-final.webp"></div>
<p style="text-align:center"><a href="gallery.html?plant=coffee#plant-motion">Follow the coffee tree to stage 6 in 3D</a></p>
```

Try the [interactive coffee skeleton](read-coffee.md) to trace a single branch.
Start near stage 1. Find the first spreading branches on the upright trunk.
By stage 3 the basal branches have had longer to extend. Look for opposite
pairs, then for the shorter laterals on them. The file uses Roux's
architectural model and differentiates trunk, primary branch, secondary
branch and leaf production.

The example uses the Julia architecture engine, seed 2026 and a curved
PlantGeom reference mesh for each blade. The sequence samples 25 horizons
between 0 and 3. At stage 3 it contains 924 geometric records.
In the [3D gallery](gallery.md), move **Stage** to 6. The same seed gives
6,337 organs, including 4,091 leaves. Later stages extend the teaching
example beyond the observations used to illustrate the model.
The crown shape reflects the chosen traits and the example's post-processing.

## Reproduce the final view's geometry

From the checkout's root Julia environment run the example in a fresh session.

```julia
using AMAPSim
include(joinpath(pkgdir(AMAPSim), "examples", "coffee", "run.jl"))
snapshot = grow_coffee(3; seed=2026)
validate_architecture(snapshot)
write_plant("coffee.opf", snapshot.result)
```

Loading only the raw FPA omits the coffee-specific organ mapping, trait
sampling, blade expansion and posture corrections. Follow the [worked
example](49-coffee-tutorial.md) to examine each hypothesis. Compare the
[measured and simulated means](53-coffee-growth-and-geometry.md) before
reusing the fitted values.
