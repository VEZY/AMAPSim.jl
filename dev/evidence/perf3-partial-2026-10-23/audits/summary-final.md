# Partial frame reconstruction prototype

Audit: **passed**, 9834 checks; 78 exact pairs; 52 warm pairs; cumulative children 732.971/900 s.

The candidate reuses pure prefix/postfix frame calculations while invoking every hook and prototype constructor. Both paths materialize meshes without a mesh cache. Geometry and materialization timings are separate; total includes both. These are descriptive same-process results.

Positive paired change means the cached path costs more. Paired percentages compare each matched observation before taking the median; ratios of pooled medians can differ because horizons mix plant sizes. The less/equal/more columns count cached values relative to the full path.

| Profile / phase | Measure | Full median | Cached median | Median full/cached ratio | Median paired change | Less / equal / more |
| --- | --- | ---: | ---: | ---: | ---: | ---: |
| rauh / geometry | ms | 9.918 | 18.369 | 0.569x | +75.852% | 0 / 0 / 24 |
| rauh / geometry | bytes | 10,318,624.0 | 11,787,800.0 | 0.822x | +21.658% | 0 / 0 / 24 |
| rauh / geometry | allocations | 150,039.0 | 194,677.5 | 0.704x | +41.962% | 0 / 0 / 24 |
| rauh / materialization | ms | 0.421 | 0.424 | 1.055x | -5.205% | 17 / 0 / 7 |
| rauh / materialization | bytes | 2,435,008.0 | 2,435,008.0 | 1.000x | +0.000% | 0 / 24 / 0 |
| rauh / materialization | allocations | 15,529.0 | 15,529.0 | 1.000x | +0.000% | 0 / 24 / 0 |
| rauh / geometry_and_materialization | ms | 10.360 | 18.808 | 0.613x | +63.416% | 0 / 0 / 24 |
| rauh / geometry_and_materialization | bytes | 12,753,632.0 | 14,222,808.0 | 0.850x | +17.612% | 0 / 0 / 24 |
| rauh / geometry_and_materialization | allocations | 165,568.0 | 210,206.5 | 0.724x | +38.080% | 0 / 0 / 24 |
| merisier / geometry | ms | 2.545 | 3.848 | 0.644x | +55.330% | 0 / 0 / 24 |
| merisier / geometry | bytes | 2,005,552.0 | 2,148,240.0 | 0.913x | +9.498% | 0 / 0 / 24 |
| merisier / geometry | allocations | 28,418.0 | 31,695.5 | 0.853x | +17.282% | 0 / 0 / 24 |
| merisier / materialization | ms | 0.110 | 0.115 | 0.962x | +3.989% | 5 / 0 / 19 |
| merisier / materialization | bytes | 474,976.0 | 474,976.0 | 1.000x | +0.000% | 0 / 24 / 0 |
| merisier / materialization | allocations | 3,107.0 | 3,107.0 | 1.000x | +0.000% | 0 / 24 / 0 |
| merisier / geometry_and_materialization | ms | 2.657 | 3.963 | 0.652x | +53.450% | 0 / 0 / 24 |
| merisier / geometry_and_materialization | bytes | 2,480,528.0 | 2,623,216.0 | 0.928x | +7.726% | 0 / 0 / 24 |
| merisier / geometry_and_materialization | allocations | 31,525.0 | 34,802.5 | 0.865x | +15.660% | 0 / 0 / 24 |

Frame cache counters below list warm cycles 1 and 2 separately; hits represent calculations skipped, while every hook/prototype constructor still runs. Entries are measured after each reconstruction.

| Profile / horizon | Prefix hits / misses, c1; c2 | Postfix hits / misses, c1; c2 | Fallbacks, c1; c2 | Entries, c1; c2 |
| --- | ---: | ---: | ---: | ---: |
| rauh / 0.25 | 0 / 7; 0 / 7 | 0 / 7; 0 / 7 | 1; 1 | 7; 7 |
| rauh / 0.5 | 0 / 19; 0 / 19 | 0 / 19; 0 / 19 | 1; 1 | 19; 19 |
| rauh / 0.75 | 0 / 29; 0 / 29 | 0 / 29; 0 / 29 | 1; 1 | 29; 29 |
| rauh / 1 | 29 / 0; 29 / 0 | 29 / 0; 29 / 0 | 1; 1 | 29; 29 |
| rauh / 1.25 | 0 / 123; 0 / 123 | 0 / 123; 0 / 123 | 1; 1 | 123; 123 |
| rauh / 1.5 | 36 / 147; 36 / 147 | 36 / 147; 36 / 147 | 1; 1 | 183; 183 |
| rauh / 1.75 | 72 / 123; 72 / 123 | 72 / 123; 72 / 123 | 1; 1 | 195; 195 |
| rauh / 2 | 195 / 0; 195 / 0 | 195 / 0; 195 / 0 | 1; 1 | 195; 195 |
| rauh / 2.25 | 0 / 628; 0 / 628 | 0 / 628; 0 / 628 | 1; 1 | 628; 628 |
| rauh / 2.5 | 0 / 754; 0 / 754 | 0 / 754; 0 / 754 | 1; 1 | 754; 754 |
| rauh / 2.75 | 317 / 455; 317 / 455 | 317 / 455; 317 / 455 | 1; 1 | 772; 772 |
| rauh / 3 | 772 / 0; 772 / 0 | 772 / 0; 772 / 0 | 1; 1 | 772; 772 |
| merisier / 0.25 | 0 / 22; 0 / 22 | 0 / 22; 0 / 22 | 1; 1 | 22; 22 |
| merisier / 0.5 | 22 / 0; 22 / 0 | 22 / 0; 22 / 0 | 1; 1 | 22; 22 |
| merisier / 0.75 | 22 / 0; 22 / 0 | 22 / 0; 22 / 0 | 1; 1 | 22; 22 |
| merisier / 1 | 22 / 0; 22 / 0 | 22 / 0; 22 / 0 | 1; 1 | 22; 22 |
| merisier / 1.25 | 0 / 37; 0 / 37 | 0 / 37; 0 / 37 | 1; 1 | 37; 37 |
| merisier / 1.5 | 37 / 0; 37 / 0 | 37 / 0; 37 / 0 | 1; 1 | 37; 37 |
| merisier / 1.75 | 37 / 0; 37 / 0 | 37 / 0; 37 / 0 | 1; 1 | 37; 37 |
| merisier / 2 | 37 / 0; 37 / 0 | 37 / 0; 37 / 0 | 1; 1 | 37; 37 |
| merisier / 2.25 | 0 / 161; 0 / 161 | 0 / 161; 0 / 161 | 1; 1 | 161; 161 |
| merisier / 2.5 | 161 / 0; 161 / 0 | 161 / 0; 161 / 0 | 1; 1 | 161; 161 |
| merisier / 2.75 | 161 / 0; 161 / 0 | 161 / 0; 161 / 0 | 1; 1 | 161; 161 |
| merisier / 3 | 161 / 0; 161 / 0 | 161 / 0; 161 / 0 | 1; 1 | 161; 161 |

Warm observations: 24 positive-horizon pairs per profile. Source attributes, geometry objects/tables, per-owner world meshes, actual merged vertices/faces/ordered owners and full geometry RNG bytes match exactly. Frozen preparation records preserve architecture RNG provenance; no architecture simulation runs in this comparison child.

This does not establish skipped AMAP view construction, skipped callback execution, rendering/FPS, long-duration memory stability or general geometry support.

Accepted historical reference SHA256: cfd54a2177ca1b65e2662f56e9f3ad40d3c3181e3e172515d3162f6983ab7fd7. Compared 78 new pairs / 156 paths with its 26 states: 1326 exact scientific-value comparisons, including full geometry RNG bytes and architecture RNG provenance.
