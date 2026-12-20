import { createHash } from "node:crypto";
import assert from "node:assert/strict";
import { readFileSync, openSync, readSync, closeSync } from "node:fs";
import { join } from "node:path";
import { fileURLToPath } from "node:url";
import { unpack, buffers } from "../src/assets/branching/geometry.mjs";
import { initialize, describe, surfaces, stride } from "../src/assets/historical/model.mjs";

const folder = process.argv[2] || fileURLToPath(new URL("../src/assets/historical/", import.meta.url));
const bytes = readFileSync(join(folder, "growth.wasm"));

function checkRauh(simulate, profile) {
  const tree = (...args) => describe(simulate(...args), profile);
  const defaults = simulate(4,1);
  for (const [seed, chance, branches, leaves, flowers] of [
    [1,100,162,318,159], [2,100,162,318,157], [1,60,58,135,57], [2,60,67,165,54], [1,0,0,12,0]
  ]) {
    const plant = tree(4,seed,chance,45);
    assert.deepEqual([plant.branches,plant.leaves,plant.flowers], [branches,leaves,flowers]);
  }
  const original = tree(4,1,60,45), tilted = tree(4,1,60,90);
  assert.deepEqual(original.rows.filter(r => !r.leaf), tilted.rows.filter(r => !r.leaf));
  const tips = plant => plant.rows.filter(r => r.leaf).map(r => r.tip);
  assert.notDeepEqual(tips(original), tips(tilted));
  assert.deepEqual(simulate(4,1), defaults);
  for (const args of [[-1,45],[101,45],[NaN,45],[60,0],[60,121],[60,Infinity]])
    assert.throws(() => simulate(4,1,...args), RangeError);

  // Under the original laws every non-floral row is seed-independent.
  // Keep the potential flower's ID, parent and bearer even when it fails.
  for (let stage=1; stage<=profile.stages; ++stage) {
    const baseline = simulate(stage,1);
    for (let seed=2; seed<=100; ++seed) {
      const sample = simulate(stage,seed);
      assert.equal(sample.length,baseline.length);
      for (let i=4; i<sample.length; i+=stride) {
        const n = baseline[i+4] === profile.flower.age ? 5 : stride;
        for (let j=i; j<i+n; ++j) {
          if (sample[j] !== baseline[j]) assert.fail(`Rauh seed ${seed} changed stage ${stage} row ${i}`);
        }
      }
    }
  }
}

for (const name of process.argv[3] ? [process.argv[3]] : ["merisier", "rauh"]) {
  const profile = JSON.parse(readFileSync(join(folder, name+".json")));
  assert.equal(profile.name, name);
  const simulate = await initialize(bytes, profile);
  const last = profile.stages;
  const rauh = name === "rauh";
  assert.equal(last, rauh ? 8 : 7);
  for (const args of [[0,1],[last+1,1],[2,0],[1,101],[2.5,1],[2,NaN],[1,.5]])
    assert.throws(() => simulate(...args), RangeError);
  const reference = simulate(2, 1);
  assert.deepEqual(Array.from(reference.slice(1,4)), rauh ? [150,195,414] : [33,71,157]);
  if (rauh) {
    checkRauh(simulate,profile);
    assert.equal(describe(reference,profile).flowers,5);
    assert.equal(describe(simulate(2,2),profile).flowers,4);
  } else assert.equal(describe(reference,profile).leaves,25);
  const opening = simulate(rauh ? 4 : 6,1);
  assert.deepEqual(Array.from(opening.slice(1,4)), rauh ? [1483,2129,4802] : [637,2334,5048]);
  const before = describe(opening,profile);
  assert.deepEqual([before.leaves,before.flowers],rauh ? [318,159] : [534,0]);
  const mature = simulate(last,1);
  assert.deepEqual(Array.from(mature.slice(0,4)), rauh ? [22006,10186,16387,62583] : [3904,989,3847,8242]);
  assert.notDeepEqual(simulate(last,2), mature);
  assert.deepEqual(simulate(2,1), reference);
  const templates = JSON.parse(readFileSync(new URL("../src/assets/branching/organs.json",import.meta.url)));
  const drawings = rauh ? ["feulit2","fleu101"] : ["feumeri2"];
  for (const mesh of drawings) {
    templates[mesh] = JSON.parse(readFileSync(join(folder,mesh+".json")));
    assert.equal(templates[mesh].name,mesh);
  }
  const shapes = unpack(templates, ["stem", ...drawings]);
  const tree = describe(mature,profile);
  assert.deepEqual([tree.leaves,tree.flowers],rauh ? [1662,1806] : [830,0]);
  const mesh = surfaces(tree, shapes, buffers);
  assert.equal(mesh.wood, (tree.segments-tree.leaves-tree.flowers)*shapes.stem.faces.length);
  assert.equal(mesh.indices.length-mesh.wood, tree.leaves*shapes[drawings[0]].faces.length +
    (rauh ? tree.flowers*shapes.fleu101.faces.length : 0));
  assert.ok(mesh.vertices.every(Number.isFinite));
  assert.ok(mesh.indices.every(i => i*12 < mesh.vertices.length));
  assert.deepEqual(mature, simulate(last,1));
  assert.throws(() => unpack({stem: {points:[0,0,0],faces:[0,0,1]}},["stem"]));
  await assert.rejects(() => initialize(bytes, {...profile,table:[NaN]}), /profile/);
  console.log(name, "checkpoints, seed changes, replay and PlantGeom surfaces passed.");

  if (!process.argv[4]) continue;
  // Match by physical path, never by enumeration order or a fitted transform.
  const {fixture, atol, rtol, seeds, trials} = JSON.parse(readFileSync(process.argv[4]+".cases.json"));
  const paths = new Map([[0, []]]), byPath = new Map();
  assert.equal(fixture.stage,2);
  assert.equal(fixture.axes,reference[1]);
  assert.equal(fixture.organs,reference[2]);
  for (let i=4; i<reference.length; i+=stride) {
    const id=reference[i], parent=reference[i+1], rank=reference[i+6];
    const age = reference[i+4];
    const lp = age === profile.leaf.age ? (rauh ? 2 : 1) : age === profile.flower?.age ? 1 : 0;
    const path = [...paths.get(parent), [lp, reference[i+2]-1, 0]];
    paths.set(id, path);
    if (rank) byPath.set(JSON.stringify([path,rank-1]),i);
  }
  assert.equal(byPath.size,fixture.geometry.length);
  // Match the little-endian axis digest in test/native_original_checks.jl.
  // This includes leaf axes and delayed buds with zero tests.
  const axes = new Map();
  for (let i=4; i<reference.length; i+=stride) {
    const id = reference[i];
    axes.set(id, {path: paths.get(id), age: reference[i+4]+1, birth: reference[i+5],
                  rank: reference[i+6], units: reference[i+8]});
  }
  function compare(a,b) {
    const x = a.path.flat(), y = b.path.flat();
    for (let j=0; j<Math.min(x.length,y.length); ++j)
      if (x[j] !== y[j]) return x[j]-y[j];
    return x.length-y.length;
  }
  const hash = createHash("sha256");
  const word = Buffer.alloc(8);
  for (const {path,age,birth,rank,units} of [...axes.values()].sort(compare)) {
    const lp = path.at(-1)[0];
    const nature = age-1 === profile.leaf.age ? 2 : 0;
    for (const v of [path.length,...path.flat(),nature,lp,0,1,units,rank,rank || units]) {
      word.writeBigInt64LE(BigInt(v));
      hash.update(word);
    }
    for (const v of [age,birth]) {
      word.writeDoubleLE(v);
      hash.update(word);
    }
  }
  assert.equal(hash.digest("hex"),fixture.axis_sha256);
  let worst=0;
  for (const o of fixture.geometry) {
    const key=JSON.stringify([o.axis_path,o.index]);
    const i=byPath.get(key);
    assert.ok(i, "Missing C++ organ "+key);
    byPath.delete(key);
    const values=[...o.base,...o.tip,o.diameter_bottom,o.diameter_top,
                  ...o.frame_main,...o.frame_secondary,...o.frame_normal,o.length];
    values.forEach((v,j) => {
      const error = Math.abs(reference[i+9+j]-v);
      worst = Math.max(worst,error);
      assert(error <= atol+rtol*Math.abs(v), "C++ mismatch "+key+" column "+j+" error "+error);
    });
  }
  assert.equal(byPath.size,0);
  console.log("C++ "+name+", stage 2, seed 1:",fixture.geometry.length,"organs, max error",worst);

  const file = openSync(process.argv[4], "r");
  function take(count) {
    const b = Buffer.alloc(count*8);
    let offset = 0;
    while (offset < b.length) {
      const n = readSync(file, b, offset, b.length-offset);
      assert(n, "Incomplete native reference");
      offset += n;
    }
    return new DataView(b.buffer, b.byteOffset, b.byteLength);
  }
  let total=0, segments=0, maxPosition=0, maxFrame=0;
  const scenarios = [...seeds.map(seed => [seed]), ...trials];
  for (const [seed,...settings] of scenarios) for (let stage=1; stage<=last; ++stage) {
    const header = take(6);
    const data = simulate(stage, seed, ...settings);
    assert.equal(header.getFloat64(0,true),stage);
    assert.equal(header.getFloat64(8,true),seed);
    for (let k=0; k<4; ++k)
      assert.equal(data[k], header.getFloat64(16+8*k,true), "header "+k+" at "+stage+"/"+seed);
    const expected = take(data.length-4);
    for (let i=4; i<data.length; ++i) {
      const col = (i-4)%stride;
      if (col >= 9 && data[i-col+6] === 0) continue;
      const wanted = expected.getFloat64(8*(i-4), true);
      const err = Math.abs(data[i]-wanted);
      const position = col >= 9 && col < 15;
      const frame = col >= 17 && col < 26;
      if (position) maxPosition = Math.max(maxPosition,err);
      if (frame) maxFrame = Math.max(maxFrame,err);
      const tolerance = position ? 1e-3 : frame ? 1e-4 : col === 5 ? 1e-12 : 0;
      if (err > tolerance)
        assert.fail(JSON.stringify({stage,seed,settings,axis:data[i-col],rank:data[i-col+6],col,
                                    actual:data[i],wanted,err}));
    }
    ++total;
    segments += data[2];
  }
  assert.equal(readSync(file, Buffer.alloc(1)),0);
  closeSync(file);
  console.log({total,segments,maxPosition,maxFrame});
}
