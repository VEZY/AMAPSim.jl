# Incremental materialization prototype

Audit: **passed**, 9364 checks; 78 exact pairs; 52 warm pairs; cumulative children 688.872/900 s.

Both paths reconstruct full AMAPSim geometry. Only unchanged supported organ world meshes are reused. Geometry and materialization timings are separate; total includes both. These are descriptive same-process results.

Positive paired change means the cached path costs more. Paired percentages compare each matched observation before taking the median; ratios of pooled medians can differ because horizons mix plant sizes. The less/equal/more columns count cached values relative to the full path.

| Profile / phase | Measure | Full median | Cached median | Median full/cached ratio | Median paired change | Less / equal / more |
| --- | --- | ---: | ---: | ---: | ---: | ---: |
| rauh / geometry | ms | 10.432 | 10.846 | 0.986x | +1.404% | 8 / 0 / 16 |
| rauh / geometry | bytes | 10,249,072.0 | 10,208,040.0 | 1.000x | +0.000% | 10 / 8 / 6 |
| rauh / geometry | allocations | 149,277.5 | 149,273.0 | 1.000x | +0.000% | 9 / 8 / 7 |
| rauh / materialization | ms | 0.446 | 0.777 | 0.587x | +70.302% | 0 / 0 / 24 |
| rauh / materialization | bytes | 2,435,008.0 | 1,917,112.0 | 1.020x | -1.950% | 14 / 0 / 10 |
| rauh / materialization | allocations | 15,529.0 | 12,677.0 | 0.980x | +2.040% | 10 / 0 / 14 |
| rauh / geometry_and_materialization | ms | 10.919 | 12.158 | 0.960x | +4.121% | 5 / 0 / 19 |
| rauh / geometry_and_materialization | bytes | 12,684,080.0 | 12,126,600.0 | 1.004x | -0.432% | 13 / 0 / 11 |
| rauh / geometry_and_materialization | allocations | 164,806.5 | 160,089.0 | 0.998x | +0.183% | 10 / 0 / 14 |
| merisier / geometry | ms | 2.893 | 2.828 | 0.986x | +1.454% | 10 / 0 / 14 |
| merisier / geometry | bytes | 1,993,392.0 | 1,993,392.0 | 1.000x | +0.000% | 6 / 18 / 0 |
| merisier / geometry | allocations | 28,266.0 | 28,266.0 | 1.000x | +0.000% | 6 / 18 / 0 |
| merisier / materialization | ms | 0.119 | 0.203 | 0.601x | +66.456% | 0 / 0 / 24 |
| merisier / materialization | bytes | 474,976.0 | 299,768.0 | 1.728x | -42.113% | 18 / 0 / 6 |
| merisier / materialization | allocations | 3,107.0 | 1,800.5 | 2.394x | -58.209% | 18 / 0 / 6 |
| merisier / geometry_and_materialization | ms | 3.015 | 3.088 | 0.953x | +4.969% | 8 / 0 / 16 |
| merisier / geometry_and_materialization | bytes | 2,468,368.0 | 2,263,536.0 | 1.086x | -7.903% | 18 / 0 / 6 |
| merisier / geometry_and_materialization | allocations | 31,373.0 | 29,540.0 | 1.058x | -5.508% | 18 / 0 / 6 |

Warm observations: 24 positive-horizon pairs per profile. Source attributes, geometry objects/tables, per-owner world meshes, actual merged vertices/faces/ordered owners and full geometry RNG bytes match exactly. Frozen preparation records preserve architecture RNG provenance; no architecture simulation runs in this comparison child.

This does not establish skipped reconstruction, rendering/FPS, long-duration memory stability or general geometry support.

Accepted historical reference SHA256: cfd54a2177ca1b65e2662f56e9f3ad40d3c3181e3e172515d3162f6983ab7fd7. Compared 78 new pairs / 156 paths with its 26 states: 1326 exact scientific-value comparisons, including full geometry RNG bytes and architecture RNG provenance.
