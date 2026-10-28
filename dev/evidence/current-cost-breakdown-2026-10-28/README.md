# Current complete-path cost diagnosis — 2026-10-28

This campaign measures the current ordinary MTG/PSE path before choosing another
optimization. It separates complete growth, final public Status materialization,
CPU/allocation profiles, and ordered mutation replay. A replay is a diagnostic,
not an equivalent architecture engine or overhead that can be subtracted from
normal growth. No production optimization is implied by this report.

## Scope and ordinary controls

Frozen sources: AMAPSim `196f2f6`, PlantSimEngine `9a626cef`,
MultiScaleTreeGraph `69a5103`, PlantGeom `e0c8d78`. The unmerged MTG bulk-write and
PlantGeom upstream candidates are excluded. FPA inputs and seed 1 are unchanged.
All execution uses Kaimon, Julia 1.13.1/O2, one compute thread, one interactive
thread and one GC thread, without Revise. Source pins and trees are recorded in
[source-pins.json](source-pins.json).

The ordinary clock includes growth, final PSE refresh and public `model_objects`
and `model_status` access for every living object, retaining a `NamedTuple` of
every status. Parsing, initial model construction, explicit GC, equality hashes
and report I/O are outside the clock; automatic GC remains inside. Mesh export,
light, physiology and display are excluded. These are architecture-only cases,
not the interactive coupled viewer.

One excluded first observation and three fresh warm observations are recorded
for each case. All six warm observations have zero compilation/recompilation.
Their process CPU and wall medians are separate observations, not additive.

| Ordinary complete path | Merisier 6 | Rauh 8 |
| --- | ---: | ---: |
| Living nodes / final Status rows | 7,667 | 81,613 |
| Median process CPU, s | 0.383659 | 5.617231 |
| Median wall, s | 0.390710 | 5.589410 |
| Median total allocated MB, decimal | 166.690 | 2,483.148 |
| Median allocation count | 3,950,701 | 59,189,326 |
| Growth wall median, s | 0.376965 | 5.390770 |
| Ordinary final Status access wall median, s | 0.013729 | 0.187767 |

Eight complete runs and two 0.25 continuations match both prior and freshly
established scientific topology/child order/attributes, botanical state,
registry, semantic event queue and full serialized RNG controls. Non-Plant
Status payloads also match exactly: object order, IDs/scales, field order,
concrete value types and canonical values; node references are normalized to
verified MTG IDs. Plant status is covered by the maintained runtime/RNG hash.

The machine retained concurrent MAESPA/CI/Kaimon jobs and substantial memory
pressure. Short wall/CPU observations are not confidence intervals, stable
cross-machine estimates or C++ performance ratios. No C++ executable is timed
in this campaign.

Raw observations: [ordinary measurements](current-baseline-measurements.toml),
[compact baseline](baseline-summary.json), [full controls](control-fingerprints.toml),
[ordinary payload controls](ordinary-payload-controls.toml).

## Current CPU and allocation profiles

Profiles cover the same complete path, after separate compilation warmups.
The Merisier CPU batch contains ten fresh plants; Rauh contains one. The table
is a **disjoint caller-context partition of selected stacks**, not exact
elapsed time by package, process CPU accounting or an Amdahl speedup ceiling.
Samples outside the complete-path markers are excluded; inclusive views overlap.

| Caller-context class, selected samples | Merisier, 2,321 samples | Rauh, 3,840 samples |
| --- | ---: | ---: |
| Creation and lifecycle | 34.77% | 41.07% |
| Dimensions and angles | 26.11% | 15.00% |
| Other botanical calculations | 14.13% | 19.32% |
| PSE runtime refresh | 6.72% | 6.22% |
| Other MTG access and traversal | 5.60% | 5.49% |
| Botanical queries | 4.39% | 3.83% |
| Ordinary final Status access | 3.53% | 4.06% |
| Copies and ledgers | 2.80% | 2.50% |
| Other PSE | 0.99% | 1.30% |
| AMAP event queue | 0.95% | 1.20% |

The sampled allocation observations use rates 0.001 / 0.0001 and record zero
compilation/recompilation. Observed sampled bytes rank creation/lifecycle first
(49,208 / 84,472 bytes), followed by dimensions/angles on Merisier and other
botanical calculations on Rauh. These are sampled bytes, not total allocations
and not rate-scaled estimates. The measured total allocations are in the
ordinary baseline above.

Separate public `performance=true` diagnostics preserve all controls. Their
warm counters report one model dispatch, one lifecycle barrier and no constructed
execution targets or batches in either case. Binding refresh records
14.19 / 178.98 ms; environment refresh records 6.27 / 124.82 ms. These timers
nest and must not be summed or combined with stack shares. Instrumentation
adds work and is not the ordinary performance measurement. Execution-plan
compilation records only 15 / 82 microseconds in those diagnostics.

Lifecycle counts explain why live-node counts alone understate the work:

| Objects during growth | Merisier 6 | Rauh 8 |
| --- | ---: | ---: |
| Added | 10,994 | 171,688 |
| Removed | 3,336 | 90,084 |
| Reparented subtrees | 2,320 | 31,534 |

The evidence directs attention toward mutation/lifecycle construction and
repeated geometry work, rather than another scheduler or plan-cache change.
Detailed sampled sites and public counter deltas are in
[profile-current.toml](profile-current.toml).

## Ordered mutation replay on current sources

Ordinary growth is repeated under the existing seven-method recorder. It
captures 248,312 / 2,349,666 ordered operations, with exact full state, queue,
RNG, registration and ordinary non-Plant Status payload agreement. Capture
includes interception, detachment and serialization; it is not an ordinary
performance sample. All hooks are restored in `finally`.

A file-backed sink bounds retained commands to chunks of 8,192, using fresh
serialization state per chunk. Tapes are 8.18 / 79.73 MB. The existing recorder
already detaches each operation independently, preserving aliases within each
birth payload, not aliases across separate commands. Replay privately owns each
deserialized chunk; this loading/allocation cost is explicitly charged. No
whole-tape deep copy or gigabyte tape is retained in RAM.

Each backend gets one excluded first observation and one post-warmup observation.
All reported post-warmup phases have zero compilation/recompilation. They are
single observations under host load, not replicated causal speedup estimates.
Direct MTG and PSE arms share dispatch, an ID lookup map and its maintenance.
The PSE arm additionally executes ordinary object registration, private Status
construction and lifecycle work. Its final `continue!(steps=0)` refresh is
charged separately. A common materialized scientific graph output is charged to
both arms, and ordinary final Status reads are charged additionally to PSE.

| Warm phase, seconds | Merisier MTG | Merisier PSE | Rauh MTG | Rauh PSE |
| --- | ---: | ---: | ---: | ---: |
| Graph mutations | 0.067558 | 0.168072 | 1.029131 | 3.224119 |
| Final refresh | 0.000002 | 0.020505 | 0.000004 | 0.307676 |
| Private chunk loading/ownership | 0.139819 | 0.140146 | 1.414065 | 1.486185 |
| Common full graph materialization | 0.058343 | 0.059006 | 0.852128 | 0.984384 |
| Additional ordinary PSE Status materialization | — | 0.010987 | — | 0.313692 |
| Mutations allocated MB, decimal | 36.159 | 94.227 | 458.518 | 1,398.739 |

Every replay matches the exact final scientific graph. PSE also matches registry
metadata, names, child order and ordinary non-Plant Status payloads, and replay
consumes no RNG. **Replay does not execute architectural decisions or advance
the Plant process state/ledgers.** Graph/registry parity does not make it an
alternative simulation or support subtracting its timings from full growth to
obtain a botanical/engine overhead percentage. Input and common output costs
also make its complete clock different from ordinary growth.

The paired replay nonetheless supports a concrete diagnosis: the ordinary
PSE mutation/lifecycle path materially costs more than direct graph edits.
The final runtime refresh alone does not explain that difference. A next
storage/lifecycle experiment should attack that path and be judged on complete
ordinary growth with all output observations charged, rather than a constructor
microbenchmark alone.

Raw reports: [Merisier](current-replay-merisier-6_0.toml),
[Rauh](current-replay-rauh-8_0.toml), [compact replay summary](replay-summary.json).

## Dimension scheduling prototype — rejected

The guarded experiment coalesced repeated dimension requests per axis, retaining
the latest actual/theoretical counts, organ symbol and request order. Surviving
axes were flushed before the pure `ArchitectureDevelopment` model returned,
before the ordinary runtime refresh and fully charged final Status reads.
Lateral insertion-angle updates remained eager: the first product on an axis
copies its parent's insertion values at birth. Historical scene-version bumps
also stayed at their original call boundaries. Allocation-enabled models,
before-growth calls, coordinated growth, light and intermediate observations
were outside this diagnostic.

Merisier has 2,320 dimension-update requests per run. The prototype flushed
583 surviving axes and skipped 417 removed axes. Every tested final graph,
state, queue, RNG, non-Plant Status payload and scene-version count matches
exactly; the 0.25 continuation also matches. Warm measurements include all
bookkeeping, final flushes and ordinary outputs, with zero compilation or
recompilation.

| Merisier 6 complete path | Opening reference | Coalesced dimensions | Closing reference |
| --- | ---: | ---: | ---: |
| Median process CPU, s | 0.383659 | 0.447996 | 0.284863 |
| Median wall, s | 0.390710 | 0.444515 | 0.282316 |
| Median allocated MB, decimal | 166.690 | 152.420 | 166.667 |

Allocated bytes fall **8.56%**, but CPU is **16.8% above the opening reference**
and **57.3% above the closing reference**. The references drift under host load;
these percentages are observed comparisons, not precise causal regression
estimates. This implementation offers no complete-path speed improvement.
The gate required either at least 10% CPU improvement, or at least 10% fewer
allocated bytes with no more than 5% CPU regression, plus exact final and
continuation controls. It fails that gate, so **Rauh was deliberately not run**.

The bookkeeping and eager work remain charged. No further attempt is made to
hide those costs, suppress scene invalidations or loosen equality. This rejects
this coalescing implementation, not every possible dimension algorithm. Pruning
can change survivor normalization scopes, so these successful short controls
also do not prove arbitrary observation-boundary deferral safe.

Four candidate runs and one continuation pass. After method restoration,
eight ordinary closing runs and two continuations pass all controls with warm
compilation/recompilation zero. Closing Rauh CPU is 5.535165 s, with 2,483.176 MB
allocated; no Rauh candidate result is claimed. The temporary geometry source
and boot driver are removed after process termination. No production changes,
new upstream branch or new PR are retained.

Data: [prototype observations](geometry-schedule-merisier.toml),
[conditional decision](geometry-case-decision.toml),
[closing reference](ordinary-closing-measurements.toml),
[comparison](geometry-summary.json), [cleanup](prototype-cleanup.json).

## Decision and bounded execution

1. Keep the ordinary MTG/PSE path. Neither constructor microbenchmarks nor
   deferred dimension work have demonstrated the required large complete-path
   gain. Removing the scheduler is not supported as the next target.
2. The next substantial hypothesis is reducing the representation/construction
   cost of **object registration, topology paths and lifecycle snapshots**.
   The current replay supplies a baseline for that path. Any compact or deferred
   representation must retain exact IDs, ordered births/removals/reparenting,
   snapshot ownership, observable Status values and intermediate coupling
   barriers. Measure the full ordinary growth path, including all public
   outputs, before retaining another design. If PSE/MTG changes are retained,
   develop them on a separate upstream branch and PR.
3. Do not claim a factor of 100, C++ parity, or an exact potential speedup from
   these profiles. Botanical work, MTG mutation and PSE lifecycle costs all
   remain significant; replay and sampled stack shares do not give an exact
   counterfactual whole-simulation limit.

Across all arms, 46 complete growth checks and five continuations preserve
the maintained controls; eight additional graph replays are counted separately
and do not advance Plant state. All three owned Kaimon children are stopped,
with no guard renewal. The sum of
observed child lifetimes through confirmed cleanup is **739.91 / 1,800 s**;
each child had an independent 600 s ceiling. The user viewer, controller and
unrelated jobs were preserved. No further variants were launched after the
coalescing gate failed. See [budget-ledger.json](budget-ledger.json),
[verification summary](verification-summary.json) and [stop proof](owned-stop-proof.json). Full dependency suites,
coupled carbon/light scenarios and new visual qualification are outside this
source-unchanged diagnostic campaign.
