# Compare growing plants

Choose **Eucalyptus PF1** and slide from stage 16 to 40. Choose **Max**
to jump to a stage and stop playback there. Press **Grow** to watch the
plant reach it with the camera fixed. Drag to turn the plant.

```@raw html
<link rel="stylesheet" href="assets/motion/viewer.css">
<section id="plant-motion" aria-label="Whole plant in 3D">
  <div class="motion-head">
    <select aria-label="Plant">
      <option value="coffee" data-page="coffee.html#growth-coffee">Arabica coffee</option>
      <option value="merisier" data-page="cherry.html#branching-lab">Wild cherry</option>
      <option value="rauh" data-page="rauh.html#branching-lab">Rauh architecture</option>
      <option value="Coco" data-page="collection.html#growth-Coco">Coconut palm</option>
      <option value="eucapf2" data-page="collection.html#growth-eucapf2">Eucalyptus PF1</option>
      <option value="fagus" data-page="collection.html#growth-fagus">Beech</option>
      <option value="pinmar" data-page="collection.html#growth-pinmar">Maritime pine</option>
      <option value="pinoir" data-page="collection.html#growth-pinoir">Black pine</option>
      <option value="CheryTree" data-page="collection.html#growth-CheryTree">Cherry variant</option>
    </select>
    <a href="coffee.html#growth-coffee">Growth notes</a>
  </div>
  <div class="viewport">
    <img src="assets/coffee-final.webp" alt="Arabica coffee at stage 3">
    <canvas hidden tabindex="0" aria-label="Rotate with the arrow keys. Use plus and minus to zoom."></canvas>
    <div class="camera" hidden>
      <button type="button" aria-label="Zoom in">+</button>
      <button type="button" aria-label="Zoom out">−</button>
      <button type="button" aria-label="Reset camera, flexion and wind">Reset</button>
    </div>
    <span role="status">Interactive view requires JavaScript and WebGL 2.</span>
  </div>
  <div class="motion-growth" hidden>
    <button id="motion-grow" type="button">Grow</button>
    <label for="motion-stage">Stage <output for="motion-stage"></output></label>
    <input id="motion-stage" type="range" min="1" max="6" value="3">
    <label>Max <select id="motion-max" aria-label="Maximum stage"></select></label>
  </div>
  <div class="motion-summary" hidden aria-live="polite"></div>
  <div class="motion-controls" hidden>
    <div><label for="stem-bend">Stem bend</label><output for="stem-bend"></output><input type="range" min="-25" max="25" value="0" id="stem-bend"></div>
    <div><label for="leaf-bend">Leaf bend</label><output for="leaf-bend"></output><input type="range" min="-65" max="65" value="0" id="leaf-bend"></div>
    <div><label for="wind">Wind</label><output for="wind"></output><input type="range" min="0" max="100" value="0" id="wind"></div>
    <button type="button" id="wind-toggle">Start wind</button>
  </div>
</section>
<script defer src="assets/motion/surface.js"></script>
<script defer src="assets/motion/timeline.js"></script>
<script defer src="assets/motion/viewer.js"></script>
```

**Live** runs [wild cherry](cherry.md) and [Rauh](rauh.md) in the browser
with seed 1. Follow their links to change the seed or try the
[branching lab](branching-lab.md) to change how shoots form.
**Julia replay** shows successive 3D snapshots of one simulation per
plant. These are model stages. Their duration varies between profiles.
**Reset** returns to the opening stage in still air.

Try **Leaf bend** at +40° on the coffee tree. Each blade curves down
from its own attachment. Now try **Stem bend**. The crown moves with
the stem while its base stays fixed. On the young coconut palm, five
sections of each leaflet bend together along one guide.

The angles add to the shape at the selected stage. Wind strength is relative.
These visual effects leave growth unchanged and do not predict wind loads.

## Follow growth

Watch the timing of the first laterals, the spacing between successive
tiers and the appearance of the leaves. Each sequence uses a fixed camera.
Scale and virtual time differ between sequences. Open a plant below
and use **Play** or drag the slider under its recorded sequence. The
recording keeps the original parameters even if you change the live model.

Rauh, wild cherry and the [historical collection](collection.md) use the
original organ drawings from the [PlantGeom reference mesh library](meshes.md)
where a drawing table is available. AMAPSim scales and orients each mesh.
Credit for the drawings goes to AMAP (CIRAD), AMAPSim symbol
library, [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/).
Coffee uses the [blade fitted for its teaching model](53-coffee-growth-and-geometry.md).

```@raw html
<div class="plates">
<a href="coffee.html"><img src="assets/coffee-final.webp" alt="Leafy Arabica coffee tree">Arabica coffee ↗</a>
<a href="cherry.html"><img src="assets/merisier-final.webp" alt="Wild cherry with lateral shoots">Wild cherry ↗</a>
<a href="rauh.html"><img src="assets/rauh-final.webp" alt="Rauh architectural example">Rauh architecture ↗</a>
</div>
```

| Example | What you can investigate | Evidence |
|---|---|---|
| [Coffee](coffee.md) | Opposite pairs, delayed laterals and expanding leaves | Documented teaching model with published observations, fitted and illustrative values |
| [Wild cherry](cherry.md) | Branching sites and different random streams | Historical FPA and numerical C++ controls |
| [Rauh](rauh.md) | Repeated tiers and upright growth | Architectural model, no species assignment |
| [Six more profiles](collection.md) | Coconut palm, eucalyptus, beech, pines and a second cherry | Historical database, demonstration runs only |

The nine files in the original `ParameterFiles.Plant` folder include variants.
Seven ran in this review, including the merisier. The other two are
[documented with their limits](collection.md). The gallery presents no
independently validated cultivar library.
