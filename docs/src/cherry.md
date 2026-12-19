# Wild cherry · merisier

Press **Grow** and follow a side shoot from stage 2 to stage 3. Switch
to **Branches** to look through the leaves. At the same stage, use the
arrows beside **Seed** to grow another tree with the same species parameters.

```@raw html
<link rel="stylesheet" href="assets/branching/lab.css">
<section id="branching-lab" data-species="merisier" aria-label="Wild cherry simulation">
  <div id="tree-status" role="status">Live growth needs JavaScript and WebAssembly GC.
    <a href="#growth-merisier">Watch the recorded tree</a>.</div>
  <div id="tree-controls" hidden>
    <div class="tree-toolbar">
      <div class="seed-picker">
        <button data-shift="-1" aria-label="Previous seed">−</button>
        <input id="tree-seed" type="hidden" value="1">
        <span>Seed <output for="tree-seed">1</output></span>
        <button data-shift="1" aria-label="Next seed">+</button>
      </div>
      <div id="tree-modes" role="group" aria-label="Representation">
        <button data-view="skeleton">Skeleton</button>
        <button data-view="wood">Branches</button>
        <button data-view="plant">Plant</button>
      </div>
      <button id="tree-wind" aria-pressed="false">Wind</button>
    </div>
    <div id="tree-notice" role="status" hidden></div>
    <div class="tree-view">
      <div id="tree-stage-view" tabindex="0" role="img" aria-label="Wild cherry in 3D. Drag or use arrow keys to rotate." aria-describedby="tree-counts">
        <canvas id="tree-lines" aria-hidden="true"></canvas>
        <canvas id="tree-surfaces" aria-hidden="true"></canvas>
      </div>
      <div class="tree-legend" hidden>
        <span>Trunk</span><span>Order 1</span><span>Order 2+</span><span>Bud</span>
      </div>
      <button id="tree-camera">Reset view</button>
    </div>
    <div class="tree-play">
      <button id="tree-run">Grow</button>
      <input id="tree-stage" type="range" min="1" max="6" value="6">
      <label for="tree-stage">Stage <output for="tree-stage"></output></label>
    </div>
    <div class="tree-summary">
      <div id="tree-counts" aria-live="polite" aria-atomic="true">
        <span><b id="tree-axes"></b> axes</span>
        <span><b id="tree-segments"></b> organs</span>
        <span><b id="tree-size"></b> leaves</span>
      </div>
      <button id="tree-reset">Reset all</button>
    </div>
  </div>
</section>
<script src="assets/motion/surface.js"></script>
<script type="module" src="assets/branching/lab.js"></script>
```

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

This example covers six whole stages and seeds 1–100 of the historical
LP64 model. **Wind** animates the drawing only. For different growth laws
or another species, use the [Julia workshop](first-plant.md).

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

The `feumeri2` drawing comes from the AMAPSim symbol library, AMAP
(CIRAD), via PlantGeom, under [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/).
The viewer converts the drawing to the simulated frame and rounds its
coordinates to four decimals. The [browser kernel and build instructions](https://github.com/VEZY/AMAPSim.jl/tree/main/docs/wasm)
include the [license notices](https://github.com/VEZY/AMAPSim.jl/tree/main/dev/native)
for the historical routines.
