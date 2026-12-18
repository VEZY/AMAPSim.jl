# Default AMAPSim: combined ordinary-source controls

Original AMAPSim `86a3215` + PSE `48492cb` versus shared-core AMAPSim `a05ee61` + PSE `16a8ba1`, without JuliaC or another executor. These controls do **not** show a warm runtime improvement: seven execution medians are 1.7–3.8% slower, and one is 0.9% faster. This is a combined-source comparison, not an AMAP-only causal estimate. Source-only cohorts remain separately qualified and unmeasured.

Five fresh models per arm/case; every measured trial re-parses the same original FPA input, builds default MTG topology/model, prepares ordinary PSE with `run!(steps=0)`, and executes `continue!`. Times below are milliseconds; ratio is original/candidate (>1 means faster candidate). The phase-sum ratio uses the median of each trial's summed phases, rather than adding independent phase medians.

| Case | Construct old/new | Prepare old/new | Execute old/new | Execution ratio | Phase sum ratio |
|---|---:|---:|---:|---:|---:|
| branch46-1-f64-all | 0.979/0.936 | 0.409/0.431 | 4.122/4.085 | 1.009 | 1.017 |
| branch46-1-f64-none | 0.858/0.869 | 0.325/0.338 | 3.872/3.983 | 0.972 | 0.986 |
| branch46-4-f64-all | 1.063/1.145 | 0.410/0.476 | 13.863/14.255 | 0.973 | 0.963 |
| branch46-4-f64-none | 1.088/1.048 | 0.397/0.397 | 13.652/13.889 | 0.983 | 0.989 |
| merisier-1-f64-all | 2.364/2.606 | 0.373/0.404 | 16.444/16.746 | 0.982 | 0.958 |
| merisier-1-f64-none | 2.360/2.353 | 0.320/0.342 | 16.179/16.463 | 0.983 | 0.983 |
| merisier-4-f64-all | 2.509/2.707 | 0.424/0.706 | 53.456/55.477 | 0.964 | 0.961 |
| merisier-4-f64-none | 2.643/2.690 | 0.376/0.508 | 53.381/54.935 | 0.972 | 0.969 |

`primary-results.json` retains all phase medians, allocated bytes, allocation counts, GC time and ratios. The original five-sample TOML checkpoints and whole-job clock receipts are archived unchanged. No accepted trial was discarded or retried. The eight cases use Float64 clocks, seed 17, development increment 0.5, two steps for Branch46 and four for Merisier. Final work is 116/461 objects and 46/184 events for Branch46, 1/4 plants, and 508/1,672 objects and 123/424 events for Merisier, 1/4 plants.

All 80 measured trials validate complete final logical state/status/geometry/history/RNG fingerprints outside the clocks. Float bits/types and array element types/shapes/values remain in the observer; it does not assert nominal equality of every array container. Only private plan NamedTuple/record representation is normalized, with all 28 named fields and actual field types preserved. Separate `run_case` gates compare 32 boundaries per arm plus byte-identical MTG exports and read-back data. Exports and intermediate boundaries are not rerun 80 times.

Merisier consumes RNG state during this matrix; Branch46 does not. No failed tests, mortality, cycle-tail or sympodial events occur in the timed cases. Those branches and funding retries are covered by the separate source-only witness cases and maintained tests, not claimed as timed-matrix coverage.

Both final roles use the same app Project/Manifest, Julia 1.13.1, two compute threads, the same pinned XPalm/MAESPA packages, and no Aqua/Documenter/TestItemRunner. The actual 21-package version/Project/public-source inventories match except the intentional AMAPSim/PSE source changes. All 48 excluded exact-path warm trials and 80 accepted trials have zero phase compilation/recompilation counters. Source/dependency images and app Project/Manifest are unchanged after measurements.

The owned background test process was paused only in ten uniquely labeled windows of at most 55 seconds, with at least 15 resumed seconds between windows. STOP/CONT states and every whole-job interval are recorded; all jobs fit. Six pairs fit one window each; the largest two pairs used one arm per window because full validation dominates wall time (50.71–51.52 seconds per large arm). The first Python orchestrator was stopped safely in a verified resumed gap after its fifth complete pair; its completed records were retained. No scientific task was interrupted and no sample was dropped.

The earlier ff buildenv/PlantGeom-mismatch runs are excluded intermediates and never timing arms. Raw full logical records remain in temporary storage under `/private/tmp/amap-default-combined-records`; compact proof/source hashes and exact five-sample timing checkpoints are committed here.

The [independent read-only audit](independent-audit.json) passes 1,519 checks covering all accepted and excluded trials, complete boundary/export evidence, phase and allocation medians, raw/archive identities, package images, and timing-window containment. No material issue remains.
