# PERF-2: a bounded apical-bud copy optimization

The targeted copy reduces the measured cost of preparing transactional bud state.
In these before/after process pairs, warm real-growth medians decrease by
**16.3–24.7%**, while growth allocation volume decreases by only **0.28–0.35%**.
The much larger micro-copy gain is reported separately. These are descriptive
results from one process per profile/revision and three warm samples per case,
not a portable speedup guarantee or completion of PERF-2.

## Source and ownership contract

The baseline commit is `b0615ffa676c7da6a20d8dd735ad7afe25d6fd3e`; production
candidate commit is `1ea64c12eda8cf0326a222513dda5a4bcf3e5118`. The identical driver bytes
are recorded in `195fd70bf5eacaa1d93879c4d57203a933fe9bfe` and the run receipts.
The accepted candidate architecture-source SHA-256 is
`6c0f9ebf300fa884b69572463d23e19a19a3a2209d7dc957d6d33b1ec0f46fe7`.

The growth-event preparation now calls a private copy operation instead of its
generic `deepcopy`. The optimized path requires `isbitstype(T)` for the clock.
It copies all seven mutable vector fields into storage isolated from the source,
and preserves the legal alias between the two Float64 history vectors. Nested
immutable records are shared as values. Other clock types, including BigFloat,
retain the complete `deepcopy` fallback. No public sampler, botanical law,
parameter, event priority, RNG draw order or historical reference outcome is
changed.

The [static review](audits/copy-candidate-static-independent.json) passes 75
checks of the then-external candidate. It is a dated source review, not a runtime
or performance result. Dedicated tests compare every copied field and raw ID,
exercise mutable histories and deliberate aliases, cover the generic-clock
fallback, and compare real cycle preparation with the old candidate plus copied
RNG. The injected failure occurs before materialization; this work does not
claim rollback of every possible later MTG/PSE failure.

## Real-growth measurements

[run-measurements.jl](run-measurements.jl) reuses the unchanged PERF-2 harness and
its pinned PERF-1 owner. Every public call is ordinary
`generate_plant(path; stage, seed=1, outputs=:none)` on the authentic unchanged
Rauh/Merisier FPA, with StandardSampling/Xoshiro. No prescribed random tape or
parity observer is installed in the performance workload.

The four Kaimon-controlled children run sequentially, with Julia 1.13.1,
`--compile=yes -O2`, ordinary inlining and one Julia, GC and BLAS thread.
Existing package caches remain present. Stage 2 is the process-first public
workload. Stage 3 follows in that child and is primed. Each stage has one first
public call and three warm public calls, then one phase pass and three warm
phase passes after public priming. Every repetition builds fresh parameters,
topology, model and RNG; advancing an already-grown plant is not a sample.

The public timer includes FPA parsing, topology, model construction and growth.
The separate growth-phase timer covers real `advance_to!` on another fresh model;
its parsing and construction have their own phase timings. Pre-sample GC,
fingerprints, complete RNG serialization, output extraction, retained-size
traversal and report I/O are outside those timers. GC occurring during a timed
operation remains included and is reported. Optional full geometry and mesh
reconstruction are disabled; ordinary dimensional updates remain inside growth.

Each child has a 330-second soft budget after inclusion and a parent-controlled
360-second hard deadline including loading. The second stage receives the
remaining driver budget. All four measurement processes close with exit 0,
signal 0, no timeout and unchanged source/driver receipts. All performance
children had closed before final functional tests and replays began.

The following values are medians of three warm repetitions; MB means 1,000,000
bytes of temporary allocation, not retained memory or peak RSS. All warm public
and growth samples have zero measured compilation and recompilation.

| Profile | Stage | Public warm ms before → after | Growth warm ms before → after | Growth allocated MB before → after | Growth allocations before → after |
|:--|--:|--:|--:|--:|--:|
| rauh | 2 | 99.938 → 76.615 | 92.054 → 71.438 | 160.712 → 160.150 | 651,885 → 635,667 |
| rauh | 3 | 440.099 → 361.172 | 460.637 → 385.447 | 685.864 → 683.548 | 2,966,690 → 2,898,944 |
| merisier | 2 | 23.421 → 16.778 | 18.059 → 13.633 | 29.435 → 29.338 | 101,975 → 99,169 |
| merisier | 3 | 79.274 → 59.737 | 76.453 → 57.546 | 123.434 → 123.088 | 482,255 → 471,321 |

These measured growth medians correspond to decreases of 22.4%/16.3% for Rauh
stages 2/3 and 24.5%/24.7% for Merisier. The public medians are a different scope;
the simulation column is not obtained by subtracting parsing or compilation.
The [independent timing summary](audits/production-timing-summary-independent.json)
retains individual ranges and allocation counters. The raw reports are in
[before-rauh](runs/before-rauh/stage2.toml),
[after-rauh](runs/after-rauh/stage2.toml),
[before-merisier](runs/before-merisier/stage2.toml) and
[after-merisier](runs/after-merisier/stage2.toml), with stage-3 reports beside them.
Three samples and fixed process order provide no confidence interval, cross-machine
regression budget, sustained-GC result or real-time guarantee.

## First calls and loading remain separate

`@timed.compile_time` covers Julia compilation, including inference and codegen;
it is not isolated LLVM time. It is reported directly and never subtracted from
wall time to manufacture pure simulation time. Only stage 2 is process-first;
stage 3 can compile additional paths after prior workloads.

| Profile | Stage | First public wall s before → after | Compilation s before → after |
|:--|--:|--:|--:|
| rauh | 2 | 116.107955 → 108.770892 | 115.887830 → 108.494121 |
| rauh | 3 | 29.650012 → 28.806869 | 29.128955 → 28.362682 |
| merisier | 2 | 110.705017 → 106.234059 | 110.417200 → 106.184100 |
| merisier | 3 | 0.241429 → 0.228854 | 0.154642 → 0.160427 |

| Profile | Package loading s before / after | Harness include s before / after |
|:--|--:|--:|
| rauh | 8.883 / 7.815 | 0.240 / 0.234 |
| merisier | 2.991 / 2.990 | 0.243 / 0.243 |

The first-call differences are single-process observations with installed caches.
They are not statistical cold-start estimates. Loading, harness inclusion,
untimed controls and process startup are not hidden in or subtracted from the
public-generation values. Compilation remains the dominant first-call cost.

## Exact state and output gates

The independent [production comparison](audits/production-comparison-independent.json)
passes **338 checks** across 64 timed fresh plants and eight extra diagnostic
plants. Every public and phase repetition agrees across revisions on the selected
MTG attributes, event trace, developmental/branching ledgers, pending queue,
horizon and full copied-RNG serialization. The full same-version RNG bytes are
retained as hex; the live RNG is not advanced by that control. Snapshot/event/
summary/manifest hashes agree, and extraction leaves selected state/RNG unchanged.

PERF-1 omits `bud_states`, so each stage/revision also creates one extra fresh
plant and retains a recursive repr of every bud field. This plant must match the
measured workload's ordinary state, exact RNG bytes and output hash first.
All four [baseline](runs/before-rauh/stage2-bud-states.txt)/
[candidate](runs/after-rauh/stage2-bud-states.txt) projection pairs are byte-identical;
the eight complete text files are retained beside their stage reports. The complete
bud projection is not independently captured for every timed sample.

IDs are normalized against surviving MTG traversal and then first appearance in
fixed field order. This preserves normalized relationships, not the historical
identity of every deleted node reference or the heap alias graph. Direct field,
raw-ID and alias tests supply those additional copy-specific checks. Equality of
selected state and outputs does not claim equality of every PSE runtime cache.

## Micro-copy cost is a separate result

The extra diagnostic plant supplies the actual retained bud-state pool at each
stage. Both generic `deepcopy` and the active engine copy are warmed before timing.
Five batches per implementation then create ten fresh copies of each source bud.
Each batch returns every result and includes destination-vector allocation.
Pre-batch GC and post-timing identity/nonmutation checks are outside its timer.

The table compares the two implementations within each **candidate child**,
using the same read-only source pool. Before-child controls are also retained.
Per-bud numbers divide each heterogeneous batch by its copy count, including
amortized destination storage.

| Profile | Stage | Retained buds | Deepcopy → targeted microseconds per bud | Deepcopy → targeted allocated bytes per bud |
|:--|--:|--:|--:|--:|
| rauh | 2 | 150 | 74.939 → 0.157 | 3703.49 → 1048.23 |
| rauh | 3 | 564 | 74.450 → 0.183 | 3711.19 → 1048.73 |
| merisier | 2 | 14 | 71.456 → 0.173 | 3125.14 → 984.57 |
| merisier | 3 | 72 | 70.543 → 0.146 | 3133.51 → 984.62 |

Reusing an unchanged source for a pure copy measurement is legitimate; it is not
reuse of mutated simulation state. The retained final pool is not a
frequency-weighted sample of every state copied during growth. The large
micro-copy factor must not be generalized to whole-plant performance; the real
growth table supplies that separate measurement.

## Functional validation

The [focused log](runs/focused/process.log) records **3,993 passing assertions**,
including **387 new copy assertions**, in 88.589777 s inside the runner and
100.402261 s total elapsed. Its [close receipt](runs/focused/close-result.json)
confirms exit 0/signal 0/no timeout with unchanged inputs. These tests overlap
other suites and must not be added to a later global count.

Both final native prescribed-stream stage-two replays pass on the candidate:

| Profile | Events | Uniforms | Zero-draw observations | Shared physical objects |
|:--|--:|--:|--:|--:|
| [Rauh](rauh-report.toml) | 219 | 414 | 308 | 773 |
| [Merisier](merisier-report.toml) | 123 | 229 | 108 | 401 |

The [functional receipt audit](audits/native-replay-independent.json) passes
279 checks. Independent retained-data audits compare
[41,877 Rauh fields](audits/native-rauh-independent.json) and
[20,590 Merisier fields](audits/native-merisier-independent.json) with zero
differences. Actual per-event/branch field values are checked online by the Julia
replay guards and are not retained for Python reinspection; the offline audit
checks their declared counts. Native replay timings are functional-gate timings,
not a performance comparison, and their prescribed streams differ from the
ordinary-RNG production workload (Merisier has 55 production events at stage 2).
Generic `completed=false` denotes the bounded reference contract;
`requested_stage_completed=true` confirms the requested stage was reached.

The final global package run **passes: 20,368 assertions, 0 failures, 0 errors
and 0 broken**, across **477 testsets and 69 test-item files**. The unfiltered
package-root runner records **744.753907 s** inside its timing scope and
**748.748321 s** total elapsed, below the 900-second hard ceiling. The
[complete log](runs/global-final/process.log),
[exit-0 receipt](runs/global-final/close-result.json) and
[unchanged-input check](runs/global-final/source-unchanged.json) confirm signal 0,
no timeout and unchanged source, tests and driver during that run.

The independent [final validation audit](audits/final-validation-independent.json)
passes **2,146 checks**, reauthenticates the performance and native artifacts,
and checks **1,383 original baseline files**. Among those original files, only
`src/models/architecture_development.jl` and `ROADMAP.md` change; all **404 original
fixture files**, previous evidence, helpers, reference tools and FPA files remain
intact. New tests and evidence are separate additions. Focused assertions overlap
the global suite and are not added to its total.

These completed gates qualify this bounded copy optimization. The broader
PERF-2 effort remains open. No new geometry/visual parity, later-stage native
coverage, distributional equivalence or biological calibration is claimed.

## Retained evidence and reproduction

[artifact-inventory.json](artifact-inventory.json) records the size and SHA-256
of every other file in this evidence directory, including drivers and receipts.

[selected-artifacts.json](selected-artifacts.json) records SHA-256, sizes and
original archive paths for the selected copies. Original archive files are
preserved. The before/after drivers, benchmark owners, input FPA and dependencies
are pinned in the raw source receipts and protocol; candidate drafts and old
temporary files are not copied into this evidence bundle.

Launch the unchanged measurement driver through Kaimon in fresh sequential
children with the flags above and the resolved test environment. Set
`AMAPSIM_PERF2_PROFILE` to `rauh` or `merisier` and
`AMAPSIM_PERF2_OUTPUT_DIR` to a new directory. Keep loading/case/phase timers and
hard deadlines distinct, preserve raw samples, and verify the selected state,
full RNG bytes, outputs and extra complete bud projection before accepting a
performance result.
