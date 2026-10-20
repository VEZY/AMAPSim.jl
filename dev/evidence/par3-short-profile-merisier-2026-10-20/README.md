# PAR-3: Merisier confirms the first initialization consumption difference

After Rauh validation and publication in `f0f0c53`, the authentic Merisier FPA
was run independently with the same source-built executable, stage 1 request,
seed 1 and supplied uniform `.25`. The C++ record and strict replay again
observe `binodec(-1, 1, 0)`: raw result **0**, **one uniform consumed**. Julia's
ordinary model construction returns the same raw result **without a draw**.
The [actual report](observed-report.toml) stops at this first consumption gap.

Both profiles stop before growth: stage reached **0**, **zero events** and
`completed=false`. This establishes an RNG stream difference, not a botanical
difference, stage-1 parity or distribution equivalence. The audit stops before
zero-to-one residence adjustment, initial differentiation or a second law
call. It preserves the existing Julia endpoint shortcut. No extra draw or
compatibility transform was added to continue past the discrepancy.

The [two-case index](../../../test/fixtures/short_profile_replay/index.toml)
binds each authentic FPA to its own capture, expected checkpoint and manifest.
The two inputs differ; tests reject exchanging their references even though
their first law, raw prefix and uniform agree. All eight Rauh case artifacts
and its earlier [validation evidence](../par3-short-profile-rauh-2026-10-20/README.md)
remain unchanged. Per-directory Git attributes preserve authentic FPA bytes.

Final validation via Kaimon, Julia 1.13.1: **1,863 assertions passed**, including
**262 short-profile assertions** and all **1,601 earlier focused regressions**.
Discovery and execution took **35.477 s**, excluding startup and dependency
loading; the short-profile testset reported **5.1 s**. See the [log](tests.log).
The model-construction messages are expected diagnostics from intentional
first-stop exceptions. The offline producer tests pass **6 cases** over both
profiles; the unchanged header's **13 probes** passed in the Rauh phase.
Normal tests use retained references without Docker or C++ compilation.
No full-package suite, ensemble or subsequent growth stage was run.

The pinned original source tree is
`30459faa11d88eef06a09fb5cda7530f0b6b1a405de7f0373791e4a0983de273`;
the shared source-built executable is
`df8e14f3c3d625350bc48416f9ffe4d756929c39048f73f469eaf145641b398b`.
All four C++ prefixes (record/replay for each profile) contain seven records
and deliberately exit 87; the harness accepts only a fully checked prefix.
Private source, binary, build and process evidence remain outside Git in the
parent workspace under `archive/validation/short-profile-replay-2026-10-20`.
This does not validate the separately archived historical executable.

The [receipt](validation.json) records scope, provenance and [tested hashes](source-hashes.json).
All **662 original frozen files** and **684 phase-1 frozen files** remain
byte-identical, including production code, helpers and capture producers.
Existing edits in this phase are limited to the index, focused test and roadmap.
The next implementation step is to resolve the legacy consumption contract
for this deterministic endpoint before resuming the short-stage comparisons.
