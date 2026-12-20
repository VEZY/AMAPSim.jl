import { bud } from "./apex.mjs";
import { skeletons } from "./coffee-skeletons.mjs";

// A fixed-size drawing keeps the number of metamers separate from their dimensions.
// Rows keep their original, one-based parent indices throughout the replay.
export function readTree(seed, tick = 30000) {
  return skeletons[seed].map(([parent, rank, phase, birth, ...events], i) => ({
    id: i+1, parent, rank, phase, born: birth <= tick,
    order: parent === 0 ? 0 : parent === 1 ? 1 : 2,
    count: events.filter(t => t <= tick).length
  }));
}

export function counts(tree) {
  return [tree[0].count, tree.filter(a => a.parent === 1 && a.born).length,
    tree.filter(a => a.parent > 1 && a.count).length];
}

export const population = Object.keys(skeletons).map(seed => ({seed, values:counts(readTree(seed))}));

export function stats(values) {
  const mean = values.reduce((x, y) => x+y, 0) / values.length;
  const sd = Math.sqrt(values.reduce((s, v) => s+(v-mean)**2, 0) / (values.length-1));
  return {mean, sd, min:Math.min(...values), max:Math.max(...values)};
}

// Read only integer counts from the simple, unquoted individual table.
// Never insert identifiers, file names or other user text into the document.
export function fieldCounts(text) {
  const [header, ...lines] = text.trim().split(/\r?\n/);
  const fields = header.split(";");
  const columns = ["groupe", "id", "metameres_tronc", "axes_primaires", "axes_secondaires"];
  const [group, id, ...traits] = columns.map(k => fields.indexOf(k));
  if (columns.some(k => fields.filter(c => c === k).length !== 1))
    throw Error("Use the semicolon-separated headers shown below the exercise.");
  const plants = new Map();
  for (const line of lines) {
    const row = line.split(";");
    if (row[group] !== "P3_Ru_i") continue;
    const name = row[id]?.trim();
    if (row.length !== fields.length || !name || plants.has(name) ||
        traits.some(i => !/^\d{1,6}$/.test(row[i])) || Number(row[traits[0]]) === 0)
      throw Error("Check the P3_Ru_i rows for duplicate IDs, missing fields or invalid counts.");
    plants.set(name, traits.map(i => Number(row[i])));
  }
  if (plants.size !== 10) throw Error("Expected ten P3_Ru_i plants. Check the group codes and IDs.");
  return [...plants.values()];
}

const trunk = "#734d37", primary = "#187358", secondary = "#b04e1f";
const rad = Math.PI / 180;
const pos = x => x.toFixed(2);
const dot = (x,y,r,fill) => `<circle cx="${pos(x)}" cy="${pos(y)}" r="${r}" fill="${fill}"/>`;
const line = (x,y,u,v,w,color) =>
  `<path d="M${pos(x)} ${pos(y)} L${pos(u)} ${pos(v)}" fill="none" stroke="${color}" stroke-width="${w}" stroke-linecap="round"/>`;
const label = (x,y,s,color="#184d41") =>
  `<text x="${x}" y="${y}" fill="${color}" text-anchor="middle" font-size="16" font-weight="550">${s}</text>`;
const svg = (alt,content) =>
  `<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 480 290" role="img" aria-label="${alt}">${content}</svg>`;

// Two synchronized projections share a scale. The mark in the leaf axil
// identifies the site even before the delayed axis exists in the simulation.
export function timingDiagram(immediate, delayed) {
  function panel(tree, x, title, term, color) {
    const main = tree.rows.filter(r => r.order === 0 && r.rank);
    const branch = tree.rows.filter(r => r.order === 1 && r.rank);
    const X = p => x - 53*p[0], Y = p => 243 - 53*p[2];
    const text = (cx,y,str,size,fill) =>
      `<text x="${cx}" y="${y}" text-anchor="middle" font-size="${size}" font-weight="600" fill="${fill}">${str}</text>`;
    let art = text(x+36,23,title,22,color) + text(x+36,46,term,19,"#485e51");
    art += line(x-27,244,x+27,244,2,"#b7bda9");
    for (const axis of [main,branch]) {
      const col = axis===main ? trunk : primary;
      for (const r of axis) {
        const u=X(r.tip), v=Y(r.tip);
        // Both extending tips advance during the same animation interval.
        const fresh = r===axis.at(-1);
        art += `<path d="M${pos(X(r.base))} ${pos(Y(r.base))} L${pos(u)} ${pos(v)}"
          stroke="${col}" stroke-width="${axis===main?8:6}" stroke-linecap="round"
          pathLength="1" class="${fresh?'read-extension':''}"/>`;
      }
      if (!axis.length) continue;
      for (const r of axis) {
        const u=X(r.tip), v=Y(r.tip);
        art += `<g class="${r===axis.at(-1)?'read-tip':''}">`;
        if (r===axis.at(-1)) art += bud(u,v,.92,axis===main?0:60);
        art += dot(u,v,6.6,col) + dot(u,v,3,"#fbfaef");
        if (axis===main) art += text(u-23,v+7,r.rank,20,trunk);
        art += "</g>";
      }
    }
    const n=branch.length;
    if (!n) {
      const y=Y(main[0].tip);
      art += bud(x+5,y,1.14,56,tree===delayed);
      art += line(x+31,y-18,x+56,y-37,1.5,color) + text(x+80,y-36,"Bud",19,color);
    }
    art += text(x+36,275,n===1?"1 side internode":n+" side internodes",19,color);
    return {art,n,rank:main.length};
  }
  const left=panel(immediate,84,"Immediate","Syllepsis",primary);
  const right=panel(delayed,324,"Delayed","Prolepsis",secondary);
  return svg(`Main node ${left.rank}. Lateral internodes at node 1. Immediate ${left.n}, delayed ${right.n}.`,
    line(240,8,240,282,1,"#b7bda9")+left.art+right.art);
}

// Schematic projection of the native MTG. The primary azimuth comes from
// AMAPSim. Use a constant rise and open secondary shoots sideways for clarity.
export function coffeeDiagram(tree, order, selected = null, overhead = false) {
  const size = tree[0].count;
  const tilt = overhead ? Math.PI/2 : .21;
  const turn = selected === null ? .56 : -rad*(tree.find(a=>a.parent===1 && a.rank===selected)?.phase ?? 0);
  const project = ([x,y,z]) => [
    (selected ? 212 : 240) + (x*Math.cos(turn) - y*Math.sin(turn))*10,
    (overhead ? 145 : 262) - 10*(z*Math.cos(tilt)+(x*Math.sin(turn)+y*Math.cos(turn))*Math.sin(tilt))
  ];
  const paths = new Map(), layers = [[],[],[]], buds = [];
  for (const a of tree) {
    if (!a.born || a.order > order) continue;
    const bearer = paths.get(a.parent);
    const origin = bearer ? bearer.points[a.rank] : [0,0,0];
    const theta = a.order === 2 ? bearer.theta + (a.phase < 180 ? 1 : -1)*.92 : a.phase * rad;
    const points = [origin];
    const marked = a.order === 1 && a.rank === selected;
    const col = marked ? secondary : [trunk,primary,secondary][a.order];
    let art = "";
    for (let i=1;i<=a.count;i++) {
      const d = a.order === 2 ? .77*i : .98*i;
      const p = a.order === 0 ? [0,0,i] :
        [origin[0]+d*Math.cos(theta), origin[1]+d*Math.sin(theta), origin[2]+.32*i-.008*i*i];
      const pt = project(p);
      const width = marked ? 4 : [4.5,2.4,1.8][a.order];
      art += line(...project(points.at(-1)),...pt,width,col);
      art += dot(...pt,width*.85,col);
      points.push(p);
    }
    paths.set(a.id,{points,theta});
    if (a.order === 1 && !a.count) {
      const [x,y] = project(origin);
      // Separate newly initiated axes from the trunk and the rank marker.
      // Project their actual azimuth in plan view. A ring has no internode.
      const u = x + 12*Math.cos(theta+turn);
      const v = y - (overhead ? 12*Math.sin(theta+turn) : 4);
      buds.push(`<circle class="primary-bud" cx="${pos(u)}" cy="${pos(v)}" r="3.6"
        fill="#fbfaef" stroke="${col}" stroke-width="2"${selected && !marked ? ' opacity=".18"' : ''}/>`);
    }
    layers[marked?2:a.order ? 0 : 1].push(
      selected && a.order && !marked ? `<g opacity=".18">${art}</g>` : art);
  }
  let drawing = layers.flat().join("");
  if (selected) {
    const [x,y] = project([0,0,selected]);
    const top = project([0,0,size])[1];
    drawing += dot(x,y,7,secondary)+dot(x,y,3,"white");
    drawing += line(424,y,424,top,1.7,primary)+line(418,y,430,y,2,primary)+line(418,top,430,top,2,primary);
    drawing += label(448,(top+y)/2+5,size-selected);
    drawing += label(211,285,`Rank ${selected} · ${size-selected} above`,secondary);
  } else if (order === 0) {
    drawing += label(350,140,"Trunk · PA1")+label(350,166,`${size} metamers`,trunk);
  }
  drawing += buds.join("");
  const [,p,s] = counts(tree);
  return svg(`${size} trunk metamers. ${order ? p : 0} primary axes shown. ${order===2?s:0} extended secondary axes shown.${selected?` Rank ${selected} selected.`:""}`,drawing);
}

export function distribution(trait, seed, field, target) {
  const values = population.map(p=>p.values[trait]);
  const obs = field?.map(row=>row[trait]);
  const all = [...values,...(obs || []),target];
  const left = Math.floor(Math.min(...all))-1, right = Math.ceil(Math.max(...all))+1;
  const x = v => 31+418*(v-left)/(right-left);
  let art = label(240,27,"20 simulations");
  function strip(vs,y,color,active) {
    const seen = new Map();
    art += line(30,y+11,450,y+11,1,"#a4b7a4");
    const dx = Math.max(1,Math.ceil((right-left)/10));
    for (let v=left;v<=right;v+=dx) art+=label(x(v),y+33,v);
    // Fold tall stacks (e.g. twenty identical trunks) into five rows.
    const unique = new Set(vs).size === 1;
    const radius = Math.min(7, 180/(right-left));
    vs.forEach((v,i)=>{
      const index = seen.get(v) ?? 0;
      const cols = unique ? 4 : Math.ceil(vs.filter(w=>w===v).length/5);
      const r = Math.min(radius,180/((right-left)*cols));
      const u = x(v)+(index%cols-(cols-1)/2)*(r*2+1);
      const h = y-Math.floor(index/cols)*(r*2+1);
      art += dot(u,h,r,active===i?secondary:color);
      if (active===i) art += dot(u,h,Math.max(1,r*.4),"white");
      seen.set(v,index+1);
    });
  }
  strip(values,113,primary,population.findIndex(p=>+p.seed===+seed));
  if (obs) {
    art+=label(240,172,"10 field reconstructions",trunk);
    strip(obs,250,trunk);
  } else {
    art+=label(240,205,`Rubi S3 · published mean ${target}`,trunk);
    art+=label(240,237,"Individual observations can be added below.",trunk);
  }
  art+=line(x(target),39,x(target),123,2,"#8a6936");
  return svg("Simulation counts by seed. The line marks the published mean. Each dot represents one plant.",art);
}
