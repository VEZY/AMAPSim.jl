# PERF-2: reduce status-adapter specialization during compilation

This experiment replaces the private status-initialization closure retained by
PlantSimEngine with `_StatusInitializer{T}`. Its six specification fields use
`Any`; the seventh original capture, the scheduling type `T`, remains a type
parameter. The callable passes the same objects, in the same order, to the
unchanged `_initial_model_status` implementation. Parameter resolution, seed
normalization, RNG creation, category selection and botanical kernels remain
in their existing owners.

The change keeps concrete FPA and callback capture types out of the retained
PSE source-adapter type. The botanical arithmetic and initialization path
remain the same.

## Diagnosis and limits of the trace

A separate cold Rauh stage-2 diagnostic records Julia's compilation trace.
The three largest `_materialize_lateral_branching_event!` specializations have
approximately 47,900-character signatures and recorded compile durations of
29.93, 25.03 and 23.30 seconds. A PSE execution-batch signature is approximately
114,300 characters. The trace also exposes materialization, hierarchy insertion
and dimension-refresh specializations with large nested runtime/parameter
types.

These observations motivate reducing retained type propagation. They do not
provide an additive allocation of the first public call's wall time: nested
compilation work and trace entries can overlap, and signature length is not
itself a runtime cost. The traced process is diagnostic evidence, separate
from the untraced before/after measurements. Warm CPU profiles from PERF-1
cannot attribute cold compilation costs.

## Public workload and timing protocol

The measured operation is the ordinary public call
`generate_plant(path; stage, seed=1, outputs=:none)`. Its timer includes FPA
reading/parsing, initial topology, model construction and `advance_to!` to
the requested virtual developmental horizon. It does not mean one outer step
per stage, calibrated physical time, or a continuation of the previous sample.
The default `StandardSampling`/`Xoshiro` engine is used. No prescribed random
tape or parity observer is installed in these performance runs.

Each profile and source revision has a separate fresh Kaimon-controlled child.
Measurements use Julia 1.13.1, normal compilation with `--compile=yes -O2`,
ordinary inlining, one Julia thread, one GC thread and one BLAS thread on the
same Apple M3 machine. Installed package caches remain present: a process-cold
sample is not a clean installation or a cache-free package load.

Package loading and harness inclusion have their own measurements. They are
not hidden in, or subtracted from, the public-generation timer. In particular,
source changes can affect package-cache work, so the generation result alone
must not be presented as complete time from process startup.

Stage 2 runs first, once as the process-first public call, followed by five
warm calls. Stage 3 runs afterwards in that same child, with one explicitly
primed first call and five warm calls. Every call starts with newly parsed
parameters, a new topology/model and a new RNG. Stage 3's first call is not an
independent cold-start measurement; it can still compile paths not encountered
at stage 2. A separately generated stage-1 result supplies a short-workload
state/output/geometry check without a claimed cold timing.

Full GC before a repetition, selected-state fingerprints, exact copied-RNG
serialization, output extraction, geometry/mesh checks, retained-size traversal
and report I/O are outside the public timer. Driver totals include these
controls and are not production-pipeline timings. Each timed phase evaluates
its target exactly once. Compilation and recompilation counters are reported
directly; neither is subtracted from wall time to manufacture a pure execution
time. Warm timing summaries require zero measured compilation/recompilation.

The harness can also measure the existing PERF-1 engine phases after public
priming. Those phases are explicitly labelled as primed, not process-cold.
The before/after production drivers in this lot set `engine_phases=false`;
their reported improvement concerns the public generation call.

## State and output gates

Before and after public output extraction, the harness checks a selected-state
fingerprint covering MTG structure and physical attributes, raw event traces,
developmental/branching ledgers, pending queue, horizon and copied RNG preview.
It also serializes the complete copied RNG and stores the exact bytes as hex,
their SHA-256 and type/version metadata. Neither check advances the live RNG.
RNG serialization comparisons are restricted to the same Julia version; these
bytes are not a portable scientific fixture format.

Each fresh repetition must match its first result. Before/after revisions must
also agree on selected state, exact copied RNG bytes and public output hashes.
Snapshot/event/summary extraction and the manifest must leave selected state
and RNG unchanged. Counts accompany the hashes so a faster but smaller
botanical workload cannot pass as an optimization.

Geometry is built through `build_geometry!(result; parameters=result.parameters)`
after public generation, outside its timer. Geometry-table rows and hashes,
materialized mesh vertices/triangles and canonical face-owner maps are compared.
The face-owner map length must equal the face count. Geometry must preserve the
architecture RNG state. These are CPU geometry/mesh gates, not GPU transfer,
renderer or visual-equivalence tests. The selected-state fingerprint does not
cover every PSE runtime cache; the check is not a new C++ parity claim.

## Measurement and validation status

All four untraced measurement processes finish with exit 0/signal 0 and no
timeout. Their drivers, flags, inputs, harnesses and dependency pins agree;
the only changed production source is `architecture_development.jl`.
Every public repetition has matching selected state, full RNG bytes, public
outputs, geometry and mesh signatures. The six short/medium/larger states
also match the retained PERF-1 state/output/geometry/mesh signatures.

The [raw comparison](performance-comparison.json) retains individual samples,
ranges, source hashes and package/harness load times.

| Profile | Stage | First public call s before → after | Compilation s before → after |
|:--|--:|--:|--:|
| rauh | 2 | 161.295 → 130.994 | 160.461 → 130.688 |
| rauh | 3 | 40.194 → 29.565 | 38.768 → 29.045 |
| merisier | 2 | 138.355 → 114.171 | 138.067 → 113.931 |
| merisier | 3 | 0.267 → 0.266 | 0.167 → 0.169 |

Only stage 2 is process-cold. Its measured compilation decreases by 18.55%
for Rauh and 17.48% for Merisier in this pair. Stage 3 is primed by stage 2.

Rauh package loading takes 4.405 s before and 8.807 s after, whereas Merisier
takes 3.039 s and 3.036 s. Harness inclusion takes respectively
0.436/0.291 s and 0.242/0.237 s. These separate costs remain visible; the
generation percentage is not a measurement of total process startup.

| Profile | Stage | Warm median ms before → after | Warm range ms before / after | Warm MiB before → after |
|:--|--:|--:|:--|--:|
| rauh | 2 | 210.09 → 98.86 | 159.48–482.38 / 93.48–108.06 | 157.27 → 156.17 |
| rauh | 3 | 533.78 → 453.47 | 520.90–1171.23 / 445.75–552.26 | 662.59 → 656.99 |
| merisier | 2 | 25.24 → 22.22 | 23.03–46.43 / 21.79–60.43 | 34.11 → 33.22 |
| merisier | 3 | 92.48 → 79.33 | 92.07–94.89 / 75.59–101.35 | 124.55 → 122.88 |

Each warm cell contains five independent fresh-state samples. Compilation
and recompilation are zero in all warm public measurements. Rauh stage 2 has
a broad pre-change timing range despite zero measured GC; the observed warm
median change is not promoted to a robust speedup estimate.


The focused candidate tests pass 128 assertions: 108 new checks for scalar,
function and dictionary specifications, independent per-plant RNGs, factory
ordering before an actual botanical draw, category callbacks, stable retained
adapter type and pre-initialization failures; plus 20 existing registry-owned
status checks. The performance-harness checks pass 19 assertions. These counts
are focused evidence, not a full-suite result.

The bounded C++/Julia shared-stream replays also pass after the change:

| Profile | Events | Uniform calls | Zero-draw shortcuts | Physical MTG records |
|:--|--:|--:|--:|--:|
| Rauh stage 2 | 219 | 414 | 308 | 773 |
| Merisier stage 2 | 123 | 229 | 108 | 401 |

Both reach the requested stage without a first mismatch and match final MTG
state against the unchanged independent C++ reference. Their generic
`completed=false` marks bounded diagnostic scope; `requested_stage_completed`
is true. Recorded uniforms, zero-draw shortcuts and native final-state fields
are also independently rechecked from retained reports. Event fields are
compared online by Julia; this external audit only rechecks their counts
because actual event rows are not retained. The
[independent audit](independent-comparison-audit.json) records 1,069 checks and
their limits. Replays use normal compilation with `--compile=yes -O0
--inline=no`, separate from the optimized performance measurements, and finish
with exit 0/signal 0 and no timeout.

The complete package suite is **not validated** in this lot. An interpreted
`--compile=min -O0` attempt was interrupted after over seven minutes without
a global result. One normal `--compile=yes -O0 --inline=no` attempt reached its
600-second deadline and needed a hard stop after SIGTERM. The termination stack
is inside LLVM code generation reached from `test-deterministic-replay.jl:127`
through `replay_microplant` and `_process_apical_growth_event!`. This identifies
the location at termination; it does not attribute the entire duration or
establish a regression against an unmeasured full-suite baseline. No assertion
count or global pass/fail result is inferred from partial execution. The
[validation outcomes](validation-outcomes.json), raw termination log and process
receipts retain both attempts. Focused tests and the separately completed
bounded profile replays are the accepted semantic evidence for this change.

Historical fixtures, replay helpers, dependencies and earlier evidence are
preserved; the
[preservation check](preservation-check.json) compares all 1,202 initially
tracked files, with only the production source and roadmap intentionally changed.

Timing entry points require Julia 1.11 or newer because the harness reads the
compilation fields of `@timed`. The non-timing tests retain a Julia-1.10-compatible
gate: they exercise fingerprints/RNG records and verify that unsupported timing
entry points reject before generation. This is an API compatibility distinction,
not a claim that a Julia 1.10 execution has already been performed in this lot.

## Interpretation and future work

There is one process-cold sample per profile and source revision. It supports
a local diagnostic comparison, not a confidence interval, broad causal claim
or portable compilation budget. Five warm samples describe observed medians
and ranges within those processes; machine load, GC, caches and sequential
before/after order remain possible confounders. Allocated bytes describe
allocation volume, not retained memory or peak RSS.

Follow-up measurements can repeat independent cold starts, inspect the
remaining ordinary and diagnostic specializations, complete the global-suite
validation and test a separately reviewed regression budget. Other candidates, larger leafy
plants, long-lived continuation, coupling callbacks, GPU upload, rendering,
interactive latency and cancellation remain separate work. This lot does not
claim exhaustive AMAPSim performance or scientific parity.

## Reproduction

Use a Kaimon-controlled child with the resolved test project and the flags
above. The ordinary workload driver is [run-production.jl](run-production.jl),
which uses [the public-call harness](../../../benchmark/perf2_compilation.jl).
The before engine matches `5504859` (measurement tooling only), and the after
engine matches `ec3eda4`. Save this evidence driver outside the checkout before
switching revisions, and use the identical saved driver for both. The retained
source hashes specify the measured bytes, including uncommitted evidence files
at measurement time.
Set `AMAPSIM_PERF2_PROFILE` to `rauh` or `merisier` and
`AMAPSIM_PERF2_OUTPUT_DIR` to a new directory. Preserve the pinned input FPA
bytes and dependency/source metadata for each revision. The driver writes
stage-2/stage-3 timing reports and a stage-1 state check.

The separate diagnostic driver is [trace-before.jl](trace-before.jl).
[run-status-tests.jl](run-status-tests.jl) and
[run-harness-tests.jl](run-harness-tests.jl) run the focused gates.
[run-full-tests.jl](run-full-tests.jl), [replay-rauh.jl](replay-rauh.jl) and
[replay-merisier.jl](replay-merisier.jl) provide the broader validation paths.
The process controller requests termination after 600 seconds for each
performance profile and the complete suite, 240 seconds for each bounded
replay; the global-suite timeout needed SIGKILL after a SIGTERM grace period.
Each performance case has a 360-second soft budget checked between repetitions.
Fast test drivers use `--compile=min -O0`; replay flags are stated above.
Raw case reports, exact RNG records, source/dependency pins and process-control
receipts are retained beside this document. The full compilation trace and
transport files remain in the external validation archive, with a
[pinned trace summary](trace-summary.json) retained here. No expected reference
is regenerated for acceptance.
