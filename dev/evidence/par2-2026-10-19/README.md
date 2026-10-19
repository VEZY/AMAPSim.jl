# PAR-2 — independent C++ mechanism evidence, 19 October 2026

This record makes small AMAPsim mechanism comparisons auditable. The independent
reference is the historical C++ engine running authored algorithmic inputs; the
Julia implementation does not generate its own expected results.

<!-- PAR2_FINAL_KAIMON_STATUS: PASSED_AFTER_FOCUSED_RECHECK -->
**Final Kaimon status: passed after full-suite plus targeted rechecks.**
The completed full package suite reported **7593 passes, 14 failures and one
error**. All 15 unsuccessful results belonged to four testitems. Only those
four test bodies were corrected; their subsequent Kaimon recheck passed with
**1576 assertions**, exit 0 and no termination signal.

The [full package receipt](full-suite-receipt.json) records both logs, process
statuses and 83-file snapshots. Its cumulative coverage replaces the old four
testitem results with their rechecks: **6057 unaffected passes +
1576 rechecked passes = 7633 passing assertions**,
with no remaining failure/error. Validation combines the completed full run
and the four targeted rechecks. Production, comparison helpers and fixtures
did not change between the two snapshots.

All **26 independent mechanism cases** are accepted: observed discrete events,
identities, states and counts match exactly. Sixteen cases have no mismatch
under the fixed protocol; ten retain only the **32 declared bounded geometry
paths**, tracked as PAR-4. Geometry uses native legacy model length units,
absolute tolerance `1e-7` and relative tolerance `1e-12`; no centimetre
conversion is inferred. Primary mode 6 remains outside the independent
insertion contract, as described below.

The [case acceptance](comparison-acceptance.toml),
[comparison summary](comparison-summary.toml), and
[snapshot receipt](comparison-receipt.json) retain individual outcomes and
implementation/report hashes (Kaimon evaluation `b5f93ddf`). The **38 original
fixture files** remain byte-for-byte unchanged.

The final local documentation build and static validation also passed:
**42 HTML pages, 44 Bonito state files and 30 licensed assets**. The offline
Python suite passed **96/96 tests**. Exact receipts and validated-source hashes
are recorded in [provenance.json](provenance.json). These gates establish the
declared mechanism scope, not global AMAPsim parity.

## Retained contract

The [strict ledger](../../../test/fixtures/cpp_mechanisms/index.toml) contains
**26 cases from 13 profiles**, two declared seeds per profile and two fresh C++
process captures per case: 52 raw runs. Repeats are byte-identical. The second
seed also gives identical raw observations for each of these forced profiles.
Each case retains its authored FPA, two raw JSONL files, exact producer manifest,
raw-only expected TOML, declarations, and hashes in a six-file case bundle.
There are 157 registered files including the ledger index.

| Profile | Isolated mechanism | Numeric horizon | Seeds |
| --- | --- | ---: | --- |
| `cycle-delayed-forced` | Forced cycle-delayed branching | 1 | 89, 1089 |
| `cycle-delayed-forced-cap` | Later-cycle cap and unrealized tail | 1 | 89, 1089 |
| `geometry-lateral45` | Ordinary insertion at 45° | 2 | 61, 1061 |
| `synthetic_death_total_pruning_stage1` | Mortality and total pruning | 1 | 713, 1713 |
| `synthetic_delayed_stage1` | Delayed branching | 1 | 79, 1079 |
| `synthetic_dormancy_stage3` | Initial dormancy | 3 | 14, 1014 |
| `synthetic_failed_test_stage1` | Failed developmental test | 1 | 711, 1711 |
| `synthetic_immediate_semimarkov_stage1` | Immediate semi-Markov whorl | 1 | 67, 1067 |
| `synthetic_immediate_stage1` | Immediate Markov whorl | 1 | 61, 1061 |
| `synthetic_progressive_pruning_stage5` | Progressive pruning | 5 | 709, 1709 |
| `synthetic_traumatic_stage1` | Traumatic branching | 1 | 109, 1109 |
| `synthetic_unbranched_stage1` | Unbranched baseline | 1 | 7, 1007 |
| `traumatic-tail-mortality-stage1` | Mortality inside a later-cycle tail | 1 | 109, 1109 |

Inputs are controls for algorithmic tests, not calibrated species parameters.
The original cycle-delayed input has active 0.5 probabilities and remains a
stochastic diagnostic outside this deterministic ledger. The forced variants
and the tail-mortality variant were declared before capture; their literal FPA
edits, parent hashes, horizons, and seeds are recorded in
[provenance.json](provenance.json). The geometry variant changes only physical
record 90, `anginsinit`, from 0 to 45 legacy degrees and uses horizon 2.

The **38 original fixture files** remain byte-for-byte unchanged relative to
protocol baseline `28a0385`: 36 case files plus the original README and index.
Their earlier expected tables remain historical synthetic diagnostics. In
particular, the older traumatic birth-time golden does not override the
independent source observation.

## Source and extraction provenance

The source tree is pinned to
`30459faa11d88eef06a09fb5cda7530f0b6b1a405de7f0373791e4a0983de273`.
The reviewed build uses GCC 15.2 in a pinned Linux arm64 image, with topology
and geometry simplification explicitly disabled (`-S0 -s0`). Full build,
binary, instrumented-tree, image, input, capture, and tool hashes are retained
in [provenance.json](provenance.json) and each case manifest.

Two numeric varargs ABI repairs are recorded separately from four observer
edits. The repairs explicitly promote intended time/rhythm values and a
physiological-age value to the `double` types required by the existing callee.
The observations read dispatches, main test sites before tail completion,
post-event counts, intrinsic cycle completion, branches, pruning, final live
axes, and actual computed geometry. They do not replace developmental laws,
random draws, or scheduler rules.

The [producer](../../../reference/legacy/cpp/capture_mechanisms.py) preserves
the engine's historical raw exit status 1; its validating harness records 0 only
after checking complete captures. Sanitizers were not enabled in this build.
The [extractor](../../../reference/legacy/cpp/extract_mechanisms.py) reads only
raw JSONL and its exact producer manifest. It independently extracts both
repeats and requires identical expected bytes. It never reads Julia model
outputs or comparison reports. The
[publisher](../../../dev/publish_cpp_mechanism_fixtures.py) checks the full
source-tree baseline and creates new destinations without overwriting inputs.

The archived Linux64 `gaspp` executable is a separate reference with an unknown
matching source revision. Its small export probes do not establish identity
with this source-built engine. An initial v6 build accidentally used a distinct
outer source copy; it was retained as a diagnostic and excluded from the
accepted source baseline. Ordinary tests need none of those external builds.

## Implementation changes under test

The independent observations and regression checks motivated five corrections:

- Architecture queues use time ascending, priority descending, then persistent
  process ID descending. Exact-key ties use the newest insertion. A bud keeps
  its process identity across later actions; the default public queue retains
  its existing insertion/FIFO contract.
- The architecture adapter supplies the historical zero-based last-test rank
  for later-cycle budgets. The public `initialize_cycle` completed-count API
  keeps its mathematical count semantics. The forced cap profile exposes five
  completed tests with three main dispatches rather than hiding the extra tail.
- Traumatic children use the fixed theoretical GU end. Tail tests advance
  counters without advancing time. The dedicated profile observes death at 0.5,
  main-test rank 2, post-event count 3, child birth 1.0, and next event 1.5.
- Primary ordinary insertion applies the source angle and respects GU position,
  including empty and projected GUs, while retaining proper rotation frames.
- Both architecture loops consume the exact selected event ID after successful
  processing. A zero-lag pruning action inserted during growth can outrank that
  growth action under legacy ordering; removing the new queue head would leave
  growth pending and could repeat it indefinitely. Recording and removing the
  held event preserves the newly queued pruning action. A bounded coordinator
  regression guards repeated dispatches, then checks the ordinary loop's two
  events at the same time.

These are bounded mechanism checks. They do not establish complete mechanism
coverage, shared stochastic streams, biological calibration, general geometry
parity, or suitability for real-time visualization.

## Geometry remains explicit PAR-4 work

The predeclared tolerance is absolute **1e-7 in native legacy model length
units**, relative **1e-12**. No centimetre conversion is inferred. Events,
identities, branches, state flags, and counts remain exact; geometric tolerance
cannot accept a missing event or organ.

The historical near-vertical main-X perturbation remains visible. Exactly
**32 coordinate paths across 10 cases** have reviewed bounds, tracked as PAR-4.
Those paths include the primary and recursive geometry views of shared
coordinates; they are not 32 independent physical organs. Tests must reproduce
exactly the declared mismatch paths and their bounded magnitudes. They may not
waive event/topology differences or widen the protocol tolerance.

The [independent scalar analysis](near_vertical_residual.py) predicts X drift
from epsilon times segment length, plus the fourth-tip Z cross coupling with a
Float32 rounding envelope. It reproduces all four forced-cycle source tips
bit-for-bit in both repeats and both seeds. The
[numeric proof record](near_vertical_residual.json) and per-case bounds retain
that evidence; Julia is not changed to reproduce the source shear artifact.

The new independent insertion case validates deterministic ordinary mode 1,
including the primary initial angle. Other primary insertion modes remain
outside this validation. Mode 6's primary initial angle is currently not
applied; its local regression checks insertion and secondary-up orientation
relative to its own bearer. It does not establish end-to-end C++ primary-mode-6
parity. This remaining limitation is tracked in PAR-4.

## Audit and replay

The offline Python suite currently passes **96/96 tests** with no skipped tests.
It covers provenance guards and retained raw-only extraction replay. From the
package root, no Julia, C++, Docker, network, or legacy installation is needed:

```sh
python3 -m unittest discover -s reference/legacy/tests -p 'test_*.py'
python3 dev/evidence/par2-2026-10-19/near_vertical_residual.py --verify-captures
```

To inspect extraction without replacing a committed expectation, choose a new
external destination:

```sh
python3 reference/legacy/cpp/extract_mechanisms.py \
  test/fixtures/cpp_mechanisms/traumatic-tail-mortality-stage1/run-1.jsonl \
  test/fixtures/cpp_mechanisms/traumatic-tail-mortality-stage1/capture-manifest.json \
  /path/to/new/expected.toml --input-kind authored_synthetic
```

Run Julia validation through a Kaimon-controlled session for the package's
`test/` environment, after verifying the loaded package path:

```julia
using AMAPSim
include(joinpath(pkgdir(AMAPSim), "test", "runtests.jl"))
```

The full local build metadata, compiler logs, binary, capture receipts, variant
recipes, and diagnostic probes are retained outside the package under the
parent workspace's `archive/validation/par2-2026-10-19/` directory. Accepted
source evidence uses `cpp-build-v6-pinned/`, `cpp-captures-v6-pinned/`, and
`tailmortality-v6-pinned/`; `scheduler-source-probe/` retains the actual-header
ordering probe. These external paths are archival pointers, not test inputs.
Original C++ sources, proprietary reference resources, binaries, and large
compiler logs are not redistributed in this public evidence directory.
