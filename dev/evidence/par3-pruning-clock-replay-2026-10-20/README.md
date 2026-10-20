# PAR-3: native pruning-clock rounding and Merisier stage two

The initial total-pruning date now follows native `Bud.cpp:152-188`: convert the
clock and active delays to Float32; add the axis-end epsilon in Float32; compare
both delays, retaining the inactive 9999 sentinel; add the selected delay to the
Float32 clock; then promote to the model's time type. This replaces the earlier
Float64 accumulation. The ordinary queue retains the native rounded date even
when a zero lag rounds slightly below the preceding dispatch. Finite and
nonnegative delay checks remain, and nonfinite narrowing/results are rejected.

The retained independent Merisier capture pins the corrected first pruning date
at dispatch 35 to **1.0101020336151123**, replacing Julia's earlier
1.010102010001. The authentic FPA, prescribed values, tape, C++ record/replay,
expected observations, capture tools and build identities are all unchanged.
There was no new C++ build or capture for this correction.

## Merisier replay

The ordinary Julia engine was replayed through Kaimon with requested stage 2,
seed 1 and the same prescribed `.25,.75,.125,.625` stream. It matches all
**101 closed source dispatches, including 9 pruning events**, and **126
uniforms/calls: 122 residences and 4 axillary Bernoulli calls**. The existing
observer checks each committed dispatch before the next candidate and stops
before consuming a draw for an unsupported request.

The next source dispatch, **102, axis 1 at 1.0349999999999993**, reaches a delayed
RETARDE1/LP1 Bernoulli with interpolated probability
`0.39933332800865173` in native Float32. Julia stops with
`unsupported_call` / `unsupported_random_request`, reporting raw probability
`0.3993333392834`; narrowing it to Float32 gives the same native value. The
observer currently admits only Float32(.4) at that site. **Uniform 127 is not
consumed and stage 2 remains incomplete.** No new mechanism discrepancy is
established in the compared prefix, and no sampler scope is expanded here.
The [report](merisier-report.toml) retains compared and omitted fields.

The full diagnostic ran once, in **63.251 seconds** excluding Julia startup and
dependency loading, using `--compile=min -O0`. This is a validation timing,
not a production performance benchmark. Its
[log](merisier-diagnostic.log) and receipt identify the precise sources.

## Fast regression coverage and scope

The normal Merisier test stops just after dispatch 35, asserting the exact native
pruning date and a matched bounded prefix. This catches the corrected behavior
without repeating the longer 101-dispatch diagnostic on every focused run.
The retained source index still authenticates the full independent prefix.
The new small arithmetic tests cover operand-rounding boundaries, death/end
selection, the inactive sentinel, zero-lag retrodates, progressive selection,
invalid inputs and the ordinary queue. Three historical timing approximations
are replaced by exact native values.

The progressive-pruning anchor and coefficient precision are unchanged. This
patch does not establish complete parity for every pruning path: native
`nextTime` can also advance to a GU end before selecting a progressive event,
and coefficient narrowing is a separate question. The plant coordinator keeps
its existing monotonicity check; zero-lag retrodates are qualified here through
the ordinary queue. No public signature or time type changes; dates produced by
this shared planner now carry the native Float32 rounding, including authored
parameters.

Final Kaimon validation, Julia 1.13.1 and TestItemRunner 1.3.2:
**3,652 assertions pass**, in **59.468 seconds** including selected test-module
setup and excluding Julia startup/dependency loading. The runner reports
45.9 seconds inside the testsets. The [byte-identical driver](run-validation.jl)
selects only the new arithmetic tests, stage-two replay checks, event-queue tests,
six architecture cases, the same-time pruning guard in ordinary/coordinated
loops and the two synthetic pruning fixtures. The
[log](tests.log) records the exact selection; the
[Kaimon completion](kaimon-final-result.json) confirms exit 0, no timeout.

The full Merisier diagnostic has its own
[driver](replay-merisier.jl), [completion](kaimon-diagnostic-result.json) and
[comparison summary](comparison.json). It was not repeated in the normal test
suite. Both historical stage-one profiles and the unchanged bounded Rauh case
are covered by the focused tests.

All **842 other existing tracked files** remain byte-identical. The
[preservation receipt](preservation.json) records the baseline and the deliberate
three-assertion update in the historical architecture test. Earlier evidence,
all reference fixtures/capture tools and the replay observer remain unchanged.
The [validation receipt](validation.json) binds the tested sources and results.
No full-package suite, statistical ensemble or performance benchmark was run.

Run both Julia drivers only from a process started or controlled via Kaimon.
