// Live Wasm growth and Julia recordings. Keep one scene on the GPU.
// These bends are display controls, independent of the growth simulation.
(() => {
  "use strict";
  const root = document.getElementById("plant-motion");
  const select = root.querySelector("select");
  const canvas = root.querySelector("canvas");
  const poster = root.querySelector("img");
  const status = root.querySelector("[role=status]");
  const panel = root.querySelector(".motion-controls");
  const camera = root.querySelector(".camera");
  const [stem, leaf, wind] = panel.querySelectorAll("input");
  const toggle = panel.querySelector("button");
  const gl = canvas.getContext("webgl2", {antialias: true, alpha: true});

  const colors = {
    stem: [.52,.36,.21], flower: [1,.93,.77], fruit: [.81,.2,.17],
    internode: [.46,.62,.2], bud: [.56,.66,.23]
  };
  // Guides and vertices use the same normalized frame. Stems and PF1
  // blades only store endpoints and widths. The others carry placed vertices.
  function decode({groups, scale}, templates) {
    let count = 0, size = 0, organs = 0;
    const batches = groups.map(group => {
      const points = templates[group.kind];
      const data = new DataView(Uint8Array.from(atob(group.xyz), c => c.charCodeAt(0)).buffer);
      const n = data.byteLength / (points ? 16 : 6*(group.size+2));
      if (!Number.isInteger(n)) throw Error("Incomplete organ data");
      count += n*group.size;
      size += n*group.faces.length;
      organs += n;
      return {...group, data, points};
    });
    const vertices = new Float32Array(count*12), indices = new Uint32Array(size);
    let offset = 0, index = 0;
    for (const {kind, size, faces, data, points} of batches) {
      let pos = 0;
      function read() {
        const value = data.getInt16(pos, true)/30000;
        pos += 2;
        return value;
      }
      while (pos < data.byteLength) {
        const base = [read(),read(),read()];
        const along = base.map(x => read()-x);
        let side, normal, bottom, top;
        if (points) {
          bottom = read();
          top = read();
          const [x,y,z] = along;
          const horizontal = Math.hypot(x,y), length = Math.hypot(x,y,z);
          side = horizontal ? [y/horizontal,-x/horizontal,0] : [1,0,0];
          normal = length ? [-z*side[1]/length,z*side[0]/length,-horizontal/length] : [0,1,0];
        }
        const t = .5+.5*Math.sin(17.31*pos);
        const color = colors[kind] || [.095+.23*t,.42+.18*t,.28-.14*t];
        for (const i of faces) indices[index++] = offset+i;
        for (let i=0; i<size; i++,offset++) {
          const start = 12*offset;
          if (points) {
            const x = points[3*i], width = bottom+x*(top-bottom);
            for (let k=0; k<3; k++) vertices[start+k] = base[k]+x*along[k]+
              width*(side[k]*points[3*i+1]+normal[k]*points[3*i+2]);
          } else {
            for (let k=0; k<3; k++) vertices[start+k] = read();
          }
          vertices.set(base, start+3);
          if (kind === "leaf") vertices.set(along, start+6);
          vertices.set(color, start+9);
        }
      }
    }
    return {vertices, indices, height: scale, organs};
  }

  const growth = root.querySelector(".motion-growth");
  const stage = root.querySelector("#motion-stage");
  const summary = root.querySelector(".motion-summary");
  const timeline = createGrowthTimeline(stage, root.querySelector("#motion-max"),
    root.querySelector("#motion-grow"), showStage);
  let profile, finalScene;
  function showStage(playback = false) {
    try {
      if (!playback) finalScene = null;
      if (playback && !finalScene) finalScene = profile.frame(+stage.max);
      scene = playback && stage.value === stage.max ? finalScene : profile.frame(+stage.value);
      gl.bufferData(gl.ARRAY_BUFFER, scene.vertices, gl.DYNAMIC_DRAW);
      gl.bufferData(gl.ELEMENT_ARRAY_BUFFER, scene.indices, gl.DYNAMIC_DRAW);
      summary.textContent = profile.label + " · " + scene.organs.toLocaleString("en") +
        (scene.organs === 1 ? " organ" : " organs");
      fit();
    } catch (error) {
      console.warn(error);
      fallback("3D unavailable at this stage. You can still watch growth.");
    }
  }

  let uniforms, scene, azimuth, elevation, zoom;
  let seconds=0, last=0, request=0, playing=false, visible=true;
  const radians = Math.PI/180;

  function fit() {
    if (!scene || !canvas.clientWidth) return;
    const dpr = Math.min(2, window.devicePixelRatio || 1);
    canvas.width = Math.round(canvas.clientWidth*dpr);
    canvas.height = Math.round(canvas.clientHeight*dpr);
    gl.viewport(0,0,canvas.width,canvas.height);
    const c = Math.cos(azimuth), s = Math.sin(azimuth);
    const ce = Math.cos(elevation), se = Math.sin(elevation);
    gl.uniform3f(uniforms.right, c,s,0);
    gl.uniform3f(uniforms.up, -s*se,c*se,ce);
    // Fit only on camera changes. A moving crown must never move the camera.
    let x0=0, x1=0, y0=0, y1=0;
    const bounds = finalScene || scene;
    const p = bounds.vertices;
    for (let i=0; i<p.length; i+=12) {
      const x = c*p[i]+s*p[i+1], y = se*(-s*p[i]+c*p[i+1])+ce*p[i+2];
      x0=Math.min(x,x0); x1=Math.max(x,x1);
      y0=Math.min(y,y0); y1=Math.max(y,y1);
    }
    const scale = 1.76*zoom*Math.min(canvas.width/(x1-x0),canvas.height/(y1-y0));
    // Keep the root and scale fixed while the tree grows.
    const ratio = scene.height / bounds.height;
    gl.uniform4f(uniforms.frame,(x0+x1)/(2*ratio),(y0+y1)/(2*ratio),
                 ratio*scale/canvas.width,ratio*scale/canvas.height);
    schedule();
  }

  function schedule() {
    if (!request && scene && visible && !document.hidden) request=requestAnimationFrame(draw);
  }
  function draw(now) {
    request=0;
    if (!scene || !visible || document.hidden) { last=0; return; }
    if (playing && last) seconds+=Math.min(.1,(now-last)/1000);
    last=playing ? now : 0;
    gl.uniform4f(uniforms.motion, stem.value*radians,leaf.value*radians,seconds,wind.value/100);
    gl.clear(gl.COLOR_BUFFER_BIT | gl.DEPTH_BUFFER_BIT);
    gl.drawElements(gl.TRIANGLES,scene.indices.length,gl.UNSIGNED_INT,0);
    if (playing) schedule();
  }

  function controls() {
    for (const input of [stem,leaf,wind]) {
      const value = input.value + (input===wind ? "%" : "°");
      input.previousElementSibling.textContent = value;
      input.setAttribute("aria-valuetext", value);
    }
    toggle.textContent = playing ? "Pause wind" : +wind.value ? "Resume wind" : "Start wind";
    schedule();
  }
  stem.oninput = leaf.oninput = controls;
  wind.oninput = () => { playing = +wind.value>0; controls(); };
  toggle.onclick = () => {
    if (!+wind.value) wind.value = 40;
    playing = !playing;
    controls();
  };
  function resetView() {
    const name=select.value;
    azimuth = name==="Coco" ? 5.3 : name==="coffee" ? .83 : .65;
    elevation = name==="Coco" ? 1.08 : ["merisier","rauh"].includes(name) ? .36 : .28;
    zoom=1;
    fit();
  }
  function orbit(dx,dy,scale=1) {
    azimuth+=dx;
    elevation=Math.max(-1.55,Math.min(1.55,elevation+dy));
    zoom=Math.max(.5,Math.min(4,zoom*scale));
    fit();
  }
  const [plus,minus,reset] = camera.children;
  plus.onclick=()=>orbit(0,0,1.2);
  minus.onclick=()=>orbit(0,0,1/1.2);
  reset.onclick=()=>{
    stem.value=leaf.value=wind.value=seconds=0;
    playing=false;
    controls();
    timeline.configure(profile.opening, profile.limit);
    resetView();
    showStage();
  };
  const keys = {ArrowLeft:[-.12,0],ArrowRight:[.12,0],ArrowUp:[0,.12],ArrowDown:[0,-.12],
                "+":[0,0,1.2],"-":[0,0,1/1.2]};
  canvas.onkeydown = e => {
    if (!Object.hasOwn(keys,e.key)) return;
    e.preventDefault();
    orbit(...keys[e.key]);
  };
  const pointers = new Map();
  const gap = ([a,b]) => Math.hypot(a.clientX-b.clientX,a.clientY-b.clientY);
  canvas.onpointerdown = e => {
    canvas.setPointerCapture(e.pointerId);
    pointers.set(e.pointerId,e);
  };
  canvas.onlostpointercapture = e => pointers.delete(e.pointerId);
  canvas.onpointermove = e => {
    const prev = pointers.get(e.pointerId);
    if (!prev) return;
    const before = pointers.size===2 && gap(pointers.values());
    pointers.set(e.pointerId,e);
    if (before) orbit(0,0,gap(pointers.values())/before);
    else orbit((prev.clientX-e.clientX)*.009,(e.clientY-prev.clientY)*.008);
  };
  new ResizeObserver(fit).observe(canvas);
  new IntersectionObserver(([entry]) => {
    visible=entry.isIntersecting;
    last=0;
    schedule();
  }).observe(root);
  document.addEventListener("visibilitychange",()=>{last=0; schedule();});

  function fallback(message) {
    timeline.stop();
    scene=finalScene=profile=null;
    canvas.hidden=camera.hidden=panel.hidden=growth.hidden=summary.hidden=true;
    poster.hidden=false;
    status.textContent=message;
  }

  // Script-local data also work when opening the exported site from disk.
  function recorded(name) {
    return new Promise((resolve,reject) => {
      const script=document.createElement("script");
      script.src="assets/motion/"+name+".js";
      script.onload=script.onerror=()=>{
        script.remove();
        if (!script.plant) return reject(Error("Missing gallery data"));
        const {opening, templates, frames} = script.plant;
        for (const key of Object.keys(templates)) templates[key]=templates[key].map(x=>x/10000);
        const limit = frames.at(-1).stage;
        resolve({opening, limit, single: frames.length===1,
          label: frames.length===1 ? "Recorded stage "+opening : "Julia replay",
          frame: n => decode(frames.find(f=>f.stage===n), templates)});
      };
      document.head.append(script);
    });
  }

  async function source(name) {
    if (location.protocol!=="file:" && (name==="merisier" || name==="rauh")) {
      try {
        const {loadProfile} = await import("../historical/model.mjs");
        const {simulate, renderer, limit} = await loadProfile(name);
        const render = await renderer();
        return {opening:name==="merisier" ? 6 : 4, limit, label:"Live · Seed 1",
          frame(n) {
            const plant = simulate(n, 1);
            return {...render(plant), organs:plant.segments};
          }};
      } catch (error) {
        console.warn("Live growth unavailable. Using the recorded stage.",error);
      }
    }
    return recorded(name);
  }

  let generation=0;
  async function load() {
    const id=++generation, name=select.value;
    const option=select.selectedOptions[0];
    const link=root.querySelector(".motion-head a");
    link.href=option.dataset.page;
    link.textContent=(name==="merisier" || name==="rauh") ? "Try other seeds" : "Growth notes";
    poster.src="assets/"+name+"-final.webp";
    poster.alt=option.textContent;
    fallback("Loading 3D plant…");
    if (!uniforms) return fallback("3D requires WebGL 2. You can still watch growth.");
    try {
      const next = await source(name);
      if (id!==generation) return;
      profile=next;
      canvas.hidden=camera.hidden=panel.hidden=summary.hidden=false;
      growth.hidden=profile.single;
      poster.hidden=true;
      status.textContent="";
      const requestedStage=Number(new URL(location.href).searchParams.get("stage"));
      const valid=!profile.single && Number.isInteger(requestedStage) && requestedStage>=1 && requestedStage<=profile.limit;
      timeline.configure(valid ? requestedStage : profile.opening, profile.limit);
      controls();
      resetView();
      showStage();
    } catch (error) {
      if (id!==generation) return;
      console.warn(error);
      fallback("3D unavailable for this plant. You can still watch growth.");
    }
  }
  function initialize() {
    try { uniforms=gl && createPlantRenderer(gl); }
    catch (error) { console.warn(error); uniforms=null; }
    load();
  }
  canvas.addEventListener("webglcontextlost",e=>{
    e.preventDefault();
    ++generation;
    uniforms=null;
    fallback("Graphics paused. Waiting for WebGL…");
  });
  canvas.addEventListener("webglcontextrestored",initialize);
  const requested=new URL(location.href).searchParams.get("plant");
  if ([...select.options].some(o=>o.value===requested)) select.value=requested;
  select.onchange=()=>{
    const url=new URL(location.href);
    url.searchParams.set("plant",select.value);
    url.searchParams.delete("stage");
    if (location.protocol!=="file:") history.replaceState(history.state,"",url);
    load();
  };
  initialize();
})();
