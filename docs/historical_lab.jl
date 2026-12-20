# One set of controls for the reviewed historical profiles.
function historical_lab(species, label, opening, limit; show_flowers=false)
    flowers = show_flowers ? """<span><b id="tree-flowers"></b> inflorescences</span>""" : ""
    settings = species == "rauh" ? """
    <div class="rauh-settings" role="group" aria-label="Rauh growth and geometry">
      <div>
        <label for="tree-branching">Branching <output for="tree-branching">100%</output></label>
        <input id="tree-branching" type="range" min="0" max="100" step="5" value="100" aria-describedby="tree-seed-hint">
      </div>
      <div id="tree-leaf-setting">
        <label for="tree-insertion">Leaf insertion <output for="tree-insertion">45°</output></label>
        <input id="tree-insertion" type="range" min="5" max="120" step="5" value="45">
      </div>
      <div class="rauh-note"><strong id="tree-branches" aria-live="polite"></strong>
        <span id="tree-seed-hint"></span></div>
    </div>""" : ""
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
      <label for="tree-stage">Stage <output for="tree-stage"></output></label>
      <input id="tree-stage" type="range" min="1" max="$limit" value="$opening">
      <label>Max <select id="tree-max" aria-label="Maximum stage"></select></label>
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
    $settings
  </div>
</section>
<script src="assets/motion/surface.js"></script>
<script src="assets/motion/timeline.js"></script>
<script type="module" src="assets/branching/lab.js"></script>
""")
end
