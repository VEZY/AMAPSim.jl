// The page and the native comparison use exactly the same Wasm entry points.
export const stride = 27;

export async function initialize(bytes, table) {
  const module = await WebAssembly.compile(bytes);
  if (WebAssembly.Module.imports(module).length) throw Error("Unexpected cherry dependency");
  const {exports: kernel} = await WebAssembly.instantiate(module);
  if (!Array.isArray(table) || table.length < 601 || table.length > 20000 ||
      !table.every(Number.isFinite)) throw Error("Invalid merisier profile");
  const laws = kernel.allocate(table.length);
  table.forEach((v, i) => kernel.set_value(laws, i, v));
  return function simulate(stage, seed) {
    if (!Number.isInteger(stage) || stage < 1 || stage > 6 ||
        !Number.isInteger(seed) || seed < 1 || seed > 100)
      throw RangeError("Choose stage 1–6 and seed 1–100");
    const result = kernel.grow(laws, stage, seed);
    const count = kernel.read_value(result, 0);
    if (!Number.isInteger(count) || count < 1 || count > 20000)
      throw Error("Invalid cherry dimensions");
    const out = new Float64Array(4 + stride*count);
    for (let i=0; i<out.length; ++i) {
      out[i] = kernel.read_value(result, i);
      if (!Number.isFinite(out[i])) throw Error("Invalid cherry measurement");
    }
    return out;
  };
}

// A rank-zero row denotes a delayed axis. Show its bud on the bearer.
export function describe(data) {
  const rows = [], tips = new Map();
  let leaves = 0;
  for (let i=4; i<data.length; i+=stride) {
    const id = data[i], parent = data[i+1], bearer = data[i+2];
    const rank = data[i+6], leaf = data[i+7] === 600;
    const point = offset => data.subarray(i+offset,i+offset+3);
    const tip = rank ? point(12) : tips.get(parent)[bearer-1];
    if (!tips.has(id)) tips.set(id, []);
    tips.get(id).push(tip);
    if (leaf) ++leaves;
    rows.push({id, parent, bearer, order: data[i+3], rank, leaf, base: rank ? point(9) : tip, tip,
               bottom: data[i+15], top: data[i+16], side: point(20), normal: point(23)});
  }
  return {rows, axes: data[1], segments: data[2], leaves};
}

// PlantGeom's LineTree reference already interchanges the transverse
// coordinates and reverses the winding. Use the simulated width and frame.
export function surfaces(plant, shapes, buffers) {
  const stems = [], crown = [];
  let height = 0;
  for (const r of plant.rows) {
    if (!r.rank) continue;
    height = Math.max(height, Math.hypot(...r.tip));
    const {base, tip, leaf, bottom, top, normal} = r;
    const tone = .5 + .5*Math.sin(17.31*r.id);
    const color = leaf ? [.095+.23*tone,.42+.18*tone,.28-.14*tone] : [.52,.36,.21];
    (leaf ? crown : stems).push({
      mesh: leaf ? shapes.feumeri2 : shapes.stem,
      base, along: tip.map((x,i) => x-base[i]), across: r.side, normal,
      bottom, top, color, leaf
    });
  }
  return buffers(stems, crown, height);
}
