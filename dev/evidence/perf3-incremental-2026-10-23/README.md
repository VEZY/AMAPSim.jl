# PERF-3: PlantGeom incremental materialization prototype

The prototype is **exact and bounded, but slower on these Rauh/Merisier workloads**.
Ordinary uncached materialization remains the default. The next useful incremental
step concerns reconstruction dependencies and frame calculations; this experiment
alone does not justify enabling a mesh cache for small eight-sided tubes.

PlantGeom's isolated `codex/amapsim-incremental-geometry` branch owns the cache.
AMAPSim's `GrowthSession(...; reuse_meshes=true)` owns one instance per controller.
Every capture still runs complete `AMAPSim.build_geometry!`, frame traversal, hooks
and geometry random draws. Only final per-organ meshes with exactly matching tube
inputs are reused. Ordered merging and display-buffer copies still run. The
ordinary viewer remains uncached.

## Implementation and revisions

- AMAPSim integration/tests: `ca100a4af6b327fa86f6d44bfe5c0ea10ff2d6a9`.
- First accepted PlantGeom prototype: `b565d228d36838c16facc1cc9c2bb4ea86b654c5`.
- Final PlantGeom counter simplification: `5a3d5b0`; full ID in [provenance](provenance.json).
- PlantGeom base: `2933d88b3acb2261f9591d4257b0024434095ea0`. Its primary checkout is unchanged.

Each key snapshots every tube input, including mutable arrays, radius, material
and the complete affine transformation tree and coefficients. Only recognized
numeric leaves/containers are considered inert. Unknown geometry, transformations
and numeric types use ordinary materialization. Keys never evaluate arbitrary
transformations. Ambiguous organ IDs force a full call. Removed/filtered organs
are evicted; public merge errors clear entries. Reset, profile change, empty
captures and close clear the controller cache. Entries own no MTG nodes.

The first complete comparison passed exactly but exposed dynamic named-tuple
allocations in counters. Four static branches remove that cost. The isolated
counter probe is diagnostic: the compiler can collapse its fixed-counter loop,
so near-zero loop timings are **not** organ throughput estimates. Final performance
conclusions use the complete repeated geometry/mesh comparison. No scientific
reconstruction rule, RNG call or dependency version changes.

## Exact comparison and compilation

The [final report](runs/comparison-tuned/comparison.toml) accepts **78 pairs**:
26 frozen architecture states (Rauh then Merisier, seed 1, horizons `0:0.25:3`),
three complete trajectories per profile. Cycle 0 primes; cycles 1 and 2 provide
**52 warm pairs / 104 path observations**. Paired order alternates. Each path uses
a fresh detached copy, fresh `Xoshiro(0)`, eight sides and uncapped ends. A cache
persists across one forward trajectory. The first divergence stops the process.

Both paths match all persisted attributes, geometry objects/tables, per-owner
world meshes, actual merged vertices/faces and ordered owner IDs, and **complete
serialized geometry RNG bytes**. The actual cached result is frozen before its
independent ordinary-materializer check. Frozen source attributes/parameters and
architecture RNG provenance remain unchanged. Architecture simulation is not
executed in this child; fresh architecture RNG invariance is checked separately
in the live controller.

The [independent audit](audits/audit-final.json) passes **9,364 checks**, including
1,326 scientific-value comparisons against the pinned 26-state historical accepted
reference. All **312 warm geometry/materialization/total phase records** have zero
compile/recompile counters. All 161 internally protected sources/inputs remain
unchanged during the final comparison. External child guards additionally cover
affected repository tests and project files.

Imports (12.804 s), helper inclusion (0.321 s), and priming/compiler counters are
separate in the raw report. The paired paths share a process: second calls can
benefit from first-call compilation. This does not compare independent cold
starts. Do not subtract compiler counters from wall time or add the encompassing
total to its nested phases.

The final O2 child exits normally in **237.005 s / 330 s** (270 s soft budget).
Julia 1.13.1, Apple M3 Max, one Julia/GC/BLAS thread, ordinary O2 and inlining.
No other validation child ran during either full performance comparison.
Correctness-only O0 children can overlap; their durations are not performance samples.

## Before / after measurements

24 positive-horizon warm pairs per profile. Milliseconds are pooled medians;
percentages are **medians of individual paired changes**, which can differ from
changes in pooled medians. Positive changes increase cost.

| Profile / stage | Full → cached median ms | Paired time change | Paired bytes change | Pairs with fewer bytes |
| --- | ---: | ---: | ---: | ---: |
| rauh / Materialization + merge | 0.446 → 0.777 | +70.30% | -1.95% | 14/24 |
| rauh / Complete geometry + mesh | 10.919 → 12.158 | +4.12% | -0.43% | 13/24 |
| merisier / Materialization + merge | 0.119 → 0.203 | +66.46% | -42.11% | 18/24 |
| merisier / Complete geometry + mesh | 3.015 → 3.088 | +4.97% | -7.90% | 18/24 |

Materialization is slower in **all 24 warm positive-horizon pairs per profile**.
Complete geometry + mesh time increases by a paired median of 4.12% / 4.97%.
The geometry routine is identical on both sides; reconstruction/GC noise can
make some encompassing pairs faster despite slower materialization. Those pairs
do not demonstrate faster incremental reconstruction.

Rauh whole-stage allocation results are mixed: fewer bytes in 13/24 pairs,
paired median -0.43%; Merisier has fewer bytes in 18/24 pairs, paired median -7.90%.
Allocation event counts and bytes can move differently. The
[detailed summary](audits/summary-final.md) retains every metric and paired count.
Pooled medians alone would overstate Rauh's allocation improvement.

At Rauh 2.25, 618/628 organs miss the cache and only 10 hit. Materialization/merge
costs 1.454 → 2.609 ms. At horizon 3 all 772 hit, yet this stage costs
1.973 → 2.786 ms. Merisier 2.25 has 161 misses and zero hits; at horizon 3 all
161 hit, yet materialization costs 0.401 → 0.614 ms. Exact keys, lookups and final
merging outweigh cheap extrusion on these workloads.

The [first accepted comparison](runs/comparison-final/comparison.toml) and its
[audit at that source revision](audits/audit-initial.json) preserve the negative
experiment before counter simplification. They are not alternative baselines for
the final timings. Different compiler/GC histories prevent attributing cross-run
timing changes solely to counter simplification.

## Functional checks and retained memory

Accepted component runs cover **589 assertions**, without summing repeated runs
of the same cache checks:

| Check | Assertions | Receipt |
| --- | ---: | --- |
| Final cache invalidation/fallback/counters/lifetime | 138 | [cache](runs/cache-final/tests.toml) |
| Live cached-controller lifecycle and full meshes, both profiles | 54 | [controller](runs/focused-final/tests.toml) |
| Existing extrusion / procedural geometry / ownership | 52 + 72 + 110 | [regression](runs/plantgeom-regression/tests.toml) |
| Cache footprint and repeated full-mesh equality | 10 | [footprint](runs/plantgeom-regression/tests.toml) |
| Ordinary controller with registered PlantGeom 0.20.0 | 149 | [compatibility](runs/compatibility/tests.toml) |
| Registered provenance / unsupported opt-in rejection | 3 + 1 | [compatibility](runs/compatibility/tests.toml) |

The 54 live cached-controller checks use the first accepted PlantGeom prototype,
before its counter-only simplification; the AMAPSim controller is unchanged.
The final PlantGeom counters are covered by the 138 cache assertions and all
78 final exact geometry comparisons.

Six cycles collect every detached candidate node with a populated cache, then
clear all entries and collect the cache object. Entries never exceed current
geometry owners. Peak observed entries: 772/161. Per-trajectory totals are
1,510 hits / 2,196 misses Rauh and 660/220 Merisier.

The separate horizon-3 `Base.summarysize(cache)` probe measures reachable object
bytes: **1,140,168 B / 222,984 B** populated. Repeated calls hit all 772/161 entries.
After `empty!`, entries are zero but dictionary capacity remains: 102,584 B /
6,584 B, versus 184 B for a fresh cache. These are retained Julia object sizes,
not allocation totals, RSS or VRAM. Long-term memory stability is not established.

The package-wide visual/doc suites and complete GL 78-frame validator are not
rerun for this opt-in prototype. Rendering/FPS, longer stress, WGLMakie, scientific
visual review and partial frame/subtree reconstruction remain open.

## Bounded execution and reproducibility

All Julia children start through Kaimon parent `35d42da5`, PID 12063. Every one of
the nine attempted children is counted, totaling **688.872 / 900 s**. The first
TOML report attempt failed after an empty-stage pair because order was a tuple.
Its incomplete report can say `running`; its final process receipt records exit 1.
The report-only fix converts order to a vector. All accepted children exit 0,
without signal or timeout.

| Child | Elapsed seconds | Result |
| --- | ---: | --- |
| cache-final | 7.580 | passed |
| comparison | 47.935 | exit 1 |
| comparison-final | 212.056 | passed |
| comparison-tuned | 237.005 | passed |
| compatibility | 61.895 | passed |
| count-probe | 4.593 | passed |
| focused-final | 43.433 | passed |
| focused-tests | 46.572 | passed |
| plantgeom-regression | 27.803 | passed |

[Drivers](drivers/), [locked temporary environment](environment/), raw receipts and
[artifact hashes](provenance.json) preserve the protocol. The temporary environment
rebases AMAPSim/PlantGeom paths and exposes already-locked GeometryBasics/StaticArrays
for standalone tests. Core/example dependency files stay unchanged. Absolute paths
record this machine; rebase them before replaying elsewhere, through Kaimon.

Frozen input binary SHA256:
`37a99ca55f44ce4f0918fa89785d81a6de4922ad8eeee7b05a8536d8f6db4667`.
The generated binary stays in the external archive; its preparation metadata and
driver are in the preceding geometry evidence. The historical reference is already
committed at `../perf3-view-2026-10-22/runs/comparison/comparison.toml`, SHA256
`cfd54a2177ca1b65e2662f56e9f3ad40d3c3181e3e172515d3162f6983ab7fd7`.
Provenance binds copied artifacts to their original archive paths.
