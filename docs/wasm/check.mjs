// Usage: node check.mjs [candidate.wasm [reference.json [organs.json]]]
import { readFile } from "node:fs/promises";
import assert from "node:assert/strict";
import { measure, readSheet } from "../src/assets/branching/calibration.mjs";
import { fittedTree, initialize } from "../src/assets/branching/model.mjs";
import { unpack, surfaces } from "../src/assets/branching/geometry.mjs";

const source = process.argv[2] || new URL("../src/assets/branching/tree.wasm", import.meta.url);
const simulate = await initialize(await readFile(source));
const meshes = process.argv[4] || new URL("../src/assets/branching/organs.json", import.meta.url);
const shapes = unpack(JSON.parse(await readFile(meshes, "utf8")));
const defaults = [1, 60, 180, 10000];
for (const [order, immediate, axes, segments] of [[0,0,1,3], [1,0,4,6], [1,1,4,9], [2,0,7,7]]) {
  const result = simulate(3, order, immediate, ...defaults);
  assert.deepEqual([result.axes, result.segments], [axes, segments]);
}
// Use the very same observations and measurement code as the live tutorial.
// Altering the held-out plant must never change the fitted values.
const sample = await readFile(new URL("../src/assets/calibration.csv", import.meta.url), "utf8");
const {check: held, ...fit} = readSheet(sample);
const {check: other, ...changed} = readSheet(sample.replace("4.0,2,2,0,6,51","5.5,2,2,0,6,27"));
assert.notEqual(held.leader_cm,other.leader_cm);
assert.deepEqual(fit,changed);
assert.equal(fit.first,2);
assert.equal(fit.angle,48);
assert.ok(Math.abs(fit.length-1.4) < 1e-10);
const exercise = (stage,order,timing) => measure(simulate(stage,order,timing,fit.length,fit.angle,180,10000));
assert.deepEqual([1,2,3].map(s=>exercise(s,1,0).laterals),[0,1,2]);
assert.deepEqual([1,2,3].map(s=>exercise(s,1,1).laterals),[1,2,3]);
const prediction = exercise(3,2,0);
assert.deepEqual(fittedTree, [3,2,0,Number(fit.length.toFixed(1)),fit.angle,180,10000]);
assert.deepEqual(measure(simulate(...fittedTree)), prediction);
assert.ok(Math.abs(prediction.leader - fit.leader) < 1e-6);
assert.ok(Math.abs(prediction.leader - held.leader_cm - .2) < 1e-6);
assert.equal(prediction.secondaries, fit.secondaries);
assert.equal(prediction.segments - held.segments,1);

const initial = simulate(0, 2, 0, ...defaults);
assert.deepEqual([initial.axes, initial.segments, initial.rows[0].rank], [1, 0, 0]);
for (const [index, bad] of [[0,13], [0,-1], [1,3], [1,1.1], [2,2], [3,0], [4,NaN], [5,360], [6,Infinity]]) {
  const args = [3, 1, 0, ...defaults];
  args[index] = bad;
  assert.throws(() => simulate(...args), RangeError);
}

// Exercise all corners of the sliders for each allowed topology and stage.
// In particular, stage 12 with two immediate orders fills the axis queue.
let largestQueue = 0;
for (let stage = 0; stage <= 12; ++stage) {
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
assert.equal(largestQueue, 91);

// E adds surfaces to an existing plant. Verify the mesh ranges separately
// from the native FPA comparison, which only describes shoot architecture.
for (const stage of [0, 1, 3, 6, 8, 12]) {
  const tree = simulate(stage, 2, 0, 1, 33, 137.5, 1000);
  const before = structuredClone(tree);
  const buds = tree.rows.filter(r => !r.rank).length;
  const flowers = tree.rows.filter(r => r.ornament === 1).length;
  const fruits = tree.rows.filter(r => r.ornament === 2).length;
  if (stage === 6) assert.ok(flowers && fruits);
  const stem = shapes.stem.faces.length;
  for (const shape of ["broadleaf", "lobed"]) {
    const {vertices, indices, wood} = surfaces(tree, shapes, {shape, length: 1.9, angle: 49});
    assert.ok(vertices.every(Number.isFinite));
    assert.ok(indices.every(i => 12*i < vertices.length));
    assert.equal(wood, tree.segments*stem + buds*shapes.bud.faces.length);
    assert.equal(indices.length - wood, tree.segments*(stem + shapes[shape].faces.length)
      + flowers*(stem + shapes.blossom.faces.length) + fruits*(stem + shapes.berry.faces.length));
  }
  assert.deepEqual(tree, before);
}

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
      assert.deepEqual([r.bottom, r.top, r.ornament, ...r.radial], [0,0,0,0,0,0]);
      assert.ok(empty.delete(axis.id), "Unexpected unextended axis");
      const tip = parent ? segments.find(s => s.axis === parent && s.rank === r.bearer).tip : [0,0,0];
      reference = {tip, base: tip};
    } else {
      const key = [axis.id, r.rank].join("/");
      reference = remaining.get(key);
      assert.ok(remaining.delete(key), "Duplicate or missing rank");
      assert.ok(Math.abs(r.bottom - reference.bottom) < 1e-6);
      assert.ok(Math.abs(r.top - reference.top) < 1e-6);
      assert.ok(Math.abs(Math.hypot(...r.radial) - 1) < 1e-6);
      assert.ok(Math.abs(r.radial.reduce((s, v, j) => s + v*(r.tip[j]-r.base[j]), 0)) < 1e-6);
      if (r.parent && r.rank === 1) {
        // The child's native radial offset independently checks the leaf azimuth.
        const node = segments.find(s => s.axis === parent && s.rank === r.bearer);
        const source = result.rows.find(s => s.id === r.parent && s.rank === r.bearer);
        const offset = reference.base.map((v, j) => v - node.tip[j]);
        const radius = Math.hypot(...offset);
        assert.ok(source.radial.every((v, j) => Math.abs(v - offset[j]/radius) < 1e-5));
      }
      const extended = segments.some(s => s.axis === axis.id && s.rank === 3);
      assert.equal(r.ornament, r.order && r.rank === 2 ? (extended ? 2 : 1) : 0);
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
  assert.equal(references.length, 126);
  assert.deepEqual(references.find(test => test.name === "fitted").input, fittedTree);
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
console.log("Passed four checkpoints, 1248 boundary cases, input validation and replay.");
