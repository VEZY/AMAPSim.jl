# PERF-1: production Rauh/Merisier CPU baseline

This baseline measures the ordinary Julia engine, independently of the PAR-3
shared-stream diagnostic. The same authentic, unchanged FPA files are used,
with seed 1, StandardSampling/Xoshiro, Float64, and `outputs=:none`. No replay
observer, prescribed random tape, external model or geometry simplification is
injected. Event traces and the developmental-site ledger remain enabled.

The measured growth operation is `advance_to!(fresh_model, stage)`: one outer
PlantSimEngine execution to the requested virtual developmental horizon. It is
not `run!(...; steps=stage)`, calibrated physical time, or a continuation of the
previous sample. Stages 1, 2, 3 are three declared workload sizes per profile;
node/event/mesh counts describe their actual scale.

## Protocol

The final measurements use Julia 1.13.1 on Apple M3, normal compilation with
`--compile=yes -O2`, ordinary inlining, one Julia thread, one GC thread and
one BLAS thread. A fresh Kaimon-controlled child is used for each profile;
children run sequentially. Existing installed package caches are present:
"cold" means first case in a new process, not a cache-free installation.

The stage 2 case runs first. Package loading, harness loading and each first
phase report their own wall/compilation times. Stages 1 and 3 run afterwards;
their first passes are priming in the same process, not independent cold starts.
`@timed.compile_time` and recompile time are reported directly; they are not
subtracted to invent a pure simulation time. Warm samples are accepted only
with zero measured compilation/recompilation. Compilation-timing fields require
Julia 1.11 or newer; the default tests keep their non-timing checks on Julia 1.10.
See [Julia's timing API](https://docs.julialang.org/en/v1.11/base/base/#Base.@timed).

Every timing phase has one evaluation. Each of five warm growth repetitions
starts with fresh parameters, topology, model and RNG. Full GC runs before a
repetition, outside its timed phases. Selected MTG structure/physical attributes,
raw events, developmental/branching ledgers, queue, horizon and a copied RNG
preview form a canonical signature after timing. Output signatures are also
checked. Public extraction must leave the selected state unchanged. Hashing,
retained-size traversal, GC before samples, report I/O and harness/provenance
compilation are excluded from phase timings. Driver totals include these
controls and are not production-pipeline performance figures.

Separate phases cover parameter parsing, initial topology, model construction,
growth, public snapshot/event/summary tables and manifest extraction. Geometry
construction uses the parameter-aware public API on another freshly grown
plant. Three warm geometry repetitions and three warm headless mesh repetitions
are measured, plus their first calls. Mesh materialization/fusion and CPU buffer
copies are separate. All coordinates, triangles and canonical face-owner maps
must match across fresh mesh repetitions; the map length must equal triangle
count. Botanical signatures are checked before/after materialization.

The uninstrumented measurements finish before sampled CPU/allocation diagnostics
start. Those diagnostics use fresh plants and verify the same selected state.
CPU stack counts are inclusive and overlap. Allocation sampling uses probability
0.001 per allocation; sampled sizes/types/stacks identify candidates, not an
exact accounting or a measured speedup. Sampler timings are excluded from the
baseline. No implementation optimization is included in this lot.

Measured counts describe the ordinary RNG workload. Merisier stage 2 has 55
events here; the prescribed PAR-3 shared stream has 123. Each benchmark repetition
uses the same production workload rather than forcing the shared-stream result.

## Interpretation and remaining scope

Allocated bytes are temporary allocation volume, not peak memory. Retained
state/mesh sizes use `Base.summarysize` outside timing, not process RSS. A prior
sample can remain referenced until its replacement; peak RSS and sustained GC
behavior require a separate lifecycle experiment. Signatures check the selected
state and outputs, not every internal runtime cache or C++ scientific parity.

These are single-machine diagnostic medians/ranges, with five growth and three
geometry/mesh warm samples. They establish no statistical confidence interval,
portable regression budget, or real-time guarantee. The FPA examples here have
no developed Leaves. Large leafy scenes, long-lived continuation, GPU upload,
rendering, interactive latency and cancellation remain for UI/PERF-3. PERF-1's
broader rendering scope remains open in the roadmap.

An initial Rauh pilot used the first harness version. It completed but is
excluded from final acceptance: its signature could remap a scheduler ordinal
as a node ID and prewarm the first public extraction. The final harness fixes
both, includes physical dimensions, and reruns all sizes. An initial fast-test
driver had a quoting parse error; it is preserved as an excluded attempt and
was corrected before the accepted tests. No measured production sources,
dependencies, historical fixtures or historical evidence are changed.

## Reproduction

Start/connect a Kaimon session for the checkout's resolved test environment.
Use Kaimon to launch a fresh child with the flags above and
`dev/evidence/perf1-2026-10-21/run-rauh.jl`, then `run-merisier.jl`. Set
`AMAPSIM_PERF1_OUTPUT_DIR` to a new output directory for each invocation.
The report writer refuses to overwrite existing reports. Apply a hard deadline
from the controlling Kaimon process; this run used 480 seconds for Rauh and 600
for Merisier, including optional post-baseline profiles. Each growth case also
has a 300-second soft budget checked between phases. Do not run timing children
in parallel. The short `run-harness-tests.jl` driver validates the tooling
separately with `--compile=min -O0`.

`summary.json` contains individual samples, min/median/max values, workload
counts, fingerprints and process outcomes. Raw case reports, mesh reports,
sampled profiles, Kaimon process receipts and resolved source/manifest hashes
are retained beside it. The external archive retains all pilot/transport files.
The exact harness measurement revision and SHA are recorded; subsequent changes
are the Julia 1.10 test gate and evidence/roadmap, not measured engine changes.

## Measured warm baseline

All values below are medians. Individual samples and ranges remain in `summary.json`.

| Profile | Stage | Events | Nodes | Growth ms | Growth MiB | Allocations | Geometry ms | Mesh merge ms | CPU copy ms |
|:--|--:|--:|--:|--:|--:|--:|--:|--:|--:|
|rauh|1|29|194|13.56|21.63|88,398|13.03|0.181|0.007|
|rauh|2|219|1079|100.99|154.27|651,885|82.47|0.634|0.023|
|rauh|3|908|4097|491.10|659.59|2,966,690|345.56|2.603|0.068|
|merisier|1|22|111|9.59|10.47|47,549|10.40|0.176|0.006|
|merisier|2|55|160|22.38|28.85|101,979|17.61|0.183|0.006|
|merisier|3|199|745|86.10|119.29|482,248|67.56|0.506|0.008|

All warm phase compile/recompile measurements are zero. All six growth cases,
six geometry cases and six mesh cases complete, with repeated state/output/mesh
signatures matching. Both measurement processes exit 0/signal 0 without timeout.

## New-process first stage 2 growth call

| Profile | Package loading s | First growth call s | Compilation within growth s | Warm growth ms | Retained state MiB |
|:--|--:|--:|--:|--:|--:|
|rauh|3.785|129.694|129.351|100.99|3.414|
|merisier|3.082|127.762|127.401|22.38|1.020|

Loading and first growth are separate measured operations, not an end-to-end
application startup benchmark. Driver/harness compilation is recorded separately.
First growth allocations include compiler work and must not be compared with
warm simulation allocation volume as though they represented the same operation.

## Optimization priorities proposed for PERF-2

1. **Initial compilation and specialization control.** The first stage 2 growth
   call spends 129.35s/127.40s in measured compilation (Rauh/Merisier), while
   warm growth takes 101.0ms/22.4ms. Keep a worker alive and evaluate bounded
   precompile workloads for both profiles and representative shapes. Measure
   type-specialization growth around organ insertion, callbacks and parameter
   tuples before changing representation or adding inference barriers. Stage 3
   Rauh still adds compilation after stage 2, so warming only one small plant
   is insufficient. Prewarming amortizes latency; it does not prove reduced
   compilation work. Exact compiler attribution needs a separate trace.

2. **Growth allocations and repeated axis work.** Rauh stage 2 allocates 154.27MiB
   across 651,885 allocations for a 3.414MiB retained state; stage 3 allocates
   659.59MiB. The warmed CPU sample reaches the transactional bud `deepcopy`
   at architecture_development.jl:5026, full-axis dimension updates at 2373,
   delayed-branch scans at 3543 and PSE `add_organ!` at registry_topology.jl:1413.
   Rauh's respective sampled flat entries are 43,32,16,54; they are inclusive
   overlapping stack counts, not disjoint time shares. The same paths appear
   in Merisier's smaller 96-snapshot diagnostic. Allocation samples also expose
   large boxed parameter/lateral-production values in branch planning.
   First prototype an ownership-safe bud-state copy and narrower parameter
   access; then evaluate reusable per-axis indexes and updates limited to
   dimensions affected by new tests. Preserve transaction abandonment, mutable
   array isolation, reverse-count dimensions and every stochastic draw.
   PSE registration/binding batching is a separate candidate requiring its
   own lifecycle validation; these samples do not establish a causal speedup.

3. **Incremental geometry before CPU mesh-copy tuning.** At stage 2 the source
   geometry reconstruction costs 82.47ms/17.61ms; materialization/merge costs
   0.634ms/0.183ms and buffer copies 0.023ms/0.006ms. At Rauh stage 3 geometry
   costs 345.56ms versus 2.603ms for merge. Track changed axes/organs, reuse
   geometry prototypes where valid, and publish geometry at an independent
   display cadence. Measure the complete requested geometry pipeline after
   each prototype; preserve coordinates, faces and owner identity. GPU upload
   and renderer costs remain to be measured on an actual UI path.

Public extraction is a lower priority on these workloads: snapshot/events/
summary plus manifest cost roughly 8.1ms for Rauh stage 2 and 1.8ms for Merisier.
Requesting outputs only when needed can help an interactive application;
the existing internal event trace/ledger must retain their contracts.

Each implementation candidate should be compared on the same workload hashes,
compiler/runtime environment and fresh states, including complete production
pipeline measurements. Re-run the bounded botanical/RNG/state checks and mesh
hash checks. Establish an improvement from measured before/after results before
setting any regression or real-time budget. No speedup is promised by this
baseline and no production optimization has yet been implemented.

## Provenance and validation closure

Both final measurement children and the final fast-test child exit 0/signal 0
without timeouts. The final tooling test passes 34 assertions; the earlier
pre-gate run is the same test coverage, not additional unique assertions.
Julia 1.10's timing test is statically skipped because its `@timed` lacks the
compilation fields; that Julia version was not executed in this local run.

The actual workspace manifest is the package-root Manifest.toml, whose SHA256
and registered package trees are retained in `resolved-environment.toml`.
PlantSimEngine 0.15.1, MultiScaleTreeGraph 0.16.0 and PlantGeom 0.20.0 match their
registered source trees. Raw `Pkg.dependencies()` reports the local AMAPSim
source relative to the active test project; it is retained as such. The
manifest's local `path="."`, anchored to the actual manifest directory,
and the loaded `pathof(AMAPSim)` both identify the measured package root.
Production files and all auxiliary benchmark sources are hashed independently
before each final child and verified unchanged afterwards.

An independent retained-data audit passes 1,429 checks over 88 files, including
recomputed statistics, input/source preservation, zero warm compilation and
registered source-tree hashes. It checks retained hashes and the runtime
attestations; raw Julia objects and mesh buffers are not serialized for Python
to recompute their fingerprints. Retained `summarysize` values vary in Rauh stage 1
and Merisier stage 2 despite stable selected state/outputs; the individual values are
preserved rather than treated as invariants. The existing 1,151-file snapshot
is retained externally: 1,150 existing files remain byte-identical, and the only
existing modified file is ROADMAP.md. All implementation additions in this lot
are opt-in benchmark tooling and its fast tests.

The retained driver files contain the exact original local FPA paths. When
reproducing from another checkout, resolve those same fixture paths under
`pkgdir(AMAPSim)` (or call `AMAPSimPerf1.run_case` directly), choose a new output
directory, and retain the new input/driver hashes with that run.
