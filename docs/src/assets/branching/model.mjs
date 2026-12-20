// The tutorial checkpoint. Verified against both the calibration CSV and tree-fitted.fpa.
export const fittedTree = [3, 2, 0, 1.4, 48, 180, 10000];

// The only browser boundary to the Julia kernel. The same adapter runs in Node.
export async function initialize(bytes) {
  const module = await WebAssembly.compile(bytes);
  if (WebAssembly.Module.imports(module).length) throw Error("Unexpected simulation dependency");
  const { exports: kernel } = await WebAssembly.instantiate(module);
  if (!kernel.grow || !kernel.read_value) throw Error("Missing field-tree entry point");

  return function simulate(stage, order, immediate, length, angle, divergence, stiffness, nodesPerUnit = 1) {
    if (nodesPerUnit !== 1 && !(nodesPerUnit === 2 && order === 1 && stage <= 3))
      throw RangeError("The two-node exercise covers orders 0–1 through step 3");
    const values = [stage, order, immediate, length, angle, divergence, stiffness];
    const limits = [[0, 12], [0, 2], [0, 1], [.5, 2], [20, 80], [90, 180], [100, 10000]];
    if (values.some((x, i) => !Number.isFinite(x) || (i < 3 && !Number.isInteger(x)) ||
        x < limits[i][0] || x > limits[i][1])) throw RangeError("Invalid field-tree controls");

    const data = kernel.grow(...values, nodesPerUnit);
    const read = index => kernel.read_value(data, index);
    const count = read(0);
    const axes = read(1);
    const segments = read(2);
    if (!Number.isInteger(count) || count < 1 || count > 1092) throw Error("Invalid plant size");

    const rows = [], stride = 18;
    for (let i = 0; i < count; ++i) {
      const row = Array.from({length: stride}, (_, col) => read(3 + stride * i + col));
      if (!row.every(Number.isFinite)) throw Error("Non-finite plant coordinate");
      const [id, parent, bearer, order, birth, rank] = row;
      rows.push({id, parent, bearer, order, birth, rank, base: row.slice(6, 9), tip: row.slice(9, 12),
                 radial: row.slice(12, 15), bottom: row[15], top: row[16], ornament: row[17]});
    }
    return {axes, segments, rows};
  };
}

// Keep the leader and the shoot at node 1. Other sites are simulated but
// excluded from both the picture and its counts in the two teaching views.
export function followBud(simulate, stage, immediate) {
  const tree = simulate(stage, 1, immediate, 1, 60, 180, 10000, 2);
  const rows = tree.rows.filter(r => r.order === 0 || r.bearer === 1);
  return {rows, axes:new Set(rows.map(r => r.id)).size, segments:rows.filter(r=>r.rank).length};
}
