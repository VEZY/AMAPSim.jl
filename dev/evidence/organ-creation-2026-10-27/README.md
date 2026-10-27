# Organ creation in ordinary MTG/PSE — 2026-10-27

AMAPSim source remains `b236d3a`. The retained upstream changes are MTG `88de95a` on PR [#110](https://github.com/VEZY/MultiScaleTreeGraph.jl/pull/110), and PSE `ce2b92a` on PR [#231](https://github.com/VirtualPlantLab/PlantSimEngine.jl/pull/231). Both extend existing PR branches; neither introduces the optional custom-node/status APIs from MTG #111/PSE #232.

## Retained changes

- MTG inserts NamedTuple child attributes directly into existing symbol columns, preserving concrete values without constructing two filled dictionaries. A new column uses the exact former staged insertion path, preserving schema, key and export order. Each node retains its own reference and empty staging dictionary. There is no row/column cache to invalidate.
- PSE lazily creates index sets and application-target vectors, avoids temporary empty ancestor vectors, returns immediately when no instances exist, inspects attribute keys without materializing values, and walks to the MTG root only for explicitly requested IDs. Status merging, ownership, initializer and lifecycle boundaries are unchanged.

The previous PR commits already contain typed MTG iteration/removal and empty-selector/environment guards. The three-arm experiment distinguishes their effect from the new organ-creation changes.

## Ordinary growth measurements

Same Apple M3 host, Julia 1.13.1/O2, one default and one GC thread, seed 1, unchanged authentic FPA inputs. Main controls: MTG `91115265`, PSE `91317b62`; previous PR controls: MTG `d240a36`, PSE `bc919b9`. Separate controlled Kaimon processes execute sequentially. Each complete series has one first observation and three warm observations; only zero compilation/recompilation observations enter medians. Parsing, initialization, explicit GC, fingerprints and counting are outside growth clocks. Ordinary native dimensional/frame bookkeeping remains active; mesh, light, physiology, rendering and exports are outside timing scope.

| Case | Main (s) | Main allocated MB | Previous PRs (s) | Previous allocated MB | New PRs (s) | New allocated MB |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| rauh | 9.973706 | 3499.129 | 7.312251 | 3020.280 | 7.802957 | 2549.077 |
| merisier | 0.527124 | 220.784 | 0.354440 | 194.915 | 0.373468 | 165.955 |

Allocations are cumulative decimal MB, not peak memory or RSS. The new changes reduce allocation traffic by about 15% relative to the previous PRs, and by about 25–27% relative to main. The full-series wall times are noisy: the candidate Merisier observations are 0.373, 1.144 and 0.371 s; that outlier is retained. Candidate Rauh medians in this series are slower than the previous PR series. Do not attribute a precise incremental latency gain from these separate sessions alone.

A second, adjacent CPU/wall comparison records previous/new PRs in A–B–B order (one warm control, two warm candidate rounds), without local concurrent Julia/C++ benchmark execution. CPU time uses Darwin process `clock()` with 1,000,000 ticks/s, including all process threads. Cold/recompiled rows are recorded but excluded; round 0 is a warmup. Its raw reports are retained separately. The planned final A round was not executed because the control process reached its 300-second guard; no value is inferred for that missing round. In the completed nearby rounds, Rauh CPU time is 7.408 s before versus 6.601 / 6.533 s after; wall time is 7.454 versus 6.562 / 6.524 s. Merisier CPU time is 0.384 versus 0.334 / 0.313 s. This suggests an additional ~11–12% Rauh CPU reduction from the new creation changes, with ~15% fewer allocated bytes, but has only one warm control. This is a bounded diagnostic, not a confidence interval or a universal framework speedup claim. Package caches and ambient desktop load are uncontrolled; first-use observations are separated and establish no cold-start improvement.

## Where creation spends resources

`creation-phases.toml` records diagnostic instrumentation, separate from uninstrumented timing. It measures seven non-overlapping add_organ regions with `time_ns` and GC allocation counters, after one priming pass. On Rauh 8 it observes 171,688 creation calls for 81,613 final nodes: creation traffic includes organs later removed. The largest regions are Status assembly (~1.389 s / 572 MB), registry insertion (~1.009 s / 357 MB), and MTG node construction (~0.533 s / 487 MB). Merisier 6 observes 10,994 calls for 7,667 final nodes. Instrumentation adds overhead and is not an end-to-end speedup comparison.

## Native C++ comparison

A new native ARM64 GCC 15 build uses the reviewed compatibility repairs, `-O2 -DNDEBUG`, seed 1, `-S0 -s0`, no output observer and no explicit mesh. The original historical source remains unchanged. Three fresh native processes per case are timed inside Scheduler::run_simulation; build, initialization and final counts are separate. Build ceiling: 120 s; each native run: 60 s.

| Case | C++ growth median | C++ axes / products | Julia axes / products |
| --- | ---: | ---: | ---: |
| Rauh 8 | 0.338096 s | 10,186 / 16,387 | 10,186 / 16,363 |
| Merisier 6 | 0.008284 s | 684 / 2,463 | 637 / 1,903 |

Native RNG algorithms differ; equal seeds do not give cross-language trajectory equality. Rauh is the stronger workload comparison (same axes, ~0.15% product difference). Merisier sizes differ materially, so its raw ratio is indicative only. Julia also retains its multiscale MTG/PSE objects, traces and ledgers; this is the practical architecture path, not an identical minimal kernel. C++ latency has not been reached; no 100x gain is claimed.

## Scientific and lifecycle validation

Every completed architecture sample compares canonical scientific topology/child order and attributes, bud/site/branch states, event trace and pending records, development time/count, registry, full serialized RNG, queue IDs/sequences/process maps/priorities and last-event ID. Initial before/after passes also match a further 0.25 continuation. This is an explicit fingerprint contract, not equality of every private cache or heap-layout detail.

- Complete MTG suite: 1,224 assertions pass, including 331 new creation assertions versus the previous PR. Tests compare column/key order and store contents to the old staging path; mutable aliases, generic numeric widening, defaults, missing/explicit nothing, row swaps and rejected insertions remain covered.
- Focused PSE creation/status/initializer/lifecycle/history suite: 639 assertions pass.
- Fourteen maintained AMAP ownership, allocation, architecture, initiation and RNG files: 3,698 assertions pass.
- Two-plant native coupled histories pass 1,375 assertions, with light/geometry PSE extensions verified loaded: new organs, expansion, abscission, separate carbon balances, complete histories and identical RNG/architecture across retention modes. The full PSE and AMAP suites, UI and aggregate ecophysiology runner were not repeated locally in this lot.

The initial MTG harness used the wrong working directory for fixtures; rerunning from its test directory passes. A new PSE allocation test initially demanded zero total allocation, while an ObjectId stored through an abstract element type may still be boxed. The corrected budget guards against recreating the Set/backing table, without promising zero identity boxing. The final production source did not change for either harness correction. A supplementary broad ambiguity assertion also found four existing MTG pairs in unchanged filter/append files; none involve the changed constructors/column methods. Their files are byte-identical to master. No changed MTG methods and no PSE methods have detected ambiguities; the legacy pairs are documented rather than treated as new regressions.

## Reproduce through Kaimon

Create controlled projects with the recorded source revisions/manifest dependencies. Set `AMAPSIM_ORGAN_BENCHMARK_OUTPUT` to one shared output directory before including `measure.jl`. On the main dependencies run `first_pass("baseline")` then three `repeated("baseline", iteration)` calls. This saves the control fingerprints and continuation in baseline-controls.jls. In fresh previous/candidate processes include the same driver, call `load_controls()` then the matching repetitions. All timing functions assert the full fingerprints. Include `paired_cpu.jl` only for the Darwin CPU follow-up; exclude rows with warm=false or round=0. Run `core-validation.jl` after measurements to avoid test-induced method invalidation in warm timings. `phase-probe.jl` temporarily instruments a disposable process and restores the original method in finally.

The preexisting local ROADMAP.md edit is preserved and excluded. Dependency PRs remain separate from AMAPSim main; using the optimization requires those branches until they are merged/released.
