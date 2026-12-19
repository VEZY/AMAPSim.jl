const lab = document.querySelector("#branching-lab");
const field = name => lab.querySelector("#tree-" + name);
const canvas = field("stage-view");
const lines = field("lines"), surface = field("surfaces");
const ctx = lines.getContext("2d");
const controls = ["stage", "order", "time", "length", "angle", "phase", "stiffness"].map(field);
const leaves = ["shape", "blade", "tilt", "bend"].map(field);
const initialLeaves = leaves.map(input => input.value);
const examples = {
  A: [3, 0, 0, 1, 60, 180, 10000],
  B: [3, 1, 0, 1, 60, 180, 10000],
  C: [3, 1, 1, 1, 60, 180, 10000],
  D: [3, 2, 0, 1, 60, 180, 10000],
  E: controls.map(input => Number(input.value)),
};

let plant, playbackFrame, timer, drag;
let azimuth, elevation;
let gl, uniforms, geometry, shapes, scene, finalScene;
let view = "plant", wind = false, animation = 0, visible = true;

function paint(now) {
  animation = 0;
  if (!scene || view === "skeleton" || !visible || document.hidden) return;
  gl.uniform4f(uniforms.motion, 0, Number(field("bend").value)*Math.PI/180, now/1000, wind ? .5 : 0);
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
    const segments = plant.rows.map(r => ({a: project(r.base), b: project(r.tip),
                                           order: r.order, rank: r.rank}));
    segments.sort((u, v) => (u.a.depth + u.b.depth) - (v.a.depth + v.b.depth));
    ctx.lineCap = "round";
    for (const {a, b, order, rank} of segments) {
      if (!rank) continue;
      ctx.lineWidth = [7, 4.8, 3.2][order] * Math.min(1, .6 + scale/130);
      ctx.strokeStyle = palette[order];
      ctx.beginPath();
      ctx.moveTo(x(a), y(a));
      ctx.lineTo(x(b), y(b));
      ctx.stroke();
    }
    for (const {b, order, rank} of segments.sort((a,b) => b.rank - a.rank)) {
      ctx.beginPath();
      ctx.arc(x(b), y(b), rank ? [3.8, 3, 2.4][order] : 4.6, 0, 2*Math.PI);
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
  ctx.fillRect(15, h-14, scale, 1);
  for (const px of [15, 15+scale]) ctx.fillRect(px, h-17, 1, 7);
  ctx.fillText("1 cm", 15, h-22);
}

function rotate(horizontal, vertical) {
  azimuth += horizontal;
  elevation = Math.min(1.45, Math.max(-1.45, elevation + vertical));
  draw();
}
function resetView() {
  azimuth = +field("phase").value === 180 ? .24 : 1;
  elevation = .2;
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
  field("foliage").hidden = view !== "plant";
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
  output("blade", length + " cm");
  output("tilt", angle + "°");
  output("bend", bend + "°");
  if (shapes) {
    const options = {shape, length: +length, angle: +angle};
    scene = geometry.surfaces(plant, shapes, options);
    if (playbackFrame && !finalScene) finalScene = geometry.surfaces(playbackFrame, shapes, options);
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
  console.error("Could not run the AMAPSim field tree.", error);
}

function start(simulate) {
  function update(playing = false) {
    const values = controls.map(input => Number(input.value));
    const [stage, order, , length, angle, phase, stiffness] = values;
    try {
      if (!playing) finalScene = playbackFrame = null;
      if (playing && !playbackFrame) playbackFrame = simulate(8, ...values.slice(1));
      plant = simulate(...values);
    } catch (error) {
      unavailable(error);
      return;
    }
    for (const key of ["time", "angle"]) field(key).disabled = order === 0;
    for (const [key, value] of Object.entries({
      stage, length: length.toFixed(1) + " cm", angle: angle + "°", phase: phase + "°", stiffness
    })) output(key, value);
    const total = plant.rows.reduce((sum, {tip, base}) =>
      sum + Math.hypot(...tip.map((x, i) => x-base[i])), 0);
    field("axes").textContent = plant.axes;
    field("axes").nextSibling.textContent = plant.axes === 1 ? " axis" : " axes";
    field("segments").textContent = plant.segments;
    field("segments").nextSibling.textContent = plant.segments === 1 ? " segment" : " segments";
    field("size").textContent = total.toFixed(1) + " cm";
    updateSurfaces();
  }
  function apply(name) {
    stop();
    wind = false;
    view = name === "E" ? "plant" : "skeleton";
    field("example").value = name;
    controls.forEach((input, i) => { input.value = examples[name][i]; });
    leaves.forEach((input, i) => { input.value = initialLeaves[i]; });
    resetView();
    update();
  }
  field("example").onchange = e => apply(e.target.value);
  for (const btn of lab.querySelectorAll("[data-view]")) btn.onclick = () => show(btn.dataset.view);
  field("wind").onclick = () => { wind = !wind; show(view); };
  for (const input of leaves.slice(0, 3)) input.oninput = () => {
    finalScene = null;
    updateSurfaces();
  };
  field("bend").oninput = () => {
    output("bend", field("bend").value + "°");
    if (!animation) animation = requestAnimationFrame(paint);
  };
  for (const input of controls) input.oninput = () => {
    stop();
    if (input !== field("stage")) field("example").value = "custom";
    update();
  };
  field("reset").onclick = () => {
    field("settings").open = false;
    apply("E");
  };
  field("run").onclick = () => {
    if (timer) return stop(true);
    const stage = field("stage");
    if (!playbackFrame || +stage.value === 8) stage.value = 0;
    field("run").textContent = "Pause";
    timer = setInterval(() => {
      stage.stepUp();
      if (+stage.value === 8) stop();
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
  apply("E");
}

try {
  const {initialize} = await import("./model.mjs");
  const response = await fetch(new URL("./tree.wasm", import.meta.url));
  if (!response.ok) throw Error("Simulation download failed (" + response.status + ")");
  const simulate = await initialize(await response.arrayBuffer());
  try {
    gl = surface.getContext("webgl2", {antialias: true, alpha: true});
    if (!gl) throw Error("WebGL 2 is unavailable");
    uniforms = createPlantRenderer(gl);
    geometry = await import("./geometry.mjs");
    const templates = await fetch(new URL("./organs.json", import.meta.url));
    shapes = geometry.unpack(await templates.json());
    surface.addEventListener("webglcontextlost", () => skeletonOnly("WebGL context lost"));
  } catch (error) {
    skeletonOnly(error);
  }
  start(simulate);
} catch (error) {
  unavailable(error);
}
