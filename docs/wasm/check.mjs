// Usage: node check.mjs candidate.wasm [reference.json]
import { readFile } from "node:fs/promises";
import assert from "node:assert/strict";
import { initialize } from "../src/assets/branching/model.mjs";

const source = process.argv[2] || new URL("../src/assets/branching/tree.wasm", import.meta.url);
const simulate = await initialize(await readFile(source));
const defaults = [1, 60, 180, 10000];
for (const [order, immediate, axes, segments] of [[0,0,1,3], [1,0,4,6], [1,1,4,9], [2,0,7,7]]) {
  const result = simulate(3, order, immediate, ...defaults);
  assert.deepEqual([result.axes, result.segments], [axes, segments]);
}
const initial = simulate(0, 2, 0, ...defaults);
assert.deepEqual([initial.axes, initial.segments, initial.rows[0].rank], [1, 0, 0]);
for (const [index, bad] of [[0,9], [0,-1], [1,3], [1,1.1], [2,2], [3,0], [4,NaN], [5,360], [6,Infinity]]) {
  const args = [3, 1, 0, ...defaults];
  args[index] = bad;
  assert.throws(() => simulate(...args), RangeError);
}

// Exercise all corners of the sliders for each allowed topology and stage.
// In particular, stage 8 with two immediate orders fills the axis queue.
let largestQueue = 0;
for (let stage = 0; stage <= 8; ++stage) {
  for (const order of [0, 1, 2]) for (const time of [0, 1]) {
    for (const length of [.5, 2]) for (const angle of [20, 80]) {
      for (const phase of [90, 180]) for (const stiffness of [100, 10000]) {
        const {rows, axes, segments} = simulate(stage, order, time, length, angle, phase, stiffness);
        assert.equal(rows.filter(r => r.rank > 0).length, segments);
        assert.equal(new Set(rows.map(r => r.id)).size, axes);
        largestQueue = Math.max(largestQueue, axes);
      }
    }
  }
}
assert.equal(largestQueue, 45);

function check(test) {
  const {input, axes, segments} = test;
  const result = simulate(...input);
  assert.deepEqual([result.axes, result.segments], [axes.length, segments.length]);
  // IDs differ from MTG IDs. Match each child to the same parent and site.
  const ids = new Map([[0, 0]]);
  const remaining = new Map(segments.map(s => [[s.axis, s.rank].join("/"), s]));
  const empty = new Set(axes.map(a => a.id));
  for (const s of segments) empty.delete(s.axis);
  let largest = 0;
  for (const r of result.rows) {
    const parent = ids.get(r.parent);
    const axis = axes.find(a => a.parent === parent && a.bearer === r.bearer);
    assert.ok(axis, "Unmatched attachment");
    assert.equal(r.order, axis.order);
    assert.ok(Math.abs(axis.birth - r.birth) < 1e-12, "Birth time");
    if (ids.has(r.id)) assert.equal(ids.get(r.id), axis.id);
    ids.set(r.id, axis.id);
    let reference;
    if (r.rank === 0) {
      assert.ok(empty.delete(axis.id), "Unexpected unextended axis");
      const tip = parent ? segments.find(s => s.axis === parent && s.rank === r.bearer).tip : [0,0,0];
      reference = {tip, base: tip};
    } else {
      const key = [axis.id, r.rank].join("/");
      reference = remaining.get(key);
      assert.ok(remaining.delete(key), "Duplicate or missing rank");
    }
    for (const end of ["base", "tip"]) {
      r[end].forEach((value, i) => {
        const delta = Math.abs(value - reference[end][i]);
        assert.ok(delta <= 1e-5, `Axis ${r.id} rank ${r.rank} ${end}[${i}] off by ${delta} cm`);
        largest = Math.max(largest, delta);
      });
    }
  }
  assert.equal(ids.size - 1, axes.length);
  assert.equal(new Set(ids.values()).size, ids.size);
  assert.equal(remaining.size + empty.size, 0);
  return largest;
}

if (process.argv[3]) {
  const references = JSON.parse(await readFile(process.argv[3], "utf8"));
  assert.equal(references.length, 85);
  let largest = 0, segments = 0;
  for (const test of references) {
    try {
      largest = Math.max(largest, check(test));
    } catch (error) {
      throw new Error(`Field tree ${test.input.join(", ")}`, {cause: error});
    }
    segments += test.segments.length;
  }
  console.log(`Matched ${references.length} plants, ${segments} segments. Maximum coordinate error ${largest} cm.`);
}
assert.deepEqual(simulate(0, 2, 0, ...defaults), initial);
console.log("Passed four checkpoints, 864 boundary cases, input validation and replay.");
