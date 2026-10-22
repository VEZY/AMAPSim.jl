# PERF-3: axial selection and local-mesh reuse experiments

Geometry reconstruction now selects parent-axis organs without visiting nested
axes. It reuses the existing private AMAP traversal, generalized to a tuple of
symbols, rather than introducing a new MTG traversal API or persistent cache.
Production change: `34f2079`, against `1e06d80`; bounded benchmark pinning: `d189065`.
Package API, dependencies, geometry types, organ order and RNG behavior are preserved.

## Selection and validation

The former selector traversed each entire axis subtree, then climbed parent
chains to recover organ ownership. The optimized selector stops at nested
`:Axis` nodes, regardless of their incoming link. It keeps `+` leaves belonging
to the parent axis, intermediate/compressed levels and existing final sorting.
Activity, scaffold checks, missing-index errors and duplicate-index node-ID ties
remain unchanged. Non-axis input retains the former validation, including the
error for an orphan organ. No cache invalidation mechanism is added.

The read-only [probe](drivers/axial-probe.jl) compared the former route, this
mixed-symbol helper and generic MTG `traverse!`, before production edits. All
26 frozen scenes preserve exact organ identities/order. Median selector times
in milliseconds are 0.203 → 0.120 for Rauh and 0.0303 → 0.0218 for Merisier.
At horizon 3, visited-node totals drop from 11,997 → 4,658 and 1,794 → 814.
These timings cover selection alone; they are not full reconstruction gains.
A generic MTG helper was unnecessary. The probe separately records the existing
MTG depth/cache discrepancy; this lot does not modify MTG or rely on that cache.

Kaimon validation passes **3,093 focused assertions** across nine affected test
files, including the new independent parent-chain oracle, single/mixed symbols,
activity/scaffolds/errors, compressed topology, cache mutations and global RNG.
Elapsed: 123.739 s, under 240 s. The **149 controller assertions** also pass,
including incremental/direct simulation, detached frames/history, geometry and
complete RNG guards: 62.270 s, under 180 s. These are focused checks, not a new
unfiltered global package suite or visual qualification.

## Exact reconstruction A/B

The [driver](drivers/compare-axial.jl) uses the previous frozen incremental
26-state dataset, seed 1 and horizons `0:0.25:3`. No biological ensemble or new
trajectory is generated. Fresh detached copies receive `Xoshiro(0)`, eight
internode sides and uncapped ends. One priming pair per horizon precedes three
warm pairs with alternating call order; execution stops at the first difference.

Julia 1.13.1, Apple M3 Max, one Julia/GC/BLAS thread, ordinary `-O2`/inlining.
PlantGeom `2933d88` has `src/*.jl` byte-identical with registered 0.20.0; no
unreleased dependency is required for the production change. Both sides retain
the already optimized neutral-Euler path, isolating this selector change.
Three renamed functions load from the saved, SHA-pinned reference, leaving
production functions intact. Shared architecture code uses the candidate
single-symbol helper on both sides; that equivalence is separately tested.

All **104 pairs match exactly**: botanical state, geometry objects, persisted
attributes, geometry tables, raw per-owner meshes, merged meshes/owners and
complete serialized geometry RNG bytes. The independent
[audit](audits/axial-comparison-independent.json) passes **1,777 checks**,
including 26 preparation receipts, repeated-scene equality, source guards,
reference/candidate Git blobs and the registered PlantGeom source comparison.
All **78 warm pairs / 156 geometry timing records** have zero compilation and
recompilation counters. The comparison clock is **250.061 s from module include**,
excluding initial driver imports; the Kaimon parent enforces a 420 s process cap.
The process exits cleanly without timeout or signal.

Warm nonzero horizons, 36 observations per profile, **median milliseconds**:

| Profile | Reference | Candidate | Horizon 3 reference → candidate |
| --- | ---: | ---: | ---: |
| Rauh | 10.500 | 10.872 | 46.235 → 44.176 |
| Merisier | 2.671 | 2.654 | 9.535 → 9.363 |

The pooled Rauh median regresses slightly. Median individual paired speedup
ratios are 1.032× / 1.029×, but some pairs are slower (minimum ratios 0.779× /
0.730×). These small, mixed timing differences come from one process and few
repeats per horizon; they do not establish a uniform speedup.

Allocated bytes decrease in **every positive-horizon warm pair**. Median paired
reductions are **1.924% Rauh / 1.493% Merisier**, with allocation-count reductions
3.122% / 2.246%. Absolute pooled medians are:

| Profile | Allocated bytes, before → after | Allocation count, before → after |
| --- | ---: | ---: |
| Rauh | 10,902,080 → 10,658,832 | 153,145 → 148,424.5 |
| Merisier | 2,095,600 → 2,064,320 | 28,847 → 28,205 |

Copying, fingerprinting, mesh materialization/merging and I/O are outside the
geometry timer. Raw per-horizon/GC/compiler/allocation records are retained in
[comparison.toml](runs/comparison/comparison.toml). No new display/FPS or complete
frame-latency gain is inferred.

## Local-mesh reuse: measured, not installed

A separate [read-only experiment](drivers/local-mesh-probe.jl) tested local
extrusion reuse after full reconstruction, keeping world transforms evaluated.
It builds each frozen scene once and samples 24 default two-ring tubes under
original, translated and quarter-turn poses. All **216 sampled ordered-mesh
comparisons** are exact; their timing counters show zero compilation. Scene
preparation has cold compilation, recorded separately. Full experiment:
43.167 s, under 180 s. Its [independent audit](audits/local-mesh-independent.json)
passes **78 checks**. RNG digests match prior validated candidate records;
this is not a cache-vs-rebuild custom-hook RNG qualification.

A 256-entry LRU simulation finds 3,579 hits among 3,706 eligible Rauh requests
and 777 among 880 Merisier requests. These counts include within-scene duplicate
shapes. “Matches previous scenes” in the raw report means a cumulative union
of all earlier scenes, not immediate-previous-frame reuse.

High reuse alone is insufficient for these small tubes. The conservative
value-snapshot key costs about 0.542 µs; median paired savings from reusing only
the local mesh are 0.458 / 0.375 µs. After key construction, median net savings
are already **−0.1245 / −0.1255 µs**, before lookup, eviction or invalidation.
The experiment therefore does not justify installing this cache on the default
profiles. It does not evaluate cheaper keys or larger curved/leaf meshes.
The exploratory [design](experiments/local-mesh-reuse-design.md) is retained as
an experiment, not an implemented API or a second roadmap.

## Next bounded work and provenance

The sampled [Rauh](runs/geometry-profile/rauh-profile.txt) and
[Merisier](runs/geometry-profile/merisier-profile.txt) profiles still point to
geometry-view construction, columnar attribute copying/node insertion and
PlantGeom reconstruction. Profile a targeted reduction there before a broader
partial-reconstruction cache. Preserve dependency ownership in PlantGeom,
scientific invalidation/RNG order and visualization-only GPU/display cadence.
No new wind model, partial reconstruction, VPalm qualification or rendered
C++ comparison is claimed here.

All six Kaimon children exit cleanly. The first three diagnostics run before
production edits; their source guards were checked at close. Tests and the final
comparison guard the candidate sources. See the
[validation receipt](audits/validation-receipt.json) and
[artifact inventory](selected-artifacts.json). The frozen binary is reused from
the local archive; its hash/generation receipt is delivered, and the preceding
benchmark can regenerate it. Captured environments retain historical local
source paths; adjust those paths when replaying in another checkout. The test
Project/Manifest represent the original Julia workspace, not a new standalone
resolved test environment. Reference retrieval emits the previous benign Julia
1.13 world-age warning; geometry calls use `invokelatest` in fresh children.
