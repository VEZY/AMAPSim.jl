# Mixed-law replay with an actively growing child

This extension combines the real positive `binodec(2, .5, 0)` preformation law
with Bernoulli survival at `.5`, in one bounded architectural profile. Only
the first realized parent internode can bear an immediate child. The child's
preformation is deterministic and its faster rhythm permits two growth
dispatches before the parent's growth unit ends. Horizon 2, maximum order 1,
one growth unit per axis, no dormancy, pruning, geometry or export.

The three contrasts use six uniforms each:

| Case | Uniform values in execution order | Survival outcome |
| --- | --- | --- |
| `all_survive` | `.25 .25 .25 .25 .25 .25` | Parent and child survive their tests |
| `parent_child_die` | `.25 .25 .25 .25 .75 .75` | Both die on their second growth dispatch |
| `cycle_tail_child_dies` | `.25 .75 .25 .25 .25 .75` | Parent survives its cycle tail; child dies on its second dispatch |

The first two uniforms are the two actual binomial trials. The remaining
uniforms drive parent survival at `.5`, child survival at `.75` and `1`, then
parent survival at `1`. The child has higher scheduling priority at the common
time `1`. Growth precedes mortality, so a failed survival test still realizes
that event's internode. These are conditional examples, without distribution
inference.

In the third contrast, the parent realizes one internode and consumes the
remaining empty test in the same event. The C++ engine temporarily repositions
on the last realized internode before branching (`Bud.cpp`), so the child is
still created on bearer rank 1 within the one-site production window. This
capture exposed a Julia bug: the window used the post-tail test position and
suppressed that child. The production fix retains the realized site's position
for branching while preserving the completed test counters. The original six
tape values and contexts were not adjusted to obtain agreement.

Each shared tape row has thirteen numeric columns:

```text
event_index axis_id time gu_index_zero_based cycle_index_zero_based test_cursor_zero_based role_code law_code n p d trial_index value
```

Role codes: `1` cycle preformation, `2` main survival, `3` cycle-tail survival.
Law codes: `1` binomial trial, `2` standalone Bernoulli. Binomial rows declare
`n=2,d=0,trial_index=1/2`; Bernoulli rows declare `n=1,d=0,trial_index=1`.
Comments beginning with `#` and empty lines are ignored. The bounded reader
accepts at most 64 rows and 8,191 ASCII bytes. All accepted captures consume the
whole tape; malformed, exhausted, surplus or incorrectly contextualized rows
fail rather than drawing from the native generator.

The C++ observer reads actual event, actor, growth-unit, cycle and test-cursor
getters at the original call sites. It checks the tape before returning each
uniform to the original transformation. The positive binomial still loops
over the original Bernoulli function; its `float` comparison is unchanged.
Without `AMAPSIM_ORACLE_MIXED_TAPE`, the original RNG path remains active.

The Julia helper `dev/mixed_replay.jl` obtains the current event from the real
queue and the active candidate state from RNG-specific observation wrappers.
Those wrappers delegate to the original engine methods with `invoke`; they
do not duplicate botanical updates. Axis ordinals follow all existing axes in
creation order, including axes that have not yet drawn. The profile has no
deletion. The test cursor uses actual mortality position under the explicitly
checked test/GU counting mode. Copies retain independent tape cursors and logs,
while the provider observes the candidate RNG passed to it.

Existing Bernoulli/binomial fixtures and producers remain unchanged. A separate
producer copies the pinned private C++ source externally, applies the existing
observers/ABI compatibility changes, then adds the mixed observations. The
fixture index pins tapes, input, raw traces, capture manifests and expectations
derived only from C++. Compiler/source/executable identities and complete
private build evidence remain outside the package.

An intentional rebuild uses new directories:

```sh
python3 reference/legacy/cpp/capture_mixed_replay.py build \
  --source-root /Users/rvezy/Documents/dev/AMAPSim/amapsim/thevitisnew/src \
  --build-root /private/tmp/amapsim-mixed-replay-build

python3 reference/legacy/cpp/capture_mixed_replay.py capture \
  --build-root /private/tmp/amapsim-mixed-replay-build \
  --input reference/legacy/cases/replay_microplant_mixed.fpa \
  --uniform-tape test/fixtures/mixed_replay/all_survive/uniforms.txt \
  --output-root /private/tmp/amapsim-mixed-replay-all-survive \
  --stage 2 --seed 1
```

Normal tests read retained C++ traces without Docker or C++ compilation. Run
`dev/run_deterministic_replay_tests.jl` through Kaimon for the Julia tests and
`python3 -m unittest discover -s reference/legacy/cpp -p test_mixed_replay.py -v`
for the offline capture harness.

This prototype covers a single profile, two laws and a small execution history.
It is not an arbitrary replay/checkpoint system or full Rauh/Merisier parity.
The source-built instrumented executable remains distinct from the archived
historical binary.
