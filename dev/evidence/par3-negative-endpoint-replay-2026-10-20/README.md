# PAR-3: fix residence endpoint consumption and resume authentic profiles

Production residence sampling now consumes the historical CDF threshold for
negative counts at exactly `p=1`, after input validation. This corrects the
primary and lateral paths. Public standard samplers, other shifted-count sites
and custom sampling policies retain their deterministic behavior. The original
first-call C++ fixtures and earlier validation evidence remain unchanged;
their current Julia audit now reports a matched checkpoint.

The authentic Rauh profile was resumed first, then Merisier, requesting stage 1
and seed1 with the same contextualized uniforms. The ordinary Julia engine
is used; a validation-only RNG observes each residence and checks committed
events before the next transactional candidate is created. It supplies no
fallback randomness and copies stream/construction state independently.

| Profile | First mismatch | C++ birth coordinate | Julia birth coordinate | Fully matched events | Matching residences / uniforms |
| --- | --- | ---: | ---: | ---: | ---: |
| Rauh | First lateral axis, event 6 | 0.20 | 0.24 | 5 | 4 / 4 |
| Merisier | First lateral axis, event 5 | 0.0100 | 0.0125 | 4 | 4 / 4 |

These are native virtual developmental coordinates, not physical-time units.
The four consumed values are `.25,.75,.125,.625`: two initial residences and
two child residences. Each birth discrepancy is detected after its event and
before the following dispatch mutates the plant or consumes another uniform.
The requested stage 1 is **not globally validated**. No birth-time correction
was included; it is the next discrepancy to resolve. The actual
[Rauh](rauh-report.toml) and [Merisier](merisier-report.toml) reports retain
compared fields, unavailable C++-only fields and consumed prefixes.

The [new fixture index](../../../test/fixtures/negative_endpoint_replay/index.toml)
binds authentic FPAs, inputs, raw record/replay observations, process statuses,
manifests and expectations derived only from independent C++ observations.
The prescribed pattern of four values was repeated 16 times before capture.
Rauh's source capture exhausted 64 values during event 28: its exit 86 and capture
harness failure 1 remain recorded, with only 27 closed events qualified by the
offline audit. Merisier recorded 27 uniforms and 20 closed events before an
unsupported Bernoulli request (`p` Float32 ≈ 0.4) in event 21; exit 88 denotes an
incomplete prefix. Neither capture is a completed plant. Each strict replay
reproduces its raw record byte for byte. Both extend well beyond the earlier
Julia divergence, so no tape extension is needed for this comparison.

Validation through Kaimon, Julia 1.13.1: **2,130 regression assertions passed**
in **62.437 s**, including 92 assertions over 26 historical C++ mechanism cases,
public sampling contracts and earlier replay tests. **185 new assertions
passed** in **23.832 s**, covering real stream consumption, copies, first-stop
behavior, malformed/context-swapped input and both authentic profile audits.
These times exclude startup and dependency loading. Standalone final reports
took 1.545 s for Rauh and 2.291 s for Merisier. See the retained
[regression log](regressions.log) and [new test log](resume-tests.log).
No full-package suite or statistical ensemble was run. The C++ offline tools
pass **19 tests**; ordinary Julia tests do not compile C++ or invoke Docker.

The original source tree SHA-256 is
`30459faa11d88eef06a09fb5cda7530f0b6b1a405de7f0373791e4a0983de273`;
the separate source-built executable is
`bd28f02dcc0abbab3490592c00f32e2fa1b59bc5e005b4300f2e4656cbd2b8bf`.
Private sources, binary, build manifest and execution evidence remain outside
Git under the parent workspace's
`archive/validation/negative-endpoint-replay-2026-10-20`.
This does not validate the separately archived historical executable.

The [receipt](validation.json) records exact tested hashes and scope. All
**696 frozen existing files**, including old fixtures, producers and evidence,
remain byte-identical. Existing edits are limited to the residence kernel,
first-checkpoint audit/tests, focused runner, roadmap and historical-protocol
notice. New fixture attributes preserve authentic FPA bytes in Git. The
[protocol](../../../reference/legacy/cpp/NEGATIVE_ENDPOINT_REPLAY.md) explains
instrumentation and prefix qualification. No geometry export was requested.
