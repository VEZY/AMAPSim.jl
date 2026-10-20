# PAR-3: authentic Rauh stops before the first growth event

The authentic Rauh FPA was run first, requesting stage 1 with seed 1. The
independent source-built C++ capture and its strict replay both stop at the
initial nondifferentiation call `binodec(-1, 1, 0)`. They consume the supplied
uniform `.25` and return raw count **0**. Ordinary Julia model construction,
observed through RNG-specific wrappers invoking the original kernel, returns
**0 without consuming a uniform**. The [actual report](observed-report.toml)
records this first **RNG consumption difference**, before any scheduled event.

The requested stage 1 was **not reached**: stage reached 0, zero events,
`completed=false`. This is not a botanical mismatch or evidence of short-stage
plant parity. The checkpoint precedes the residence adjustment from zero to
one, initial differentiation, bud attachment and scheduler registration. No
extra Julia draw was inserted and no subsequent call was attempted.

The [fixture index](../../../test/fixtures/short_profile_replay/index.toml)
binds the unchanged authentic FPA, prescribed value, contextualized tape,
seven-record raw record/replay prefixes, manifests and C++-derived expectation.
The original source tree SHA-256 is
`30459faa11d88eef06a09fb5cda7530f0b6b1a405de7f0373791e4a0983de273`;
the separate source-built executable is
`df8e14f3c3d625350bc48416f9ffe4d756929c39048f73f469eaf145641b398b`.
The deliberate C++ exit 87 denotes this incomplete prefix, not a finished
simulation. Full private sources, executable, build and execution evidence
remain in the parent workspace under
`archive/validation/short-profile-replay-2026-10-20`.

Validation via Kaimon, Julia 1.13.1: **1,796 assertions passed**, including
**195 new checkpoint assertions** and all **1,601 prior focused regressions**.
Discovery and execution took **34.521 s**, excluding startup and dependency
loading; the new testset reported **2.0 s**. The [log](tests.log) includes the
expected model-construction diagnostic when the audit deliberately throws.
No full-package suite, distribution ensemble or later growth stage was run.
The offline producer tests pass **6 cases**; the C++ header probe passes
**13 cases**. Ordinary Julia tests read retained evidence and do not compile C++.

The [receipt](validation.json) and [tested hashes](source-hashes.json) record
provenance and scope. All **662 frozen existing files**, including production
code, prior references and prior evidence, remain byte-identical. Existing
edits are limited to the focused runner and roadmap. The
[protocol](../../../reference/legacy/cpp/SHORT_PROFILE_REPLAY.md) describes
reproduction and the strict stop behavior. Merisier is the next independent
confirmation; its capture has not been run in this phase.
