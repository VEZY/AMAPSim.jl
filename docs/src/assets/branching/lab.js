// All geometry and timing come from the compiled model. The canvas only
// projects its segment endpoints, in centimetres, into the current view.
const lab = document.querySelector("#branching-lab");
const field = name => lab.querySelector("#tree-" + name);
const canvas = lab.querySelector("canvas");
const ctx = canvas.getContext("2d");
const controls = ["stage", "order", "time", "length", "angle", "phase", "stiffness"].map(field);
const defaults = controls.map(input => Number(input.value));
const examples = {
  A: [3, 0, 0, 1, 60, 180, 10000],
  B: [3, 1, 0, 1, 60, 180, 10000],
  C: [3, 1, 1, 1, 60, 180, 10000],
  D: [3, 2, 0, 1, 60, 180, 10000],
};

let plant, playbackFrame, timer, drag;
let azimuth = 0.3, elevation = 0.28;

function draw() {
  if (!plant) return;
  const w = canvas.clientWidth, h = canvas.clientHeight;
  if (!w || !h) return;
  const ratio = Math.min(window.devicePixelRatio || 1, 3);
  canvas.width = w * ratio;
  canvas.height = h * ratio;
  ctx.scale(ratio, ratio);
  const css = getComputedStyle(lab);
  const colour = key => css.getPropertyValue("--" + key).trim();
  const palette = ["stem", "lateral", "third"].map(colour);

  const ca = Math.cos(azimuth), sa = Math.sin(azimuth);
  const ce = Math.cos(elevation), se = Math.sin(elevation);
  function project([x, y, z]) {
    const front = sa * x + ca * y;
    return {x: ca*x - sa*y, y: se*front - ce*z, depth: ce*front + se*z};
  }
  const lines = plant.rows.map(r => ({a: project(r.base), b: project(r.tip),
                                     order: r.order, rank: r.rank}));
  // Keep the ground and the ruler still while the plant grows on playback.
  const ends = playbackFrame
    ? playbackFrame.rows.flatMap(r => [project(r.base), project(r.tip)])
    : lines.flatMap(l => [l.a, l.b]);
  const xs = ends.map(p => p.x), ys = ends.map(p => p.y);
  const left = Math.min(-2.7, ...xs), right = Math.max(2, ...xs);
  const top = Math.min(-3, ...ys), bottom = Math.max(0, ...ys);
  const scale = Math.min((w - 48) / (right - left), (h - 56) / (bottom - top));
  const ox = (w - scale * (left + right)) / 2;
  const oy = (h - scale * (top + bottom)) / 2 - 5;
  const x = p => ox + p.x * scale;
  const y = p => oy + p.y * scale;
  function circle(p, radius, fill, border) {
    ctx.beginPath();
    ctx.arc(x(p), y(p), radius, 0, 2*Math.PI);
    ctx.fillStyle = fill;
    ctx.fill();
    ctx.strokeStyle = border;
    ctx.lineWidth = 1.6;
    ctx.stroke();
  }
  ctx.beginPath();
  ctx.ellipse(ox, oy + 2, 22, 4 + 8*Math.abs(se), 0, 0, 2*Math.PI);
  ctx.fillStyle = colour("hair");
  ctx.fill();
  ctx.lineCap = "round";
  lines.sort((u, v) => (u.a.depth + u.b.depth) - (v.a.depth + v.b.depth));
  for (const {a, b, order, rank} of lines) {
    if (!rank) continue;
    const width = [7, 4.8, 3.2][order] * Math.min(1, .6 + scale / 130);
    ctx.lineWidth = width;
    ctx.strokeStyle = palette[order];
    ctx.beginPath();
    ctx.moveTo(x(a), y(a));
    ctx.lineTo(x(b), y(b));
    ctx.stroke();
  }
  for (const {b, order, rank} of lines) {
    if (rank) circle(b, [3.8, 3, 2.4][order], palette[order], colour("paper"));
  }
  for (const {a, rank} of lines) {
    if (!rank) circle(a, 4.6, colour("paper"), colour("bud"));
  }

  ctx.fillStyle = colour("ink");
  ctx.font = "12px system-ui";
  ctx.fillRect(15, h-9, scale, 1);
  for (const px of [15, 15+scale]) ctx.fillRect(px, h-12, 1, 7);
  ctx.fillText("1 cm", 15, h-17);
}

function rotate(horizontal, vertical) {
  azimuth += horizontal;
  elevation = Math.min(1.45, Math.max(-1.45, elevation + vertical));
  draw();
}
function resetView() {
  azimuth = .3;
  elevation = .28;
  draw();
}
canvas.addEventListener("pointerdown", event => {
  canvas.setPointerCapture(event.pointerId);
  drag = event;
});
canvas.addEventListener("pointermove", event => {
  if (drag?.pointerId !== event.pointerId) return;
  rotate((event.clientX - drag.clientX) / 90, (event.clientY - drag.clientY) / 90);
  drag = event;
});
canvas.addEventListener("lostpointercapture", () => { drag = null; });
canvas.addEventListener("keydown", event => {
  const change = {ArrowRight: [.15,0], ArrowLeft: [-.15,0], ArrowUp: [0,.15], ArrowDown: [0,-.15]};
  if (change[event.key]) {
    event.preventDefault();
    rotate(...change[event.key]);
  }
});
field("camera").onclick = resetView;

function stop() {
  clearInterval(timer);
  timer = null;
  field("run").textContent = "Play";
}
function unavailable(error) {
  stop();
  field("controls").hidden = true;
  field("status").hidden = false;
  console.error("Could not run the AMAPSim field tree.", error);
}

function start(simulate) {
  const presets = lab.querySelectorAll("button[data-example]");
  function update(playing = false) {
    const values = controls.map(input => Number(input.value));
    const [stage, order, , length, angle, phase, stiffness] = values;
    try {
      if (!playing) playbackFrame = null;
      if (playing && !playbackFrame) playbackFrame = simulate(8, ...values.slice(1));
      plant = simulate(...values);
    } catch (error) {
      unavailable(error);
      return;
    }
    for (const btn of presets) {
      const match = examples[btn.dataset.example].every((v, i) => v === values[i]);
      btn.setAttribute("aria-pressed", String(match));
    }
    for (const key of ["time", "angle", "phase"]) field(key).disabled = order === 0;
    for (const [key, value] of Object.entries({
      stage, length: length.toFixed(1) + " cm", angle: angle + "°", phase: phase + "°", stiffness
    })) lab.querySelector('output[for="tree-' + key + '"]').value = value;

    const total = plant.rows.reduce((sum, {tip, base}) =>
      sum + Math.hypot(...tip.map((x, i) => x - base[i])), 0);
    field("axes").textContent = plant.axes;
    field("axes").nextSibling.textContent = plant.axes === 1 ? " axis" : " axes";
    field("segments").textContent = plant.segments;
    field("segments").nextSibling.textContent = plant.segments === 1 ? " segment" : " segments";
    field("size").textContent = total.toFixed(1) + " cm";
    draw();
  }
  function apply(values) {
    stop();
    controls.forEach((input, i) => { input.value = values[i]; });
    update();
  }
  for (const btn of presets) btn.onclick = () => apply(examples[btn.dataset.example]);
  for (const input of controls) input.oninput = () => { stop(); update(); };
  field("reset").onclick = () => { resetView(); apply(defaults); };
  field("run").onclick = () => {
    if (timer) return stop();
    const stage = field("stage");
    if (Number(stage.value) >= 8) stage.value = 0;
    playbackFrame = null;
    field("run").textContent = "Pause";
    timer = setInterval(() => {
      stage.stepUp();
      if (Number(stage.value) === 8) stop();
      update(true);
    }, 850);
    update(true);
  };
  document.addEventListener("visibilitychange", () => { if (document.hidden) stop(); });
  new ResizeObserver(draw).observe(canvas);
  new MutationObserver(draw).observe(document.documentElement, {
    attributes: true, attributeFilter: ["class", "data-theme"]
  });
  field("status").hidden = true;
  field("controls").hidden = false;
  update();
}

try {
  const {initialize} = await import("./model.mjs");
  const response = await fetch(new URL("./tree.wasm", import.meta.url));
  if (!response.ok) throw Error("Simulation download failed (" + response.status + ")");
  start(await initialize(await response.arrayBuffer()));
} catch (error) {
  unavailable(error);
}
