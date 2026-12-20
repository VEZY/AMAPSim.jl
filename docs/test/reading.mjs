// Run with Node 24. Exercise the same markers, cohorts and counts as the browser.
import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";
import { apexDiagram, wornTwig } from "../src/assets/branching/apex.mjs";
import { initialize, followBud } from "../src/assets/branching/model.mjs";
import { skeletons } from "../src/assets/branching/coffee-skeletons.mjs";
import { coffeeDiagram, counts, distribution, fieldCounts, timingDiagram,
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
for (const [step, left, right] of [[1,0,0],[2,1,0],[3,2,1]]) {
  const early = followBud(simulate,step,1), late = followBud(simulate,step,0);
  for (const [tree,length,birth] of [[early,left,1],[late,right,2]]) {
    const side = tree.rows.filter(r=>r.order===1);
    assert.ok(side.every(r=>r.bearer===1 && r.birth===birth));
    assert.equal(side.filter(r=>r.rank>0).length,length);
    assert.equal(tree.axes,1+Number(step>=birth));
    assert.equal(tree.segments,step+length);
    assert.deepEqual(side.map(r=>r.rank),step<birth?[]:length===0?[0]:length===1?[1]:[1,2]);
  }
  const plate=timingDiagram(early,late);
  checkPlate(plate);
  assert.ok(plate.includes(`Immediate ${left}, delayed ${right}`));
  assert.match(plate,/Syllepsis/);
  assert.match(plate,/Prolepsis/);
}
assert.throws(()=>followBud(simulate,4,0),RangeError);
assert.throws(()=>simulate(3,2,0,1,60,180,10000,2),RangeError);
assert.throws(()=>simulate(3,1,1,1,60,180,10000,0),RangeError);

assert.equal(population.length,20);
assert.deepEqual(population.map(p=>+p.seed), Array.from({length:20},(_,i)=>2026+i));
for (const seed of Object.keys(skeletons)) {
  const rows=skeletons[seed];
  assert.deepEqual(rows[0].slice(4),Array.from({length:24},(_,i)=>(i+1)*1250));
  // Count what the reader actually sees, including an initiated shoot
  // with no internode yet. Each emitted woody metamer draws one line.
  for (const tick of rows[0].slice(4)) {
    const tree = readTree(seed,tick);
    const segments = tree.reduce((sum,a)=>sum+a.count,0);
    const waiting = tree.filter(a=>a.order===1 && a.born && !a.count);
    for (const top of [false,true]) {
      const plate = coffeeDiagram(tree,2,null,top);
      assert.equal((plate.match(/<path /g) || []).length,segments);
      assert.equal((plate.match(/class="primary-bud"/g) || []).length,waiting.length);
    }
  }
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
const atEight = rank=>readTree(2026,rank*1250).find(a=>a.parent===1 && a.rank===8);
assert.equal(atEight(8).born,true);
assert.equal(atEight(8).count,0);
assert.equal(atEight(9).count,1);
assert.deepEqual([at(8),at(18),at(22),at(24)],[[17],[6,6],[],[0,0]]);
// The two buds at rank 24 must straddle the trunk in top view and
// remain visible beyond the selected node in the rank exercise.
for (const top of [true,false]) {
  const plate=coffeeDiagram(readTree(2026),1,top ? null : 24,top);
  const buds=[...plate.matchAll(/class="primary-bud" cx="([\d.]+)" cy="([\d.]+)"/g)];
  assert.equal(buds.length,2);
  const dx=buds.map(m=>Number(m[1])-(top?240:212));
  const dy=buds.map(m=>Number(m[2])-145);
  assert.ok(dx[0]*dx[1]<0);
  if(top) assert.ok(dy[0]*dy[1]<0);
  else assert.ok(dx.every(x=>Math.abs(x)>11));
}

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
console.log("Passed shoot histories, six node-by-node projections, 20 coffee trees, 24 ranks and local S3 comparisons.");
