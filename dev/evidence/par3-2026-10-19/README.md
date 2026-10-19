# PAR-3: observation contracts and refreshed baselines

The [prospective protocol](../../../reference/legacy/par3-contract.toml) is
committed before new simulations. This first gate establishes what the archived
MTG exports actually observe, then refreshes the already examined Rauh and
Merisier seed-1 baselines after the PAR-2 corrections. These are diagnostics,
not an independent holdout or a demonstration of distribution equivalence.

The archived executable and the source-built PAR-2 oracle have separate engine
identities. Source inspection suggests possible differences in element counting,
axis states and physiological-age definitions; controlled exports must resolve
them before attributing residuals to stochastic growth. Original inputs and
fixtures remain unchanged. Captures live outside the package repository.

The [first amendment](../../../reference/legacy/par3-contract-amendment1.toml)
declares the mixed-preformation input and its four cases before eight new
captures. The [second amendment](../../../reference/legacy/par3-contract-amendment2.toml)
pins the corrected output/ledger candidate before rerunning the authentic
baselines. No parameters were fitted and no distribution holdout was generated.
The [third amendment](../../../reference/legacy/par3-contract-amendment3.toml)
pins two explicit unsimplified cases, the mounted capture producer and runtime
before four further captures. It also corrects the original protocol's
description of Rauh as deterministic: its terminal preformation is stochastic.
The [fourth amendment](../../../reference/legacy/par3-contract-amendment4.toml)
declares a deterministic two-input contrast before four captures of the global
U-level mask. It changes only the lateral axis's maximum growth-unit count.

## Archived observation controls

The 14 authored cases have two fresh captures each. Twenty-two captures pass
the output/log/library harness; six fail with `SIGSEGV` on all-failed or fully
pruned plants. Failed MTG files are partial or empty and have **no validated
zero-organ observation**. Successful repeats differ only in their documented
first-line timestamp. The shell driver's raw-byte failure on that timestamp
is distinct from a capture-harness failure.

- [Initial ten cases](microexport-contract.json), with their
  [preparation](microexport-preparation.json) and
  [raw-only analyzer](analyze_microexports.py).
- [Four mixed-preformation cases](mixed-microexport-contract.json), with their
  [prospective preparation](mixed-preparation.json),
  [case matrix](mixed-case-matrix.json) and
  [analyzer](analyze_mixed_microexports.py).

The successful cycle-tail case exports two `E` rows. The separate PAR-2 source
oracle observes two realized internodes and five tests for identical input
bytes; its hidden counters are not claimed to be archived-binary observations.
The active mixed cases export 10/13 elements at stage 2 and 15/16 at stage 3.
Cross-engine seed identity is deliberately outside the contract.

Julia's [before](mixed-julia-before.toml) and [after](mixed-julia-after.toml)
observations preserve the same native realized counts and GU test budgets:

| Stage | Seed | Earlier legacy `E` | Corrected legacy `E` | Native realized Internodes |
| ---: | ---: | ---: | ---: | ---: |
| 2 | 1 | 18 | 8 | 8 |
| 2 | 2 | 18 | 7 | 7 |
| 3 | 1 | 27 | 15 | 15 |
| 3 | 2 | 27 | 11 | 11 |

The correction changes the observation, not which organs grew. Output counts
exclude empty own axes, GU and Zone containers and nature-2 subtrees. Bearer
strata use realized Internode ordinals, checked against the recorded bearer.
GU/Zone candidates precede the archived writer's global level compression.
Optional geometry explicitly retains the earlier test-rank convention and
empty-primary view for source-oracle/PAR-4 continuity; archived path homology
is not thereby established.

Both normal termination and physiological mortality produce raw `DEATH=1`.
New comparisons retain raw histograms under `raw_only` and do not assign
semantic active/ended/dead states. Initial axis physiological age and the first
exported own GU age are also different observables and are not compared.
The visible child after the cycle-tail case is attached after the second `E`;
a visible child downstream of an unrealized bearer test remains unobserved.

## Authentic input provenance

The [provenance receipt](authentic-provenance.json) authenticates two fresh runs
each of Rauh age 14 and Merisier age 20, both seed 1. All six raw outputs per
run are present. Raw logs/outputs and original resources remain untouched.
Rebuilt schema-5 summaries match their authenticated MTG/OPF exactly; other
output bytes repeat exactly and MTG changes only at its timestamp.

The canonical hashes match the 2026-08-04 pins exactly:

- Rauh: `d92fc676cf1c6ded5160e38cce562a6548d1764a2ab1c8175cfe11da0f37cd52`.
- Merisier: `b4c771001fc4e3677fb62c54e5f859c1299ad48c89c4972e8a425cab4ed4aac5`.

The preflight pins the FPA, full staged bundle, executable, image and resolved
runtime libraries. The bundle and runtime inventories are measured provenance checks,
not scientific thresholds declared after looking at a holdout. Its exported
standard indexes and detailed receipts are in the external archive.

The [Julia receipt](julia-receipt.toml) completes both declared baselines with
source hashes unchanged. The structural comparisons use `raw_only`, zero
count tolerance and the authenticated legacy summaries:

| Profile | Observable | Archived | Julia realized scope | Difference |
| --- | --- | ---: | ---: | ---: |
| Rauh age 14 | Axes | 9,613 | 9,007 | -606 |
| | Growth units | 12,299 | 11,693 | -606 |
| | Zones | 17,983 | 17,377 | -606 |
| | Elements | 47,050 | 46,444 | -606 |
| Merisier age 20 | Axes | 1,375 | 1,338 | -37 |
| | Growth units | 4,910 | 5,032 | +122 |
| | Zones | 7,652 | 7,302 | -350 |
| | Elements | 67,038 | 63,486 | -3,552 |

Both zero-tolerance baseline comparisons fail. The complete reports retain
[182 Rauh metrics](rauh-structure.json) and
[317 Merisier metrics](merisier-structure.json), including local bearer ranks.
Rauh's order-0 and order-1 counts match; its order-2/3/4 deficits are
respectively 12/150/444 in each of B/U/Z/E. That pattern motivated the
explicit unsimplified control below. The earlier apparent exact Rauh agreement used attempted
test positions and did not establish realized-organ parity. Merisier's current
single-seed differences are not classified as stochastic equivalence or failure
of a distribution criterion. No ensemble has been evaluated.

The observed Julia generation times are about 375 seconds for Rauh and 415
seconds for Merisier, without explicit mesh reconstruction. They include
compilation, concurrent validation workload and one diagnostic profiling peek;
they are single-run observations, not benchmark baselines or a speedup ratio.

## Explicit unsimplified reference controls

The default Rauh export has 6,615 one-element terminal axes, all with nonzero
geometry, sharing only five OPF topology IDs. Its terminal age-78 preformation
uses one test with probability 0.899999976158. See the
[terminal audit](rauh-terminal-audit.json) and its
[reproducible analyzer](audit_rauh_terminal_axes.py). Default sharing can
therefore correlate realizations across axes; an exact comparison to independent
per-axis Julia growth requires a stated reference mode.

The amendment-3 cases retain the same FPA/resource bytes, horizons, seed 1 and
three export formats, while explicitly setting both `-S0` and `-s0`. Each has
two valid fresh captures. Canonical MTGs and the five other output files repeat
exactly; only the raw MTG timestamp changes. Reports and authenticated indexes
are kept separate from the default cohort. The
[audit driver](audit_unsimplified.py) launches no simulator and checks both
captured summaries against raw MTG/OPF, producer and runtime pins, and the
already completed Julia baseline's source hashes.

| Profile | Observable | Archived `-S0 -s0` | Julia realized scope | Difference |
| --- | --- | ---: | ---: | ---: |
| Rauh age 14 | Axes | 8,930 | 9,007 | +77 |
| | Growth units | 11,616 | 11,693 | +77 |
| | Zones | 17,300 | 17,377 | +77 |
| | Elements | 46,367 | 46,444 | +77 |
| Merisier age 20 | Axes | 1,347 | 1,338 | -9 |
| | Growth units | 4,513 | 5,032 | +519 |
| | Zones | 6,963 | 7,302 | +339 |
| | Elements | 61,020 | 63,486 | +2,466 |

The [Rauh sharing proof](unsimplified-rauh-topology-sharing.json) records
5,932 `inflo` branches with 5,932 distinct topology IDs, versus
6,615 branches and five IDs under the default invocation. The
[Merisier proof](unsimplified-merisier-topology-sharing.json) records
1,347 branches and 1,347 IDs for `rameaux_courts_et_fleurs`, versus
1,375 branches and 131 IDs by default. The two flags change jointly: this
control demonstrates disappearance of sharing and changed counts under that
invocation, without isolating each flag's causal effect or establishing
distribution equivalence. Both zero-tolerance Julia comparisons still fail.

The default Rauh deficit of 606 is consequently insufficient evidence for an
architectural rule change. Future independent-realization ensembles must freeze
their simplification mode prospectively; default simplified growth is a separate
compatibility contract. Merisier's residuals and writer-level compression remain
open. No parameters, thresholds, frozen fixtures or holdout samples were changed.

## Deterministic global-U export control

The [observations](global-u-mask-observations.json),
[provenance](global-u-mask-provenance.json) and
[offline audit driver](global-u-mask-audit.py) authenticate all four captures
and the prospectively declared prerequisites. Both inputs have one order-0
primary axis and one order-1 child attached to its first E. The primary retains
one E with identical raw features. Only the child's initial-age GU cap changes.

| Authored input | Primary own E | Child own E | Declared classes | Raw U rows |
| --- | ---: | ---: | --- | ---: |
| Child capped at one GU | 1 | 1 | `$/P/B/E` | 0 |
| Child capped at two GUs | 1 | 2 | `$/P/B/U/E` | 3: primary 1, child 2 |

This supports a global U mask for this pair, including a U on the unchanged
primary in the variant. The child U rows both have raw `STEP=2`; the primary U
has `STEP=1`. The control omits U, so a primary U-STEP comparison is unavailable.
These fields do not establish internal event times 1/2/3 predicted from source.
The OPF has no own GU decomposition to reconstruct. C/Z and hidden-object
effects remain separate gates.

The earlier summary reader rejected these compressed levels; those initial
derivation errors remain in the external capture. The corrected reader accepts
omitted U/Z only when a consistent CLASSES table omits them, keeps P/B/E required,
and labels zeros as raw exported-row counts rather than logical organ absence.
Its 142 offline support tests pass. The
[eight prior-summary replays](global-u-mask-prior-summary-replay.json) are
byte-identical against their unchanged default/unsimplified MTG/OPF inputs.
New summaries are separate offline products. The native Julia model and its
frozen fixtures were not changed by this control or reader fix.

## Local ledger staging

A documented macOS Julia `SIGINFO` peek found a full
`deepcopy(status.branching_site_states)` in every apical event of the initial
Rauh run. That run was stopped through Kaimon; its
[interruption receipt](before-optimization-status.json) reports signal 15 and
zero successful baseline results. Exit code zero with a nonzero signal is not
a passing validation. No elapsed-time speedup is inferred from that run.

The event now stages only accessed vectors, copies each once, and commits only
touched keys. Tombstones preserve floating-cleanup deletions. The live public
ledger remains a dictionary. This isolates staged values without promising a
global rollback of already materialized topology. Dedicated tests check
abandonment, shared production updates, deletion/recreation, equality with
deep-copy staging and allocation growth from 4 to 10,000 sites.

The [whole-event comparison](ledger-equivalence.toml), produced by
[this isolated driver](compare_ledger_staging.jl), runs six authored profiles
at seeds 1 and 2 under both staging implementations: 24 captures, 12 matched
trajectories. All eight observed components match exactly: semantic events,
branches, manifest, full normalized topology, 64 UInt64 samples of a copied
final RNG, ledger, ordered pending queue and floating cleanup. Qualification
checks ensure the requested mechanisms, mortality and cleanup actually occur.
The temporary constructor replacement is confined to that child process and
restored in `finally`; production source hashes remain unchanged.

After restricting the private `get!` default to `F<:Function` to remove method
ambiguities, a [fresh final-source comparison](ledger-equivalence-final.toml)
repeats all 24 captures and again matches all eight components on all 12
qualified trajectories. Earlier authentic baselines retain their original
source hashes and were not regenerated after this dispatch-only correction.

A separate warmed one-site update, including commit, allocated 592 bytes for
both 4-site and 10,000-site ledgers. Deep-copy staging allocated 1,152 and
2,732,896 bytes respectively. These are local allocation measurements on this
host and Julia 1.13.1, not whole-simulation timings or a real-time guarantee.

## Reproduction and remaining gates

The validation record is [validation.json](validation.json). The architecture
and developmental-characterization subset passes 2,091 assertions. The initial
eight-file focused run had 1,063 passes and one obsolete synthetic Zone-count
expectation failure. That expectation was corrected from the unchanged frozen
topology; a separate rerun of the full reference-fixture file passes 449/449.
The original failed run remains recorded. The complete native suite then
finished with 7,687 passes and one Aqua ambiguity failure (7,688 assertions,
35m10.6s). Its [receipt](full-native-receipt.toml) remains `completed=false`
because the driver stops on that failure. Restricting the staged-ledger
default to `F<:Function` resolves all 14 ambiguous method pairs. A fresh
nine-file replay, including Aqua and all eight original focused files, passes
**1,366/1,366** on the [final source snapshot](focused-final-receipt.toml).
This is a complete run followed by a targeted repair/replay; a single passing
complete post-fix run is not claimed. The slower interpreted full attempt was
terminated through Kaimon after the native failure and remains incomplete.

Documentation builds check 42 pages, 44 Bonito states and 30 licensed assets.
The offline reference harness passes 142 tests and reproduces eight earlier
summaries byte for byte. All 38 original fixture files (36 under `reference`
plus the fixture README/index) and all 157 C++ fixture files remain identical
to the PAR-2 revision `77cb0246`.
The [runtime diagnostic](full-validation-runtime.json) retains one-second
samples of the interpreted and normally compiled validation processes. The
latter includes LLVM optimization work; neither snapshot measures whole-run
proportions or establishes a model-runtime bottleneck.

Run Julia drivers through Kaimon, with the package's test environment:
`dev/capture_observation_contract.jl INPUT.fpa NEW_OUTPUT.toml` for the fixed
mixed matrix, and `dev/refresh_legacy_baselines.jl SAMPLE_ROOT NEW_OUTPUT_DIR`
for Rauh/Merisier. Drivers refuse existing destinations and record hashes;
the latter also checks both authentic FPA pins. Baselines are diagnostics,
not independent ensemble samples.

External captures are retained under the parent workspace's
`archive/validation/par3-2026-10-19/`, including raw files, case definitions,
logs, normalization manifests, authenticated indexes and Kaimon receipts.
The initial analyzer replays against its `microexports/` directory and the
mixed analyzer against `microexports/amendment/`; raw originals are never edited.

PAR-3 remains open. Distribution acceptance still needs a prospective protocol
with disjoint calibration/holdout seeds, plant-level sampling, primary metrics,
engineering margins and uncertainty criteria. Matching first-GU ages, complete
writer-level compression and robust attachment/joint distributions remain
explicit follow-up work. No biological equivalence, geometry acceptance or
fixture promotion is claimed here.

For the compression gate, inspected local C++ computes a global maximum of
direct child counts at each decomposition level before output filtering, then
declares intermediate levels only when that maximum exceeds one. Its tree
walk skips simplified instances; empty containers and nature-2 axes can still
influence the pre-filter scan. The local source is not identified as the
archived binary's exact revision. Existing archived microexports are consistent
with a global mask, but do not establish its entire hidden-object scope.
The amendment-4 contrast above tests this global-U prediction under explicit
`-S0 -s0`. Its result does not establish the C/Z mask, the influence of hidden
objects, or the complete projection of native Julia containers into raw rows.
