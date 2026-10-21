# PAR-3: bounded Rauh stage-two continuation beyond U256

Rauh now reaches the requested stage 2 on the retained shared observables:
**219 closed dispatches** (207 growth + 12 pruning), the shared fields of
**161 branch-created observations**, and **414 calls/uniforms**
(409 residences + 5 one-trial preformation binomial aggregates) match the
independent C++ trace, with no first mismatch. The Julia report is
`bounded_stage_matched/requested_stage_reached`, with
`requested_stage_completed=true`; see [rauh-report.toml](rauh-report.toml)
and [comparison.json](comparison.json). This does not establish global parity.

## Bounds and independent reference

The predeclared continuation budget is **512 uniforms, 512 dispatches and
30 seconds per native capture**. Seed 1 and the prescribed pattern
`.25,.75,.125,.625` repeated 128 times are unchanged. The native record uses
512 available values; it consumes 414, and the strict replay tape contains
those 414 observed contexts and values. No further random site or law is
admitted. Both source and Julia stop at their first unsupported request,
context/output difference, explicit budget or requested horizon.

The new C++ observer is the SHA-pinned previous observer with exactly one
header substitution: input capacity 256 to 512. Source instrumentation, event
bound and transforms remain inherited. The producer, validator and extractor
use isolated SHA-pinned parents; earlier files and fixtures are immutable.
Record and strict replay are byte-identical. Native argv, pre-initialization
HotStop and terminal attest horizon 2. Native success exit 1 is translated to
harness success 0; [the fixture index](../../../test/fixtures/rauh_stage2_extended_profile_replay/index.toml)
retains both statuses, input/tool hashes and build provenance. The expected
reference was acquired and projected from C++ without Julia-generated truth.

All **879,947 raw bytes** preceding the old 256-uniform budget terminal are
preserved exactly, including the residence begin before U257. All first 256
normalized calls are identical. The complete projection and the old partial
projection have different metadata/CPP-only fields; only their shared event
and branch fields are asserted to agree. See [native-prefix-audit.json](native-prefix-audit.json).

| Call | Dispatch | Axis at the call | Role | Query/current age | U | Result |
| ---: | ---: | ---: | ---: | --- | ---: | ---: |
| 255 | 162 | 16 | 5 | 72 / 71 | .125 | 0 |
| 256 | 162 | 98 | 4 | 75 / 75 | .625 | 0 |
| 257 | 162 | 98 | 5 | 76 / 75 | .25 | 0 |

The scheduled actor of dispatch 162 is axis 16. Axis 98 is its new constructor,
whose initialization continues through U257 and now completes within that
closed dispatch. Its source branch record has parent 16 and birth coordinate
2. These are distinct identities, not a rebasing of the actor to the child.

## Julia lane and comparison limits

The validation helper requires an explicit extended source origin and
`stage=2, allow_axillary=true, allow_rauh=true, max_uniforms=512`. The default
remains 256, including the old Rauh lane. Only capacities 256 and 512 are
accepted; extended provenance must declare 512 uniforms and 512 events.
Tape text remains bounded ASCII: 65,535 bytes by default, 131,071 extended.
The reviewed residence roles 4/5 and CycleAMAP.cpp:135 post-cap preformation
role 8 retain their previous transforms and guards. The original Julia
botanical kernels supply results; expected values are checked afterwards.
Production sources are unchanged.

The C++ reference retains **80 zero-draw preformation observations** and
**100 zero-draw categorical observations**, without a matching Julia stream. The separate five binomial-trial records are bound to
the aggregates; Julia compares their trial results through those aggregates,
not the entire separate array. The comparison receipt lists ten additional
C++ preformation fields absent from the Julia call projection, and the
uncompared fields of the canonical event/branch projection. Additional raw C++
fields outside that projection, such as `next_time`, are also outside scope. The **150 final native axis records**, final
manifest/MTG snapshot, attachment metrics beyond the shared branch fields and
geometry are not compared. Stage completion applies to the requested horizon
on this trace. The inherited generic `completed=false` field is retained;
`requested_stage_completed=true` and `stop_kind=requested_stage_reached` carry
the horizon result.

## Validation

Kaimon, Julia 1.13.1 and TestItemRunner 1.3.2: **6,746 selected assertions
pass** in **65.310 seconds** excluding startup/dependency loading, including
**101 new assertions in a 9.5-second testset** and 6,645 unchanged historical
assertions. The earlier 41-assertion protocol probe is included in those 101,
not counted again. All three Kaimon-controlled runs exit zero without timeout;
see [tests.log](tests.log), [protocol-tests.log](protocol-tests.log),
[validation.json](validation.json) and [kaimon-runs.json](kaimon-runs.json).

The new tests exercise capacity/origin isolation, bounded text and row counts,
transactional copies across U256, independent source integrity, and a
three-call fragment of the real vigor kernels with the real FPA. That fragment
authors the observed parent/constructor pre-states, rebases only its local
call ordinals, and reproduces source calls 255–257 without replaying a plant.
A changed expected query at the third call is rejected before the third
uniform. Integrity assertions about the final native axes and zero-draw arrays
verify the source fixture; they do not compare those streams against Julia.

The full trace ran once via Kaimon with normal compilation and `-O1`, under a
**240-second process deadline**, and exited zero without timeout. Its replay
call took **173.502 seconds**, of which Julia reports **171.276 seconds of
compilation**. This is a cold diagnostic cost, not a production benchmark;
no speedup or steady-state cost is inferred. The new full profile is excluded
from default tests. [replay-rauh.jl](replay-rauh.jl) reproduces the diagnostic,
and [run-validation.jl](run-validation.jl) selects focused tests. Start every
Julia process through Kaimon.

All **128 offline capture/extraction tests pass** (121 previous + 7 new),
with suite wall time **7.069 seconds**; see [cpp-offline-tests.log](cpp-offline-tests.log)
and [receipt](cpp-offline-tests.json). No ensemble or full package suite ran.

All **962 protected existing tracked files** remain byte-identical. Existing
changes are limited to the validation helper, focused runner and roadmap.
The cleanup, production sources, previous tests, fixtures and evidence are
preserved; see [preservation.json](preservation.json) and
[source-hashes.json](source-hashes.json). Private original/instrumented sources
and the native binary remain outside Git in
`archive/validation/rauh-stage2-extended-replay-2026-10-21` in the parent
workspace; [native-retention.json](native-retention.json) records their hashes.

The next bounded step is to compare the zero-draw streams and final MTG/axis
state before extending the horizon or claiming broader architectural parity.
