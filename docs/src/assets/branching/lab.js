const lab = document.querySelector("#branching-lab");
const historical = lab.dataset.species;
const field = name => lab.querySelector("#tree-" + name);
const canvas = field("stage-view");
const lines = field("lines"), surface = field("surfaces");
const ctx = lines.getContext("2d");
const controls = (historical ? ["stage", "seed"] :
                  ["stage", "order", "time", "length", "angle", "phase", "stiffness"]).map(field);
const rauh = historical === "rauh";
if (rauh) controls.push(field("branching"), field("insertion"));
const leaves = historical ? [] : ["shape", "blade", "tilt", "bend"].map(field);
const lastStage = Number(field("stage").max);
const initialLeaves = leaves.map(input => input.value);
const initialControls = controls.map(input => Number(input.value));
const examples = {
  A: [3, 0, 0, 1, 60, 180, 10000],
  B: [3, 1, 0, 1, 60, 180, 10000],
  C: [3, 1, 1, 1, 60, 180, 10000],
  D: [3, 2, 0, 1, 60, 180, 10000],
  E: initialControls,
};

let plant, playbackFrame, timer, drag;
let azimuth, elevation;
let gl, uniforms, geometry, shapes, scene, finalScene, species;
let view = "plant", wind = false, animation = 0, visible = true;

function paint(now) {
  animation = 0;
  if (!scene || view === "skeleton" || !visible || document.hidden) return;
  const bend = historical ? 0 : Number(field("bend").value)*Math.PI/180;
  gl.uniform4f(uniforms.motion, 0, bend, now/1000, wind ? .5 : 0);
  gl.clear(gl.COLOR_BUFFER_BIT | gl.DEPTH_BUFFER_BIT);
  gl.drawElements(gl.TRIANGLES, view === "wood" ? scene.wood : scene.indices.length, gl.UNSIGNED_INT, 0);
  if (wind) animation = requestAnimationFrame(paint);
}

function draw() {
  if (!plant) return;
  const w = canvas.clientWidth, h = canvas.clientHeight;
  if (!w || !h) return;
  const ratio = Math.min(window.devicePixelRatio || 1, 3);
  for (const layer of [lines, surface]) {
    const width = Math.round(w*ratio), height = Math.round(h*ratio);
    if (layer.width !== width || layer.height !== height) {
      layer.width = width;
      layer.height = height;
    }
  }
  ctx.setTransform(ratio, 0, 0, ratio, 0, 0);
  ctx.clearRect(0, 0, w, h);
  const css = getComputedStyle(lab);
  const colour = key => css.getPropertyValue("--" + key).trim();
  const palette = ["stem", "lateral", "third"].map(colour);
  const ca = Math.cos(azimuth), sa = Math.sin(azimuth);
  const ce = Math.cos(elevation), se = Math.sin(elevation);
  function project([x, y, z]) {
    const back = sa*x + ca*y;
    return {x: ca*x - sa*y, y: -se*back - ce*z, depth: se*z - ce*back};
  }

  // Every mode uses the same camera. Fit the last stage during playback.
  let left = -2.35, right = 2.35, top = -3, bottom = 0;
  function fit(x, y, z) {
    const u = ca*x - sa*y, v = -se*(sa*x + ca*y) - ce*z;
    left = Math.min(left, u);
    right = Math.max(right, u);
    top = Math.min(top, v);
    bottom = Math.max(bottom, v);
  }
  const bounds = finalScene || scene;
  if (bounds) {
    const {vertices: p, height} = bounds;
    for (let i=0; i<p.length; i+=12) fit(height*p[i], height*p[i+1], height*p[i+2]);
  } else {
    for (const r of (playbackFrame || plant).rows) fit(...r.tip);
  }
  const scale = Math.min((w-54)/(right-left), (h-86)/(bottom-top));
  const ox = (w-scale*(left+right))/2, oy = (h-scale*(top+bottom))/2;
  const x = p => ox + p.x*scale, y = p => oy + p.y*scale;
  ctx.beginPath();
  ctx.ellipse(ox, oy+2, 22, 4+8*Math.abs(se), 0, 0, 2*Math.PI);
  ctx.fillStyle = colour("hair");
  ctx.fill();

  if (view === "skeleton") {
    const segments = plant.rows.filter(r => !r.leaf && !r.flower).map(r => ({
      a: project(r.base), b: project(r.tip), order: Math.min(r.order, 2), rank: r.rank
    }));
    segments.sort((u, v) => (u.a.depth + u.b.depth) - (v.a.depth + v.b.depth));
    ctx.lineCap = "round";
    for (const {a, b, order, rank} of segments) {
      if (!rank) continue;
      ctx.lineWidth = historical ? [3, 1.8, 1][order] : [7, 4.8, 3.2][order] * Math.min(1, .6 + scale/130);
      ctx.strokeStyle = palette[order];
      ctx.beginPath();
      ctx.moveTo(x(a), y(a));
      ctx.lineTo(x(b), y(b));
      ctx.stroke();
    }
    for (const {b, order, rank} of segments.sort((a,b) => b.rank - a.rank)) {
      if (historical && rank) continue;
      ctx.beginPath();
      ctx.arc(x(b), y(b), historical ? 2 : rank ? [3.8, 3, 2.4][order] : 4.6, 0, 2*Math.PI);
      ctx.fillStyle = rank ? palette[order] : colour("paper");
      ctx.fill();
      ctx.strokeStyle = rank ? colour("paper") : colour("bud");
      ctx.lineWidth = 1.6;
      ctx.stroke();
    }
  } else {
    gl.viewport(0, 0, surface.width, surface.height);
    gl.uniform3f(uniforms.right, ca, -sa, 0);
    gl.uniform3f(uniforms.up, sa*se, ca*se, ce);
    gl.uniform4f(uniforms.frame, (left+right)/(2*scene.height), -(top+bottom)/(2*scene.height),
                 2*scale*scene.height/w, 2*scale*scene.height/h);
    if (!animation) animation = requestAnimationFrame(paint);
  }
  ctx.fillStyle = colour("ink");
  ctx.font = "12px system-ui";
  const cm = historical ? [50,20,10,5,1].find(n => n*scale <= w/4) || 1 : 1;
  ctx.fillRect(15, h-14, scale*cm, 1);
  for (const px of [15, 15+scale*cm]) ctx.fillRect(px, h-17, 1, 7);
  ctx.fillText(cm+" cm", 15, h-22);
}

function rotate(horizontal, vertical) {
  azimuth += horizontal;
  elevation = Math.min(1.45, Math.max(-1.45, elevation + vertical));
  draw();
}
function resetView() {
  // Match the camera in docs/growth.jl for the historical gallery.
  azimuth = historical ? -.65 : +field("phase").value === 180 ? .24 : 1;
  elevation = historical ? .23 : .2;
}
canvas.addEventListener("pointerdown", event => {
  canvas.setPointerCapture(event.pointerId);
  drag = event;
});
canvas.addEventListener("pointermove", event => {
  if (drag?.pointerId !== event.pointerId) return;
  rotate((event.clientX - drag.clientX)/90, (event.clientY - drag.clientY)/90);
  drag = event;
});
canvas.addEventListener("lostpointercapture", () => { drag = null; });
canvas.addEventListener("keydown", event => {
  const change = {ArrowRight: [.15,0], ArrowLeft: [-.15,0], ArrowUp: [0,.15], ArrowDown: [0,-.15]};
  if (Object.hasOwn(change, event.key)) {
    event.preventDefault();
    rotate(...change[event.key]);
  }
});
field("camera").onclick = () => { resetView(); draw(); };

function show(mode) {
  view = scene ? mode : "skeleton";
  surface.hidden = view === "skeleton";
  lab.querySelector(".tree-legend").hidden = !surface.hidden;
  for (const btn of lab.querySelectorAll("[data-view]")) {
    btn.setAttribute("aria-pressed", String(btn.dataset.view === view));
  }
  field("wind").disabled = surface.hidden;
  if (surface.hidden) wind = false;
  field("wind").setAttribute("aria-pressed", String(wind));
  if (!historical) field("foliage").hidden = view !== "plant";
  if (rauh) field("leaf-setting").hidden = view !== "plant";
  draw();
}
function skeletonOnly(error) {
  scene = finalScene = shapes = null;
  field("modes").hidden = field("wind").hidden = true;
  field("notice").hidden = false;
  field("notice").textContent = "3D surfaces need WebGL 2 and the organ meshes. You can still grow the skeleton.";
  console.warn(error);
  show("skeleton");
}

function updateSurfaces() {
  const [shape, length, angle, bend] = leaves.map(input => input.value);
  if (!historical) {
    output("blade", length + " cm");
    output("tilt", angle + "°");
    output("bend", bend + "°");
  }
  if (shapes) {
    const build = model => historical ? species.surfaces(model, shapes, geometry.buffers) :
      geometry.surfaces(model, shapes, {shape, length: +length, angle: +angle});
    scene = build(plant);
    if (playbackFrame && !finalScene) finalScene = build(playbackFrame);
    gl.bufferData(gl.ARRAY_BUFFER, scene.vertices, gl.DYNAMIC_DRAW);
    gl.bufferData(gl.ELEMENT_ARRAY_BUFFER, scene.indices, gl.DYNAMIC_DRAW);
  }
  show(view);
}
function output(name, value) {
  lab.querySelector('output[for="tree-' + name + '"]').value = value;
}

function stop(paused = false) {
  clearInterval(timer);
  timer = null;
  field("run").textContent = paused ? "Resume" : "Grow";
}
function unavailable(error) {
  stop();
  field("controls").hidden = true;
  field("status").hidden = false;
  console.error("Could not run the AMAPSim simulation.", error);
}

function start(simulate) {
  function reportRauh([stage, , probability, angle]) {
    output("branching", probability + "%");
    output("insertion", angle + "°");
    field("branching").setAttribute("aria-valuetext", probability + " percent");
    field("insertion").setAttribute("aria-valuetext", angle + " degrees");
    field("branches").textContent = plant.branches + (plant.branches === 1 ? " branch." : " branches.");
    field("seed-hint").textContent = probability === 0 ? "The trunk can still bear leaves and flowers." :
      stage === 1 ? "Side shoots start extending at stage 2." :
      probability === 100 ? "Only flowering varies with the seed. Try 60%." :
      "Change the seed to sample another branching pattern.";
  }
  function reportFieldTree([stage, order, , length, angle, phase, stiffness]) {
    for (const key of ["time", "angle"]) field(key).disabled = order === 0;
    for (const [key, value] of Object.entries({
      stage, length: length.toFixed(1) + " cm", angle: angle + "°", phase: phase + "°", stiffness
    })) output(key, value);
    const total = plant.rows.reduce((sum, {tip, base}) =>
      sum + Math.hypot(...tip.map((x, i) => x-base[i])), 0);
    field("axes").nextSibling.textContent = plant.axes === 1 ? " axis" : " axes";
    field("segments").nextSibling.textContent = plant.segments === 1 ? " segment" : " segments";
    field("size").textContent = total.toFixed(1) + " cm";
  }
  function update(playing = false) {
    const values = controls.map(input => Number(input.value));
    try {
      if (!playing) finalScene = playbackFrame = null;
      if (playing && !playbackFrame) playbackFrame = simulate(lastStage, ...values.slice(1));
      plant = simulate(...values);
    } catch (error) {
      unavailable(error);
      return;
    }
    field("axes").textContent = plant.axes;
    field("segments").textContent = plant.segments;
    if (historical) {
      output("stage", values[0]);
      output("seed", values[1]);
      field("size").textContent = plant.leaves;
      if (field("flowers")) field("flowers").textContent = plant.flowers;
      if (rauh) reportRauh(values);
    } else reportFieldTree(values);
    updateSurfaces();
  }
  if (!historical) examples.F = species.fittedTree;
  const fromGuide = new URLSearchParams(location.search).get("example") === "fit";
  const opening = historical ? null : fromGuide ? "F" : "E";
  function apply(name = opening) {
    stop();
    wind = false;
    view = !name || name === "E" ? "plant" : name === "F" ? "wood" : "skeleton";
    if (!historical) field("example").value = name;
    const defaults = name ? examples[name] : initialControls;
    controls.forEach((input, i) => { input.value = defaults[i]; });
    leaves.forEach((input, i) => { input.value = initialLeaves[i]; });
    resetView();
    update();
  }
  if (historical) {
    for (const button of lab.querySelectorAll("[data-shift]")) button.onclick = () => {
      stop();
      const seed = field("seed");
      seed.value = (+seed.value-1 + Number(button.dataset.shift)+100)%100 + 1;
      update();
    };
  } else field("example").onchange = e => apply(e.target.value);
  for (const btn of lab.querySelectorAll("[data-view]")) btn.onclick = () => show(btn.dataset.view);
  field("wind").onclick = () => { wind = !wind; show(view); };
  for (const input of leaves.slice(0, 3)) input.oninput = () => {
    finalScene = null;
    updateSurfaces();
  };
  if (!historical) field("bend").oninput = () => {
    output("bend", field("bend").value + "°");
    if (!animation) animation = requestAnimationFrame(paint);
  };
  for (const input of controls) input.oninput = () => {
    stop();
    if (!historical && input !== field("stage")) field("example").value = "custom";
    update();
  };
  field("reset").onclick = () => {
    if (!historical) field("settings").open = false;
    apply();
  };
  field("run").onclick = () => {
    if (timer) return stop(true);
    const stage = field("stage");
    if (!playbackFrame || +stage.value === lastStage) stage.value = stage.min;
    field("run").textContent = "Pause";
    timer = setInterval(() => {
      stage.stepUp();
      if (+stage.value === lastStage) stop();
      update(true);
    }, 850);
    update(true);
  };
  document.addEventListener("visibilitychange", () => {
    if (document.hidden && timer) stop(true);
    draw();
  });
  new IntersectionObserver(([entry]) => { visible = entry.isIntersecting; draw(); }).observe(lab);
  new ResizeObserver(draw).observe(canvas);
  new MutationObserver(draw).observe(document.documentElement, {
    attributes: true, attributeFilter: ["class", "data-theme"]
  });
  field("status").hidden = true;
  field("controls").hidden = false;
  apply();
}

async function asset(path, binary = false) {
  const response = await fetch(new URL(path, import.meta.url));
  if (!response.ok) throw Error(path+" download failed ("+response.status+")");
  return binary ? response.arrayBuffer() : response.json();
}

try {
  const [model, bytes, laws] = await Promise.all([
    historical ? import("../historical/model.mjs") : import("./model.mjs"),
    asset(historical ? "../historical/growth.wasm" : "./tree.wasm", true),
    historical ? asset(`../historical/${historical}.json`) : null,
  ]);
  if (historical && (laws.name !== historical || laws.stages !== lastStage))
    throw Error("Growth controls and model do not match");
  species = model;
  const simulate = await species.initialize(bytes, laws);
  try {
    gl = surface.getContext("webgl2", {antialias: true, alpha: true});
    if (!gl) throw Error("WebGL 2 is unavailable");
    uniforms = createPlantRenderer(gl);
    geometry = await import("./geometry.mjs");
    const drawings = historical ? [laws.leaf, laws.flower].filter(Boolean).map(d => d.name) : [];
    const [meshes, ...organs] = await Promise.all([
      asset("./organs.json"), ...drawings.map(name => asset(`../historical/${name}.json`))
    ]);
    organs.forEach((drawing, i) => {
      if (drawing.name !== drawings[i]) throw Error("Unexpected organ drawing");
      meshes[drawing.name] = drawing;
    });
    shapes = geometry.unpack(meshes, historical ? ["stem", ...drawings] : undefined);
    surface.addEventListener("webglcontextlost", () => skeletonOnly("WebGL context lost"));
  } catch (error) {
    skeletonOnly(error);
  }
  start(historical ? (...values) => species.describe(simulate(...values), laws) : simulate);
} catch (error) {
  unavailable(error);
}
