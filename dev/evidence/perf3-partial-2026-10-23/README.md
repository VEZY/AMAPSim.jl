# PERF-3: partial frame reconstruction prototype

The prototype preserves exact geometry and RNG results, but costs more than full
reconstruction on these Rauh/Merisier workloads. It remains experimental and
disabled by default. The final paired median increase for complete geometry plus
mesh materialization is **63.42% for Rauh and 53.45% for Merisier**. Every measured
positive-horizon warm pair allocates more bytes and takes longer in that scope.

This experiment establishes a conservative frame dependency contract. It does
not establish a faster interactive pipeline or skipped subtree traversal.

## API and reconstruction scope

PlantGeom's isolated `codex/amapsim-incremental-geometry` branch provides
`ReconstructionFrameCache()`, `reconstruction_frame_cache_stats(cache)`, and
`empty!(cache)`. Pass the cache with `reconstruction_cache=cache` to
`rebuild_geometry!` or `reconstruct_geometry_from_attributes!`. AMAPSim forwards
the same optional keyword from `build_geometry!` to its temporary geometry view.

Prefix hits reuse pure placement/insertion frame calculations. Postfix hits
reuse the final frame/endpoints after checking the actual hook result and
remaining frame inputs. Keys snapshot local inputs, resolved parent/anchor poses,
relevant parent dimensions, topology context and reconstruction configuration.
A changed parent pose produces misses in dependent descendants. Stable
`SourceNodeID` values identify organs across freshly created temporary views.
Unknown inputs, ambiguous identities and unsupported modes conservatively use
ordinary reconstruction. Failed calls clear the cache; removed entries are
evicted after successful traversal.

Every node is still visited. Every orientation/bending hook and prototype
callback still executes in its original order. The complete AMAPSim temporary
view construction and geometry RNG resolution still run. Entries store copied
frame values; they do not cache geometry objects, meshes, callbacks or source
nodes. Both measured paths use ordinary uncached merged mesh materialization;
the preceding organ mesh cache is not enabled in this comparison. Use one cache
per logical plant, clear it when plant identity changes, and use it sequentially.

## Source revisions

- AMAPSim integration/tests: `3439a6c2c96eb05621530276a8e4e1dbc169ac1b`.
- Initial PlantGeom frame prototype: `c6812f106d66107108f30cc15b771043707427de`.
- Final PlantGeom dependency snapshot refinement: `08b39e3536e17f93bc052180c97f84ee8ad2d289`.
- PlantGeom experiment base: `5a3d5b06503c51f1b77ec5b90fd9fb4e15e15be8`.

The refinement snapshots only attributes read by each stage, avoiding irrelevant
parent/post-hook values while retaining the actual resolved dimensions and
rotation. No scientific reconstruction rule or RNG call changes. The PlantGeom
primary `main` checkout remains at `2933d88b3acb2261f9591d4257b0024434095ea0`.
The [provenance record](provenance.json) binds revisions and copied artifacts;
the [compressed PlantGeom patch](plantgeom-changes.patch.gz) records this lot.

## Exact comparison and compilation

The [final O2 report](runs/comparison-final/comparison.toml) accepts **78 exact
pairs**: 26 frozen architecture states, Rauh then Merisier, seed 1, horizons
`0:0.25:3`, with three forward trajectories per profile. Each cycle starts with
a fresh cache. Cycle 0 primes the paths; cycles 1 and 2 supply **52 warm pairs**,
including 24 positive-horizon pairs per profile. Full/cached order alternates.
Each path receives a detached copy of the same state and fresh `Xoshiro(0)` for
geometry, eight tube sides and uncapped ends. The first divergence stops the run.

Direct `isequal` comparisons cover persisted attributes, geometry objects and
tables, per-owner world meshes, actual merged vertices/faces/ordered owner IDs,
and **complete serialized geometry RNG bytes**. The actual returned merged mesh
is frozen before an independent ordinary-materializer diagnostic. Frozen source
attributes/parameters and architecture RNG provenance remain unchanged. This
child does not run architecture simulation. Separate live integration tests
advance each profile and verify that detached geometry reconstruction leaves
the live topology, simulation status/step and full architecture RNG unchanged.

The [independent final audit](audits/audit-final.json) passes **9,834 checks**,
including **1,326 scientific-value comparisons** against the pinned historical
26-state reference. All **312 warm geometry/materialization/total phase records**
have zero compile and recompile counters. All 162 internally protected
source/input files remain unchanged; external process guards additionally cover
affected test/project files.

The timers separate input copying, geometry reconstruction, ordinary mesh
materialization and their measured encompassing total. Candidate timers include
dependency scans/snapshots, lookups, invalidation, frame restoration and cache
bookkeeping. Exact diagnostics, GC/lifetime checks and report I/O remain outside
those timers. Do not add the encompassing total to its nested phases.

Imports (**12.333 s**), helper inclusion (**0.308 s**) and priming/compiler counters
are recorded separately. The paired paths share a process and compilation, so
these are not independent cold-start comparisons. Warm timings are observed
without compilation; compiler time is never subtracted from elapsed time.

## Before/after measurements

The table summarizes the final 24 positive-horizon warm pairs per profile.
Milliseconds are pooled medians. Percentage changes are medians of the
individual paired changes; mixed plant sizes mean these percentages can differ
from a percentage calculated from the two pooled medians. Positive changes
increase cost.

| Profile / stage | Full → partial median ms | Paired time change | Paired bytes change |
| --- | ---: | ---: | ---: |
| Rauh / Geometry reconstruction | 9.918 → 18.369 | +75.85% | +21.66% |
| Rauh / Ordinary materialization + merge | 0.421 → 0.424 | -5.20% | 0.00% |
| Rauh / Complete geometry + mesh | 10.360 → 18.808 | +63.42% | +17.61% |
| Merisier / Geometry reconstruction | 2.545 → 3.848 | +55.33% | +9.50% |
| Merisier / Ordinary materialization + merge | 0.110 → 0.115 | +3.99% | 0.00% |
| Merisier / Complete geometry + mesh | 2.657 → 3.963 | +53.45% | +7.73% |

Geometry and total time/bytes are higher in all 24 warm positive-horizon pairs
for each profile. Ordinary mesh materialization has exactly equal bytes and
allocation counts on both paths; its timing variation does not demonstrate an
algorithmic improvement. Allocation event counts also rise: paired medians
**+41.96% / +17.28%** for geometry and **+38.08% / +15.66%** for the total,
Rauh/Merisier respectively. The [detailed summary](audits/summary-final.md)
retains all stages, event counts, pair counts and per-horizon cache counters.

At horizon **2.25**, all **628 Rauh** and **161 Merisier** organs miss both frame
stages. Rauh geometry takes 34.823 → 59.770 ms and 32.122 → 56.847 ms in the two
warm cycles; Merisier takes 9.106 → 16.646 ms and 8.964 → 17.402 ms. Broad invalidation
at this growth transition leaves no frame reuse to amortize bookkeeping.

At horizon **3**, all **772 / 161** organ frames hit both stages. Thus the cache
does reuse calculations on unchanged frames; reuse alone does not make this
whole workload faster. Per trajectory, each stage records 1,421 hits / 2,285
misses on Rauh and 660 / 220 on Merisier. The scene root uses the ordinary path
once per horizon.

The [initial accepted comparison](runs/comparison/comparison.toml) and
[initial audit](audits/audit-initial.json) preserve the earlier negative result:
paired total increases of 93.67% / 62.22%. The refined and initial comparisons
run in separate processes with different compilation/GC histories. Their timing
differences are descriptive and cannot isolate the effect of the refinement;
the final conclusions use the paired final full/partial observations.

## Functional checks and retained memory

Accepted component runs cover **617 assertions**, counting the final focused
checks once rather than adding repeated earlier executions:

| Check | Assertions | Receipt |
| --- | ---: | --- |
| Final frame invalidation, callbacks/RNG, fallback, errors and lifetime | 60 | [focused](runs/focused-refined/tests.toml) |
| Live Rauh/Merisier detached reconstruction, actual meshes and architecture RNG | 44 | [integration](runs/focused-refined/tests.toml) |
| Existing convention / topology / AMAP core / prototype / procedural / materialization-cache checks | 12 + 24 + 97 + 12 + 72 + 138 | [regression](runs/plantgeom-regression/tests.toml) |
| Ordinary controller with registered PlantGeom 0.20.0 | 149 | [compatibility](runs/registered-compatibility/tests.toml) |
| Registered dependency provenance and optional-cache rejection/default behavior | 3 + 6 | [compatibility](runs/registered-compatibility/tests.toml) |

Focused tests cover local/parent changes, decomposition successor anchors,
append/prune and sibling phyllotaxy, real hook RNG and callback side effects,
post-hook attribute writes, mutated returned geometry, duplicate identities,
exceptions, unsupported coordinate/warning/constraint modes, and populated-cache
node lifetime. Arbitrary prototype callbacks execute on both first calls and
frame hits. Registered compatibility verifies the ordinary path remains usable
without the experimental API.

All six comparison cycles collect every detached candidate source node while
the populated cache is alive, clear its entries, then collect the cache object.
The generic PlantGeom test separately verifies reconstructed input-node weak
references. Peak entries are **772 / 161**. Reachable cache object size at horizon
3 is **1,329,134 B / 268,486 B**. After `empty!`, entries/counters are zero, while
dictionary capacity leaves **168,160 B / 10,720 B** reachable. These are
`Base.summarysize` object sizes, not allocation totals, RSS or VRAM. Long-duration
memory stability is not established.

## Bounded execution and reproducibility

All seven Julia children start through Kaimon parent session `35d42da5` and exit
normally with exit code 0, signal 0 and no timeout. Their complete elapsed times,
including imports and teardown, total **732.971 / 900 s**. The two performance
children run separately without another validation child competing with them.
Julia 1.13.1, Apple M3 Max, one Julia/GC/BLAS thread, ordinary O2 with inlining for
the comparisons; focused/compatibility checks use O0.

| Child | Elapsed seconds | Result |
| --- | ---: | --- |
| comparison | 247.733 | passed, initial exact comparison |
| comparison-final | 244.705 | passed, final exact comparison |
| focused | 54.351 | passed |
| focused-final | 55.671 | passed |
| focused-refined | 55.161 | passed |
| plantgeom-regression | 14.120 | passed |
| registered-compatibility | 61.230 | passed |

The final O2 child uses a 270 s soft / 330 s hard cap. Source guards, raw process
receipts, [drivers](drivers/) and the [locked temporary environment](environment/)
preserve the protocol. Environment source paths are rebased locally;
GeometryBasics, StaticArrays and Logging are exposed as already-locked direct
test dependencies. No dependency versions change. Absolute paths describe this
machine and must be rebased for another checkout, with Julia started via Kaimon.

The frozen input binary remains outside Git at the archive path recorded in
the comparison; it is not copied into this evidence folder. Its SHA256 is
`37a99ca55f44ce4f0918fa89785d81a6de4922ad8eeee7b05a8536d8f6db4667`.
The existing committed [historical reference](../perf3-view-2026-10-22/runs/comparison/comparison.toml)
has SHA256 `cfd54a2177ca1b65e2662f56e9f3ad40d3c3181e3e172515d3162f6983ab7fd7`.
The [validation protocol](drivers/validation-plan.md) distinguishes planned
dependency cases from the specific accepted receipts above.

Full package-wide visual/doc suites, the complete GL pipeline, rendering/FPS and
scientific visual inspection are not rerun here. A future performance prototype
should first test a persistent geometry view with explicit dirty generations
from growth events, so unchanged work can avoid repeated scanning/snapshotting.
Callbacks must retain their current execution contract unless a separate,
explicit replay-safe contract is demonstrated.
