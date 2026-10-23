# Partial frame reconstruction prototype

Audit: **passed**, 9826 checks; 78 exact pairs; 52 warm pairs; cumulative children 357.754/900 s.

The candidate reuses pure prefix/postfix frame calculations while invoking every hook and prototype constructor. Both paths materialize meshes without a mesh cache. Geometry and materialization timings are separate; total includes both. These are descriptive same-process results.

Positive paired change means the cached path costs more. Paired percentages compare each matched observation before taking the median; ratios of pooled medians can differ because horizons mix plant sizes. The less/equal/more columns count cached values relative to the full path.

| Profile / phase | Measure | Full median | Cached median | Median full/cached ratio | Median paired change | Less / equal / more |
| --- | --- | ---: | ---: | ---: | ---: | ---: |
| rauh / geometry | ms | 10.171 | 20.114 | 0.506x | +97.444% | 1 / 0 / 23 |
| rauh / geometry | bytes | 10,268,832.0 | 12,463,016.0 | 0.783x | +27.674% | 0 / 0 / 24 |
| rauh / geometry | allocations | 150,032.5 | 214,736.5 | 0.653x | +53.072% | 0 / 0 / 24 |
| rauh / materialization | ms | 0.406 | 0.419 | 0.985x | +1.556% | 8 / 0 / 16 |
| rauh / materialization | bytes | 2,435,008.0 | 2,435,008.0 | 1.000x | +0.000% | 0 / 24 / 0 |
| rauh / materialization | allocations | 15,529.0 | 15,529.0 | 1.000x | +0.000% | 0 / 24 / 0 |
| rauh / geometry_and_materialization | ms | 10.589 | 20.534 | 0.516x | +93.673% | 1 / 0 / 23 |
| rauh / geometry_and_materialization | bytes | 12,703,840.0 | 14,898,024.0 | 0.816x | +22.499% | 0 / 0 / 24 |
| rauh / geometry_and_materialization | allocations | 165,561.5 | 230,265.5 | 0.675x | +48.057% | 0 / 0 / 24 |
| merisier / geometry | ms | 2.558 | 4.232 | 0.607x | +64.707% | 0 / 0 / 24 |
| merisier / geometry | bytes | 2,005,552.0 | 2,263,888.0 | 0.878x | +13.844% | 0 / 0 / 24 |
| merisier / geometry | allocations | 28,418.0 | 35,059.0 | 0.782x | +27.949% | 0 / 0 / 24 |
| merisier / materialization | ms | 0.111 | 0.110 | 1.010x | -1.007% | 13 / 0 / 11 |
| merisier / materialization | bytes | 474,976.0 | 474,976.0 | 1.000x | +0.000% | 0 / 24 / 0 |
| merisier / materialization | allocations | 3,107.0 | 3,107.0 | 1.000x | +0.000% | 0 / 24 / 0 |
| merisier / geometry_and_materialization | ms | 2.671 | 4.344 | 0.616x | +62.221% | 0 / 0 / 24 |
| merisier / geometry_and_materialization | bytes | 2,480,528.0 | 2,738,864.0 | 0.898x | +11.308% | 0 / 0 / 24 |
| merisier / geometry_and_materialization | allocations | 31,525.0 | 38,166.0 | 0.798x | +25.326% | 0 / 0 / 24 |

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
