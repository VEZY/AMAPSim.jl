# Static mechanism and protocol review

This review is based on saved source, reports and process receipts. It does not
start Julia or claim an additional execution. Candidate measurement numbers and
functional test outcomes remain pending at the time of this review.

## Production change

The production diff adds `@inline` to
`Base.getproperty(group::ParameterGroup, name::Symbol)` in
`src/parameters/types.jl`. Its body, dispatch signature, struct layout and all
call sites are unchanged. Both the special `:values` branch and the ordinary
NamedTuple property projection remain the same expressions. It adds no RNG
operation, cache, copied state or reordered model operation. Inlining can expose
the constant property name and concrete NamedTuple field to the caller's
optimizer, potentially avoiding materialization/boxing of a large wrapper.
That last mechanism is a compiler explanation, not proof of a measured byte
share or a claim that every call is now allocation-free.

## Original measurement block and interrupted profiling

The original raw report remains `status = "failed"`, with error
`soft budget before profile preparation`. Its final Kaimon-controlled process
receipt records **218.915978292 s**, exit code **1**, termination signal **0**,
and `timed_out = false`. It must not be represented as a fully successful child.

The complete uninstrumented block was checkpointed before that trailing failure:
13 ordered priming rows and 65 warm rows from five fresh 13-checkpoint
trajectories. All 60 positive-horizon warm compile/recompile counters are zero.
There are **28 full exact-state records** in that block: all 13 priming horizons,
then the three declared neighboring guards (2, 2.25, 2.5) in five warm
trajectories. The other warm rows are explicitly `timed_only`; they must not be
described as full exact-state checks at all 78 rows.

The exact records include all source attributes, parameter digest, canonical
private-runtime digest and per-field digests, PSE step, node count, and full
serialized architecture RNG. Historical all-grid priming comparisons and the
original frozen RNG references are separate guards. Candidate priming must
compare the complete records to this baseline, and its retained warm neighboring
guards must do the same.

The saved original `before/measure-source.jl` matches its original protected
harness digest. Post-exit source guards were captured before edits: 160 internal
protected paths and 287 externally protected paths, both unchanged. An offline
execution of the existing auditor's baseline-only inspection passes 1,714
checks. These guards and the preserved failure explain the narrow reuse of the
completed measurement block; they do not manufacture a missing profiler result.

The candidate harness changes baseline acceptance and skips redundant CPU
profiling to fit the remaining budget. The bodies from `fresh` through
`prepared_transition` (including the measured transition and state checks) are
byte-identical between saved original and candidate harnesses. No timing-body
change is involved in the comparison.

The original CPU flat/tree reports were completed after three sampled
transitions; each text reports 804 total snapshots. The flat `advance_to!`
stack entry has 355 inclusive counts. These counts overlap across stack frames
and include broader process activity. They cannot establish disjoint time or
allocation-byte shares. In particular, the CPU profile alone does not identify
the ParameterGroup accessor as the dominant byte allocator. **There is no fresh
original allocation-profile result for this h2 to h2.25 transition.**

## Historical allocation corroboration

An existing completed sampled stage-3 report identifies the same accessor:

`dev/evidence/perf2-growth-hotspot-2026-10-21/runs/after-rauh/profile/profile.toml`

It records `getproperty @ .../src/parameters/types.jl:105` with **27 sampled
allocation events and 23,848 observed sampled bytes**, within 2,476 total
allocation samples and 633,849 observed sampled bytes, at sampling probability
0.001. The corresponding
`runs/after-rauh/source-before.json` pins `src/parameters/types.jl` to
`d9b4490e34b2128eaac290a7cae7f7c0feeea7f3c35c7e256d31666742192027`,
exactly the current original accessor source hash.

This is evidence that boxed parameter projection was an existing allocation
candidate on the identical accessor source. The historical workload is stage 3,
and other package sources have changed since that report. It is **not** a fresh
h2.25 baseline allocation profile and cannot assign that historical sample
percentage or byte volume to the current transition.

## What the controlled comparison can establish

Only the compiler hint changes in production. If the candidate's uninstrumented
transition bytes fall substantially while all declared exact-state and full RNG
guards pass, the original/candidate comparison empirically identifies allocation
volume eliminated by exposing these parameter projections to the compiler.
Exact total allocation volume comes from uninstrumented `@timed` counters, not
from multiplying sampled bytes by the inverse sample probability. It does not
provide exact original allocation-site byte attribution, nor prove a single
globally dominant function.

An isolated production-accessor versus preserved-original-accessor allocation or
code-generation probe would strengthen the boxing explanation if budget permits.
It should preserve identical inputs and returned values, keep compile costs out
of retained allocation measurements, and remain separate from the plant timing.
The candidate's fresh allocation sampler can identify remaining costs, with its
observed sample counts/bytes reported as samples. It cannot substitute for the
missing original sampler.

## Focused functional coverage

`focused.jl` selects five existing TestItemRunner files without editing them. It
copies their byte-identical text into a temporary discovery folder, checks that
the selected sources do not depend on `@__DIR__` or `@__FILE__`, and checks their
hashes again after the run. It records actual TestItemRunner counts only after
successful execution.

The selected tests cover:

- Parameter interpolation and validation, legacy schema/parser/round-trip,
  nested botanical parameter projections and source-aware errors.
- Immediate, delayed, traumatic and cycle-delayed branching laws, residence
  caps, production windows, signed vigor rules, and direct `.values` access.
- Dimension/angle laws and deterministic supplied-draw geometry formulas.
- Bud candidate field preservation, mutable isolation and alias behavior,
  copied RNG equivalence, and transaction abandonment after an authored failure.
- Axis-owned preorder, live node identity, topology mutations, detached axes,
  physical neighbors, first-match ties and invalid-index handling.

This is appropriate focused functional coverage for a body-preserving compiler
hint, alongside the live exact plant/RNG comparisons. It is not a fresh full
package suite, fresh C++ replay campaign, Merisier performance qualification, or
rendering/geometry-pipeline performance rerun. Successful execution and actual
counts must be taken from the eventual focused test receipt; this static review
does not assert they have passed.
