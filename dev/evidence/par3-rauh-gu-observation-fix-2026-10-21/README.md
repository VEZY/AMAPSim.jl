# PAR-3: Rauh GU observation phase and final-state continuation

This continuation starts from `0f418b3fd8ec371d5822c12b73700a2b87fc322f`.
The preceding [first-gap evidence](../par3-rauh-stage2-state-replay-2026-10-21/README.md)
remains immutable. Its zero-draw entry 43 stopped at event 47 / axis 1 /
time 1.04 / U83 because the observer retained the GU index from before
`_prepare_cycle!`.

## Corrected observation

The observer now reads `state.growth_unit_index - 1` at the actual
`initialize_cycle` invocation. Native `createGu()` has already attached the
new GU before `CycleAMAP::init`; the Julia production kernel likewise advances
the GU before invoking its initializer. The pre-prepare test cursor and actual
target cycle argument retain their separate contracts. No production kernel,
expected value, fixture, scheduler or admitted random law changes.

The fast checkpoint executes the original production `_prepare_cycle!` from
an explicitly authored second-GU boundary. It observes GU 1 / cycle 0 /
test cursor -1 (zero-based), result 5, with no additional uniform at U83.
Changing the reference GU to 0 still stops immediately before any draw.
This fragment verifies the phase correction; it does not replay the preceding
trajectory.

A separate tiny generated plant exercises the actual finalizer callback,
committed development-site ledger, copy isolation, first mismatch and TOML
serialization. Its locally mirrored expectation is explicitly synthetic and
tests the interface only. Scientific final-state comparison uses the unchanged
independent C++ reference, never that local mirror.

## Reproduction and bounds

Run through Kaimon with the test project and verified local AMAPSim source:

```julia
include("dev/evidence/par3-rauh-gu-observation-fix-2026-10-21/run-validation.jl")
```

The bounded diagnostic is separate from the default fast tests:

```julia
include("dev/evidence/par3-rauh-gu-observation-fix-2026-10-21/replay-rauh.jl")
```

Seed 1 and the same `.25, .75, .125, .625` sequence are retained, with 512
available values, a strict 414-observation native tape, and a 512-dispatch
ceiling. The diagnostic has a 240-second child-process deadline and runs at
`-O1`; fast tests use `--compile=min -O0`. Existing native captures retain
their 512-uniform / 512-event / 30-second limits; no recapture is needed.

Coverage remains scoped to the compared event, stochastic and zero-draw
fields. LP2/LP3 shortcuts recorded as uncompared stay outside the 180-entry
native zero-draw lane. The physical final projection excludes geometry,
primary-axis birth time, C++ scheduling/death flags, GU test interval, cycle
intrinsic-ended flag, annual-shoot grouping, runtime seed scaffolds and other
organ/bud attributes. This deterministic replay cannot establish global
distributional or geometric parity.

## Observed result

The bounded stage-2 replay passes with no first mismatch:

| Compared observations | Matched |
| --- | ---: |
| Closed dispatches | 219 (207 growth, 12 pruning) |
| Lateral-creation observations | 161 |
| Uniforms / stochastic calls | 414 (409 residences, 5 preformations) |
| Zero-draw calls | 180 (80 Cycle135 preformations, 100 delayed LP1 categorical) |
| Final axes | 150 |
| Final growth units / cycles | 73 / 73 |
| Final zones | 87 |
| Final tests / internodes | 195 / 195 |

All **773 physical records** match on their declared shared fields, including
the surviving construction identities, ranks and attachments. The independent
reference and actual Julia projection are retained separately. The
`final_state.compared_fields` table and additional child-axis fields in
[`rauh-report.toml`](rauh-report.toml) specify the exact comparison.

The report records `requested_stage_completed = true`,
`status = "bounded_stage_matched"`, `stop_kind = "requested_stage_reached"`
and `final_state.status = "final_mtg_shared_state_matched"`. Its generic
`completed = false` field retains the existing bounded-replay contract;
the acceptance here is the requested stage, not an unbounded simulation.

There are **128 explicitly uncompared Julia zero-draw callbacks**: 53 LP2
and 75 LP3. They consume no uniforms and do not advance the 180-entry target
cursor. This result does not extend native zero-draw coverage to those sites.

The diagnostic takes **171.608 seconds**, including **169.258 seconds of
Julia-reported compilation**, excluding process startup. It exits zero within
the 240-second deadline. This is a cold validation cost, not a production
performance benchmark; the full diagnostic remains outside default tests.

Next: qualify the remaining LP2/LP3 zero-draw sites and other omitted states
separately, then extend the horizon or turn to the Merisier final-state lane.

## Fast validation and preservation

Kaimon verifies Julia 1.13.1, the test project and the local `src/AMAPSim.jl`.
The selected seven-file suite passes **6,936 assertions in 92.820 seconds**,
with no failures, errors or broken tests: 6,746 earlier-lane assertions,
113 zero-draw/state assertions and 77 final-state assertions. The increase
over the preceding 6,905-assertion suite is 31 assertions. Preflight runs of
the two affected files also pass separately (113 and 77 assertions).
The slow full trajectory is not added to the default test runner.

`validation.json`, `kaimon-runs.json`, the logs and pre-launch source hashes
retain process outcomes and source provenance. `reference-audit.json` verifies
the 20 existing files of the three native fixture lanes against the baseline.
`final-comparison-audit.json` independently checks retained actual final
records, stochastic calls and zero-draw observations. Events are compared
online by the Julia observer; the report retains their accepted counter and
field contract, not a second full actual event table for offline reinspection.
`preservation.json` records the protected checkout boundary. Production
sources, dependencies, native fixtures and preceding evidence remain intact.
