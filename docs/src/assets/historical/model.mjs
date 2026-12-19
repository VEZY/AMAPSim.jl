// The page and the native comparison use exactly the same Wasm entry points.
export const stride = 27;

export async function initialize(bytes, profile) {
  const module = await WebAssembly.compile(bytes);
  if (WebAssembly.Module.imports(module).length) throw Error("Unexpected model dependency");
  const {exports: kernel} = await WebAssembly.instantiate(module);
  const {table, stages, leaf} = profile;
  if (!Array.isArray(table) || table.length < 5 || table.length > 20000 ||
      !table.every(Number.isFinite) || !Number.isInteger(stages) || stages !== table[0] ||
      leaf?.age !== table[3] || stages < 1 || stages > 6) throw Error("Invalid FPA profile");
  const laws = kernel.allocate(table.length);
  table.forEach((v, i) => kernel.set_value(laws, i, v));
  return function simulate(stage, seed) {
    if (!Number.isInteger(stage) || stage < 1 || stage > stages ||
        !Number.isInteger(seed) || seed < 1 || seed > 100)
      throw RangeError(`Choose stage 1–${stages} and seed 1–100`);
    const result = kernel.grow(laws, stage, seed);
    const count = kernel.read_value(result, 0);
    if (!Number.isInteger(count) || count < 1 || count > 20000)
      throw Error("Invalid plant dimensions");
    const out = new Float64Array(4 + stride*count);
    for (let i=0; i<out.length; ++i) {
      out[i] = kernel.read_value(result, i);
      if (!Number.isFinite(out[i])) throw Error("Invalid plant measurement");
    }
    return out;
  };
}

// A delayed bud has no completed unit. A failed floral test has one
// completed unit but no organ. Neither gets a stem or a floral mesh.
export function describe(data, profile) {
  const rows = [], tips = new Map();
  let leaves = 0, flowers = 0;
  for (let i=4; i<data.length; i+=stride) {
    const id = data[i], parent = data[i+1], bearer = data[i+2];
    const rank = data[i+6], age = data[i+7];
    if (!rank && data[i+8]) continue;
    const leaf = rank > 0 && age === profile.leaf.age;
    const flower = rank > 0 && age === profile.flower?.age;
    const drawing = leaf ? profile.leaf.name : flower ? profile.flower.name : "stem";
    const point = offset => data.subarray(i+offset,i+offset+3);
    const tip = rank ? point(12) : tips.get(parent)[bearer-1];
    if (!tips.has(id)) tips.set(id, []);
    tips.get(id).push(tip);
    if (leaf) ++leaves;
    if (flower) ++flowers;
    rows.push({id, parent, bearer, order: data[i+3], rank, leaf, flower, drawing, base: rank ? point(9) : tip, tip,
               bottom: data[i+15], top: data[i+16], side: point(20), normal: point(23)});
  }
  return {rows, axes: data[1], segments: data[2], leaves, flowers};
}

// PlantGeom's LineTree reference already interchanges the transverse
// coordinates and reverses the winding. Use the simulated width and frame.
export function surfaces(plant, shapes, buffers) {
  const stems = [], crown = [];
  let height = 0;
  for (const r of plant.rows) {
    if (!r.rank) continue;
    height = Math.max(height, Math.hypot(...r.tip));
    const {base, tip, leaf, flower, bottom, top, normal} = r;
    const tone = .5 + .5*Math.sin(17.31*r.id);
    const color = flower ? [1,.93,.72] : leaf ? [.095+.23*tone,.42+.18*tone,.28-.14*tone] : [.52,.36,.21];
    (leaf || flower ? crown : stems).push({
      mesh: shapes[r.drawing],
      base, along: tip.map((x,i) => x-base[i]), across: r.side, normal,
      bottom, top, color, leaf
    });
  }
  return buffers(stems, crown, height);
}
