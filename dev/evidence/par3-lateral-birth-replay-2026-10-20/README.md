# PAR-3: lateral birth dates and bounded profile replay

The production correction follows `RamifEngineAMAP::verticille()` in the
independent C++ source: only immediate `ANTICIPE` branches whose nature is
`SimpleImmediateOrgan` (Nature 2) use `timeloc - theBud->timeForATest`.
The interval belongs to the bearer and is its current, post-growth value.
At a GU ending, timing is refreshed below the physiological-age ceiling even
when the bearer reaches its maximum GU count or dies. At the age ceiling it
retains the previous interval, matching the C++ condition. This refresh adds
no parent event when the bearer has ended.
Other immediate natures retain `timeloc`. Axis, annual shoot and bud birth
attributes now agree, and the first child event is scheduled from that birth
plus the child's interval. Creation context and RNG observation time remain
the actual parent dispatch time. The ordinary engine preserves the source
ordering, including a child event earlier than the dispatch that created it.

The same authentic inputs and prescribed pattern `.25,.75,.125,.625` were
replayed first for Rauh, then Merisier, using independently captured C++ data.

| Profile | Result on observed fields | Matched events | Residences / uniforms |
| --- | --- | ---: | ---: |
| Rauh | Requested stage 1 reached without divergence | 29 | 73 / 73 |
| Merisier | Closed prefix matched; replay tool stops before Bernoulli | 20 | 27 / 27 |

The [Rauh report](rauh-report.toml) records `bounded_stage_matched` and
`requested_stage_completed=true`. The [Merisier report](merisier-report.toml)
records `unsupported_call`, not a botanical divergence. Its C++ source stops
before the next uniform at event 21, development coordinate
`0.032499999999999994`, on Bernoulli probability
`0.40000000596046448` (Float32). The Julia audit reaches a Bernoulli request
after the same 20 events and 27 uniforms. No Bernoulli draw or outcome is
invented. These coordinates are native developmental coordinates, not
physical-time units.
Merisier's 27 uniforms include 26 through its 20 closed events and one
residence in the open event 21. The pending event guard runs before that
preparation; a deliberately changed pending actor or time stops at 26 draws.

The compared event and branch fields, first-stop diagnostics and omitted
fields are retained in both reports. This establishes agreement within the
observed horizon and prescribed draws. It does not establish full plant,
geometry or distribution parity. Merisier stage 1 remains incomplete.
The next step is an independently instrumented Bernoulli scope, with actual
site context and record/replay observations, before extending its audit.

## Independent reference and bounds

The [fixture index](../../../test/fixtures/lateral_birth_replay/index.toml)
binds input bytes, raw record/replay data, uniforms, process statuses,
manifests and C++-derived expectations. The new wrapper derives its header
from the pinned prior header with exactly one change: input capacity
64 to 256. It changes no botanical equation or native sampling transform.
The 512-event bound and 30-second capture timeout remain. The longer input
pattern permits Rauh's 73 uniforms; the previous 64-value fixture remains
unchanged. Source record and strict replay are byte-identical for each profile.
Rauh exits with the native successful code 1; Merisier exits 88 at the
explicit unsupported law. Both capture harnesses exit 0.

The Julia observer accepts at most 256 contextualized uniforms, compares
committed events before the next candidate, checks retained pending event
and residence contexts at incomplete boundaries, and rejects an extra event
inside a completed C++ horizon before it mutates the plant. It supplies no
fallback RNG and runs through the ordinary engine.

The source tree SHA-256 is
`30459faa11d88eef06a09fb5cda7530f0b6b1a405de7f0373791e4a0983de273`;
the new source-built executable is
`520fa7e34cccb045eb7a37ddcc5a4425d558d0bde6cafe60d0d99dd83a6b755d`.
Private source copies, executable, build manifest, process evidence and
retention inventory remain outside Git in the parent workspace under
`archive/validation/lateral-birth-replay-2026-10-20`.
This does not validate the separately archived historical executable.

## Validation

Kaimon, Julia 1.13.1: **3,431 regression assertions + 387 residence/lifecycle
assertions passed**, **3,818 total**, in **70.957 s + 80.613 s** excluding Julia
startup and dependency loading. Standalone final profile reports took 7.358 s
for Rauh and 4.278 s for Merisier. These diagnostic timings use
`--compile=min -O0` and are not production performance benchmarks.
The new offline capture/extraction tools pass **15 tests** in 0.176 s.

The [validation receipt](validation.json) records the exact source hashes,
Kaimon process outcomes and test counts. The [core regression log](regressions.log)
covers the earlier deterministic replay mechanisms, public sampling, historical
C++ mechanisms and seven selected architecture lifecycle cases. The
[residence test log](residence-tests.log) covers the corrected birth attributes,
first queued and actually dispatched child event for Natures 0/1/2, observer
boundaries, terminal bearer timing and both authentic profiles. The tests
require neither Docker nor a C++ build. No full-package suite or statistical
ensemble was run.

All 736 frozen existing files, including prior fixtures, producers and
evidence, remain byte-identical. Existing edits are confined to the production
birth correction, observer, two test files and roadmap. Authentic FPA bytes
are preserved with per-fixture Git attributes. The new C++ capture and
extraction tools have their own offline Python tests; they are validation
tooling, separate from the Julia simulation implementation.

The capture tools can be reproduced with a fresh build directory:

```sh
python3 reference/legacy/cpp/capture_lateral_birth_replay.py build \
  --source-root /path/to/thevitisnew/src --build-root /path/to/new-build
python3 reference/legacy/cpp/capture_lateral_birth_replay.py record \
  --build-root /path/to/new-build --input /path/to/input.fpa \
  --stage 1 --seed 1 --uniform-values /path/to/values.txt \
  --output-root /path/to/new-record
python3 reference/legacy/cpp/capture_lateral_birth_replay.py replay \
  --build-root /path/to/new-build --input /path/to/input.fpa \
  --stage 1 --seed 1 --uniform-tape /path/to/new-record/uniforms.txt \
  --output-root /path/to/new-replay
python3 -m unittest discover -s reference/legacy/cpp \
  -p test_lateral_birth_replay.py -v
```

Each case's `values.txt` retains the prescribed 256-value pattern. Use the
extractor's `--raw`, `--capture`, `--tape`, `--values` and `--output` arguments
to project new expectations from those C++ observations alone.
