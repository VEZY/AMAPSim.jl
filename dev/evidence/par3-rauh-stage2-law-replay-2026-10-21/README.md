# PAR-3: Rauh stage-two preformation binomial replay

The previously unsupported request before U74 is identified at
`CycleAMAP::init` (`CycleAMAP.cpp:135`), after the native preformation cap.
It is a positive shifted `binodec` aggregate with **n=1, rounded n=1,
p=0.8999999761581421 (Float32), d=0**, containing one internal Bernoulli
trial. The old terminal's Bernoulli n=1 was not enough to identify that
aggregate; an independent source probe now records its true caller and
parameters before drawing.

The first call is dispatch 30, axis 29, developmental coordinate 1.04,
query/current reference age 77, initialization cycle 0 and available budget
25. The GU and test getter context is captured before the new GU is prepared;
the cycle field records the actual target argument of `CycleAMAP::init`.
Julia takes its own real state snapshot before `_prepare_cycle!`, then observes
the original `initialize_cycle` and post-cap `sample_shifted_count` arguments.
It compares actual/native trial rounding, n/p/d, ages, target cycle and budget
before sampling. The original kernel supplies the count and adds the shift.
Only the compatibility sampler uses `Int(Float32(u) < Float32(p))`; expected
results are checked afterwards and never injected.

The separate `allow_rauh=true,allow_axillary=true,stage=2` mode requires its
own independent origin and twenty-column tape. It is exclusive with the
interpolated and categorical modes. Only residence roles 4/5 and this reviewed
preformation role 8 are admitted. Active preformations must round to one trial
in both actual Julia and native Float32 arithmetic. Any finite active p at
this site is compared per call, without a probability whitelist. Other active
trial counts or random sites stop before their next draw. Production `src/`,
historical modes, tests and references are unchanged.

## Observed bounded result

The independent C++ record and strict replay are byte-identical. Julia matches
**161 completed dispatches** (157 growth + 4 pruning), the shared fields of
**96 created-branch observations**, and **256 calls/uniforms**:
251 residences + 5 preformation binomial aggregates. There is no first
mismatch in this bounded comparison. See the [Julia report](rauh-report.toml)
and [exact comparison scope](comparison.json).

| Call | Dispatch | Axis | U | Native/Julia aggregate result |
| ---: | ---: | ---: | ---: | ---: |
| 74 | 30 | 29 | .75 | 1 |
| 76 | 31 | 28 | .625 | 1 |
| 78 | 32 | 27 | .75 | 1 |
| 80 | 33 | 26 | .625 | 1 |
| 82 | 34 | 25 | .75 | 1 |

All five calls have the parameters and age listed above. The internal trial
is recorded separately by C++, then bound to its shifted aggregate; it does
not add a pseudo-call to the unified 256-call stream. Julia compares its
trial result through that aggregate observation, without comparing the whole
separate trial-record array.

The next stop is the **existing 256-uniform limit before U257**, rather than
a newly unsupported law or a botanical mismatch. Only **254 calls belong to
closed dispatches**; the last two belong to the interrupted dispatch 162.
Its scheduled actor is **axis 16**, time 1.3600000000000003. Call 255 advances
that actor's vigor; call 256 starts a new constructor, **axis 98**. The next
residence has query/current ages 76/75, n=-1,p=1,d=0. Julia matches its retained
runtime context before consuming any U257. This unfinished constructor is not
claimed as a committed attachment. No branch-created observation exists for it.

The report is `reference_prefix_matched/cpp_residence_reference_exhausted`,
with `pending_residence_context_checked=true` and
`requested_stage_completed=false`: **Rauh stage two remains incomplete**.
Native argv, pre-initialization HotStop and terminal attest requested horizon 2;
no simulation completion is inferred from the harness. The raw terminal and
final capture manifest say `uniform_budget`; an inherited pre-adapter stdout
label is not used to classify the stop.

The predeclared 256 values remain the repeated pattern `.25,.75,.125,.625`,
seed 1, with 512-event and 30-second native capture bounds. No bound was
increased. The source retains **55 deterministic preformation observations**
and **36 deterministic categorical observations**, all without uniforms.
These separate zero-draw streams are not compared by the Julia adapter.
The [comparison receipt](comparison.json) lists all ten C++ preformation
fields absent from its Julia call projection. Geometry and final MTG snapshots
are not qualified. This conditional trace does not establish global botanical
or distributional parity.

## Validation

Kaimon, Julia 1.13.1 and TestItemRunner 1.3.2: **6,645 selected assertions pass**
in **55.646 seconds** excluding startup/dependency loading. This includes
**436 new assertions** in a **2.9-second testset**, plus the unchanged 378
categorical, 2,451 interpolated and 3,380 stage-two compatibility assertions.
The earlier 107-assertion protocol probe is included in those 436 and is not
counted again. Both runs have exit zero; see [tests.log](tests.log),
[protocol-tests.log](protocol-tests.log) and the [receipt](validation.json).

The new tests exercise Float32 ties, shifted results, rounding mismatches
before zero-count shortcuts, context drift before drawing, candidate copy
isolation, strict origins/tape formats, source integrity and one actual
FPA/kernel microcall. That microcall authors the observed age-77 pre-state and
runs the original `_prepare_cycle!` with the real FPA. Only its isolated call
ordinal is rebased; it does not replay the previous 29 events. It distinguishes
the exact FPA token 0.899999976158 from the native Float32 value above.

The full bounded Rauh comparison ran once through Kaimon in **172.803 seconds**
with `--compile=min -O0`. This is a diagnostic cost, not a production benchmark;
it is excluded from the default new tests. [replay-rauh.jl](replay-rauh.jl)
reproduces that diagnostic, [run-validation.jl](run-validation.jl) selects the
four focused test files, and [run-new-validation.jl](run-new-validation.jl)
selects only the new file. Start Julia drivers only in a process controlled by
Kaimon. No full package suite or ensemble was run.

All **121 offline capture/extraction tool tests pass**, including 12 new ones;
see the [log](cpp-offline-tests.log) and [receipt](cpp-offline-tests.json).
The measured suite wall time is 4.376 seconds. An additional real native
replay changes only the first preformation shift from d=0 to d=1, leaving n,
p, U and context unchanged. The binary rejects it after 73 uniforms, before
U74, with `rauh_context_or_binomial_parameter_mismatch`. Its
[receipt](cpp-shift-guard.json) records the expected native exit 86 and producer
exit 1; the intentionally rejected run is not an accepted oracle.

All **927 frozen existing tracked files** remain byte-identical. Existing
changes are limited to the validation helper, focused runner and roadmap;
production sources, old fixtures, tests and evidence are preserved. See the
[preservation receipt](preservation.json), [source hashes](source-hashes.json)
and [native retention receipt](native-retention.json). Private source/probe/final
builds remain outside Git in `archive/validation/rauh-stage2-law-replay-2026-10-21`
in the parent workspace. The new producers and projections load SHA-pinned
parents in isolated modules; no earlier observer is rewritten.

```sh
python3 -m unittest discover -s reference/legacy/cpp -p 'test*.py' -v
```
