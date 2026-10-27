# Organ creation and insertion-angle updates — 2026-10-27

The retained AMAPSim change uses the existing axis-boundary traversal for
lateral insertion updates and a single preorder minimum reduction for the
first product. It preserves the explicit-index tie rule, axis-ID sorting,
equations, update order and scene-version bumps. It adds no persistent cache
and does not postpone geometry or skip mature-organ updates. Boundary pruning
uses the existing canonical nearest-owner contract enforced by normalization
and reconstruction; inconsistent manually edited bearer metadata is outside
that contract.

PSE PR #231 constructs lifecycle snapshots through a geometry-type function
barrier, allocates ancestor paths at their final length, and iterates addition
IDs without a temporary tuple. Snapshot children/ancestor tuples, shallow
geometry aliases, Status identity, registration order and lifecycle boundaries
are unchanged. No MTG or PlantGeom source is changed in this lot.

## Complete growth measurements

Julia 1.13.1, O2, one default plus one control thread, one GC thread; authentic
unchanged FPA inputs and seed 1. Baseline: AMAPSim `d122f36`, PSE `f408287`,
MTG `88de95a`. Candidates: AMAPSim `56ae464`, PSE `657a2a6`, same MTG.
Package paths were checked through Kaimon in every child. Baseline source was
frozen with Git archives, excluding the pre-existing ROADMAP.md working edit.

The principal experiment uses one process, in this fixed order: baseline,
dimensions only, creation only, combined, closing baseline. Only the selected
function definitions are reloaded between arms. Each changed arm has a separate
compilation-bearing first pass, then three fresh-plant warm measurements; the
closing control has two. The initial unchanged baseline also has a separate
three-observation wall-time series. All primary CPU observations have zero
recorded compilation and recompilation. A fresh candidate process loads the
actual source files and repeats both cases three times without method reloads.

Parsing, initialization, explicit GC and fingerprinting are outside the growth
clock. Growth includes AMAPSim events, native dimension/frame bookkeeping,
MTG/PSE creation/removal, and final PSE refresh. Mesh reconstruction, rendering,
light and physiology are excluded from these timings. Process CPU is measured
with macOS `clock()` over all Julia threads; it can include control-thread work.
It is not a CPU accounting of individual packages. GC during growth is included.

| Case | Primary warm wall median before → combined | Primary process CPU median before → combined | Median allocated bytes before → combined |
| --- | ---: | ---: | ---: |
| Rauh 8, 81,613 final nodes | 6.378 → 5.416 s | 6.392 → 5.322 s (−16.7%) | 2,527,000,448 → 2,255,767,888 (−10.7%) |
| Merisier 6, 7,667 final nodes | 0.337 → 0.290 s | 0.340 → 0.292 s (−14.0%) | 164,538,816 → 150,049,456 (−8.8%) |

These are cumulative allocation traffic, not retained RAM or peak RSS.
The observations are short and fixed-order, not confidence intervals. All
outliers remain in the normalized raw data. The closing baseline CPU medians
are 6.382 s and 0.320 s; combined CPU reductions relative to that closing
control are about 16.6% and 8.6%. The fresh candidate medians are 5.160 s and
0.311 s CPU (5.125 s and 0.312 s wall), with essentially the same allocation
traffic. Merisier wall/CPU gains are consequently less stable than Rauh's.
The requested native C++ latency has not been reached; no new C++ run is
claimed. Previous native timings have different RNG trajectories and geometric
bookkeeping boundaries, as documented in the preceding evidence.

The isolated component measurements prevent attributing the full gain to PSE:

| Arm | Rauh CPU / allocated bytes | Merisier CPU / allocated bytes |
| --- | ---: | ---: |
| Baseline | 6.392 s / 2,527,000,448 | 0.340 s / 164,538,816 |
| AMAPSim angles only | 5.802 s / 2,460,041,808 | 0.346 s / 160,724,608 |
| PSE creation only | 6.147 s / 2,317,604,896 | 0.307 s / 153,867,504 |
| Combined | 5.322 s / 2,255,767,888 | 0.292 s / 150,049,456 |

The angle-only Merisier timing does not establish a speed improvement.
Allocation reductions are consistent. Gains from the two arms cannot be added:
they share allocation/GC costs and the short timings contain variation.

Compilation is separated in `observations.json`. For example, the fresh
candidate first growth is 8.957 s for Merisier (8.620 s compilation) and 8.401 s
for Rauh (2.968 s compilation). Package loading is outside those values. The
method-reloaded first passes measure recompilation, not cold startup. No
controlled compilation-speed improvement is claimed.

## Mechanism and correctness

`snapshot-micro.toml` measures 1,000 escaping snapshots at depths 3/16/32,
with three repetitions per arm and no timed compilation. At depth 16, the
last observation allocates 408,224 → 232,224 bytes; at depth 32 it allocates
664,224 → 360,224 bytes. The microprobe compares all snapshot fields against
the former expression. It is not a whole-growth timing. The allocation test
also compares independent final-size ancestor append against former copy/push.

All **52** complete growth observations match the same immutable scientific,
runtime, registry, semantic event-queue and full serialized RNG fingerprints.
The six first-pass pairs also check **12** continuations by another 0.25 against
the previous control. This covers topology and child order, all scientific
attributes, bud/site/branch state, event traces/ledgers, event counters and
pending records. Private execution/render caches are outside the maintained
fingerprint predicate.

The normalized `observations.json` preserves every recorded numeric metric,
including parse/init and compilation-bearing observations. Identical full
fingerprints and counts are stored once per profile; each row points to its
reference key. Export verifies every original fingerprint/count before
deduplication. `summary.json` contains the unrounded medians.

## Validation through Kaimon

| Gate | Passing assertions |
| --- | ---: |
| New PSE allocation/snapshot contracts | 38 |
| Focused AMAP dimension/oracle and axis-traversal contracts | 183 |
| PSE creation/object/status/lifecycle/stabilization regressions | 2,109 |
| Expanded AMAP architecture/native/geometry/allocation/RNG selection | 4,079 |
| Two-plant native histories, expansion and abscission | 1,375 |
| Authentic Rauh/Merisier FPA light/carbon/growth, abundant and limited | 1,265 |

The AMAP focused and expanded selections overlap; counts are not added.
Historical dimension/angle kernels independently compare all attributes across
12 FPA counting modes, maturation, primary diameter, sympody, rank ties, live
mutation, valid reparenting and compressed topology. PSE tests retain snapshot
topology after later insertions/reparenting/removal, generic values and geometry
aliases, dirty-set membership and output-history retention. FPA coupling checks
carbon balances and abundant-case architecture/RNG; native histories also cover
two plants sharing raw MTG IDs and removal histories. Both PSE extensions for
PlantGeom and ArchimedLight are confirmed loaded.

These are selected regressions, not a new complete local PSE/AMAP test-suite
claim. The full remote CI runs on PR #231. Benchmarks ran serially; after they
finished, independent validation processes ran concurrently. Their lifetime
guards are 1,200 s for baseline and initial candidate, 900 s for the remaining
test children. The controller and the user's visualizer were preserved.

## Reproduction

All Julia starts and execution use Kaimon. Use the recorded dependency
environment from the [Status-assembly evidence](../status-assembly-2026-10-27/README.md),
adapting source paths to the revisions in `provenance.json`. The earlier
Manifest hash and actual source-file hashes identify the dependency/source
state; no benchmark dependency was changed here.

Create frozen source archives for `d122f36` and `f408287`, and place the tested
candidate source checkouts at the paths expected by `reload-setup.jl`. Define
`OUT` as an empty directory, adapt `ROOT`/fixture paths in `measure.jl`, include
that driver, and call `first_pass("baseline")` to create the control. Compare
`EXPECTED` and `CONTINUED` with the references in `observations.json` as well.
Include `paired_cpu.jl` and `reload-setup.jl`, then repeat the recorded arms
with `select_arm!`, an excluded first pass, and `cpu_sample`. Use a disposable
process because private methods are reloaded. The fresh candidate confirmation
instead loads the ordinary candidate packages without reloading methods.

Run `focused-validation.jl` before `pse-validation.jl` in the initial candidate
process. `amap-validation.jl` is the separate maintained test-item selection.
`coupled-prelude.jl`, `native-history-driver.jl` and `fpa-coupling-driver.jl` run
the two ecophysiology gates. Test count TOMLs and exact drivers are retained.
The initial focused attempt had a LOAD_PATH ordering error in the temporary
harness; it was corrected before the reported passing run, with no production
change.
