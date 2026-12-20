# Grow a branching plant

Press **Grow** to watch the tree develop. Switch between **Skeleton**,
**Branches** and **Plant** to see how the same shoots carry leaves.
Drag to turn the tree. Use **Stage** to inspect stages 0–12 in A–F
or the first three nodes in G.
Choose **Max** to jump to a stage and end playback there.
To watch the first internode emerge, select **G · Follow one bud**.

```@raw html
<link rel="stylesheet" href="assets/branching/lab.css">
<section id="branching-lab" aria-label="Interactive field tree">
  <div role="status" id="tree-status">The live model needs JavaScript and WebAssembly GC.
    You can also <a href="axes.html">compare the four plants as diagrams</a>.</div>
  <div id="tree-controls" hidden>
    <div class="tree-toolbar">
      <select id="tree-example" aria-label="Choose an example">
        <option value="A">A · Main axis</option>
        <option value="B">B · Delayed</option>
        <option value="C">C · Immediate</option>
        <option value="D">D · Third level</option>
        <option value="E" selected>E · Leafy tree</option>
        <option value="F">F · Fitted tree</option>
        <option value="G">G · Follow one bud</option>
        <option value="custom" hidden>Custom tree</option>
      </select>
      <div id="tree-modes" role="group" aria-label="Representation">
        <button data-view="skeleton">Skeleton</button>
        <button data-view="wood">Branches</button>
        <button data-view="plant">Plant</button>
      </div>
      <button id="tree-wind" aria-pressed="false">
        <svg width="20" height="18" viewBox="0 0 24 20" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" aria-hidden="true">
          <path d="M2 7h8a2.8 2.8 0 1 0-2.8-2.8M4 10.5h15a3 3 0 1 0-3-3M2 14h10a2.4 2.4 0 1 1-2.4 2.4"/>
        </svg>Wind
      </button>
    </div>
    <div id="tree-notice" role="status" hidden></div>
    <div id="tree-bud" hidden>
      <div role="group" aria-label="Branching at node 1">
        <button data-timing="1">Immediate (sylleptic)</button>
        <button data-timing="0">Delayed (proleptic)</button>
      </div>
      <div id="tree-bud-note" role="status"></div>
    </div>
    <div class="tree-view">
      <div id="tree-stage-view" tabindex="0" role="img" aria-label="Field tree in 3D. Drag or use arrow keys to rotate." aria-describedby="tree-counts">
        <canvas id="tree-lines" aria-hidden="true"></canvas>
        <canvas id="tree-surfaces" aria-hidden="true"></canvas>
      </div>
      <div class="tree-legend" hidden>
        <span>Main axis</span><span>Lateral</span><span>Order 2</span><span>Bud</span>
      </div>
      <button id="tree-camera">Reset view</button>
    </div>
    <div class="tree-play">
      <button id="tree-run">Grow</button>
      <label for="tree-stage">Stage <output for="tree-stage"></output></label>
      <input type="range" id="tree-stage" aria-label="Stage" min="0" max="12" value="6">
      <label>Max <select id="tree-max" aria-label="Maximum stage"></select></label>
    </div>
    <div class="tree-summary">
      <div id="tree-counts" aria-live="polite" aria-atomic="true">
        <span><b id="tree-axes"></b> axes</span>
        <span><b id="tree-segments"></b> segments</span>
        <span><b id="tree-size"></b> total length</span>
      </div>
      <button id="tree-reset">Reset all</button>
    </div>
    <details id="tree-settings">
      <summary>Adjust the tree</summary>
      <div class="tree-fields">
        <fieldset>
          <legend>Growth</legend>
          <label for="tree-order">Maximum order</label>
          <select id="tree-order">
            <option value="0">0 · Main axis</option><option value="1">1 · Laterals</option>
            <option value="2" selected>2 · Third level</option>
          </select>
          <label for="tree-time">Branching</label>
          <select id="tree-time"><option value="0">Delayed (proleptic)</option><option value="1">Immediate (sylleptic)</option></select>
          <label for="tree-length">Internode <output for="tree-length"></output></label>
          <input id="tree-length" type="range" min="0.5" max="2" step="0.1" value="1">
          <label for="tree-angle">Branch angle <output for="tree-angle"></output></label>
          <input id="tree-angle" type="range" min="20" max="80" value="33">
          <label for="tree-phase">Divergence <output for="tree-phase"></output></label>
          <input id="tree-phase" type="range" min="90" max="180" step="0.5" value="137.5">
          <label for="tree-stiffness">Stiffness <output for="tree-stiffness"></output></label>
          <input id="tree-stiffness" type="range" min="100" max="10000" step="100" value="1000">
        </fieldset>
        <fieldset id="tree-foliage">
          <legend>Leaves</legend>
          <label for="tree-shape">PlantGeom mesh</label>
          <select id="tree-shape"><option value="broadleaf">Broadleaf</option><option value="lobed">Lobed</option></select>
          <label for="tree-blade">Blade length <output for="tree-blade"></output></label>
          <input id="tree-blade" type="range" min="0.6" max="2.4" step="0.1" value="1.9">
          <label for="tree-tilt">Leaf angle <output for="tree-tilt"></output></label>
          <input id="tree-tilt" type="range" min="30" max="105" value="49">
          <label for="tree-bend">Leaf bend <output for="tree-bend"></output></label>
          <input id="tree-bend" type="range" min="-45" max="75" value="26">
        </fieldset>
      </div>
    </details>
  </div>
</section>
<script src="assets/motion/surface.js"></script>
<script src="assets/motion/timeline.js"></script>
<script type="module" src="assets/branching/lab.js"></script>
```

## Follow one axillary bud

Select **G**. Only the main stem and the side shoot at node 1 are shown
and counted. Each step adds one node to the main stem. Stop at step 2
and switch between the two kinds of branching.

- **Syllepsis** (immediate branching). The bud starts developing at node 1.
  Its first internode extends as node 2 appears on the main stem.
- **Prolepsis** (delayed branching). The bud rests for one extra step here.
  At step 1 a dashed ring in **Skeleton** marks the resting site. At
  step 2 the ring turns solid and the new axis enters the count.
  Its first internode extends as node 3 appears.

The two axes have the same rhythm in G. Each **growth unit** contains
two internodes, so a step shows half a unit.

```@raw html
<p><a href="read-coffee.html?step=timing#reading-lab">Compare the two histories side by side</a>.</p>
```

## Read the tree

**E · Leafy tree** opens at stage 6. Switch to **Branches** to look through
the crown. In **Skeleton**, each line is an internode. A hollow circle
marks an axis that has started but has no internode yet. It already counts
as an axis. The length shown adds up all the internodes, including those
on side shoots. Changing the view keeps the same plant, stage and scale.

Try the [four workshop examples](axes.md) at stage 3. In A–F a stage
shows a whole **flush** (one uninterrupted period of extension). Each
axis adds one internode near the start of its own flush. The stem and an
immediate lateral can therefore both be visible in the first frame.

- **A** starts with the main axis alone.
- **B** and **C** both have four axes. In B a new lateral waits until
  the end of the growth unit. In C it starts during that unit. Each
  lateral gains one segment, bringing the total from six to nine.
- **D** lets the first laterals branch in turn. Under **Adjust the tree**,
  set branching to *Immediate*. The limit on consecutive immediate
  branching keeps the new order-2 axes from elongating.

**F · Fitted tree** reopens the [guided calibration](calibrate.md) at
stage 3. Turn the seven segments in **Branches**. The leader measures
4.2 cm and the total length of all shoots is 9.8 cm. Switch to **Plant**
to add illustrative foliage.

## Give the shoots shape

Choose **Plant** on any example. Each internode carries a blade at its tip.
The second node on each lateral bears a flower. When the next internode
appears, a berry takes its place. These are illustrative rules for the
viewer. The workshop files describe shoots only.

Under **Adjust the tree** in A–F, change the **divergence angle** to
turn successive insertions around their parent. This changes their spiral
arrangement (**phyllotaxy**). **Leaf angle** opens a blade away from
the stem. **Leaf bend** curves the blade from base to tip. Try a lobed
leaf, then switch on **Wind**. This animation leaves the growth calculations
unchanged. Explore more shapes in the [PlantGeom library](meshes.md).

## What runs in the browser?

A small Julia model compiled to WebAssembly runs on your device. It uses
AMAPSim's timing, branching limits, dimensions and bending functions.
The controls cover stages 0–12 and orders 0–2 in A–F. G follows the first
three nodes, with fixed geometry settings. A stage has no fixed calendar duration.
WebGL 2 draws PlantGeom meshes on this skeleton. The skeleton also works
without WebGL.

[Fit a tree from measurements](calibrate.md) using the same model.
To explore random branching with a historical species model,
[grow a wild cherry](cherry.md) and change its seed. For your own FPA file
or a PlantSimEngine coupling, continue in the [Julia workshop](first-plant.md)
and [give the organs shape](shape.md).
