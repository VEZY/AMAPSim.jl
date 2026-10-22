# PERF-2: bounded axis-local growth searches

The next measured AMAPSim-owned cost is repeated axis traversal during growth:
dimension updates, branch phyllotaxy and physical-neighbor lookup visit lateral
subtrees before excluding their nodes. The candidate prunes those subtrees and
returns immediately when the requested physical neighbor is found.

The original five-sample comparison reduces growth allocations in all four
cases. Its warm growth timings are mixed: Rauh stages 2/3 and Merisier stage 3
improve, while **Merisier stage 2 increases from 13.972 to 16.156 ms (+15.6%)**.
That regression remains in the report. A separate bounded eleven-sample
Merisier2 comparison gives practically stable growth (+0.55%), with no confirmed
Merisier2 growth gain. The original and supplemental samples are kept
separately. Independent measurement audits, both native stage-2 guards and
the full Julia suite pass: **20,408 assertions**, zero failures/errors/broken.
The final independent validation and preservation audit passes **3,860 checks**.

This is a bounded implementation comparison, not completion of PERF-2 or a
portable performance guarantee. Work began on 2026-10-21 and resumed on
2026-10-22; the directory retains its original date.

## Change and identified cost

Fresh sampled stage-3 CPU diagnostics reach `_update_axis_dimensions!`,
`_branch_phyllotaxy` and `_adjacent_axis_phytomer`, alongside substantial
PlantSimEngine organ registration. In the before-Rauh flat profile, the
dimension-update entry has 149 inclusive samples, delayed-branch planning has
128, and PSE `add_organ!` has 201; these entries overlap. They identify a
substantial traversal family under AMAPSim's control, without proving exclusive
time shares or one globally largest function. Merisier reaches the same paths
in a smaller sample. Profiling follows the uninstrumented measurements.

The production change is confined to
[`architecture_development.jl`](../../../src/models/architecture_development.jl):

- `_axis_owned_nodes(axis, symbol)` returns a typed vector of the existing
  nodes in preorder, stopping before another Axis and its subtree. Dimension,
  phyllotaxy, growth-unit and first-product selections retain their existing
  attribute filters, sorting and updates.
- `_adjacent_axis_phytomer` performs a typed preorder search with early return.
  Its index validation, direction rule, absent-neighbor result and first-match
  behavior for duplicate owned indices are retained.

The queries use the live topology without introducing a persistent index or
cache. The full descendant search for child axes selected by `BearerAxisID`
is retained. RNG calls, event ordering, parameters and lifecycle registration
are unchanged by the patch. Behavior is checked separately below.

## Revisions and measurement protocol

- Baseline: `b9cebd1a18d21bf2fa4e243e1f2fc43de37a78a3`, including the previously
  validated bud-copy optimization.
- Production candidate: `1351d8c977ec9306d50acae22dad8b9bc7421933`.
- Validation and supplemental protocol pinned by `733cae8`.
- Baseline architecture source SHA-256:
  `6c0f9ebf300fa884b69572463d23e19a19a3a2209d7dc957d6d33b1ec0f46fe7`.
- Candidate architecture source SHA-256:
  `e97fe3c0a07dbc5123b086b4cd7a7ad11866083017ff99d9dadaefc96c91d907`.
- Identical original measurement-driver SHA-256 on both revisions:
  `b719a605521343dc232051fba9154df30fdebf93b49a76a41d5468743ce77a95`.

See [protocol.json](protocol.json) and
[run-measurements.jl](run-measurements.jl). Each profile/revision uses one
serial fresh child controlled by Kaimon, with stages 2 then 3, seed 1, five
warm repetitions after each first call, and independently fresh plant state
for every repetition. Measurements use ordinary `Xoshiro`/`StandardSampling`;
the prescribed native random stream belongs to a separate functional gate.

The environment is Julia 1.13.1 on Apple M3, AMAPSim 0.1.0, PlantSimEngine
0.15.1, MultiScaleTreeGraph 0.16.0 and PlantGeom 0.20.0. Processes use
`--startup-file=no --threads=1 --gcthreads=1 --compile=yes -O2`, with ordinary
production inlining enabled and one BLAS thread. Installed package caches are
present. Package loading and harness inclusion are reported separately.

The public timer measures `generate_plant`, including parameter reading,
topology, model construction and growth. The phased growth timer measures
`advance_to!` on another freshly initialized model after public priming. Neither
timer is calculated by subtracting compilation from elapsed time. Optional
full geometry/mesh reconstruction is disabled; ordinary growth dimension
updates remain inside the growth timer.

Explicit GC before each sample, fingerprints, complete RNG serialization,
public-output extraction, retained-size traversal, extra diagnostic plants,
report I/O and sampled profiling are outside those timers. GC occurring during
the measured operation remains included. First public calls and compiler
counters are retained separately from warm repetitions. The initial comparison
contains 96 timed fresh plants and eight additional fresh bud-state diagnostics.

## Original before/after results

Values below are medians of five warm fresh-state measurements. Percentage
changes use the original unrounded medians; negative means less elapsed time.
Allocation bytes are temporary allocation volume, not retained memory or peak
RSS. All original warm public and growth compilation/recompilation counters
are zero.

| Profile | Stage | Growth ms before → after | Change | Growth bytes before → after | Growth allocations before → after |
| --- | --- | --- | --- | --- | --- |
| Rauh | 2 | 70.856 → 68.332 | −3.6% | 160,149,696 → 155,992,608 | 635,667 → 572,715 |
| Rauh | 3 | 460.085 → 302.445 | −34.3% | 683,547,504 → 659,800,832 | 2,898,944 → 2,552,259 |
| Merisier | 2 | 13.972 → 16.156 | +15.6% | 29,338,008 → 28,993,320 | 99,169 → 94,500 |
| Merisier | 3 | 72.383 → 53.510 | −26.1% | 123,088,320 → 120,727,504 | 471,321 → 442,295 |

Growth allocation bytes decrease by 1.17–3.47%, and allocation counts by
4.71–11.96%. The original timing ranges and public medians are:

| Profile | Stage | Growth range ms before → after | Public median ms before → after |
| --- | --- | --- | --- |
| Rauh | 2 | [68.276, 73.053] → [64.402, 74.617] | 76.079 → 74.076 |
| Rauh | 3 | [407.991, 495.003] → [285.920, 334.743] | 421.779 → 298.982 |
| Merisier | 2 | [13.823, 14.343] → [14.856, 21.481] | 17.571 → 17.474 |
| Merisier | 3 | [56.543, 85.912] → [52.756, 60.557] | 61.214 → 58.906 |

These are one process pair per profile, not independent process-level
replications. The small Rauh2 change overlaps individual ranges. Merisier2's
public median is nearly unchanged while its independently initialized growth
median regresses; that discrepancy prompted the supplemental comparison.

First public calls are recorded separately, in seconds:

| Profile | Stage | Elapsed before → after | Reported compilation before → after |
| --- | --- | --- | --- |
| Rauh | 2 | 105.414 → 111.063 | 105.219 → 110.901 |
| Rauh | 3 | 28.455 → 28.738 | 27.973 → 28.353 |
| Merisier | 2 | 109.883 → 111.565 | 109.812 → 111.296 |
| Merisier | 3 | 0.218 → 0.248 | 0.149 → 0.171 |

Stage 2 is the first public case after package/harness loading; stage 3 follows
stage 2 and is already primed. This lot makes no first-call compilation
improvement claim. A single process per revision does not estimate cold-start
variability.

## Supplemental Merisier2 comparison

Both supplemental children closed cleanly under their 240-second caps. Their
reported elapsed times after harness inclusion are 137.735 s for the baseline
and 142.636 s for the candidate. The
[retained-data independent audit](audits/repeat2-independent.json) passes
**246 checks**, including exact RNG/state/output equality against the original
case. Medians and full observed ranges are:

| Scope | Before ms, median [min, max] | After ms, median [min, max] | Median change |
| --- | --- | --- | --- |
| Growth | 15.304750 [13.939916, 23.505917] | 15.388917 [14.299583, 23.548292] | +0.55% |
| Public generation | 17.880584 [16.190375, 21.831750] | 17.088875 [15.665625, 21.335666] | −4.43% |

Growth is practically stable in this pair. The initial +15.6% regression is
not reproduced at its original magnitude, but the repeat does not establish a
Merisier2 growth speedup or a cause for the difference between pairs. In
particular, no causal attribution to host noise is established. Growth allocation
bytes fall from 29,341,080 to 28,993,320 (−1.19%), and allocation counts from
99,176 to 94,500 (−4.71%). The repaired harness differs from the original one,
so only within-pair comparisons are used for these descriptive conclusions.

The [supplemental driver](run-merisier2-repeat.jl) retains eleven warm fresh
plants per scope and revision, with iteration 0 explicitly discarded as a
warmup for each scope. It uses the same baseline/candidate and ordinary `-O2`
production with inlining, one serial fresh process per revision, a 240-second
hard deadline and a 210-second soft budget after harness inclusion. All retained
warm compilation/recompilation counters are zero. All 24 records per revision
(two warmups and 22 warm repetitions) agree in selected state, public outputs
and complete serialized RNG with the original Merisier2 case.

An earlier supplemental attempt reached its 240-second deadline in Julia
driver inference/inlining before writing a complete measurement report. Its
receipt is retained as an interrupted driver attempt and contributes no
timing sample. Only the measurement orchestration was adjusted: identical
`Base.invokelatest` barriers on both revisions avoid propagating the large
driver through inference, and each completed sample is checkpointed. Included
dispatch overhead is present on both sides. Production compilation/inlining
and the architecture source are unchanged by this driver repair.
The repaired driver SHA-256 is identical on both revisions:
`24fed39e22c71d2ca2de4a9f543e1bb274f56a8db3dc22e5d88327f6a4331097`.
The supplemental audit SHA-256 is
`2e14aef2a9c9c6ba7306e02159114efb3624211323ca4829409ffa36df1e0db9`.

Original and supplemental distributions remain separate; only the explicit
warmup rows are excluded. They are not pooled and favorable iterations are not
selected. The repeat cannot retrospectively remove the original regression.

## Correctness and validation status

The [original retained-data audit](audits/measurements-independent.json) passes
**652 checks**. It compares all timed
public and phased results against their respective before/after case, including
the complete same-version Julia Serialization bytes of a copied ordinary RNG,
selected MTG attributes, event trace, developmental/branching ledgers, pending
queue, horizon, counts and public-output hashes. Output observation is checked
for nonmutation. Four before/after pairs of extra fresh diagnostic plants also
have byte-identical projections of every retained bud-state field.

The comparison canonicalizes node IDs. These field projections do not inspect
every PSE cache or prove a complete heap-alias graph or all historical/deleted
node identities. They complement direct reference/ownership tests. RNG-state
serialization is a same-Julia-version control, separate from cross-language
prescribed-uniform replay.

- **Focused tests: passed**, 2,811 assertions, zero failures/errors/broken;
  72.309 s in the runner and 82.212 s elapsed, under the 240-second hard cap.
  The [driver](run-focused-tests.jl) copies eight unchanged test files to a
  temporary discovery directory. Fixtures and helpers still resolve through
  the real package. The new
  [axis-owned traversal tests](../../../test/test-axis-owned-traversal.jl)
  contribute 40 assertions on preorder, nested/compressed topology, reference
  ownership, insertion/reparenting/detachment, legitimate traversal caches,
  neighbor direction, missing neighbors and duplicate-index ties.
- **Global tests: passed**, 20,408 assertions, zero failures/errors/broken;
  729.810 s in the runner and 736.823 s from driver start, under the
  900-second hard cap. The [driver](run-global-tests.jl) runs unfiltered
  package discovery and the real default testset: 482 testsets, 70 test files.
  The child closed cleanly and all tested source/driver bytes remained unchanged.
  The [full log](validation/global-final/process.log) retains the counts and
  individual testset progress.
- **Native shared-stream Rauh stage 2: passed online**, 219 matched events,
  414 shared uniforms, 308 observations without a draw, and 773 final shared
  MTG rows. The [driver](replay-rauh.jl) measures 42.798 s, including 23.771 s
  reported compilation. The [report](rauh-report.toml) records the final shared
  MTG as matched.
- **Native shared-stream Merisier stage 2: passed online**, 123 matched events,
  229 shared uniforms, 108 observations without a draw, and 401 final shared
  MTG rows. The [driver](replay-merisier.jl) measures 30.400 s, including
  23.798 s reported compilation. The [report](merisier-report.toml) records the
  final shared MTG as matched.
- **Independent offline native comparison: passed**. The
  [Rauh audit](audits/final-validation-independent-native-rauh.json) compares
  41,877 scalar values and 1,894 time values, including 773 shared physical rows;
  the [Merisier audit](audits/final-validation-independent-native-merisier.json)
  compares 20,590 scalar values and 954 time values, including 401 shared
  physical rows. All shared nontime values match exactly. The time contract
  allows `atol=1e-12, rtol=0`; the observed maximum absolute delta is **zero**
  for both profiles. Event/branch details checked online are not all retained
  for independent offline reconstruction.
- **Final validation/preservation audit: passed**,
  [3,860 checks](audits/final-validation-independent.json). All 1,490 files
  tracked at the baseline remain present; the only intentional changes among
  them are `src/models/architecture_development.jl` and `ROADMAP.md`. The
  overlapping protected inventories remain byte-identical: 404 fixture files,
  68 FPA inputs, 74 development helpers, 677 previous evidence files, 133
  reference files and four parameter files. New tests and this evidence bundle
  are additions. The final audit SHA-256 is
  `5c9b846ffff345a265d27558e6d7b2512adff80c5cfdce08984578e13b6a3dd4`.

Functional children use normal compilation with `-O0 --inline=no`. Their
elapsed times are validation costs, not ordinary production performance data.
Global and native validation began after every performance child had closed.
Both native children closed cleanly under their respective 180-second caps,
with unchanged-source guards. Their first-mismatch guards report no mismatch;
`requested_stage_completed=true`, `stop_kind=requested_stage_reached` and
`final_state_status=compared`. Their generic `completed=false` records the
bounded replay contract, rather than an unfinished requested stage. The shared
final-state status is `final_mtg_shared_state_matched`; geometry is not compared
by this guard.

## Budget outcome and profiling limits

All original uninstrumented stage-2/stage-3 measurements and extra diagnostics
completed, with unchanged-source receipts. Three measurement children closed
cleanly. **Before-Rauh reached its 360-second hard deadline in the trailing
profiler**, after those measurements: its closure is
`exitcode=0, termsignal=15, timed_out=true`. This is not a clean completed child.

The retained before-Rauh CPU flat text has its footer (1,838 snapshots). Its
tree text is partial, has no footer and is not used to derive figures. No
completed allocation-profile report is present, and full sampled-profile
equality is unverified for that child. Before-Merisier and both candidates
retain complete sampled CPU/allocation reports. These diagnostics are outside
the uninstrumented timers; inclusive stacks overlap and uniformly sampled
allocation sizes do not provide exact byte totals. Missing profiling evidence
is not inferred successful from completed timings.

The original and supplemental measurement runs are bounded separately. No
large ensemble, later-stage native expansion or visual inspection is part of
this lot. Optional full geometry and meshes were not compared. The wider
PERF-2 effort remains open, including lifecycle registration, parameter
specialization and incremental geometry work supported by separate evidence.

## Retained evidence

Raw original timing reports retain all samples, compiler counters and state
controls:

| Profile | Baseline stage 2 / 3 | Candidate stage 2 / 3 |
| --- | --- | --- |
| Rauh | [2](runs/before-rauh/stage2.toml) / [3](runs/before-rauh/stage3.toml) | [2](runs/after-rauh/stage2.toml) / [3](runs/after-rauh/stage3.toml) |
| Merisier | [2](runs/before-merisier/stage2.toml) / [3](runs/before-merisier/stage3.toml) | [2](runs/after-merisier/stage2.toml) / [3](runs/after-merisier/stage3.toml) |

The supplemental [baseline](runs/repeat2-before-merisier/repeat.toml) and
[candidate](runs/repeat2-after-merisier/repeat.toml) reports remain separate.
The interrupted [earlier repeat receipt](runs/repeat-before-merisier/close-result.json)
and [before-Rauh profiler timeout receipt](runs/before-rauh/close-result.json)
are retained alongside successful results.

Functional receipts/logs are grouped under `validation/`, including
[focused tests](validation/focused/process.log), the full global log above,
and [Rauh](validation/replay-rauh/process.log) /
[Merisier](validation/replay-merisier/process.log) native guards. Independent
reports and their audit scripts are under `audits/`;
[provenance](provenance/provenance.json) and the
[driver repair record](provenance/resume-driver-change.json) retain environment,
source and orchestration context. [selected-artifacts.json](selected-artifacts.json)
records copied artifact provenance, and
[artifact-inventory.json](artifact-inventory.json) pins the delivered bundle.
