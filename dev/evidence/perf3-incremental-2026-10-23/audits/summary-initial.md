# Incremental materialization prototype

Audit: **passed**, 9354 checks; 78 exact pairs; 52 warm pairs; cumulative children 349.995/900 s.

Both paths reconstruct full AMAPSim geometry. Only unchanged supported organ world meshes are reused. Geometry and materialization timings are separate; total includes both. These are descriptive same-process results.

| Profile / phase | Full median ms | Cached median ms | Median paired ratio | Full bytes | Cached bytes |
| --- | ---: | ---: | ---: | ---: | ---: |
| rauh / geometry | 10.395 | 10.191 | 1.000x | 10,216,792 | 10,208,584 |
| rauh / materialization | 0.419 | 0.746 | 0.549x | 2,435,008 | 1,961,176 |
| rauh / geometry_and_materialization | 10.816 | 11.014 | 0.961x | 12,651,800 | 12,088,528 |
| merisier / geometry | 2.449 | 2.616 | 0.995x | 1,993,392 | 1,993,392 |
| merisier / materialization | 0.104 | 0.171 | 0.597x | 474,976 | 307,792 |
| merisier / geometry_and_materialization | 2.551 | 2.803 | 0.966x | 2,468,368 | 2,273,600 |

Warm observations: 24 positive-horizon pairs per profile. Source attributes, geometry objects/tables, per-owner world meshes, actual merged vertices/faces/ordered owners and full geometry RNG bytes match exactly. Frozen preparation records preserve architecture RNG provenance; no architecture simulation runs in this comparison child.

This does not establish skipped reconstruction, rendering/FPS, long-duration memory stability or general geometry support.

Accepted historical reference SHA256: cfd54a2177ca1b65e2662f56e9f3ad40d3c3181e3e172515d3162f6983ab7fd7. Compared 78 new pairs / 156 paths with its 26 states: 1326 exact scientific-value comparisons, including full geometry RNG bytes and architecture RNG provenance.
