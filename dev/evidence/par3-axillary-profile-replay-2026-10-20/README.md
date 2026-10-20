# PAR-3: native axillary Bernoulli and Merisier replay

The C++ observer now records the previously unsupported Bernoulli at the actual
`RamifEngineAMAP::verticille()` callsite. It is a **delayed RETARDE1 branch
(source mechanism 2), lateral production 1**, not an immediate branch. The
observed probability is `0.40000000596046448`, the native Float32 representation
of 0.4. The original native comparison and deterministic endpoint shortcuts
remain in place; instrumentation observes the uniform, Float32 conversion and
returned result.

Merisier was replayed with seed 1 and the same predeclared pattern
`.25,.75,.125,.625`, requesting stage 1. The independent source capture and
strict C++ replay are byte-identical. Julia agrees through that horizon on
the observed calls, events and branch fields: **22 events and 38 uniforms**,
partitioned into **34 residence calls and 4 axillary Bernoulli calls**. No first
divergence was found within this horizon. The final
[Merisier report](merisier-report.toml) records `bounded_stage_matched` and
`requested_stage_completed=true`; it retains the compared and omitted fields.

| Source call | Event | Bearer test cursor, zero based | Uniform | Bernoulli result |
| ---: | ---: | ---: | ---: | ---: |
| 28 | 21 | 11 | 0.625 | 0 |
| 29 | 21 | 10 | 0.25 | 1 |
| 32 | 21 | 9 | 0.625 | 0 |
| 33 | 21 | 8 | 0.25 | 1 |

Each call has LP 1, slot 1 of 1, bearer/query reference age 0 and current
candidate reference age 1. The actual scanned bearer differs from the bud's
completed test counter. The two successful decisions initialize real children,
interleaving their residence draws in the source call stream. Their birth
coordinate is the theoretical GU end, 1.0; their first dispatch is beyond the
requested horizon. Native coordinates are virtual development coordinates,
not physical-time units. This is bounded agreement conditioned on the supplied
draws, without a claim of full geometry or plant-distribution parity.

## Reference and observer contract

The [fixture index](../../../test/fixtures/axillary_profile_replay/index.toml)
binds authentic FPA bytes, the prescribed values, contextualized tape,
record/replay observations, process statuses, manifests and C++-derived
expectations. It remains a C++ reference; Julia acceptance is recorded
separately here. The tape has the prior 13 columns followed by LP, slot and
whorl size. Residence rows use zeros for those three fields. The unified
`calls` array preserves actual consumption order; `residences` and
`axillary_calls` are exact partitions.

The new C++ scope is limited to RETARDE1/LP1/Float32(0.4), plus the previously
reviewed negative-count, p=1 residence threshold. Other active laws stop before
drawing. Bounds remain 256 uniforms, 512 events and a 30-second source capture
timeout. Stage 1 completes well inside them. Native successful exit code 1
and capture harness exit code 0 are retained independently. No geometry export
was requested. No original C++ source, previous producer, header or fixture
was edited.

Julia explicitly opts in with `allow_axillary=true`. The original engine loop
and public sampling entry point still choose slots; a validation-only RNG
supplies the prescribed values and applies the reviewed native Float32
comparison. Runtime context comes from the real delayed scan's captured
phytomere, its GU/cycle/legacy test rank, actual LP and candidate vigor state.
No expected observation is used to construct that context or a sampling result.
The observer checks each call before drawing and each committed event before
the next candidate. Copies isolate cursors, observations and construction state.
Child initialization temporarily leaves the axillary scope. The default
13-column mode preserves the prior behavior and unsupported-law boundaries.

This validation helper depends on the pinned internal delayed callback shape.
It reads only the explicitly named `phytomer` and `previous_state` captures,
including a defined `Core.Box` when present, and validates node identity,
ancestry, integer ages, LP and mechanism before the draw. A changed callback
shape is refused. This is an internal validation adapter; no production API
or botanical algorithm was changed.

## Validation and preservation

Kaimon, Julia 1.13.1: **387 historical regression assertions and 1,651 new
assertions passed, 2,038 total**, in **85.096 s + 34.495 s**, excluding Julia
startup and dependency loading. The standalone final Merisier comparison took
**6.130 s**. These diagnostic runs use `--compile=min -O0`; their timings are
not production performance benchmarks.

The [receipt](validation.json) and exact source hashes record the final Kaimon
runs. The [historical regression log](regressions.log) covers both prior
authentic profiles, birth scheduling, terminal timing, transactional copies
and previous boundaries. The [new test log](axillary-tests.log) covers the
native Float32 boundary, actual source calls, callback guards, interleaved
child initialization, and first-stop behavior. Deliberately changed contexts
stop before call 28 consumes its uniform; a changed expected result stops
after that single attempted draw and before event 21 commits. A changed child
residence at call 30 stops before its next draw. Fixture tests require neither
Docker nor a C++ compilation. The offline capture/extraction tools pass
13 tests; their [log](cpp-offline-tests.log) is retained separately.

All **774 frozen existing files** remain byte-identical, including production
sources and earlier fixtures/evidence. Existing edits are confined to the
validation observer, focused runner and roadmap. No statistical ensemble or
full-package suite was run. Per-fixture attributes preserve original FPA bytes
in Git.

The original source tree SHA-256 is
`30459faa11d88eef06a09fb5cda7530f0b6b1a405de7f0373791e4a0983de273`;
the final source-built executable is
`e5b8423bb796b74915b1bbd15f03355a993d420aeccef10a9f2325ca9541f55d`.
Private sources, both build attempts, raw process evidence and inventories
remain outside Git under the parent workspace's
`archive/validation/axillary-profile-replay-2026-10-20`. The earlier probe that
identified the real delayed callsite is retained there. This does not validate
the separately archived historical executable.

To reproduce the new capture, use `capture_axillary_profile_replay.py build`
with `--source-root` and a new `--build-root`, then its `record` and `replay`
subcommands with the authentic input, `--stage 1 --seed 1`, and respectively
the retained `values.txt` and generated `uniforms.txt`. The raw-only extractor
accepts `--raw`, `--capture`, `--tape`, `--values` and a new `--output`.
The focused Julia runner includes the new test file and must be launched via
Kaimon. The offline tooling check is:

```sh
python3 -m unittest discover -s reference/legacy/cpp \
  -p test_axillary_profile_replay.py -v
```
