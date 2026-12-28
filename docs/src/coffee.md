# Arabica coffee

```@raw html
<div id="growth-coffee" data-growth="Coffea arabica" data-end="3" data-rows="5"><img alt="Coffea arabica at stage 3" src="assets/coffee-final.webp"></div>
<p style="text-align:center"><a href="gallery.html?plant=coffee#plant-motion">Follow the coffee tree to stage 6 in 3D</a></p>
```

Stop at stage 1. The trunk has eight nodes. Its first pair of branches,
at node 7, has one internode on each side. Find these spreading branches (**plagiotropic axes**)
on the upright trunk (**orthotropic axis**). The same tip keeps
extending the trunk (**monopodial growth**). This combination is a feature
of [Roux's architectural model](origins.md).

By stage 3 the lower branches have had longer to extend. Pick one and
trace it back to the trunk in the [interactive coffee skeleton](read-coffee.md).
A **primary branch** grows directly from the trunk. It starts developing
without an intervening rest (**syllepsis**). A **secondary branch** grows
on a primary after a rest (**prolepsis**). Compare the two orders in
[Dauzat et al. (2013, Fig. 2)](https://www.alice.cnptia.embrapa.br/alice/bitstream/doc/979008/1/buildingfoundations.pdf#page=2).

The example uses the Julia architecture engine, seed 2026 and a curved
PlantGeom reference mesh for each blade. The sequence samples 25 horizons
between 0 and 3. At stage 3 it contains 311 stem segments and 613 leaves
(924 organs). Look below the first pair of branches. Each of the six
lowest trunk nodes still carries its two leaves.
In the [3D gallery](gallery.md), move **Stage** to 6. The same seed gives
6,337 organs, including 4,091 leaves. The leaves at those six nodes
have now fallen. Later stages extend the teaching
example beyond the observations used to illustrate the model.
The crown shape reflects the chosen traits and the example's post-processing.

## What changes in a neighbour's shade?

[Move a taller coffee tree to the east or west](@ref coffee-phototropism).
Follow four new internodes on the young tree. Switch phototropism and
light-dependent elongation on and off separately to see what sets the
direction of a shoot and what sets its length.

## Reproduce the final view's geometry

[Install the coffee example dependencies](@ref coffee-example-setup), then
run this in a fresh Julia session with the same environment.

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
reusing the fitted values. [Compare branch diameter laws and inspect
stem taper](@ref rubi-calibration) on ten irrigated Rubi trees.
