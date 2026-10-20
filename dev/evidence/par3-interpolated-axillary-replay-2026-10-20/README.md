# PAR-3: interpolated delayed axillary Bernoulli and Merisier stage two

A new explicit validation mode instruments the same RETARDE1 delayed branch
(source mechanism 2), lateral production 1, with its actual interpolated
probability. At this reviewed callsite it admits finite native Float32
`0 < p < 1`; it does not whitelist individual points along a curve. Exact production
endpoints 0/1 retain their no-draw shortcuts; raw active Float64 values that
narrow to endpoints remain explicitly unsupported. Other random laws/sites
remain unsupported. The production simulator and original C++ Bernoulli transform
are unchanged. The observer records the probability supplied to that transform.

Julia opts in with `stage=2,allow_axillary=true,allow_interpolated=true` and
requires the new independent source origin. It obtains the bearer, legacy
indices, query/current reference ages, LP and slot from the real callback and
plant state. The calculated probability is narrowed to Float32 and compared
exactly with the C++ observation **before** drawing. Results come from the
supplied uniform with the native strict `Float32(u) < p32` comparison, not from
expected results. Earlier reference origins and their Float32(.4) guards remain
strict when this new mode is not selected.

## Observed replay

Merisier requests native stage 2, seed 1 and the unchanged prescribed pattern
`.25,.75,.125,.625`. The new independent native record and strict C++ replay
are byte-identical. Their bytes preserve the old capture prefix up to its
previous unsupported terminal. Julia matches **101 closed dispatches**
(92 growth events and 9 pruning events) and **142 calls/uniforms**
(130 residences and 12 axillary Bernoulli calls) on the retained shared fields.
The full [report](merisier-report.toml) records compared and omitted fields.

The newly observed Bernoulli calls all have native probability
`0.39933332800865173`, bearer/query reference age 1, current reference age 2,
GU 1/cycle 0 in zero-based native indices, and LP 1/slot 1 of 1.

| Source call | Bearer test cursor, zero based | Uniform | Native/Julia result |
| ---: | ---: | ---: | ---: |
| 127 | 12 | .125 | 1 |
| 130 | 11 | .75 | 0 |
| 131 | 10 | .125 | 1 |
| 134 | 9 | .75 | 0 |
| 135 | 7 | .125 | 1 |
| 138 | 5 | .75 | 0 |
| 139 | 3 | .125 | 1 |
| 142 | 2 | .75 | 0 |

Successful calls interleave the real initial/transition residence draws of
four child initializations, source axes 42–45. The 142 calls comprise **125
calls in closed dispatches and 17 calls in the interrupted dispatch 102**.
The C++ raw records four additional branch creations in that interrupted
dispatch, while `expected.branches` contains only the 40 branches of closed
dispatches. Those four pending attachments are not claimed as committed or
compared by the completed-event observer.

The next boundary is a **categorical request before uniform 143**, still in
dispatch 102, axis 1 at 1.0349999999999993. C++ reports `categorical`, `n=3`
and terminal field `p=0.800000011920929`; its generic role-0 terminal does not
qualify the callsite or full probability vector. Julia stops on
`Distributions.Categorical{Float64, Vector{Float64}}`. Equal categorical
parameters are not established. The report is `unsupported_call` /
`unsupported_random_request`, with **stage 2 incomplete** and no global parity
claim. No categorical draw or synthetic continuation is supplied.

## Bounds and preservation

The tape remains sixteen columns, with **256-uniform / 512-event** bounds and
a **30-second C++ capture timeout**. The new source wrapper/header/extractor
are pinned derivations of the preserved lifetime observer and pruning mapping,
loaded in isolated modules. Native argv, pre-initialization HotStop and terminal
all attest the requested horizon 2. Constructor IDs remain unique across pruning.
The source tree hash remains
`30459faa11d88eef06a09fb5cda7530f0b6b1a405de7f0373791e4a0983de273`.
Private source/builds and the earlier narrow admission prototype are retained
outside Git under `archive/validation/interpolated-axillary-replay-2026-10-20`
in the parent workspace; the narrow prototype was not used to capture a plant.

## Validation

Kaimon, Julia 1.13.1, TestItemRunner 1.3.2: **2,451 new assertions pass** in
**6.151 seconds** excluding Julia startup/dependency loading, alongside
**3,380 historical stage-two assertions** that passed in the earlier combined
run (40.0 seconds inside their testset). This is **5,831 unique successful
assertions**; the initial 109-assertion protocol probe is not added again.

The first combined run reported one error in the new isolated microtest: its
anonymous callback lacked the explicitly required `phytomer` field under
test execution. The test now uses an explicit callable fixture with
`phytomer`, `previous_state` and output fields. Only that new test file changed;
the helper and historical tests are byte-identical to the combined run. The
[new-file rerun](tests.log) is fully successful. The
[initial combined log](initial-combined-tests.log) retains both that error and
the successful historical subset; the [receipt](validation.json) records their
separate exit statuses. No failed run is reported as an overall success.

The new tests cover the Float32 threshold including equality, canonical tape
probabilities, source-context drift before drawing, candidate copies, explicit
origin/opt-in, legacy guards and budgets. Two small MTG callsite projections
use actual Merisier FPA curves and retained calls 127/130, producing results
1/0. Only the isolated call ordinal is rebased; these projections do not claim
to simulate the 101-event history. The full profile comparison ran once via
Kaimon in **65.925 seconds**, with `--compile=min -O0`, reaching the categorical
boundary. These timings are validation costs, not production benchmarks.

The [combined driver](run-validation.jl) reproduces the two-file selection;
[the new-file driver](run-new-validation.jl) reproduces only the repaired tests.
The [profile driver](replay-merisier.jl) performs the full comparison. Run each
only from a process started or controlled via Kaimon.

All **97 offline capture/extraction tool tests pass** in **1.258 seconds**
(87 historical and 10 new); see the [log](cpp-offline-tests.log) and
[receipt](cpp-offline-tests.json). They cover probability/site guards,
record/replay integrity, old-prefix preservation and both import/extraction
orders of the isolated producers. No native simulation is run by these tests.

All **857 frozen existing tracked files** remain byte-identical, including
production sources, old fixtures and earlier evidence. Existing edits are
limited to the validation helper, focused runner and roadmap. The
[preservation receipt](preservation.json), [comparison summary](comparison.json)
and [source hashes](source-hashes.json) record their exact scope. No ensemble
or full-package suite was run.

For a fresh native capture, use `capture_interpolated_axillary_profile_replay.py`
with new build/output paths, then its record/replay commands with
`--stage 2 --seed 1` and the retained prescribed values/tape. The raw-only
extractor is `extract_interpolated_axillary_profile_replay.py`. All dependencies
and the new header are hash checked. The offline tool suite is:

```sh
python3 -m unittest discover -s reference/legacy/cpp -p 'test*.py' -v
```
