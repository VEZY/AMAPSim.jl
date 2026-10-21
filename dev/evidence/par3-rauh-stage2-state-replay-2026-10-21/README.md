# PAR-3: Rauh zero-draw kernels and final physical MTG

The comparison stops at the **first context difference**, in zero-draw entry
**43**, a deterministic preformation on **axis 1, dispatch 47, time 1.04**:
`gu_index_zero_based` is **1 in C++ and 0 in the Julia observer**. Before it,
**42 zero-draw entries match** (25 preformations + 17 delayed LP1 transitions),
**46 dispatches are closed** and **83 uniforms match** (78 residences + 5
one-trial binomial aggregates). The pending dispatch 47 is not committed.

The source orders its observation after creating the new GU; the Julia
observer stores a snapshot before the original `_prepare_cycle!` increments
the real counter. This is an observation-phase context difference, **not a
demonstrated botanical failure**. No expectation or production rule was changed
to erase it. See [context-phase-audit.json](context-phase-audit.json),
[comparison.json](comparison.json) and [rauh-report.toml](rauh-report.toml).

The final physical-MTG comparator and independent C++ reference are prepared
and covered by fast tests, but **the runtime final MTG was not reached or
qualified**. The replay was not continued past the first difference. The
remaining source result 5 in entry 43 is not claimed as compared: comparison
stopped at the earlier GU field. There are also **27 explicitly uncompared
Julia deterministic callbacks** (17 in LP2, 10 in LP3). Native LP2 does have
real CDF calls; no claim is made that all other callbacks are redundant or
that the 180-entry source scope is exhaustive.

## Independent source and bounds

The unchanged Rauh input and prescribed sequence `.25,.75,.125,.625` use
seed 1, at most 512 uniforms and 512 dispatches, and 30 seconds per native
capture. The requested horizon is stage 2, a developmental coordinate.
The existing 414-context tape and all historical source observations are
preserved. No new stochastic transform is enabled.

The ordered zero-draw sidecar authenticates the existing raw C++ stream,
index and projected expectation. Its 180 entries are 80 post-cap Cycle135
preformation aggregates and 100 delayed LP1 native cumulative transitions.
Their original `call_index=0` is not an order counter: the sidecar retains
source row order and the number of uniforms consumed before each entry.
Its two partitions are checked against the immutable C++ expectation.

The supplementary final C++ observer runs only after the original 150 axis
snapshots and before the stage-completion terminal. Removing its rows recovers
the entire previous raw byte for byte. Record and strict replay are identical.
The public supplement reconstructs the new full raw from the old raw plus
`snapshot.jsonl`; it does not duplicate the historical input, tape or raw.
The new [fixture index](../../../test/fixtures/rauh_final_mtg_replay/index.toml)
records tool/source/build hashes and process/harness statuses. Native success
exit 1 is distinguished from harness success 0.

The supplement has 623 physical detail rows and one closure row. Joined with
the original 150 axes, its 773 physical records are 150 axes, 73 GUs, 73 cycles,
87 zones, 195 tests and 195 internodes. Empty containers are preserved. In this
case 78 axes are empty, all 195 tests are realized, and no surviving zone is empty.

## Runtime comparison and scope

The validation adapter invokes the original Julia kernels, observes actual
arguments and returned values, and compares afterwards. It does not inject
expected states, counts, probabilities or contexts. Zero-draw observations
are copied with candidate RNGs. Guards check omitted entries before another
uniform, after a committed event and at stage completion; an unsupported
request or first difference stops immediately. The final MTG comparison runs
only after the entire preceding event/draw/zero-draw trace matches.

Delayed groups are identified by their actual parameter-object identity.
Only the independently instrumented LP1 transitions advance the 100-entry
source stream. Other deterministic Julia callbacks preserve the original
shortcut under StandardSampling, must consume zero uniforms, and remain in
an explicitly UNCOMPARED report section. They do not count towards the 180
source matches. New random laws and ambiguous ownership remain blocked.

The final projection reads the current MTG and the committed development-site
ledger. Historical ledger entries whose containers were pruned are excluded
using the actual surviving axis/GU/cycle/zone IDs and their ancestry. Axes use
observed construction ordinals, retaining gaps after pruning. Every surviving
axis is included, including Nature 2 and axes without a developed GU. Physical
GU/Cycle/Zone indices and all test ranks come from actual nodes/ledger records;
failed tests and theoretical tails are not fabricated as Phytomers.

The old source field `bearer_test_index_zero_based` actually denotes its
lowest physical INTERNODE rank. Julia therefore uses the checked realized
bearer rank, not the legacy test rank. A fast failed-test-gap regression
keeps these distinct. Internode creation time is compared to actual
`EmissionTime`, rather than inherited axis `BirthTime`. GU physiological age
is read from its own actual GU; axis initial age is read from the axis.
No unit conversion or numerical tolerance is silently introduced.

The primary-axis birth attribute is unavailable in the Julia MTG. Its bearer
and lateral-production defaults are nonapplicable. C++ `death` and `end_unit`
are overloaded scheduling flags, not comparable standalone mortality states;
their raw values and `mechanism_source_code` remain outside the final match.
GU `test_interval` and cycle `intrinsic_ended` are also not compared.
AnnualShoot grouping, runtime seed scaffolds, geometry and other organ/bud
attributes are outside this physical projection. Exact shared/omitted fields,
including metadata and normalized native aliases, are listed in
[comparison.json](comparison.json). A bounded match does not establish global
botanical or distributional parity.

## Validation and retained diagnostic

Kaimon/Julia 1.13.1/TestItemRunner 1.3.2: **6,905 selected assertions pass**
in **89.074 seconds** excluding startup/dependency loading. This includes
**159 new assertions**: 110 zero-draw assertions in a 20.2-second testset and 49
final-projection assertions in a 0.8-second testset. The earlier protocol and
scope probes are subsets/earlier versions, not extra unique assertions.
The final added microcheckpoint reproduces entry 43 using the real kernel:
it starts from an explicitly authored state GU 1 / cycle 0 at the event 47 / U83
checkpoint and verifies the exact context stop while the real state advances
to GU 2. It runs no preceding trajectory and draws no additional uniform.
See [tests.log](tests.log), [validation.json](validation.json) and
[kaimon-runs.json](kaimon-runs.json).

The retained final diagnostic takes **186.921 seconds**, including
**186.525 seconds of Julia-reported compilation**. It exits zero because the
validation adapter returns a structured first-difference report. Its status
is `first_divergence/zero_draw_state_divergence`, not stage completion.
The earlier stopped observer-scope run takes 168.940 seconds and is retained
separately. These cold diagnostic costs are excluded from default tests.

Every Julia process was controlled by the verified Kaimon session, with
Julia 1.13.1, the real AMAPSim source and the test project. The full replay is a
cold diagnostic with normal compilation and `-O1`, under a 240-second process
deadline. It is excluded from default tests and is not a production benchmark.
[replay-rauh.jl](replay-rauh.jl) reproduces it; [run-validation.jl](run-validation.jl)
selects focused compatibility tests and [run-new-tests.jl](run-new-tests.jl)
selects only the two new test files. Start every Julia process through Kaimon.

The first full diagnostic stopped after 27 closed events, 60 uniforms and 29
matched zero-draw entries (12 preformations + 17 categorical transitions),
before final-state comparison. The observer incorrectly applied its LP1
scope guard to a deterministic callback from another lateral group. Its
[stop receipt](initial-observer-stop.json) and [log](initial-observer-stop.log)
are retained; this instrumentation stop is not a botanical difference or an
accepted stage result. Ownership resolution and explicitly uncompared
shortcuts were then tested on small real-kernel fragments before the next
full diagnostic. The final attachment getter was also corrected to the
physical-rank contract above before the final diagnostic.

The native build had one include-path failure before any simulation. A
syntax preflight and corrected isolated build preceded the successful record
and replay. The failed attempt and its correction receipt remain in the
private archive. All 136 offline capture/extraction tests pass (128 previous
+ 8 new), with suite wall time 7.400 seconds; see [cpp-offline-tests.log](cpp-offline-tests.log)
and its [receipt](cpp-offline-tests.json). No ensemble or full package suite ran.

All **996 protected existing tracked files** remain byte-identical. Existing
changes are restricted to the validation helper, focused runner and roadmap;
production sources, historical tests, fixtures, evidence and cleanup are
preserved. See [preservation.json](preservation.json),
[source-hashes.json](source-hashes.json) and [native-retention.json](native-retention.json).
The original/instrumented native sources and binary stay outside Git in the
parent workspace archive. The C++ reference and Julia comparison are published
as separate contextual commits.

Next: align the GU observation phase using the actual state at the reviewed
initialization point, then resume the same stream with the same first-difference
rule. Only after that boundary is resolved can the prepared final-MTG callback
qualify the runtime state. Extending C++ zero-draw coverage to LP2/LP3 is a
separate explicit scope extension; broader state fields and longer horizons
remain unqualified.
