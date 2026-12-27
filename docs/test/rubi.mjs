import assert from "node:assert/strict";
import {readFileSync} from "node:fs";
import {blade, diameter, leafPath} from "../src/assets/rubi/explore.mjs";
import data from "../src/assets/rubi/s3.mjs";

assert.equal(blade(10).toFixed(2), "35.29");
// Changes in mm² and mm at PA3, PA2 and PA1 for a blade growing from 10 to 30 cm².
for (const [law, sections, diameters] of [
  ["linear", [0.480008, 0.480008, 0.480008], [0.070906, 0.039209, 0.012857]],
  ["gallery", [0.711507, 0.564016, 0.365425], [0.086976, 0.040677, 0.010129]],
  ["floor", [0.711507, 0.224895, 0.365425], [0.086976, 0.022184, 0.010129]]
]) {
  assert.ok(leafPath(law, 10).every(r => r.diameter === 0 && r.section === 0));
  const changes = leafPath(law, 30);
  assert.deepEqual(changes.map(r => +r.section.toFixed(6)), sections);
  assert.deepEqual(changes.map(r => +r.diameter.toFixed(6)), diameters);
}
const expected = {
  gallery: [4.5, 5.20], term: [0, 2.62], proportional: [1.45, 2.48],
  section: [1.45, 3.53], floor: [1.45, 3.58], bend: [1.45, 3.69]
};
for (const law of Object.keys(data.scores)) {
  const [base, at100] = expected[law];
  assert.equal(diameter(law, 0), base);
  assert.equal(diameter(law, 100).toFixed(2), at100.toFixed(2));
  for (let s = 1; s <= 2500; s++) {
    assert.ok(diameter(law, s) >= diameter(law, s-1));
  }
}
assert.equal(diameter("floor", 1), data.floor);
assert.ok(diameter("section", 1) > data.floor);
assert.equal(diameter("floor", 1000).toFixed(2), "6.05");
assert.equal(data.taper[0].opf.toFixed(2), "22.46");
assert.equal(data.taper.at(-1).opf, 5);
assert.equal(data.apex[0].mean, 1.77);

const {cohorts, parameters, scores, added, wins} = data.history;
assert.equal(cohorts.length, 25);
for (const [i, row] of cohorts.entries()) {
  assert.equal(row.time, i / 8);
  assert.ok(row.emitted >= row.standing && row.standing >= 0);
  if (i) assert.ok(row.emitted >= cohorts[i - 1].emitted);
}
assert.ok(parameters.duration <= parameters.onset && parameters.q < 1);
assert.equal(cohorts.at(-1).emitted.toFixed(1), "615.9");
assert.equal(cohorts.at(-1).standing, 538.5);
assert.equal(added.toFixed(3), "0.306");
assert.equal((data.history.standing + added).toFixed(3), "1.868");
const {by_rank, better, brier, uniform, rank_brier, retention_wins, rank_wins} = data.history;
assert.equal(by_rank.length, 17);
for (const [i, row] of by_rank.entries()) {
  assert.equal(row.apex, i + 1);
  assert.ok(row.observed >= 0 && row.observed <= 1);
  assert.ok(row.predicted >= 0 && row.predicted <= 1);
  if (i) assert.ok(row.axes <= by_rank[i - 1].axes);
}
assert.equal(by_rank[0].axes, data.retained + data.excluded);
assert.equal(by_rank[11].axes, 84);
assert.equal(by_rank.at(-1).axes, 7);
assert.equal(better, 82);
assert.equal(retention_wins, 10);
assert.equal(rank_wins, 4);
assert.equal(brier.toFixed(4), "0.0654");
assert.equal(rank_brier.toFixed(4), "0.0659");
assert.equal(uniform.toFixed(4), "0.1107");
assert.equal(wins, 6);
assert.equal(scores.standing.power.rmse.toFixed(3), "0.552");
assert.equal(scores.historical.power.rmse.toFixed(3), "0.555");
assert.equal(scores.simulated.power.rmse.toFixed(3), "0.672");

// The standalone Julia fit uses exactly the group inputs from the published plot.
const calibration = new URL("../../examples/coffee/calibration/", import.meta.url);
const table = readFileSync(new URL("branch_means.csv", calibration), "utf8");
const groups = table.trim().split(/\r?\n/).slice(1).map(row => row.split(",").map(Number));
assert.deepEqual(groups, data.branches.map(({x, mean, n}) => [x, mean, n]));
