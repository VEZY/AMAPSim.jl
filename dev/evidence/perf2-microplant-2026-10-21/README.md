# PERF-2: sharing Plant status types across custom RNG implementations

The adopted change reduces repeated compilation when several independently
defined RNG types drive the same microplant. In one before/after process pair,
the three calls accumulated **17.444151 → 15.490269 s** of compilation. The
second and third adapters accumulated **4.221653 → 2.716963 s**. Their retained
Plant status types changed from three distinct types to one shared type.
This is a bounded observation of reuse across RNG types, not a general
first-call or ordinary-engine speedup claim.

## Adopted source and contract

The baseline is `22744bff5daaa0eaa7df42e0a151be729216eea7`; the adopted source is
commit `32993eebb3df4cdd7c7051e49dd5f42d3a598bd6`.
The final SHA-256 of `src/models/architecture_development.jl` is
`8c7ef60663e350a9262a915a915958a6f9e5dfcfb77553580e4bb77549f89b08`.
The [final Kaimon provenance receipt](environment/final-provenance-result.json)
confirms Julia 1.13.1, AMAPSim 0.1.0 from this checkout, PlantSimEngine 0.15.1
from the installed depot package and the project's test environment.
The final global run includes the test-only Coffee expectation repairs in
`8ae56d0a7b57145db19369b701f4458436d94c80`; its production source remains
`32993ee`. This directory and the roadmap retain the evidence for those revisions.

Only an initial **Plant** status with a supplied `rng_factory` receives a
`Ref{Union{Nothing,AbstractRNG}}` for its RNG field. Every other field retains
its ordinary `Ref(value)` representation; the omitted-factory path is unchanged.
The factory still runs before botanical initialization. The getter returns the
actual RNG object, and its existing `copy` and `rand` methods still handle
transactional events. No draw, botanical rule, event order, model parameter or
reference outcome is replaced by the storage change.

PSE 0.15.1 preserves these references on the measured initial-Plant and existing
Plant growth routes. A later Plant dynamically created through PSE's
`add_organ!` can reconstruct concrete references; this change does not promise
shared status types on that route. Other fields containing user-specific types
can also introduce specializations. The RNG's own methods remain specialized.

## Measured three-adapter protocol

[run-multi-adapter.jl](run-multi-adapter.jl) defines namespaces A, B and C, each
including the same unchanged deterministic replay helper. Thus their
`UniformTapeRNG` types are genuinely different. All three helpers and the
PERF-1 canonicalizer are included before timing. Each namespace then runs one
fresh, one-event survival microplant with the same `[0.25]` tape.

The before and after measurements each use a fresh Kaimon-controlled process,
Julia 1.13.1, normal compilation, `-O0 --inline=no`, one Julia thread, one GC
thread and one BLAS thread. Installed package caches are reused. Namespace A
is the first workload call; B and C run in that same process and measure reuse
across additional RNG types. They are not independent cold-process samples.
Explicit pre-call GC runs outside the timer. The timed `replay_microplant`
wrapper includes generation and its own `event_table(model)` extraction before
returning. Subsequent snapshot/summary extraction, canonicalization, RNG
serialization and report I/O run outside that timer. GC occurring during the
timed wrapper remains included in its wall time and reported `gctime`.
No wall-minus-compilation subtraction is used.
The reported `@timed.compile_time` covers Julia compilation, including inference
and code generation; it does not isolate LLVM time.

| Namespace | Compile before (s) | Compile after (s) |
|:--|--:|--:|
| A | 13.222498 | 12.773307 |
| B | 2.125696 | 1.368054 |
| C | 2.095956 | 1.348909 |
| Sum | 17.444151 | 15.490269 |

The observed sum decreases by 11.2%; B+C decreases by 35.6%. These percentages
describe this one pair, without a process-level variance estimate. An earlier
single-adapter prototype measured roughly 13.54 → 13.45 s and did not establish
a meaningful first-adapter gain. The six rejected or superseded trials are
recorded in [bounded-experiments.json](bounded-experiments.json). Their complete
diagnostic material remains outside Git; none supplies the adopted-source
performance estimate.

## Equality and provenance controls

For each namespace, the retained reports compare full canonical snapshot,
event and summary representations; actual RNG type; PSE reference/value types;
status type and its digest; tape values, probability, cursor and draw log; and
the complete serialized copy of the RNG. Serialized bytes are compared
before/after within the same namespace and Julia version, not between distinct
RNG types. The extraction performs no raw random preview. The actual retained
RNG remains identical to the reference value, with one draw and cursor 2.
All retained outputs and full RNG states agree before/after. The independent
offline [audit of these Julia reports](audits/multi-rng-slot-independent-audit.json)
passes 149 checks. The original [before](runs/multi-before/multi-adapter.toml) and
[after](runs/multi-after/multi-adapter.toml) reports are retained with their
launch, close and unchanged-input receipts.

Both runs use byte-identical drivers and flags. Driver snapshots and receipts
are retained independently of the before Git tree. The original helper, FPA,
dependencies and earlier fixtures remain unchanged. Relevant SHA-256 pins are:

| Input | SHA-256 |
|:--|:--|
| Multi-adapter driver | `7ffd6fd8e72c1d09772458279f8d2ae5ee36ba30c0145ade799f827d1228498c` |
| `dev/deterministic_replay.jl` | `256c388a701ce6b2f07c70b7194f8896ec43ab63a8143939cfac0fb2bd2fde4a` |
| Survival FPA | `96148b3dce45bda31c44f0ab842b6c77f9f1e428866855e8e455a2f7c97e8118` |
| PERF-1 canonicalizer owner | `711cca312491bd87315e3395de797121d0523e96fe476aab63abdc6dc2a3b9d4` |

The external archive is `archive/validation/perf2-microplant-2026-10-21/`,
relative to the parent AMAPSim workspace. `multi-before/` and `multi-after/`
retain reports, process logs, launch flags, source snapshots, unchanged-input
receipts and clean process exits. The scripts and rejected experiment receipts
remain there for inspection; they do not supply botanical expectations.

## Validation status

[run-focused-tests.jl](run-focused-tests.jl) copies the six selected test files
byte-for-byte into a temporary discovery root, while fixtures and helpers keep
resolving through the real `pkgdir(AMAPSim)`. The final Kaimon run passes
**1,751 assertions in 24.051449 s**, including **111 new custom-RNG status
assertions**. This covers replay, copies/abandonment, factory timing, status
ownership, retained reference types and the ordinary default path. An initial
draft assumed that bulk RNG output was invariant to splitting a request into
smaller requests. That assumption was invalid; the regression now compares
scalar calls. The [accepted focused log](runs/focused-final/process.log) and
[clean process exit](runs/focused-final/close-result.json) retain the result.

The two retained stage-two replays pass on the adopted source, with no first
mismatch and no uncompared zero-draw callbacks in these contracts:

| Profile | Events | Uniforms | Zero-draw observations | Physical objects | Wall / compile (s) |
|:--|--:|--:|--:|--:|--:|
| [Rauh](rauh-report.toml) | 219 | 414 | 308 | 773 | 40.007636 / 21.566693 |
| [Merisier](merisier-report.toml) | 123 | 229 | 108 | 401 | 26.950793 / 21.092218 |

Replay times above describe these functional gates only; they are not a
performance comparison. The generic `completed=false` field denotes the
bounded diagnostic contract, while `requested_stage_completed=true` confirms
that the requested stage was reached.

Both report `bounded_stage_matched`, `requested_stage_completed=true` and
`final_mtg_shared_state_matched`; their [Rauh](runs/replay-rauh/process.log) and
[Merisier](runs/replay-merisier/process.log) logs have clean exit receipts and
unchanged-input checks. The object totals sum the compared axes, growth units,
cycles, zones, tests and internodes. These are the existing bounded native
contracts; no geometry or additional law is qualified by this rerun.

The first complete global discovery run **failed** after **724.674329 s**:
**19,934 passed, 32 failed, 0 errored**. Its
[log](runs/discovered-preexisting-failures/process.log),
[exit-1 receipt](runs/discovered-preexisting-failures/close-result.json) and
[failure list](audits/global-failures.json) are retained as discovered failures,
not a package-suite pass. Of these failures, 31 were stale Coffee numeric
expectations following the earlier Nature-2 birth-clock correction, and one
mixed independently owned fixture cohorts into the historical ledger count.

The direct [Coffee control on baseline commit `22744bf`](controls/baseline-22744bf/coffee-control.toml)
reproduces the observed current-source metrics: H1 has 20 leaves and no pending
axes; H3 has 613 leaves; H5 has 2,598 leaves; the 20-member ensemble mean is
614.5. It uses the byte-identical installed Manifest, with
[launch](controls/baseline-22744bf/launch-args.json),
[clean exit](controls/baseline-22744bf/close-result.json),
[environment](controls/baseline-22744bf/baseline-environment.json) and a
[non-executable copy of the control driver](controls/baseline-22744bf/driver.txt).
The independent [final repair audit](audits/coffee-baseline-repair-independent-audit-final.json)
verifies all 1,290 tracked baseline files and 14 directly controlled metrics.
The 31 repairs change test literals, preserve existing API/RNG/ownership and
continuation assertions and tolerances, and change no Coffee model or RNG result.

The fixture-ledger repair keeps the historical cohort separate from independent
sibling corpora and adds missing, extra and changed owned-evidence guards.
Its [focused run](runs/integrity-final/process.log) passes **25 assertions**
with a [clean exit](runs/integrity-final/close-result.json). A fresh read-only
[byte audit](audits/original-fixture-preservation.json) confirms that all
**404 original fixture files** still match `22744bf` exactly. These are
test-only repairs; the adopted production storage change remains unchanged.

The final global package run **passes: 19,981 assertions, 0 failures,
0 errors and 0 broken**, across **471 testsets and 68 test-item files**.
[run-global-tests.jl](run-global-tests.jl) preserves default TestItemRunner
discovery and `DefaultTestSet` counts across the complete corpus, with normal
`-O0 --inline=no` and a 900-second process ceiling. The
[retained log](runs/global-final/process.log) records **699.648858 s** inside the
runner and **703.113029 s** total elapsed time. Its
[close receipt](runs/global-final/close-result.json) confirms exit 0, signal 0
and no timeout; the [input check](runs/global-final/source-unchanged.json)
confirms unchanged source, tests and driver during the run. This completes the
global validation gate for the adopted change; the broader PERF-2 work remains
open.

The independent [final validation audit](audits/final-validation-independent.json)
passes 2,141 checks, and the [final preservation audit](audits/preservation-final-independent.json)
passes 1,341 checks, including all 404 original fixture files. Offline native
audits compare [41,877 Rauh fields](audits/final-validation-independent-rauh-native.json)
and [20,590 Merisier fields](audits/final-validation-independent-merisier-native.json)
with zero differences. Actual per-event field values are not retained in these
final reports; their equality is qualified by the online replay guards, not
reconstructed by the offline audits.

The earlier 600-second global timeout stopped in code generation reached from
the deterministic microplant test. That termination location does not assign
the whole duration to one microplant, and this storage change is not presented
as a proven explanation or resolution of that timeout. There is no new claim
about ordinary `-O2` performance, geometry/visual parity, model distributions or
biological calibration.

[accepted-evidence-selection.json](accepted-evidence-selection.json) indexes
the selected file sizes, SHA-256 values and source archive paths. Originals
remain in the external archive. Other failed or timed-out trials retain only
[compact accounting](audits/diagnostic-attempt-accounting.json) here; their
full logs are external and supply no successful-validation claim.

[artifact-inventory.json](artifact-inventory.json) hashes every other file in
this evidence directory, including the drivers, reports and audit receipts.

## Reproduction

Launch each driver through Kaimon in a fresh, controlled child using the pinned
test environment and source revision. Set `AMAPSIM_MICRO_OUTPUT_DIR` to a new
directory for [run-multi-adapter.jl](run-multi-adapter.jl) or
[run-microplant.jl](run-microplant.jl); both checkpoint their reports there.
Keep the same compiler/thread flags and driver bytes for the before/after pair.
The controlling process owns the hard deadline. Focused/global test totals must
come from their actual runner results, without adding overlapping assertions or
inferring results from an interrupted run.
