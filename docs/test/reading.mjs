// Run with Node 24. Exercise the same markers, cohorts and counts as the browser.
import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";
import { apexDiagram, wornTwig } from "../src/assets/branching/apex.mjs";
import { initialize } from "../src/assets/branching/model.mjs";
import { skeletons } from "../src/assets/branching/coffee-skeletons.mjs";
import { coffeeDiagram, counts, distribution, fieldCounts, flushDiagram,
         population, readTree, stats } from "../src/assets/branching/reading.mjs";

function checkPlate(svg) {
  assert.match(svg, /role="img"/);
  assert.match(svg, /aria-label=".+"/);
  assert.doesNotMatch(svg, /undefined|NaN|Infinity/);
}
for (const mode of ["mono","relay"]) {
  for (let frame=0;frame<4;frame++) checkPlate(apexDiagram(mode,frame));
}
checkPlate(wornTwig());
assert.match(wornTwig(),/Faint scar/);
assert.match(apexDiagram("mono",3),/Scale scars/);
assert.match(apexDiagram("relay",3),/Second stub/);

const wasm = await readFile(new URL("../src/assets/branching/tree.wasm",import.meta.url));
const simulate = await initialize(wasm);
for (let flush=1;flush<=3;flush++) {
  for (const immediate of [0,1]) {
    const tree = simulate(flush,1,immediate,1,60,180,10000);
    const plate = flushDiagram(tree,flush);
    checkPlate(plate);
    assert.ok(plate.includes(`${flush+immediate-1} visible lateral`));
    assert.equal(plate.includes("Waiting bud"),!immediate);
  }
}

assert.equal(population.length,20);
assert.deepEqual(population.map(p=>+p.seed), Array.from({length:20},(_,i)=>2026+i));
for (const seed of Object.keys(skeletons)) {
  const rows=skeletons[seed];
  assert.deepEqual(rows[0].slice(4),Array.from({length:24},(_,i)=>(i+1)*1250));
  rows.forEach(([parent,rank,phase,birth,...ticks],i)=>{
    assert.ok(Number.isInteger(phase));
    assert.ok([birth,...ticks].every((v,k,a)=>v<=30000 && (!k || v>=a[k-1])));
    if (!i) return;
    assert.ok(parent>=1 && parent<=i && rank>0);
    const event=rows[parent-1][3+rank];
    assert.ok(event<=birth);
    if (parent===1) assert.equal(birth,event);
  });
}
assert.deepEqual([0,1,2].map(k=>stats(population.map(p=>p.values[k])).mean),[24,28.3,12.7]);
assert.deepEqual(counts(readTree(2026)),[24,29,11]);
for (let rank=1;rank<=24;rank++) {
  const tree=readTree(2026,rank*1250);
  assert.equal(counts(tree)[0],rank);
  for (const order of [0,1,2]) checkPlate(coffeeDiagram(tree,order));
  checkPlate(coffeeDiagram(tree,2,null,true));
  checkPlate(coffeeDiagram(readTree(2026),1,rank));
}
const at = r=>readTree(2026).filter(a=>a.parent===1 && a.rank===r).map(a=>a.count);
assert.deepEqual([at(8),at(18),at(22),at(24)],[[17],[6,6],[],[0,0]]);

// Only synthetic rows in the repository. Never bundle the local field file.
const csv = ["\uFEFFid;axes_secondaires;groupe;axes_primaires;metameres_tronc",
  "held;100;P3_Ru_n;100;100",...Array.from({length:10},(_,i)=>`tree${i};${i};P3_Ru_i;12;20`)].join("\r\n");
const field=fieldCounts(csv);
assert.deepEqual(field[3],[20,12,3]);
assert.equal(stats(field.map(r=>r[2])).mean,4.5);
for (const bad of [csv.replace("tree1","tree0"),csv.replace("tree0;0","tree0;"),
                   csv.replace("tree0;0","tree0;-1"),csv.replace("P3_Ru_i","P2_Ru_i"),
                   csv.replace("groupe","group")]) assert.throws(()=>fieldCounts(bad));
for (const k of [0,1,2]) {
  for (const table of [null,field]) checkPlate(distribution(k,2026,table,[22.8,27.8,16.7][k]));
}
console.log("Passed shoot histories, live flushes, 20 coffee trees, 24 ranks and local S3 comparisons.");
