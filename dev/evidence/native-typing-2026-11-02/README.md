# Ordinary native-engine typing qualification

> Historical component qualification at commit `40fadc3`. These records and
> staged timing controls cover the experimental arena/PSE adapter with unchanged
> package `src/`. The later shared-planner port changes the actual default MTG
> path and requires separate-package Julia-world comparisons; this paired
> development-module driver is not evidence for shared-core changes.

This change keeps concrete native planner payloads, projection identities and
property metadata visible to Julia's compiler. The original botanical samplers
and geometry implementation remain the source of scientific values. No JuliaC
binary or alternative executor is used by this qualification.

The scope is the experimental `dev/native` engine and its optional ordinary
PlantSimEngine adapter. It does not replace AMAPSim's default package runtime.
The package's `src/` files are byte-identical to the untouched comparison source.

The first milestone passed 34 focused typing/identity/value checks, 1,653 existing
native PSE integration assertions, and 6,144 independent original-species fixture
assertions. The latter retain C++ architecture/geometry observations and test
RNG-preserving geometry and continuation. These ran with Julia 1.13.1, two threads
and fixed PSE revision `48492cb1df603864ac88c34f75011b0cf011d907`.

For a source comparison, load the candidate package and the chosen fixed PSE
revision in a Kaimon session, then run:

```julia
using AMAPSim, PlantSimEngine
include(joinpath(pkgdir(AMAPSim), "dev", "qualification", "native_typing_parity.jl"))
report = NativeTypingParity.run_checks("/absolute/path/to/untouched-AMAPSim")
```

The untouched source must be a separate checkout. The driver verifies identical
package `src/` files before loading two independent development engines. It
compares every boundary, including step zero: complete botanical parameters and
state, all RNG fields, native arenas/events/traces, geometry, PSE topology,
canonical statuses and retained streams. Empty structural objects preserve their
lack of status. The registry backreference in plant status is excluded because it
contains the runtime itself; its botanical state and registered-ID mapping are
compared separately.

The default cases cover branch46 and Merisier, one and four plants, heterogeneous
plant IDs, increment 0.5, and retained/no-output execution. Host snapshots use
dynamic field records to avoid specializing on the complete parameter schema;
this representation is used only for qualification. It does not change model
storage or execution. The machine-readable result records actual object/organ
counts, RNG draws, stream/sample counts and exact per-step fingerprint hashes.

The final source-parity gate passed 63 assertions, bringing this qualification
set to 7,894 passing assertions. Each row below passed at step zero and after
every step with exact histories and RNG state.

| Input | Plants | Steps | Retain | Objects | Internodes | RNG draws |
| --- | ---: | ---: | --- | ---: | ---: | ---: |
| branch46 | 1 | 2 | all | 48 | 46 | 0 |
| branch46 | 4 | 8 | none | 189 | 184 | 0 |
| Merisier | 1 | 8 | all | 284 | 282 | 650 |
| Merisier | 4 | 8 | none | 2,604 | 2,599 | 5,683 |

See `qualification.json` for input/source/driver hashes, the fixed PSE source
inventory and all 30 per-boundary fingerprint hashes. A separate ordinary gate using PSE candidate `d16e8c5d3` also passed 63
assertions; all 30 fingerprint hashes match the fixed-PSE source controls exactly.
See `combined-pse-d16.json` for that independent core-compatibility evidence.
Together the fixed-core and combined-core gates contain 7,957 passing assertions.

Fingerprint epoch 2 preserves scalar floating-point bits, array shapes and
all element-type labels. Only the four synthetic source-loading namespaces are
removed from type labels. The private registration dictionary is encoded as its
sorted keys and typed `ObjectId.value` data; its intentionally changed Pair-vector
declared element type is bookkeeping. Epoch 1's first measurement warmup was
rejected because that storage type leaked into `repr` hashing even though all
scientific snapshots were equal. `fingerprint-epoch1-rejection.json` preserves the
bounded witness; no epoch 1 warmup was accepted as a performance measurement.
Both source hashes are now asserted equal at each boundary before controls run.

Construction, compilation, warm execution and source typing effects require
separate performance controls. This correctness evidence makes no speed claim.

## Ordinary phase controls

The measurement helper keeps the original and ported modules loaded once, then
creates fresh `NativePlant` declarations and a fresh scenario for every trial.
Each construction uses the original FPA authoring path. No arm receives reused
parsed parameters, precompiled scientific inputs, or a prepared simulation.

After the source-parity call above, prepare controls in a Kaimon cell:

```julia
include(joinpath(pkgdir(AMAPSim), "dev", "qualification", "native_typing_measurements.jl"))
qualified = Dict(
    "fingerprint_epoch" => report.fingerprint_epoch,
    "cases" => [Dict(String(k) => v for (k, v) in pairs(row)) for row in report.cases],
)
controls = NativeTypingMeasurements.prepare_controls(
    "/absolute/path/to/untouched-AMAPSim", qualified,
)
```

In a later cell, warm each case with `warm_case(controls, index)` and keep those
records excluded. During a quiet timing window, run
`measure_case(controls, index; samples=5)`. Source order alternates between
samples. Every fresh trial validates its complete final state/RNG/history hash
and actual work counts outside all phase clocks.

Construction, ordinary `run!(steps=0)` preparation, and ordinary
`continue!(steps=N)` execution have separate elapsed time, bytes, allocation
counts, GC time, and compilation/recompilation counters. A full collection runs
before each trial, outside every phase clock. Warmup readiness and excluded-trial
counts are recorded in `measurement-readiness.json`; no warmup is an accepted
performance measurement.
