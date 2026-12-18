// Orthographic previews of the actual catalogue triangles. Use a depth buffer
// so folded blades and overlapping petals occlude one another without WebGL.
(() => {
  const tones = {
    leaf:[51,139,68], flower:[203,87,73], fruit:[191,67,48], stem:[147,101,63],
    bud:[142,156,56], unclassified:[64,135,125]
  };
  const labels = {leaf:"Leaf", flower:"Flower", fruit:"Fruit", stem:"Stem",
    bud:"Bud", unclassified:"Unclassified"};
  const defaults = row => [row.category === "flower" ? 1.32 : .38, .52];
  const fmt = n => n.toLocaleString("en-US");

  function draw(canvas, model, pitch, yaw, lines) {
    const ratio = 2;
    const w = canvas.width = Math.round(canvas.clientWidth * ratio);
    const h = canvas.height = Math.round(canvas.clientHeight * ratio);
    if (!w || !h) return;
    const ctx = canvas.getContext("2d");
    const image = ctx.createImageData(w,h);
    const depth = new Float32Array(w*h).fill(-Infinity);
    const {points,faces} = model;
    const screen = new Float64Array(points.length);
    const ca = Math.cos(pitch), sa = Math.sin(pitch), cb = Math.cos(yaw), sb = Math.sin(yaw);
    const tilt = .88, ct = Math.cos(tilt), st = Math.sin(tilt);
    let left=Infinity, right=-Infinity, top=Infinity, bottom=-Infinity;
    for (let i=0;i<points.length;i+=3) {
      const x=points[i], y=points[i+1]*cb-points[i+2]*sb, z=points[i+1]*sb+points[i+2]*cb;
      const u=x*ca-z*sa;
      const a=screen[i]=u*ct-y*st, b=screen[i+1]=-u*st-y*ct;
      screen[i+2]=x*sa+z*ca;
      left=Math.min(left,a); right=Math.max(right,a);
      top=Math.min(top,b); bottom=Math.max(bottom,b);
    }
    const scale=.82*Math.min(w/Math.max(1e-8,right-left),h/Math.max(1e-8,bottom-top));
    for(let i=0;i<screen.length;i+=3) {
      screen[i]=(screen[i]-(left+right)*.5)*scale+w*.5;
      screen[i+1]=(screen[i+1]-(top+bottom)*.5)*scale+h*.5;
      screen[i+2]*=scale;
    }
    const rgb=tones[model.category];
    for(let i=0;i<faces.length;i+=3) {
      const a=3*faces[i], b=3*faces[i+1], c=3*faces[i+2];
      const x=screen[a], y=screen[a+1], z=screen[a+2];
      const dx=screen[b]-x, dy=screen[b+1]-y, dz=screen[b+2]-z;
      const ex=screen[c]-x, ey=screen[c+1]-y, ez=screen[c+2]-z;
      const area=dx*ey-dy*ex;
      if(Math.abs(area)<1e-7) continue;
      const nx=dy*ez-dz*ey, ny=dz*ex-dx*ez;
      const diffuse=Math.sign(area)*(.7*area-.36*nx-.61*ny)/Math.hypot(nx,ny,area);
      const shade=.64+.52*Math.max(0,diffuse), highlight=32*Math.max(0,diffuse)**6;
      const x0=Math.max(0,Math.floor(x+Math.min(0,dx,ex))), x1=Math.min(w-1,Math.ceil(x+Math.max(0,dx,ex)));
      const y0=Math.max(0,Math.floor(y+Math.min(0,dy,ey))), y1=Math.min(h-1,Math.ceil(y+Math.max(0,dy,ey)));
      const d0=Math.hypot(ex,ey), d1=Math.hypot(dx,dy), d2=Math.hypot(dx-ex,dy-ey);
      for(let py=y0;py<=y1;py++) for(let px=x0;px<=x1;px++) {
        const u=((px-x)*ey-(py-y)*ex)/area, v=(dx*(py-y)-dy*(px-x))/area;
        if(u<0 || v<0 || u+v>1) continue;
        const id=py*w+px, distance=z+u*dz+v*ez;
        if(distance<depth[id]) continue;
        depth[id]=distance;
        const edge=lines && Math.min(u/d0,v/d1,(1-u-v)/d2)*Math.abs(area)<.65*ratio;
        const light=shade*(1.09-.19*py/h);
        for(let l=0;l<3;l++) image.data[4*id+l]=edge ? rgb[l]*.33 : rgb[l]*light+highlight;
        image.data[4*id+3]=255;
      }
    }
    ctx.putImageData(image,0,0);
  }

  function library(root, rows) {
    const get = selector => root.querySelector(selector);
    const search=get("input"), category=get("select"), detail=get(".mesh-detail"),
      view=get("canvas"), wire=get("[data-wire]"), copy=get("[data-copy]"),
      results=get(".mesh-results"), previous=get("[data-prev]"), next=get("[data-next]");
    const perPage=12;
    const first=["fleu101","feulit2","entn105","feumeri","frumeri","fleumeri","aigu101",
      "feuipopulus","coconut","feueucapf1","feucecro","apexpisum"];
    const priority = r => first.includes(r.name) ? first.indexOf(r.name) : r.source==="builtin" ? 20 : r.uses.length ? 21 : 22;
    rows.sort((a,b) => priority(a)-priority(b) || a.name.localeCompare(b.name,"en",{numeric:true}));
    for (const [key,label] of Object.entries(labels))
      if(rows.some(r => r.category===key)) category.add(new Option(label,key));
    let active, filtered, page=0, pitch, yaw, drag, pending=false;
    const previews=new Map();
    function paint() {
      if(!active || pending) return;
      pending=true;
      requestAnimationFrame(() => {
        pending=false;
        if(active) draw(view,active,pitch,yaw,wire.getAttribute("aria-pressed")==="true");
      });
    }
    function reset() { [pitch,yaw]=defaults(active); paint(); }
    function show(row, link=false) {
      active=row;
      detail.hidden=!row;
      if(!row) return;
      get("[data-origin]").textContent=labels[row.category]+" · "+(row.source==="smb" ? "AMAPsim SMB" : "Built in");
      get("[data-name]").textContent=row.name;
      get("[data-size]").textContent=fmt(row.points.length/3)+" vertices · "+fmt(row.faces.length/3)+" triangles";
      const uses=get("[data-uses]");
      uses.replaceChildren();
      if(row.uses.length) {
        const grouped=new Map();
        for(const entry of row.uses) {
          const [name,id]=entry.split(" #");
          if(!grouped.has(name)) grouped.set(name,[]);
          grouped.get(name).push(+id);
        }
        for(const [name,ids] of [...grouped].sort(([a],[b]) => Number(b==="mod_Rauh")-Number(a==="mod_Rauh"))) {
          const line=document.createElement("div");
          line.textContent=name+" #"+ids.sort((a,b)=>a-b).join(", ");
          uses.append(line);
        }
      } else uses.textContent=row.source==="smb" ? "No linked example in these tables" : "Schematic reference";
      get("[data-snippet]").textContent='reference_mesh("'+row.name+'")';
      copy.textContent="Copy Julia";
      for(const [canvas,item] of previews) canvas.parentElement.setAttribute("aria-pressed",item===row);
      if(link) {
        const url=new URL(location.href);
        url.searchParams.set("mesh",row.name);
        history.replaceState(null,"",url);
      }
      reset();
    }
    const redraw = () => {
      paint();
      for(const [canvas,row] of previews) draw(canvas,row,...defaults(row),false);
    };
    function list() {
      results.replaceChildren(); previews.clear();
      const last=Math.max(1,Math.ceil(filtered.length/perPage));
      page=Math.min(last-1,Math.max(0,page));
      previous.disabled=page===0;
      next.disabled=page===last-1;
      get(".mesh-pages").hidden=!filtered.length;
      get(".mesh-pages span").textContent="Page "+(page+1)+" of "+last;
      for(const row of filtered.slice(page*perPage,(page+1)*perPage)) {
        const button=document.createElement("button"), canvas=document.createElement("canvas");
        const name=document.createElement("span");
        name.textContent=row.name;
        button.append(canvas,name);
        button.setAttribute("aria-pressed",active===row);
        button.onclick=() => {
          show(row,true);
          if(detail.getBoundingClientRect().top<65) detail.scrollIntoView({block:"start"});
        };
        previews.set(canvas,row);
        results.append(button);
      }
      if(!filtered.length) results.textContent="No matching drawing. Clear the search or choose another category.";
      redraw();
    }
    function filter(initial) {
      const terms=search.value.toLowerCase().trim().split(/\s+/);
      filtered=rows.filter(r => (!category.value || r.category===category.value) &&
        terms.every(t => [r.name,r.category,r.source,...r.uses].join(" ").toLowerCase().includes(t)));
      const chosen=initial && filtered.find(r => r.name===initial) || filtered[0];
      page=Math.max(0,Math.floor(filtered.indexOf(chosen)/perPage));
      get("output").textContent=fmt(filtered.length)+" of "+fmt(rows.length);
      show(chosen); list();
    }
    search.oninput=category.onchange=() => filter();
    previous.onclick=() => {page--; list();};
    next.onclick=() => {page++; list();};
    get("[data-reset]").onclick=reset;
    wire.onclick=() => {wire.setAttribute("aria-pressed",wire.getAttribute("aria-pressed")!=="true");paint();};
    view.onpointerdown=e => {view.setPointerCapture(e.pointerId);drag=[e.clientX,e.clientY,pitch,yaw];};
    view.onpointermove=e => {
      if(!drag) return;
      pitch=drag[2]+(e.clientX-drag[0])*.012;
      yaw=drag[3]-(e.clientY-drag[1])*.012;
      paint();
    };
    view.onlostpointercapture=() => {drag=null;};
    view.onkeydown=e => {
      if(!["ArrowUp","ArrowDown","ArrowLeft","ArrowRight","Home"].includes(e.key)) return;
      e.preventDefault();
      if(e.key==="Home") return reset();
      pitch+=e.key==="ArrowLeft" ? -.15 : e.key==="ArrowRight" ? .15 : 0;
      yaw+=e.key==="ArrowDown" ? -.15 : e.key==="ArrowUp" ? .15 : 0;
      paint();
    };
    copy.onclick=async () => {
      const code=get("[data-snippet]");
      try {await navigator.clipboard.writeText(code.textContent);copy.textContent="Copied";}
      catch {window.getSelection().selectAllChildren(code);copy.textContent="Select & copy";}
    };
    get("[data-export]").onclick=() => {
      const obj=["o "+active.name];
      for(let i=0;i<active.points.length;i+=3) obj.push("v "+active.points.slice(i,i+3).join(" "));
      for(let i=0;i<active.faces.length;i+=3) obj.push("f "+active.faces.slice(i,i+3).map(n=>n+1).join(" "));
      const a=document.createElement("a");
      a.download=active.name+".obj";
      a.href=URL.createObjectURL(new Blob([obj.join("\n")+"\n"],{type:"text/plain"}));
      a.click(); setTimeout(()=>URL.revokeObjectURL(a.href),1000);
    };
    filter(new URLSearchParams(location.search).get("mesh"));
    new ResizeObserver(redraw).observe(root);
  }

  function start() {
    const root=document.querySelector("[data-mesh-bank]");
    if(!root) return;
    const data=document.createElement("script");
    data.src="assets/mesh-data.js";
    data.onload=() => library(root,window.amapDrawings);
    data.onerror=() => {root.querySelector("output").textContent="Missing mesh data";};
    document.head.append(data);
  }
  if(document.readyState==="loading") document.addEventListener("DOMContentLoaded",start);
  else start();
})();
