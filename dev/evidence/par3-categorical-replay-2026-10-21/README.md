# PAR-3: native delayed cumulative transitions and Merisier stage two

The first previously unsupported categorical call is now identified at
`RamifEngineAMAP::testDelayedRamification`, delayed LP1 Markov branching.
An independently built C++ probe observes dispatch 102, axis 1, time
1.0349999999999993, GU 1/cycle 0, bearer test cursor 1, position 12,
direction 1, query age 1 and current age 2. Its effective previous state is
RETARDE1 (native code 2).

The authentic source row is **[0.800000011920929, 1, -0.800000011920929]**.
Its left-to-right Float32 cumulative thresholds are
**[0.800000011920929, 1.7999999523162842, 0.9999999403953552]**.
This is a legacy cumulative transition with an unreachable residual state,
not a valid categorical probability mass function. The original C++ selects
the first cumulative threshold strictly greater than `Float32(u)`. Its
thresholds are neither normalized nor sorted. Equality advances to the next
threshold. An undefined native array crossing is explicitly unsupported.

Julia's original kernel exposes canonical botanical state order and clips
the second source parameter to the remaining mass. The validation adapter
reads both actual FPA parameters at the real callsite, reconstructs the native
Float32 source row, checks the actual canonical weights produced by the
original kernel, then applies the native sequential transform to the shared
uniform. It maps the resulting source index to the actual previous botanical
state family. Expected results are checked after sampling and never injected.
Raw C++ state aliases are retained, while Julia compares the observable
botanical family rather than claiming equality of unobservable native aliases.

The explicit new `allow_categorical=true` mode requires
`allow_axillary=true, allow_interpolated=true, stage=2`, a distinct native
reference origin and a twenty-column tape. The extra columns retain all
three native row entries and the source previous state. C++ strict replay
checks every tape column before drawing; Julia compares the full calculated
row, CDF, real bearer, ages, position, direction and previous state family.
Earlier reference modes and fixtures remain immutable. Production sources
are unchanged. This conditional replay does not establish global botanical
or distributional parity.

Native deterministic categorical shortcuts are observed separately with zero
uniforms. They are retained by the extractor, while the adapter preserves
production shortcuts without comparing that separate zero-draw call stream.
The sampled-call qualification covers the unified one-draw stream only; it
does not establish equality of deterministic categorical call parameters.

## Observed bounded result

The source-built C++ record and strict replay are byte-identical and both
reach the actual requested horizon 2. Julia reaches that same horizon with
**123 completed dispatches** (114 growth and 9 pruning) and **229 shared
calls/uniforms**: 181 residences, 38 axillary Bernoulli calls and 10 native
cumulative transitions. All retained shared event and branch fields match,
including the 63 created-branch observations across completed dispatches.
There is **no first divergence** in this run. See the [raw Julia report](merisier-report.toml)
and [comparison scope](comparison.json).

The first newly supported call is 143: prescribed U=.125 gives native
index 0 and canonical one-based index 2, preserving delayed type 1. Source
and actual Julia rows and CDF agree before the draw. The independent source
also retains 55 zero-uniform categorical shortcuts and 55 final axes; their
separate shortcut parameters, final axis snapshots and final manifest are
not compared by this adapter. Geometry is outside this replay.

Bounded completion is reported by `status=bounded_stage_matched`,
`stop_kind=requested_stage_reached` and `requested_stage_completed=true`.
The inherited generic stop-report field `completed` remains false even for
historically successful bounded runs; it is not the stage acceptance flag.
The raw report's categorical omission list names the native aliases. The
[comparison receipt](comparison.json) additionally lists all seven retained
C++ categorical fields absent from the Julia call projection. No full-field
or global botanical/distributional parity claim follows from this result.

The predeclared record input remains 256 values of the repeated pattern
`.25,.75,.125,.625`, seed 1, with 512-event and 30-second native capture
limits. The accepted strict replay uses exactly the 229 consumed rows.
No bound was increased and no ensemble was run. Native argv,
pre-initialization HotStop and terminal all attest horizon 2. Private
probe/final builds and the original source remain outside Git; their
[retention receipt](native-retention.json) pins the source/build/tool evidence.

## Validation

Kaimon, Julia 1.13.1, TestItemRunner 1.3.2: **378 new assertions pass in
5.260 seconds** excluding startup/dependency loading. They cover source-vector
and context checks before drawing, signed residuals, nonmonotone sequential
CDFs, Float32 ties, undefined crossings, semantic index mapping, copy isolation,
strict origins/column formats, fixture integrity and one actual FPA/kernel
microcall. The microcall authors a small bearer context from the native
observations, rebasing only the isolated call ordinal; it does not reconstruct
the 101-event history. See [tests.log](tests.log).

The unchanged historical selections pass **2,451 interpolated assertions**
and **3,380 stage-two compatibility assertions**. Together with the final
new-file result this is **6,209 unique successful assertions**. The
[initial combined run](initial-combined-tests.log) has overall exit 1: its
single new microtest expectation used authored 0.8 rather than the exact FPA
token 0.800000011921. Only that new assertion was corrected to the analytical
token value; the helper and historical files are unchanged. The successful
new-file rerun is separate. An earlier [protocol run](initial-protocol-tests.log)
retains a test keyword-argument error corrected before the combined run.
No unsuccessful overall run is reported as successful.

The complete Merisier comparison ran **once**, through Kaimon, in
**109.851 seconds** with `--compile=min -O0`. It is a diagnostic cost, not a
production benchmark, and is excluded from the default cheap new tests.
[replay-merisier.jl](replay-merisier.jl) reproduces that diagnostic;
[run-new-validation.jl](run-new-validation.jl) selects the new tests and
[run-validation.jl](run-validation.jl) selects the three relevant test files.
Start all Julia drivers only from a Kaimon-controlled process.

All **109 offline C++ capture/extraction tool tests pass in 2.009 seconds**;
see the [log](cpp-offline-tests.log) and [receipt](cpp-offline-tests.json).
An additional real native replay changes only the second vector entry and
its consistent residual, leaving the scalar first probability unchanged.
The binary rejects it with `categorical_context_or_vector_mismatch` after
142 draws, **before U143**. Its [receipt](cpp-vector-guard.json) records the
expected native exit 86; this intentionally rejected run is not a source oracle.

All **891 frozen existing tracked files** remain byte-identical. Existing
changes are limited to the validation helper, focused runner and roadmap;
production sources, historical tests, fixtures and evidence are preserved.
The [preservation receipt](preservation.json), [source hashes](source-hashes.json)
and [validation receipt](validation.json) retain the exact scope. No full
package suite was required or run.

The new source observer is `capture_categorical_profile_replay.py` with
`categorical_replay.hpp`/`categorical_support.hpp`, strict twenty-column
validation in `categorical_replay_validation.py`, and independent source-only
projection in `extract_categorical_profile_replay.py`. The parent tools are
SHA-pinned and loaded in isolated modules. The offline suite is:

```sh
python3 -m unittest discover -s reference/legacy/cpp -p 'test*.py' -v
```
