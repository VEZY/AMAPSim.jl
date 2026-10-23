# Complete PERF-3 pipeline measurements, dedicated 1200-second budget

Completed O2 pipeline: 78 exact frames, 52 warm frames including zero, 48 positive-horizon warm frames. Two warm repetitions per horizon; descriptive statistics only.

Process budget: 911.223712 s / 1200 s cumulatively across the first failed O2 run, a synthetic render-cache probe and the final completed O2 run. All child imports, diagnostics, screenshot/report I/O and teardown are included. Controller startup and offline artifact analysis are outside the child timers.

| Child | Actual seconds | Exit code | Signal | Timed out |
| --- | ---: | ---: | ---: | --- |
| full | 418.683894 | 1 | 0 | False |
| render-cache-probe | 29.765727 | 0 | 0 | False |
| full2 | 462.774091 | 0 | 0 | False |

Compilation counters overlap wall time and nested phase counters overlap engine counters. No subtraction or additive compilation total is claimed. Rendering below includes synchronization and pixel readback to CPU; it is not pure GPU time or input-to-screen latency.

## Startup and first profile trajectories

| Operation | Wall s | Compile s | Recompile s | Allocated MiB | Allocations |
| --- | ---: | ---: | ---: | ---: | ---: |
| module_loading | 3.291835 | 0.178813 | 0.092568 | 199.119 | 3004579 |
| independent_oracle_preparation | 24.790599 | 16.710619 | 0.000000 | 2909.247 | 25169172 |
| rauh:create_viewer | 49.467068 | 49.061612 | 4.990796 | 7083.849 | 132017797 |
| rauh:priming_reset | 0.029605 | 0.024178 | 0.000000 | 5.775 | 102397 |
| merisier:create_viewer | 22.352294 | 22.206909 | 0.000000 | 218.032 | 3910058 |
| merisier:priming_reset | 0.003133 | 0.000000 | 0.000000 | 5.195 | 86818 |

First trajectories below include first-use frame compilation; the second profile shares the already-loaded process. Each row sums one phase across its 13 first-trajectory frames. Core phases are nested in engine calls and compile counters may overlap; rows must not be added.

| Profile | Phase | Frames | Wall sum s | Compile-counter sum s | Recompile-counter sum s |
| --- | --- | ---: | ---: | ---: | ---: |
| rauh | complete measured frame pipeline | 13 | 114.894315 | — | — |
| rauh | simulation | 13 | 109.721797 | 109.153624 | 0.000000 |
| rauh | snapshot_copy | 13 | 0.108487 | 0.030978 | 0.000000 |
| rauh | geometry | 13 | 2.842735 | 2.631707 | 0.000000 |
| rauh | mesh | 13 | 0.654113 | 0.634967 | 0.000000 |
| rauh | cpu_buffers | 13 | 0.056437 | 0.056207 | 0.000000 |
| rauh | engine_call_including_nested_core_phases | 13 | 113.396816 | 112.519905 | 0.000000 |
| rauh | publication_call | 13 | 0.323627 | 0.280453 | 0.000000 |
| rauh | synchronized_render_and_readback | 13 | 1.112430 | 0.730773 | 0.000000 |
| merisier | complete measured frame pipeline | 13 | 81.010527 | — | — |
| merisier | simulation | 13 | 78.710285 | 78.626287 | 0.000000 |
| merisier | snapshot_copy | 13 | 0.034278 | 0.000000 | 0.000000 |
| merisier | geometry | 13 | 1.883063 | 1.819511 | 0.000000 |
| merisier | mesh | 13 | 0.008772 | 0.000000 | 0.000000 |
| merisier | cpu_buffers | 13 | 0.000168 | 0.000000 | 0.000000 |
| merisier | engine_call_including_nested_core_phases | 13 | 80.637119 | 80.445798 | 0.000000 |
| merisier | publication_call | 13 | 0.037047 | 0.000000 | 0.000000 |
| merisier | synchronized_render_and_readback | 13 | 0.335759 | 0.000000 | 0.000000 |

## Positive-horizon warm frames

Frame pipeline wall time and core/outer phase wall times are measured independently. Engine includes nested core phases; do not add overlapping rows.

| Profile | Phase | n | Min ms | Median ms | p95 ms | Max ms | Median allocated MiB | Median allocations |
| --- | --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| rauh | complete measured frame | 24 | 16.103 | 52.784 | 222.468 | 261.592 | — | — |
| rauh | simulation | 24 | 0.069 | 9.796 | 157.074 | 161.475 | 20.899 | 73202 |
| rauh | snapshot_copy | 24 | 1.809 | 4.839 | 13.877 | 14.118 | 3.223 | 79953 |
| rauh | geometry | 24 | 1.573 | 10.806 | 57.694 | 60.952 | 9.747 | 149282 |
| rauh | mesh | 24 | 0.050 | 0.359 | 1.733 | 22.261 | 2.302 | 15509 |
| rauh | cpu_buffers | 24 | 0.002 | 0.012 | 0.038 | 0.108 | 0.276 | 16 |
| rauh | engine_call_including_nested_core_phases | 24 | 4.961 | 35.728 | 199.567 | 234.593 | 52.187 | 363374 |
| rauh | publication_call | 24 | 2.030 | 3.288 | 4.846 | 4.926 | 1.993 | 31209 |
| rauh | synchronized_render_and_readback | 24 | 9.015 | 13.176 | 24.886 | 45.568 | 0.740 | 5890.5 |
| merisier | complete measured frame | 24 | 17.406 | 27.475 | 99.700 | 113.017 | — | — |
| merisier | simulation | 24 | 0.068 | 0.125 | 57.843 | 71.786 | 0.003 | 147.5 |
| merisier | snapshot_copy | 24 | 2.044 | 2.220 | 3.985 | 3.995 | 0.568 | 12738 |
| merisier | geometry | 24 | 2.427 | 2.953 | 9.281 | 9.281 | 1.912 | 28274 |
| merisier | mesh | 24 | 0.079 | 0.103 | 0.354 | 0.364 | 0.446 | 3091 |
| merisier | cpu_buffers | 24 | 0.003 | 0.005 | 0.031 | 0.037 | 0.046 | 16 |
| merisier | engine_call_including_nested_core_phases | 24 | 4.705 | 8.137 | 71.310 | 85.041 | 7.672 | 59621 |
| merisier | publication_call | 24 | 2.013 | 2.108 | 4.578 | 4.721 | 1.697 | 26543 |
| merisier | synchronized_render_and_readback | 24 | 10.040 | 19.485 | 24.007 | 24.203 | 0.197 | 1690 |

All min/median/p95/max values for wall, compile/recompile, GC seconds, allocated bytes and allocation counts are retained in summary.json for each phase, both profiles and the two warm stage-3 repetitions. Supplementary publisher timings overlap publication; validation diagnostics are outside frame timers.


## Stage 3 warm frames

| Profile | n | Nodes | Vertices | Faces | Frame min ms | Frame median ms | Frame p95 ms | Frame max ms |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| rauh | 2 | 4097 | 12352 | 12352 | 96.015 | 96.615 | 97.216 | 97.216 |
| merisier | 2 | 745 | 2576 | 2576 | 36.814 | 36.913 | 37.011 | 37.011 |

## Full-GC cycle memory

RSS is current process resident memory from macOS ps, not the cumulative peak. Both include the Julia compiler, validation fixtures and GL caches. VRAM and long-run leakage are not measured.

A current render plot may retain at most one retired vertex vector when its coordinates equal the newly published mesh. It must be exactly the current plot and shader positions array; retired owner vectors and every preceding cycle buffer must collect. This bounded rendering cache is distinct from retained frame history. All frame and plot buffers must collect after viewer close and owned-Figure replacement.

| Profile | Cycle | Current RSS MiB | GC live MiB | Controller MiB | Frames | Metrics | Retired pairs collected | Active equal-value cache | Prior cycle buffers collected | Prior scene collected | Plots |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | --- | --- | ---: |
| rauh | 0 | 2378.688 | 284.046 | 13.042 | 2 | 13 | 11 | 0 | True | True | 1 |
| rauh | 1 | 2168.812 | 285.315 | 13.042 | 2 | 13 | 11 | 0 | True | True | 1 |
| rauh | 2 | 2241.016 | 285.452 | 13.042 | 2 | 13 | 11 | 0 | True | True | 1 |
| merisier | 0 | 1922.438 | 289.481 | 3.012 | 2 | 13 | 10 | 1 | True | True | 1 |
| merisier | 1 | 1911.500 | 289.642 | 3.012 | 2 | 13 | 10 | 1 | True | True | 1 |
| merisier | 2 | 1983.422 | 289.778 | 3.012 | 2 | 13 | 10 | 1 | True | True | 1 |

## Close and Figure replacement

| Profile | Observation | Current RSS MiB | GC live MiB | Figure scene collected | Screen collected | Controller collected | Source scene collected | All frame buffers collected | Plot positions collected |
| --- | --- | ---: | ---: | --- | --- | --- | --- | --- | --- |
| rauh | before_figure_replacement | 2240.672 | 270.802 | False | False | True | True | not separately observed | not separately observed |
| rauh | after_figure_replacement | 2242.766 | 252.535 | True | True | True | True | True | True |
| merisier | before_figure_replacement | 1993.344 | 285.671 | False | False | True | True | not separately observed | not separately observed |
| merisier | after_figure_replacement | 1994.828 | 258.158 | True | True | True | True | True | True |

## Real control callback reset memory

| Starting profile | Reset action | Active profile | RSS MiB | GC live MiB | Controller MiB | Frames | Metrics |
| --- | --- | --- | ---: | ---: | ---: | ---: | ---: |
| rauh | reset_button | rauh | 2019.406 | 267.026 | 0.374 | 1 | 1 |
| rauh | profile_menu | merisier | 2019.625 | 267.272 | 0.564 | 1 | 1 |
| rauh | profile_menu_return | rauh | 2019.688 | 267.041 | 0.374 | 1 | 1 |
| rauh | coalesced_reset_requests | rauh | 2019.797 | 267.044 | 0.374 | 1 | 1 |
| merisier | reset_button | merisier | 2021.328 | 267.317 | 0.564 | 1 | 1 |
| merisier | profile_menu | rauh | 2021.328 | 267.087 | 0.374 | 1 | 1 |
| merisier | profile_menu_return | merisier | 2021.328 | 267.322 | 0.564 | 1 | 1 |
| merisier | coalesced_reset_requests | merisier | 2021.328 | 267.322 | 0.564 | 1 | 1 |

Maximum recorded cumulative peak RSS: 2436.562 MiB. Maximum recorded current RSS: 2378.688 MiB. These are distinct observations.

## Earlier attempt and qualification boundaries

The first O2 run failed its original zero-retired-vertex gate after 52 accepted exact frames. All accepted runtime/RNG/display-buffer records agree with the completed rerun. The independent synthetic probe reproduces the at-most-one equal-coordinate plot cache and verifies its release on reset; it is not a biological run.

Architecture RNG is compared as full serialized state at all 78 frames. Actual capture geometry RNG remains internal: unchanged geometry-source qualification from the preceding 104-pair comparison plus independently rebuilt reference RNG checks are reported separately. Runtime, topology/attributes, vertices, faces and ordered owner buffers are exact comparisons. The scope is serial simulation and hidden GL rendering with CPU readback. No visual approval, FPS guarantee, pure GPU timing, VRAM measurement or long-duration no-leak claim follows from this pilot.
