# PERF-3: temporary view construction and attribute copies

The disposable geometry view now stages each organ directly in a fresh, unbound
`MultiScaleTreeGraph.ColumnarAttrs`. The node constructor binds this container
without copying every attribute into a second dictionary. Dropping the capacity
pre-scan also avoids scanning column presence solely to size a dictionary.
Known-root ID allocation avoids repeatedly walking the temporary parent chain.
All filtering, augmentation and deletion remain before binding. No source node
container is reused; arbitrary attributes and shallow mutable payload identity
are preserved. There is no new dependency, public API, persistent cache or
partial reconstruction mechanism.

The reference is `fddd2ac88183ac92d6ad67ed7f989f1e2b2ebe33`. Production and
45 candidate-neutral regression assertions are committed as `159df72`.

## Validation and scope

The 45 new assertions passed on the unmodified reference before the optimization.
They cover attribute presence, explicit missing/nothing, arbitrary payloads,
container isolation before and after binding, multi-plant fresh IDs, later-organ
Euler aliases, exact raw geometry, source immutability and complete RNG state.
Via Kaimon, all **3,138 assertions** across ten affected test files pass in a
103.411 s child (240 s cap), and **149 controller assertions** pass in 51.779 s
(180 s cap). Correctness children ran concurrently; these durations are process
budget receipts, not performance comparisons. Full A/B runs alone.

## Exact reconstruction A/B

All **104 pairs match exactly**: botanical state, geometry objects, persisted
attributes, geometry tables, raw per-owner meshes, merged meshes and owner order,
and complete serialized geometry RNG bytes. The independent
[audit](audits/view-comparison-independent.json) passes **2,884 checks**, including
26-scene repeatability, frozen/preparation/source guards and exact committed
candidate/reference blobs. All **78 warm pairs / 156 timing records** have zero
compilation and recompilation. The entire Kaimon child completes in **252.217 s**
under the **420 s cap**, without signal or timeout (soft measurement budget 360 s).
The driver reports 251.967 s including its initial imports; module-include clock
244.009 s and comparison clock 242.682 s have narrower scopes. The harness import
counter is not a separate fresh-process startup measurement.

Warm positive horizons, **36 pairs per profile**, median milliseconds:

| Profile | Reference | Candidate | Horizon 3 reference → candidate |
| --- | ---: | ---: | ---: |
| Rauh | 10.341 | 10.003 | 45.615 → 41.313 |
| Merisier | 2.703 | 2.479 | 8.909 → 8.506 |

Median individual paired time reductions are **3.907% / 4.195%**. Some pairs
are slower (minimum reference/candidate ratios 0.817× / 0.663×); only one process
and three repeats per horizon were used. This supports modest gains on these
workloads, without establishing a uniform speedup or a compilation improvement.

**Every positive-horizon warm pair allocates fewer bytes.** Median paired byte
reductions are **4.645% / 3.436%**. Allocation counts slightly increase: median
paired increases **0.329% / 0.356%**. Fewer bytes and fewer allocation events are
different measures here; the optimization mainly saves the extra attribute
container's storage, while fresh unbound containers still have an allocation cost.

| Profile | Allocated bytes, before → after | Allocation count, before → after |
| --- | ---: | ---: |
| Rauh | 10,748,568 → 10,208,040 | 148,434.5 → 149,273 |
| Merisier | 2,064,320 → 1,993,392 | 28,205 → 28,266 |

These pooled medians do not equal the median of individual percentage reductions.
Per-horizon, compiler, GC and priming records are retained in
[comparison.toml](runs/comparison/comparison.toml).

The protocol reuses 26 frozen incremental scenes, seed 1, horizons `0:0.25:3`,
Rauh then Merisier. Each pair reconstructs fresh detached copies, `Xoshiro(0)`,
eight internode sides and uncapped ends; a priming pair precedes three warm pairs
per horizon, in alternating order, with first-divergence termination. The baseline
is byte/SHA pinned and loaded as **four** renamed functions, including the old
attribute copier; 74 shared declarations must retain identical normalized ASTs.
This ensures the reference does not silently call the optimized copying helper.
Both sides retain the prior neutral-Euler adaptation and axial selector.

The timing covers `build_geometry!` only. Copies, fingerprints, mesh materialization,
merging and report I/O are outside it. Cold priming/import/compiler counters remain
separate; wall time is never estimated by subtracting compiler time.
Julia 1.13.1, Apple M3 Max, one Julia/GC/BLAS thread, normal `-O2` and inlining.
PlantGeom main `2933d88` has source byte-identical to registered 0.20.0;
MultiScaleTreeGraph is 0.16.0, PlantSimEngine 0.15.1. No unreleased dependency
change is required. AMAP retains its published dependency and Euler adaptation.

## Diagnostic probes and limits

Before production edits, read-only probes isolated copying, representative
attachment and actual horizon-3 view topology. The independent audit passes
90 checks. Copying alone allocates more without pre-sizing, whereas copy plus
attachment saves the second dictionary clone. On the 772/161 selected Rauh/
Merisier products, constructor-only median allocated bytes decrease from
6,582,736 to 4,339,280 and 1,230,752 to 821,968. These are microprobe measurements,
not complete reconstruction or frame latency. Known-root ID timing is mixed
and has no independent allocation benefit; no standalone speedup is claimed.

The staging dictionary capacity changes the internal column/key iteration order
in all six real-state attribute probe cases. Values, key presence and payload
identity still match; the construction probe sorts keys and cannot establish
order equality. The complete geometry A/B, including geometry tables and raw
owner meshes, is the acceptance test. The copy helper does not alter source
attribute containers. Code depending on disposable view dictionary iteration
order is outside this qualification; built-in aliases and existing custom
prototype tests pass.

The initial attribute probe failed before measurements because a docstring was
placed directly above `using`. Its original source and failure log/receipt are
retained separately; the header-only correction then passes. Failed setup is
excluded from every metric. No biological ensemble or new calibration is run.

This is a focused reconstruction and lifecycle qualification, not a new unfiltered
package suite, rendered comparison, FPS measurement, VPalm qualification or
long-duration RAM/VRAM test. No display latency gain is inferred. PERF-3 remains
open for those checks and a separately scoped partial-reconstruction design.

## Evidence and reproduction

Production/test commit: `159df72`; independently pinned benchmark: `5b67e05`.
See the [artifact inventory](selected-artifacts.json),
[run/environment receipt](audits/collection-receipt.json),
[probe audit](audits/probe-audit-independent.json) and
[diagnostic close audit](audits/diagnostic-close-audit.json).
The successful diagnostic children took 40.069 s (profile), 8.027 s (attribute),
7.819 s (construction), 9.108 s (baseline tests); the excluded setup failure took
1.282 s. All processes are closed, under their declared caps. Source guards were
checked at diagnostic close before production edits; final tests/comparison guard
the candidate. No new Julia process was started outside Kaimon.

The [comparison driver](drivers/compare.jl) calls the retained
[benchmark](sources/candidate-perf3_geometry.jl) with explicit baseline revision
and SHA. Use the [manager](drivers/manage-run.py) through an inspected project
session in Kaimon; it owns the child deadline and records close status. Adapt
captured absolute source/environment paths when replaying elsewhere. The frozen
binary remains in the local archive (3.7 MiB); its complete hash/preparation receipt
is delivered. `prepare_inputs` in the previous benchmark can regenerate it; no
new simulation was needed for these measurements. Exact serialized RNG byte
comparisons require the same Julia version.

The measured Project/Manifest are retained separately from the package workspace
and test Project. The latter uses the original Julia workspace; its zero-byte
versioned test Manifest is retained as observed, not presented as a resolved
standalone environment. See the [environment inventory](audits/environment-inventory.json).
The reference retrieval emits the previously observed Julia 1.13 world-age
warning; it is loaded only in fresh children and geometry calls use `invokelatest`.
There is no production method replacement or alias installed in normal package use.

Next bounded work is to remeasure the complete interactive pipeline with this
change and check repeated-frame memory/cadence, before designing broader partial
reconstruction. PlantGeom retains scientific geometry dependencies/invalidation;
the rendering extension retains visual buffers and display cadence.
