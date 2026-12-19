# Grow a branching plant

What changes when a bud starts growing earlier? Choose **B** and then **C**.
Both plants have four axes at stage 3. Count the extra segments on the laterals.

```@raw html
<link rel="stylesheet" href="assets/branching/lab.css">
<section id="branching-lab" aria-label="Interactive field tree">
  <div role="status" id="tree-status">The live model needs JavaScript and WebAssembly GC.
    You can also <a href="axes.html">compare the four plants as diagrams</a>.</div>
  <div id="tree-controls" hidden>
    <div class="tree-presets" role="group" aria-label="Workshop checkpoints at stage 3">
      <button data-example="A"><b>A</b> Main axis</button>
      <button data-example="B"><b>B</b> Delayed</button>
      <button data-example="C"><b>C</b> Immediate</button>
      <button data-example="D"><b>D</b> Third level</button>
    </div>
    <div class="tree-grid">
      <div class="tree-view">
        <div class="tree-legend">
          <span>Main axis</span><span>Lateral</span><span>Order 2</span><span>Bud</span>
        </div>
        <canvas tabindex="0" role="img" aria-label="Field tree in 3D. Drag or use arrow keys to rotate." aria-describedby="tree-counts"></canvas>
        <div class="tree-tools"><span>Drag to rotate</span><button id="tree-camera">Reset view</button></div>
        <div class="tree-play">
          <button id="tree-run">Play</button>
          <input type="range" id="tree-stage" aria-label="Stage" min="0" max="8" value="6">
          <label for="tree-stage">Stage <output for="tree-stage"></output></label>
        </div>
      </div>
      <div class="tree-fields">
        <label for="tree-order">Maximum order</label>
        <select id="tree-order">
          <option value="0">0 · Main axis</option>
          <option value="1">1 · Laterals</option>
          <option value="2" selected>2 · Third level</option>
        </select>
        <label for="tree-time">Branching</label>
        <select id="tree-time">
          <option value="0">Delayed</option><option value="1">Immediate</option>
        </select>
        <label for="tree-length">Internode <output for="tree-length"></output></label>
        <input id="tree-length" type="range" min="0.5" max="2" step="0.1" value="1">
        <label for="tree-angle">Insertion angle <output for="tree-angle"></output></label>
        <input id="tree-angle" type="range" min="20" max="80" value="50">
        <label for="tree-phase">Divergence <output for="tree-phase"></output></label>
        <input id="tree-phase" type="range" min="90" max="180" step="0.5" value="137.5">
        <label for="tree-stiffness">Stiffness <output for="tree-stiffness"></output></label>
        <input id="tree-stiffness" type="range" min="100" max="10000" step="100" value="1000">
      </div>
    </div>
    <div class="tree-summary">
      <div id="tree-counts" aria-live="polite" aria-atomic="true">
        <span><b id="tree-axes"></b> axes</span>
        <span><b id="tree-segments"></b> segments</span>
        <span><b id="tree-size"></b> total length</span>
      </div>
      <button id="tree-reset">Reset all</button>
    </div>
  </div>
</section>
<script type="module" src="assets/branching/lab.js"></script>
```

## Read the tree

Each coloured line is an internode. A hollow circle marks an axis that has
started but has no internode yet. It already counts as an axis. **Total
length** adds up all the internodes, including those on side shoots.
**Play** keeps a fixed scale as the tree grows. Moving a slider fits
the view to the tree. Use the scale bar to compare lengths.

- **Timing.** At stage 3, B has six segments and C has nine. In B a new
  lateral waits until the end of the growth unit to start. In C it starts
  during that unit. Each lateral gains one segment.
- **Order.** Compare B and D. The first laterals can now branch in turn.
  Set D to *Immediate*. The limit on consecutive immediate branching in
  these examples keeps the new order-2 axes from elongating.
- **Shape.** Press **Reset all** and vary divergence, the angle around the
  parent between successive shoots. Insertion angle controls how far a shoot
  departs from its parent. Lower stiffness to accentuate bending on longer
  shoots. Stiffness is the workshop's empirical parameter.

## What runs in the browser?

Each change runs a small Julia model compiled to WebAssembly on your device.
It uses AMAPSim's timing, branching limits, dimensions and bending functions
for a deterministic teaching tree. Each growing axis produces one internode
per growth unit. The controls cover stages 0–8 and orders 0–2.
A stage is a growth coordinate, with no fixed calendar duration.

[Download the four workshop files](axes.md) to reproduce the checkpoints.
For a species with leaves, random events, your own FPA file or a
PlantSimEngine coupling, continue in the [Julia workshop](first-plant.md)
and [give the organs shape](shape.md).
