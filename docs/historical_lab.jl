# One set of controls for the reviewed historical profiles.
function historical_lab(species, label, last_stage; show_flowers=false)
    flowers = show_flowers ? """<span><b id="tree-flowers"></b> flowers</span>""" : ""
    Base.HTML("""
<link rel="stylesheet" href="assets/branching/lab.css">
<section id="branching-lab" data-species="$species" aria-label="$label simulation">
  <div id="tree-status" role="status">Live growth needs JavaScript and WebAssembly GC.
    <a href="#growth-$species">Watch the recorded tree</a>.</div>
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
      <div id="tree-stage-view" tabindex="0" role="img" aria-label="$label in 3D. Drag or use arrow keys to rotate." aria-describedby="tree-counts">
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
      <input id="tree-stage" type="range" min="1" max="$last_stage" value="$last_stage">
      <label for="tree-stage">Stage <output for="tree-stage"></output></label>
    </div>
    <div class="tree-summary">
      <div id="tree-counts" aria-live="polite" aria-atomic="true">
        <span><b id="tree-axes"></b> axes</span>
        <span><b id="tree-segments"></b> organs</span>
        <span><b id="tree-size"></b> leaves</span>
        $flowers
      </div>
      <button id="tree-reset">Reset all</button>
    </div>
  </div>
</section>
<script src="assets/motion/surface.js"></script>
<script type="module" src="assets/branching/lab.js"></script>
""")
end
