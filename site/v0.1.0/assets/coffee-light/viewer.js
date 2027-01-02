// Replay complete Julia scenes. No light or growth calculation runs in the browser.
(() => {
  "use strict";
  const root = document.getElementById("coffee-light");
  const fieldset = root.querySelector("fieldset");
  const [stand, detail] = root.querySelectorAll("canvas");
  const [turn, elongate, age] = root.querySelectorAll("input");
  const neighbour = root.querySelector("select");
  const status = root.querySelector("[role=status]");
  const source = new URL("data.js", document.currentScript.src);
  let data;

  function surface(canvas) {
    const w = canvas.clientWidth, h = canvas.clientHeight;
    const dpr = Math.min(3, window.devicePixelRatio || 1);
    canvas.width = Math.round(w * dpr);
    canvas.height = Math.round(h * dpr);
    const ctx = canvas.getContext("2d");
    ctx.scale(dpr, dpr);
    ctx.lineJoin = ctx.lineCap = "round";
    const css = getComputedStyle(root);
    const ink = css.color, paper = css.backgroundColor;
    const accent = css.getPropertyValue("--vp-c-brand-1").trim();

    function path(points, color, width) {
      ctx.beginPath();
      points.forEach(([x,y], i) => i ? ctx.lineTo(x,y) : ctx.moveTo(x,y));
      if (width) {
        ctx.strokeStyle = color;
        ctx.lineWidth = width;
        ctx.stroke();
      } else {
        ctx.fillStyle = color;
        ctx.fill();
      }
    }
    function label(text, x, y, size = 12) {
      ctx.font = "500 " + size + "px system-ui, sans-serif";
      ctx.textAlign = "center";
      ctx.fillStyle = ink;
      ctx.fillText(text, x, y);
    }
    function dot([x,y], radius, color) {
      ctx.fillStyle = color;
      ctx.beginPath();
      ctx.arc(x, y, radius, 0, Math.PI * 2);
      ctx.fill();
    }
    return {ctx, w, h, ink, paper, accent, path, label, dot};
  }

  function drawStand(history, offset) {
    const {ctx, w, h, accent, ink, paper, path, label, dot} = surface(stand);
    const {trees, tip} = history.at(-1);
    const scale = Math.min((w - 12) / 69, (h - 44) / 81);
    const X = x => w/2 + (x - offset) * scale;
    const Y = y => h - 30 - y * scale;
    const project = ([x,y,z]) => [X(x), Y(Math.sin(.30) * y + Math.cos(.30) * z)];
    const palette = ["#245d39", "#297048", "#338457", "#508d42", "#70a552", "#84b457"];

    function plant(rows) {
      for (const row of rows) {
        const [depth,x,y,a,b,c,d,e,f] = row;
        if (row.length === 6) {
          path([[X(x),Y(y)],[X(a),Y(b)]], "#96633c", Math.max(.65,c * scale));
          continue;
        }
        // The reference only stores the two leaf margins and the midrib.
        // Apply the projected transformation recorded for this leaf.
        const lines = [[],[],[]];
        data.blade.forEach(([u,v,t], i) => lines[i%3].push(
          [X(x + a*u + c*v + e*t), Y(y + b*u + d*v + f*t)]
        ));
        const shade = Math.abs(Math.round(depth * 100)) % 4;
        const midrib = lines[1].reverse();
        path(lines[0].concat(midrib), palette[shade]);
        path(lines[2].concat(midrib), palette[shade+2]);
        path(midrib, "#a2c577", .45);
      }
    }
    path([[4, Y(0)], [w-4, Y(0)]], ink, .75);
    if (trees[1]) {
      ctx.globalAlpha = .52;
      plant(trees[1]);
      ctx.globalAlpha = 1;
    }
    plant(trees[0]);
    const shoot = [history[0].base, ...history.map(f => f.tip)].map(project);
    path(shoot, paper, 4);
    path(shoot, accent, 2);
    dot(project(tip), 5, paper);
    dot(project(tip), 3.5, accent);
    label("Young", X(0), h-9, 11);
    if (trees[1]) label("Older", X(offset), h-9, 11);
  }

  function drawShoot(history, reference) {
    const {ctx,w,h,accent,ink,paper,path,label,dot} = surface(detail);
    const origin = history[0].base;
    const scale = Math.min((w - 14) / 7, (h - 78) / 16);
    const base = h/2 + scale*8 - 3;
    const front = ([x,,z]) => [w/2 + (x-origin[0])*scale, base - (z-origin[2])*scale];
    const points = [origin, ...history.map(f => f.tip)].map(front);
    const last = history.at(-1).tip[0] - origin[0];
    const displacement = Math.abs(last) < .005 ? "0 cm" :
      Math.abs(last).toFixed(2) + " cm " + (last < 0 ? "W" : "E");
    label("Main shoot", w/2, base-16*scale-15);
    ctx.setLineDash([4,4]);
    path([front(origin),front(reference.tip)], ink, 1.5);
    ctx.setLineDash([]);
    path(points, accent, 3.5);
    points.forEach((point,i) => {
      const current = i === points.length-1;
      dot(point, current ? 6 : 4, accent);
      if (!current) dot(point, 2, paper);
    });
    label("W", 10, base+18, 11);
    label("E", w-10, base+18, 11);
    label(displacement, w/2, base+36, w < 125 ? 11 : 13);
    detail.setAttribute("aria-label", "Main shoot tip displacement " + displacement);
  }

  function draw() {
    if (!data || !stand.clientWidth) return;
    const mode = turn.checked ? (elongate.checked ? "both" : "turn") :
      (elongate.checked ? "length" : "neither");
    const runs = data[neighbour.value];
    const history = runs[mode].slice(0, age.valueAsNumber);
    const frame = history.at(-1);
    drawStand(history, {east:20, west:-20, alone:0}[neighbour.value]);
    drawShoot(history, runs.neither[history.length-1]);
    const total = history.reduce((sum,f) => sum + f.length, 0);
    const par = frame.par.reduce((sum,value) => sum + value, 0);
    root.querySelector("output").textContent = frame.age;
    age.setAttribute("aria-valuetext", "Virtual age " + frame.age);
    root.querySelector('[data-value="par"]').textContent = +par.toFixed(2) + " W/m²";
    root.querySelector('[data-value="vigor"]').textContent = (100*frame.vigor).toFixed(1) + "%";
    root.querySelector('[data-value="length"]').textContent = frame.length.toFixed(2) + " cm";
    root.querySelector('[data-value="total"]').textContent = total.toFixed(2) + " cm";
    root.querySelector(".cl-light").textContent = "PAR at age " + frame.sampled + " (W/m²)  ·  " +
      ["East", "West", "North", "South"].map((name,i) => name + " " + frame.par[i]).join("  ·  ");
  }

  function load() {
    const script = document.createElement("script");
    script.src = source;
    script.onload = script.onerror = () => {
      script.remove();
      if (!script.coffee) {
        status.textContent = "Coffee replay unavailable. See the Julia example below.";
        return;
      }
      data = script.coffee;
      data.blade = data.blade.map(row => row.map(n => n / 1e5));
      for (const name of ["east","west","alone"])
        for (const frames of Object.values(data[name]))
          for (const frame of frames)
            frame.trees = frame.trees.map(rows =>
              rows.sort((a,b) => b[0]-a[0]).map(row => row.map(n => n / 100)));
      fieldset.disabled = false;
      status.hidden = true;
      fieldset.addEventListener("input", draw);
      new ResizeObserver(draw).observe(stand);
      new MutationObserver(draw).observe(document.documentElement,
        {attributes:true, attributeFilter:["class","data-theme"]});
      draw();
    };
    document.head.append(script);
  }

  if ("IntersectionObserver" in window) {
    const observer = new IntersectionObserver(entries => {
      if (entries.some(entry => entry.isIntersecting)) {
        observer.disconnect();
        load();
      }
    }, {rootMargin:"350px"});
    observer.observe(root);
  } else load();
})();
