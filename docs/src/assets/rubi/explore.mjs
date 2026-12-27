import data from "./s3.mjs";

// All curves use blade area in cm² and return a diameter in mm.
// The original pipe model uses m² for demand and cm² for wood section.
const galleryTerm = s => 400 / Math.PI * 2.400041799384522 * (s / 10000) ** 0.8250499944422907;
const d0 = data.floor;
const laws = {
  gallery: ["Gallery", s => Math.sqrt(4.5 ** 2 + galleryTerm(s))],
  term: ["Gallery without base", s => Math.sqrt(galleryTerm(s))],
  proportional: ["Proportional section", (s, a) => Math.sqrt(d0 ** 2 + a * s / 100)],
  section: ["Refitted section", (s, a, b) => Math.sqrt(d0 ** 2 + a * (s / 100) ** b)],
  floor: ["Diameter with floor", (s, a, b) => Math.max(d0, a * (s / 100) ** b)],
  bend: ["Bend plus linear", (s, a, b) => Math.sqrt(d0 ** 2 + (16 - d0 ** 2) * s / (s + a) + b * s)]
};

export function diameter(key, s) {
  return laws[key][1](s, ...data.scores[key].coef);
}

export const blade = l => 0.4616 * l + 0.3067 * l ** 2;

// Other foliage (cm²) at each axis base after setting leaf 1760 to zero.
// The Rubi regression test checks these inputs on the seed-2026 tree.
const pathBases = [
  {pa: 3, name: "Secondary", area: 331.2800437, primary: 2.8},
  {pa: 2, name: "Primary", area: 1305.1180405, primary: 4.5},
  {pa: 1, name: "Stem", area: 15816.48423914, primary: 9}
];

export function leafPath(law, finalArea) {
  return pathBases.map(({pa, name, area, primary}) => {
    function width(s) {
      if (pa === 2 && law === "floor") return diameter("floor", s);
      const extra = law === "linear" ? 400 / Math.PI * 2.400041799384522 * s / 10000 : galleryTerm(s);
      return Math.sqrt(primary ** 2 + extra);
    }
    const start = width(area + 10), end = width(area + finalArea);
    return {pa, name, section: Math.PI * (end ** 2 - start ** 2) / 4, diameter: end - start};
  });
}

function bindPath(panel) {
  const slider = panel.querySelector("input"), law = panel.querySelector("select");
  function draw() {
    const area = Number(slider.value);
    panel.querySelector("#rubi-blade").setAttribute("transform", `scale(${Math.sqrt(area / 50)})`);
    panel.querySelector("output").textContent =
      `Blade 10 → ${area} cm² · +${area - 10} cm² per green segment`;
    for (const row of leafPath(law.value, area)) {
      panel.querySelector("#rubi-pa" + row.pa).innerHTML =
        `<span>${row.name}</span><span>${row.section.toFixed(3)} mm²</span><span>${row.diameter.toFixed(3)} mm</span>`;
    }
  }
  slider.oninput = law.onchange = draw;
  panel.hidden = false;
  draw();
}

function plot(panel, options) {
  const box = panel.querySelector(".r-plot");
  const slider = panel.querySelector("input[type=range]");
  const output = panel.querySelector("output");
  const {min, max, step, ticks, top, ystep, xlabel, ylabel, series, points = [], read} = options;
  Object.assign(slider, {min, max, step, value: options.value});
  slider.setAttribute("aria-label", xlabel);
  const W = Math.max(292, Math.floor(box.clientWidth)), H = W < 500 ? 246 : 278;
  const left = 32, right = W - 18, bottom = H - 46;
  const x = v => left + (v - min) / (max - min) * (right - left);
  const y = v => bottom - v / top * (bottom - 32);
  const parts = [`<svg viewBox="0 0 ${W} ${H}" role="img" aria-label="${ylabel} by ${xlabel}">
    <text x="4" y="16" class="r-axis">${ylabel}</text>
    <text x="${(left + right) / 2}" y="${H-4}" text-anchor="middle">${xlabel}</text>`];
  for (let t = 0; t <= top; t += ystep) {
    parts.push(`<path class="r-grid" d="M${left} ${y(t)}H${right}"/>
      <text x="${left-9}" y="${y(t)+4}" text-anchor="end">${t}</text>`);
  }
  for (const t of ticks) {
    parts.push(`<text x="${x(t)}" y="${bottom+19}" text-anchor="middle">${t}</text>`);
  }
  for (const p of points) {
    if (p.x > max) continue;
    if (p.q1 != null) parts.push(`<path class="r-iqr" d="M${x(p.x)} ${y(p.q1)}V${y(p.q3)}"/>`);
    parts.push(`<circle class="r-dot" cx="${x(p.x)}" cy="${y(p.mean)}" r="3.6">
      <title>Mean ${p.mean.toFixed(2)} · n = ${p.n}</title></circle>`);
  }
  for (const [j, curve] of series.entries()) {
    const n = curve.steps || 240;
    const line = Array.from({length: n + 1}, (_, i) => {
      const t = min + (max - min) * i / n;
      return `${x(t).toFixed(2)},${y(curve.fn(t)).toFixed(2)}`;
    });
    parts.push(`<polyline class="r-line r-c${j}" points="${line.join(" ")}"/>`);
  }
  parts.push(`<g class="r-cursor"><path d="M0 26V${bottom}"/>${series.map((_, j) =>
    `<circle class="r-c${j}" r="4.3"/>`).join("")}</g></svg>`);
  box.innerHTML = parts.join("");
  const cursor = box.querySelector(".r-cursor");
  function inspect() {
    const t = Number(slider.value);
    cursor.setAttribute("transform", `translate(${x(t)},0)`);
    series.forEach(({fn}, i) => cursor.querySelector(".r-c" + i).setAttribute("cy", y(fn(t))));
    output.textContent = read(t);
    slider.setAttribute("aria-valuetext", output.textContent);
  }
  box.onpointerdown = event => {
    const bounds = box.getBoundingClientRect();
    const f = ((event.clientX - bounds.left) * W / bounds.width - left) / (right - left);
    slider.value = min + f * (max - min);
    inspect();
  };
  slider.oninput = inspect;
  inspect();
}

function leaf(panel) {
  const fullSun = panel.querySelector("select").value === "sun";
  const sla = fullSun ? 10.9 : 9.6;
  plot(panel, {
    min: 0, max: 16, step: 0.1, value: panel.querySelector("input").value,
    ticks: [0, 4, 8, 12, 16], top: 100, ystep: 20,
    xlabel: "Blade length (cm)", ylabel: "One-sided area (cm²)",
    series: [{fn: blade}],
    read: l => {
      const area = blade(l), dm = 0.1 * area / sla;
      return `${l.toFixed(1)} cm  →  ${area.toFixed(2)} cm²  →  ${dm.toFixed(3)} g dry mass  →  ${(dm * 1.34 * 0.4).toFixed(3)} g C`;
    }
  });
}

function branches(panel) {
  const [a, b] = Array.from(panel.querySelectorAll("select"), el => el.value);
  const zoom = panel.querySelector("input[type=checkbox]").checked;
  const end = zoom ? 200 : 2500;
  const keys = [a, b];
  panel.querySelector(".r-score").textContent = "Tree-held-out RMSE · " +
    keys.map(key => data.scores[key].rmse.toFixed(3) + " mm").join("  vs  ");
  plot(panel, {
    min: 0, max: end, step: 1, value: Math.min(end, panel.querySelector("input[type=range]").value),
    ticks: zoom ? [0, 50, 100, 150, 200] : [0, 500, 1000, 1500, 2000, 2500],
    top: zoom ? 6 : 12, ystep: zoom ? 1 : 2,
    xlabel: "Supported leaf area (cm²)", ylabel: "Branch base diameter (mm)",
    points: data.branches, series: keys.map(key => ({fn: s => diameter(key, s)})),
    read: s => `${s} cm²  →  ` + keys.map(key => diameter(key, s).toFixed(2) + " mm").join("  vs  ")
  });
}

function retentionPlot(panel) {
  const ranks = data.history.by_rank;
  const at = rank => ranks[Math.round(rank) - 1];
  const series = ["observed", "predicted"].map(field =>
    ({steps: ranks.length - 1, fn: rank => 100 * at(rank)[field]}));
  plot(panel, {
    min: 1, max: ranks.length, step: 1, value: panel.querySelector("input").value,
    ticks: [1, 5, 9, 13, 17], top: 100, ystep: 25,
    xlabel: "Node rank from the tip", ylabel: "Positions with a blade (%)",
    series,
    read: rank => {
      const {observed, predicted, axes} = at(rank);
      return `Rank ${rank} · ${axes} branches · ${(100*observed).toFixed(1)}% recorded · ${(100*predicted).toFixed(1)}% predicted`;
    }
  });
}

function historyPlot(panel) {
  const values = data.history.cohorts;
  const at = t => values[Math.round(8 * t)];
  const series = ["emitted", "standing"].map(field =>
    ({steps: values.length - 1, fn: t => at(t)[field]}));
  plot(panel, {
    min: 0, max: 3, step: 0.125, value: panel.querySelector("input").value,
    ticks: [0, 0.5, 1, 1.5, 2, 2.5, 3], top: 650, ystep: 150,
    xlabel: "Developmental time (horizons)", ylabel: "Mean leaves per tree",
    series, points: [{x: 3, mean: 538.5, n: data.trees}],
    read: t => {
      const {emitted, standing} = at(t);
      return `H${t} · ${emitted.toFixed(1)} emitted · ${standing.toFixed(1)} still present · ${(emitted-standing).toFixed(1)} lost`;
    }
  });
}

function trunk(panel) {
  const mode = panel.querySelector("select").value;
  const taper = mode === "taper";
  panel.querySelector(".r-legend").textContent = taper
    ? "Solid line · model. Dashed line · OPF reconstruction. One measured mean at the base."
    : "Solid line · rank means. Bars · middle 50%. Dashed line · model.";
  const slider = panel.querySelector("input");
  const reset = slider.dataset.mode && slider.dataset.mode !== mode;
  slider.dataset.mode = mode;
  if (taper) {
    const series = ["model", "opf"].map(k => ({steps: 20, fn: t => data.taper[Math.round(t / 5)][k]}));
    plot(panel, {
      min: 0, max: 100, step: 5, value: reset ? 50 : slider.value, ticks: [0, 25, 50, 75, 100],
      top: 25, ystep: 5, xlabel: "Distance from base (% of stem length)", ylabel: "Stem diameter (mm)",
      series, points: [{x: 0, mean: data.taper[0].opf, n: data.trees}],
      read: t => `${t}%  ·  model ${series[0].fn(t).toFixed(2)} mm  ·  ${t ? "OPF" : "measured"} ${series[1].fn(t).toFixed(2)} mm`
    });
    return;
  }
  const points = data[mode].map((p, i) => ({...p, x: i+1}));
  plot(panel, {
    min: 1, max: points.length, step: 1, value: reset ? 1 : slider.value,
    ticks: mode === "base" ? [1, 5, 10, 15, 20, 23] : [1, 2, 4, 6, 8, 10],
    top: 6, ystep: 1, xlabel: mode === "base" ? "Rank from base" : "Rank from tip",
    ylabel: "Internode length (cm)", points,
    series: [{fn: t => points[Math.round(t)-1].mean, steps: points.length-1}, {fn: () => 4}],
    read: t => `Rank ${t}  ·  mean ${points[t-1].mean.toFixed(2)} cm across ${points[t-1].n} trees  ·  model 4 cm`
  });
}

function mount(id, render) {
  const panel = document.getElementById(id);
  if (!panel) return;
  panel.hidden = false;
  panel.onchange = event => {
    if (event.target.type === "range") return;
    render(panel);
  };
  let width = 0;
  new ResizeObserver(([entry]) => {
    if (entry.contentRect.width === width) return;
    width = entry.contentRect.width;
    requestAnimationFrame(() => render(panel));
  }).observe(panel);
}

if (typeof document !== "undefined") {
  const selectors = document.querySelectorAll("#rubi-branch select");
  for (const select of selectors) {
    for (const [key, [name]] of Object.entries(laws)) select.add(new Option(name, key));
    select.value = select.dataset.initial;
  }
  mount("rubi-leaf", leaf);
  const path = document.getElementById("rubi-pipe");
  if (path) bindPath(path);
  mount("rubi-branch", branches);
  mount("rubi-retention", retentionPlot);
  mount("rubi-history", historyPlot);
  mount("rubi-trunk", trunk);
  const mass = document.getElementById("rubi-mass");
  if (mass) {
    const arms = [
      ["Gallery", data.wood.gallery],
      ["Refit branch diameters", data.wood.default],
      ["Also shorten stem uniformly", data.wood.uniform],
      ["Use observed length profile", data.wood.profile],
      ["S3 harvest", 108.8]
    ];
    for (const [label, grams] of arms) {
      const row = document.createElement("div");
      row.innerHTML = `<span>${label}</span><b>${grams.toFixed(1)} g</b>
        <div><i style="width:${100 * grams / data.wood.gallery}%"></i></div>`;
      mass.append(row);
    }
    mass.hidden = false;
  }
}
