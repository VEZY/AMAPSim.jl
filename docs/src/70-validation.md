# [Validation and reference evidence](@id validation)

Which tree should you expect to reproduce? Check the parameter file,
the development stage and the random inputs before comparing two crowns.
A stage counts development in the model. It does not specify a calendar
date or the age of a measured tree.

## [What the comparison covers](@id release-evidence)

Use the original Merisier (wild cherry) or Rauh files to reproduce the
workshop. Use the recorded random inputs to check a growth decision
against C++. For a comparison with measured plants, start with the
[Rubi calibration](@ref rubi-calibration).

The Julia comparisons in this section used macOS arm64, Julia 1.13.3,
PlantSimEngine 0.16.2, PlantGeom 0.21.5 and MultiScaleTreeGraph 0.17.1.
We reran Julia and checked archived C++ results. We distinguish the
original Julia revision `ba8de75` from the version with the FPA age
and geometry corrections.

### Does the implementation follow the recorded growth decisions?

At stage 2 we gave the public engine the random numbers recorded in
two instrumented C++ runs. Both before and after the age correction, all
events and draws matched, including the recorded decisions that consumed
no draw. The shared fields in the final records also matched. We checked
axes, cycles, growth units, zones, tests and internodes. The comparison
excludes some C++ fields such as the branch mechanism code and the
axis death flag.

| Profile | Events | Draws | Decisions without draws | Final records | Paired internodes |
| --- | ---: | ---: | ---: | ---: | ---: |
| Merisier | 123 | 229 | 108 | 401 | 105 |
| Rauh | 219 | 414 | 308 | 773 | 195 |

All 900 comparisons of length and end diameters met the original limits
(`atol = rtol = 1e-6` in model units). Coordinates and orientations
still differ. Of 600 endpoints, 596 exceeded the coordinate limit.
Of 900 frame vectors, 829 exceeded the orientation limit. The largest
difference along a single coordinate was 0.065 mm for Merisier and
0.199 mm for Rauh. The comparison covers internode cones with the
recorded geometry inputs. It does not test the light intercepted by
a reconstructed crown.

Use `dev/geometry_parity.jl` to replay the references in
`test/fixtures/geometry_profiles_replay`. The workshop uses a different
`merisier.fpa` in `test/fixtures/native_originals`. Its lateral branching
laws and sampling protocol differ. The workshop's 71 organs at stage 2
and the replay's 105 organs therefore answer different questions.

### Does the workshop reproduce the original species examples?

The workshop starts with historical LP64 sampling. It uses the original
species files and a separate experimental engine in `dev/native`.
At seed 1 on `ba8de75`, all four complete Julia snapshots reproduced the
SHA-256 hashes of [the snapshots compared with C++ in October](https://github.com/VEZY/AMAPSim.jl/tree/ba8de75416451ce2d51fbfdb45217a4fe0d5bfe5/dev/evidence/native-originals-2026-10-28).
This check covers growth through the requested stage followed by
analytic geometry. The counts include organs on leaf-bearing axes.

| Original input | Stage | Active axes | Realized organs |
| --- | ---: | ---: | ---: |
| Merisier | 6 | 637 | 2,334 |
| Merisier | 20 | 10,059 | 56,951 |
| Rauh | 8 | 10,186 | 16,387 |
| Rauh | 14 | 28,333 | 50,464 |

### [How does the FPA age limit affect a tree?](@id fpa-age-limit)

For an FPA curve labelled `rtmaxetap` (field 119), growth first evaluates
the curve at the reference age. It then discards the fractional part and
caps the result at 9,999, following the historical engine. The curve
itself retains its original values. A curve authored directly in Julia
without that FPA provenance keeps its floating-point limit.

For example, the independent C++ test in
`test/fixtures/native_originals/age_boundary.toml` uses a limit of 3.5.
At stage 5, the public generator on `ba8de75` produced four growth units
with 64 organs. The corrected generator produces three units with 48
organs, matching C++. To repeat this check, run the following example.

```julia
using AMAPSim
file = joinpath(pkgdir(AMAPSim), "test", "fixtures", "native_originals",
                "fractional-maximum-age-v2.fpa")
tree = generate_plant(read_parameters(file); stage=5, seed=1)
length(geometry_table(tree; require_geometry=false)) # 48
```

!!! tip "When to repeat a simulation"
    Rerun growth and any calculations that depend on the resulting tree
    if the FPA limit can be fractional after interpolation or exceed 9,999.
    Both Merisier files have integer control points but use linear
    interpolation. The Rubi example has a constant limit of 4.

With the original workshop Merisier file, the corrected public generator
also reproduced the C++ counts of 10,059 axes and 56,951 organs at stage
20 with seed 1 **when supplied with the workshop sampler**. The test
used an adapter to copy the mutable LP64 generator for tentative growth
decisions. Both Julia engines processed 179,644 events. For all 135,900
apical events, they agreed on time, test count, organ production, end of
growth unit and bud death. This comparison checks growth. The complete
geometry check in the previous table applies to the workshop engine.

### Does one seed reproduce a mature crown?

The public generator normally uses `Xoshiro`. After the age correction
we grew both Merisier files one stage at a time with seed 1. At stage 20
the workshop file gave 57,769 organs and the AMAPStudio file gave 60,550.
You can identify each file by the first 12 digits of its SHA-256 hash,
`052ed21866f4` for the workshop and `cf316a3ecd55` for AMAPStudio.

The following table compares the **AMAPStudio** file with an archived
C++ executable using the same input and seed. Both simplifications were
disabled in C++ (`-S0 -s0`). Here we count only **visible E elements**
in the historical MTG export. This excludes branches of nature 2 and
their descendants, including the Merisier leaf production.

| Merisier at stage 20 | Trunk | Order 1 | Order 2 | Order 3 | Order 4 | Total |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| C++ archive | 505 | 7,484 | 37,268 | 14,241 | 1,522 | 61,020 |
| Public, Xoshiro at `ba8de75` | 505 | 8,388 | 40,421 | 11,823 | 656 | 61,793 |
| Public, Xoshiro after correction | 505 | 7,529 | 33,231 | 9,900 | 572 | 51,737 |
| Public, LP64 adapter after correction | 505 | 7,594 | 38,300 | 16,868 | 409 | 63,676 |

The earlier Xoshiro total was within 1.3% of the archive even though the
growth rule was wrong. After correction it is 15.2% below the archive.
With the LP64 test adapter it is 4.4% above. The archive does not supply
the sequence of draws, so a single tree cannot tell us whether either
sampler systematically overproduces branches.

For Rauh at stage 14, the equivalent comparison gave 46,367 visible
elements in the C++ archive, 46,397 with Xoshiro on `ba8de75` and 46,360
with the LP64 adapter before and after correction. Each pair of archived
captures at a given setting repeats the same tree. Raw axis states alone
cannot establish mortality.

### Does inspecting a tree change its geometry?

With the [same Xoshiro stream](@ref geometry-streams) and stable node
IDs, you can [preview a growing tree](@ref preview-a-tree) without
changing the next branches. We compared trees drawn at each selected
stage with trees drawn only at the target stage. The growth events,
topology, growth generator state and geometry matched in all 20 cases.
We used seeds 1 and 2, with and without organ profiles, at stages 1, 2
and 6 for Merisier and stages 1 and 2 for Rauh.

Would a different branch position affect a light calculation? We used
ArchimedLight 0.5.0 to sum the photosynthetically active radiation (PAR)
absorbed by all leaves of one stage-6 Merisier over one hour. The table
shows energies in **kJ per tree** at 5 mm resolution. The previews
used the light model’s own geometry stream at stages 1 and 2.

| Growth seed | Leaves | Final only at `ba8de75` | With previews at `ba8de75` | Corrected, either schedule |
| --- | ---: | ---: | ---: | ---: |
| 1 | 466 | 967.7 | 1,017.8 | 1,034.7 |
| 2 | 635 | 1,106.6 | 1,133.4 | 1,135.8 |

We also drew every stage, or drew copies at stages 1 and 2. At both
5 and 10 mm resolution, all four schedules now give exactly the same
energy **for each leaf** within each seed and resolution. We used an
8 m × 8 m nonperiodic scene with wood, eight sky sectors, no scattering
and no feedback to growth. The forcing was 450 W/m² of PAR for one
hour from noon on 21 June at latitude 43.61° N.

!!! warning "Recompute geometry-dependent results"
    The new assignment of draws can also change a single final
    reconstruction. Start from a tree without stored draws. Rerun light
    interception and any processes that depend on the geometry. If they
    affect growth, rerun the coupled simulation from the beginning.

### Can I use the examples as calibrated trees?

The Merisier and Rauh checks use historical simulations. They provide no
independent measurements of trees in the field. For an example that uses
measurements, see the [Rubi calibration](@ref rubi-calibration). Compare
the number of blades present as well as total area. A larger number of
smaller blades can reproduce the same area.

## Reading the earlier studies

The sections below preserve earlier results under their original
observation contracts. In particular, the rank counts and default
simplification settings changed between studies. The mature crown
comparison above uses unsimplified exports and identifies the sampler
for each run.

## PAR-3 observation contracts

The PAR-3 controls distinguish realized organs from developmental tests before
comparing whole-plant distributions. Archived exports from a forced cycle-tail
case contain two `E` rows; the separate source oracle records two realized
internodes and five tests on the same authored input. A second, prospectively
declared mixed-preformation matrix exercises active axes. Julia counts each
realized product on a visible axis as one historical `E`, independently of
its botanical symbol, and excludes containers with no products of their own.
Native developmental-site counters retain the attempted tests separately.

The archived writer can suppress a globally unique decomposition level, so
Julia's growth-unit and zone candidates are not guaranteed raw `U`/`Z` row
counts. Local bearer-rank strata use realized internode ordinals. The optional
geometry view retains its explicitly declared historical test-rank paths and
empty-primary convention for the frozen source-oracle tests; archived path
homology remains a separate gate.

Normal termination and physiological mortality both produce raw `DEATH=1` in
controlled archived exports. New comparisons use `raw_only`, retain those
histograms and exclude semantic axis-state metrics. Likewise, an axis's initial
physiological age is distinct from the first exported own growth-unit age;
those strata are unavailable for comparison until matching observables exist.
Completely empty or pruned archived exports can crash: failed captures remain
explicit and are never converted into validated zero-organ plants.

Two repeat captures each of Rauh and Merisier reproduce the historical
canonical MTG hashes exactly. Their complete provenance chain is checked through inputs,
resources, executable, runtime libraries, container, raw outputs and rebuilt
summaries. These seed-1 diagnostics are neither a holdout nor distribution
acceptance. Earlier whole-plant comparisons below precede these observation
corrections and must be read as historical evidence. Current receipts are kept
in the repository under `dev/evidence/par3-2026-10-19/`.

Four additional authenticated captures explicitly disable topology and geometry
simplification (`-S0 -s0`). Rauh's 5,932 `inflo` branches then have 5,932 distinct
OPF topology IDs, versus five shared IDs for 6,615 terminal axes by default.
In the October comparison, its Julia-minus-reference B/U/Z/E residual changes from -606 to +77. The
terminal preformation is stochastic, correcting its earlier description as
deterministic. Merisier also changes under this invocation and retains
structural residuals. Both flags change jointly, so their separate effects
remain unisolated. Future ensembles must declare the reference mode before
execution; these single-seed controls establish neither distribution nor
geometry acceptance.

## Evidence layers

The native-organ Phase A snapshot was captured with content hashes for 1,493
execution inputs and repository identities for all seven local integration
checkouts. Its complete partitioned result is reported below. Documentation is
validated in a separate Phase B because recording the Phase A totals changes
this page: the package-quality recheck, documentation build, and independent
static export must therefore use the post-edit tree. Neither local phase
replaces clean-checkout CI or a registered-installation release gate.

| Layer | Recorded result | What it establishes |
| --- | --- | --- |
| Core package — native-organ Phase A | The fresh Kaimon-controlled Julia 1.12.1 partition passed 6,426/6,426 assertions across 214/214 unique testitems in 35 files, with zero failures, errors, or broken tests; summed TestItemRunner time was 1h22m57.183s. The authoritative inventory SHA-256 is `6166d0db6eb12151ce847b66209293efef1f49fa9733bac9f542077febee5de3` | Parameter, stochastic-law, event, topology, generic declared-product development, PlantSimEngine lifecycle, native-Leaf geometry and secondary growth, output, reference-evidence, metadata, benchmark-reporting, extension-boundary, API, provenance, and quality regressions on one guarded snapshot |
| Package quality — Phase A plus post-documentation recheck | The Phase A `Package quality checks` item passed 298/298 assertions. Because this page records those results, the final handoff additionally retains a post-edit Phase B rerun rather than treating the pre-edit item as documentation evidence | Aqua, the pinned two-tier public surface, citation and the exact 30-file documentation-asset ledger, coffee schema-3 provenance, and release metadata |
| CairoMakie extension | 9 assertions pass in an isolated environment | Weak-dependency activation, headless figure creation, topology and generated-result visualization, and geometry keyword forwarding |
| Command-line application | 42 assertions pass in the separate `app/` environment | Help and parsing, explicit legacy-boundary exclusions, stable exit codes, deterministic naming and seeds, MTG and OPF generation, manifests, overwrite behavior, failure handling, and the no-Makie core boundary |
| Bonito/WGLMakie documentation — post-edit Phase B | The final local handoff runs the documentation build and independent static-export checker on the tree containing these Phase A totals; any later documentation or asset edit invalidates that evidence | Complete site execution plus landing-page structure, local WGLMakie bundle, canvas, serialized Bonito state, deterministic numerical fallback, and the exact asset union |
| Maintained ecophysiology example | The guarded H1 test passed 527/527 assertions. A separate refreshed H2 oracle passed with 182 native Leaves, exact topology/PlantSimEngine/report identity, current source-owner mapping, positive radiative area, valid photosynthesis, and carbon conservation | Native Leaves receive distributed ArchimedLight outputs through the declared PlantSimEngine writer contract; non-Leaves do not receive the Leaf light fields |
| Benchmark smoke | The workflow-equivalent deterministic smoke validated six queue/topology/native-scene cases in a schema-1 report (`15da78a8fe01e4ef12035dfc2803c2d810a37e517b93f5e05c74d77950036f18`) with coffee workloads disabled | The current harness and resolved local source graph execute with workflow settings; this is not a causal performance result or release threshold |
| Legacy harness support code | 152 offline Python tests pass at `ba8de75` | Case validation, output validation, raw comparison, deterministic timestamp-only MTG canonicalization, strict future-schema rejection at file and programmatic boundaries, strict promotion-proposal auditing, schema-5 MTG/OPF bearer-rank and physiological-age summaries with an explicit partial-age-capture boundary, read-only OPF mesh materialization, scaffold-, nature-2-, test-position-, branching-order-, bearer-rank-, physiological-age-, and optionally branch-type-aware structural comparison, opt-in geometry-envelope, indexed primary-axis, recursive lateral-axis, and mesh-bound tolerances, and predeclared ensemble and holdout evaluation without Docker or AMAPStudio |
| External legacy capture | Two independent runs each for `mod_Rauh` and `Merisier` | The archived executable and pinned container produce validated LineTree, OPF, and MTG outputs for the recorded commands |
| Plagiotropic frame capture | Two independent runs each for synthetic mode-2 and mode-5 `mod_Rauh`, age-6, seed-1 cases | With only `rgtypins` changed, both cases retain identical `B`, `U`, `Z`, and `E` counts but distinct geometry; the OPF hashes identify the historical captures. Current regressions check the transverse rotation and leveling rules analytically |
| Julia-to-legacy reference comparison | See [the two stage-2 replays and the later single-seed comparisons](@ref release-evidence) | Agreement covers recorded observations. Population predictions, lateral coordinates and meshes require separate evidence. |

The package, quality, extension, application, and documentation layers run
without the archived executable or proprietary assets. External capture is
opt-in and remains outside package tests. A passing
kernel test or successful legacy capture is not, by itself, a whole-plant
equivalence result.

The preceding pre-canonical checkpoint passed 2,084/2,084 on the declared
Julia 1.10 line using Julia 1.10.11 and HTTP 2.6.3 in 3m05.1s. The canonical
MTG v0.3 changes have not yet been rerun locally on Julia 1.10, so that older
result is historical evidence rather than a compatibility claim for the
current tree. Neither local result replaces the remote candidate workflows or
a clean registered installation.

## Independent C++ mechanism contract (PAR-2)

The PAR-2 ledger under `test/fixtures/cpp_mechanisms/` contains 26 authored
algorithmic fixtures: 13 parameter profiles, each evaluated at two declared
seeds, with two fresh C++ process captures per case. The profiles isolate
unbranched growth, immediate Markov and semi-Markov branching, delayed and
cycle-delayed branching, dormancy, failed tests, mortality, traumatic branching,
total and progressive pruning, mortality during a later cycle's completion
tail, and a nonvertical insertion-mode-1 geometry case. The earlier
cycle-delayed input with active `0.5` probabilities remains
a stochastic diagnostic and is excluded from this deterministic ledger.

These captures come from an instrumented historical C++ source build. They are
separate from the archived `gaspp` executable discussed below, whose source
revision remains unknown. The retained source-tree digest is
`30459faa11d88eef06a09fb5cda7530f0b6b1a405de7f0373791e4a0983de273`;
each fixture also pins the instrumented tree, build manifest, compiler,
container image, binary, instrumentation, producer, extractor, input, and raw
capture hashes. The producer manifest records two explicit numeric varargs
compatibility patches needed by the contemporary compiler. Ordinary tests do
not rebuild or run this C++ program.

`reference/legacy/cpp/extract_mechanisms.py` reads only a raw JSONL capture and
its producer manifest to create the expected TOML. It never reads Julia
observations. Both retained raw repeats must independently reproduce exactly
the same expected bytes. The Julia fixture validator verifies the immutable
file ledger and the hash chain; the offline Python replay additionally runs
the pinned extractor. Producer-manifest paths and commands are retained as
provenance data and are not followed or executed by these tests.

The shared observations distinguish the main test's rank before cycle-tail
completion from the number of completed tests after that completion. They
also observe intrinsic cycle completion directly: the C++ `ENDCYCLE`
dispatch bit alone is insufficient because mortality can short-circuit the
function that sets it. Missing observations and nonapplicable fields have
separate declarations. Axes use local creation ordinals and events retain
processing order; process-local node addresses are absent from comparisons.

The source checks motivated four narrowly scoped corrections: traumatic
children use the bearer's theoretical growth-unit end as their birth time;
the architecture adapter supplies the historical zero-based last-test rank
when calculating a later cycle's available budget; generated architecture
queues preserve historical process ordering at tied event times; and primary
geometry applies the observed insertion-mode-1 initial angle. The public
`initialize_cycle` completed-count API and the default queue insertion order
retain their existing contracts. The older synthetic fixture bytes remain
historical diagnostics; the traumatic snapshot's previous birth-time claim
does not serve as a current behavioral oracle.

Both architecture loops remove the event they actually executed, after its
processing succeeds. A same-time action created during that processing can
rank ahead of it, especially with zero-lag pruning; removing the new queue head
would leave the old growth event pending. The pruning regression checks both
loops and bounds the coordinator's callback count.

The theoretical growth-unit end stays anchored to its first dispatch, test
interval, and original test budget. Completion-tail tests advance the counters
without advancing time, so subtracting their completed count from the remaining
duration would move that deadline incorrectly. The dedicated tail-mortality
profile observes death at `0.5`, main-test rank 2, three completed tests, and a
traumatic child born at the fixed growth-unit end `1.0` with its next event at
`1.5`.

Event order, times, identities, branching, state flags, test counts, and
topology counts compare exactly. Geometry uses an absolute tolerance of
`1e-7` in native legacy coordinate units and a relative tolerance of `1e-12`.
No conversion to physical centimetres is inferred.

Sixteen cases match within these tolerances. In the other ten, the C++
engine adds a small horizontal component to a vertical stem. Julia keeps
the stem vertical. The same 16 coordinate differences appear in two views
of the primary axis. All 32 paths must match the independent PAR-2 predictions
in `dev/evidence/par2-2026-10-19/README.md`, including their magnitude bounds.
The tests also compute the Julia tips directly from segment lengths and the
specified angles, checking each coordinate to `1e-14` in both views.

The October 2026 run recorded in `dev/parity/mechanism-residual-refresh.toml`
used the former C++ tilt in Julia. The original inputs, raw captures, expected
values and comparator remain unchanged. The gate rejects undeclared geometry
differences, missing organs, events, branches and count differences.

The retained fixtures define the acceptance gate; final execution results
must be recorded for the exact implementation snapshot. Their presence alone
does not establish a passing comparison, biological calibration, identical
random streams, complete mechanism coverage, general geometry parity, or
performance suitability.

From the package root, replay the independent expectations without Julia,
C++, Docker, or network access:

```sh
python3 -m unittest discover -s reference/legacy/tests \
  -p test_mechanism_extraction.py -v
```

To run the Julia checks, start a Kaimon-controlled session for the package's
`test/` environment and invoke the ordinary test runner through that session:

```julia
using AMAPSim
include(joinpath(pkgdir(AMAPSim), "test", "runtests.jl"))
```

The mechanism testitems validate the retained ledger, generate the Julia
observations, and enforce exact semantic comparisons plus the bounded PAR-4
geometry declarations. They do not regenerate independent expectations.

## Earlier matched-horizon diagnostic

This earlier study used the default simplification settings and a
different rule for counting elements. The following tables preserve the
historical numbers. The PAR-3 comparison supersedes the earlier claim
of exact structural agreement for Rauh.

| Case | Metric | Legacy | Julia |
| --- | --- | ---: | ---: |
| Rauh 14 | MTG-visible axes | 9,613 | 9,613 |
| Rauh 14 | MTG-visible developed growth units | 12,299 | 12,299 |
| Rauh 14 | MTG-visible developed zones | 17,983 | 17,983 |
| Rauh 14 | legacy `E` elements | 47,050 | 47,050 |
| Merisier 20 | MTG-visible axes | 1,375 | 1,306 |
| Merisier 20 | MTG-visible developed growth units | 4,910 | 5,200 |
| Merisier 20 | MTG-visible developed zones | 7,652 | 7,549 |
| Merisier 20 | legacy `E` elements | 67,038 | 65,333 |

The diagnostic exposed implementation defects that are now covered by package
regressions: the missing summary `zone_count`, premature next-growth-unit
scheduling after early cycle completion, shared lateral-site occupancy across
different productions, branching from nature-2 simple immediate organs, and
delayed children born at the processing event rather than at the bearer's
theoretical growth-unit end.

The comparison now also distinguishes ordinary topology totals from developed
hierarchy counts. AMAPSim initializes one root growth unit, zone, and internode
scaffold before the first event; the scaffold is deliberately not wrapped in a
`Phytomer`. These nodes have no growth-unit physiological age and are excluded
from the legacy-compatible counts above.
It also follows the source-level export boundary in `OutputMtgAmapsim`:
nature-2 axes and their descendants are absent from the historical `B/U/Z/E`
hierarchy and are represented as organ features on their bearer internodes.
Newly created axes without a developed test position are absent too because the
writer traverses a borne axis only after its geometry has at least one element.
That historical comparison treated legacy `E` as numerical test positions,
including unrealized tests, and derived it from `DevelopmentSiteCount` on
retained zones. The PAR-3 controls above invalidate that interpretation:
archived `E` rows observe realized organs. Current manifests retain native
developmental counters separately and declare the corrected `legacy_mtg_*`
observation contract. The historical numbers below are preserved as evidence
of the earlier comparison, not current acceptance.

The next event-level split localizes the large residual gap. On the primary
axis, the realized Julia and legacy profiles agree exactly: Rauh has 14 growth
units and 238 internodes, while Merisier has 20 growth units and 505 internodes.
The per-growth-unit internode sequences also agree. Divergence begins with
lateral branch realization, survival, and pruning, not with the requested
developmental horizon or primary-axis apical timing.

The schema-2 diagnostic adds eight metrics at each of the five observed global
branching orders. Rauh now has `all_equal = true` for all 49 global and
order-stratified structure and state metrics. Merisier still differs globally
by 69 visible axes, 290 growth units, 103 zones, and 1,705 `E` elements. Its
order-0 primary axis is exact, while the remaining structure shifts from
orders 3 and 4 toward orders 1 and 2:

| Global order | Rauh axes, legacy / Julia | Rauh `E`, legacy / Julia | Merisier axes, legacy / Julia | Merisier `E`, legacy / Julia |
| ---: | ---: | ---: | ---: | ---: |
| 0 | 1 / 1 | 238 / 238 | 1 / 1 | 505 / 505 |
| 1 | 75 / 75 | 4,485 / 4,485 | 61 / 74 | 7,478 / 9,282 |
| 2 | 981 / 981 | 17,931 / 17,931 | 846 / 996 | 36,656 / 45,344 |
| 3 | 3,756 / 3,756 | 19,596 / 19,596 | 415 / 213 | 21,451 / 9,908 |
| 4 | 4,800 / 4,800 | 4,800 / 4,800 | 52 / 22 | 948 / 294 |

The historical Rauh result was described as structural parity at one selected
horizon. PAR-3 supersedes that claim because its test-position observable and
axis-state interpretation were not established. For Merisier, 30 of the 49 metrics differ
at seed 1, including the active/ended split inside the higher orders. A claim about distributions would require a separate study.
The exploratory manifests, summaries, and reports remain outside the
repository.

## Legacy capture boundary

The scripts under `reference/legacy/` run the archived amd64 `gaspp` executable
in a read-only, network-disabled Docker container. Source inputs and runtime
libraries are mounted read-only; raw outputs and complete manifests are written
only to an explicit external directory.

The verified 2026-08-04 captures returned the historical status `1`, which the
harness accepts only when every requested output, format header, dependency,
and fatal-log check passes. The two runs of each case differed only in the MTG
generation timestamp on the first line. Raw files were retained unchanged, so
their byte-level comparison correctly remained unequal.

The compact verification record is
`reference/legacy/verification/2026-08-04.toml`. It records hashes and
classifications, not redistributable inputs or outputs. The source revision of
the archived binary remains unknown, so these cases establish executable
behavior rather than source-to-binary identity.

## Derived structural summaries

Create a separate summary from an external raw MTG:

```sh
python3 reference/legacy/docker/summarize_mtg.py \
  /external/capture/run-1/raw/plant.mtg \
  /external/capture/plant-summary.json \
  --opf /external/capture/run-1/raw/plant.opf
```

The summary retains the raw file hash and legacy file, age, and seed headers.
Its structural hash excludes the volatile timestamp and source filename and
covers node counts, legacy axis states, growth-unit step bounds, and coordinate
and diameter ranges. Current summary schema 5 also records `B/U/Z/E` and
axis-state counts by the FORM-A ENTITY-CODE column, which is the writer's
global branching order, source-ordered geometry rows for every developed
internode on the unique order-0 axis, and recursive bearer paths for every
legacy-visible axis. Every nonprimary axis is also counted by the positive
one-based local `E` position on its immediate bearer axis. This complete rank
stratum spans all branching orders; it is not geometric height or a
whole-plant primary-axis rank. With the optional raw OPF, the summary
additionally records the
first own growth-unit `<phyAge>` value for each axis on which that value exists,
plus the exact number of legacy-visible axes for which it is unobserved. It
never rewrites either raw input.

Use [`read_legacy_plant`](@ref) to [inspect the archived files](@ref legacy-architecture)
in Julia with their original hierarchy. The public [`read_plant`](@ref) function
continues to require a native `Scene/Plant/Axis/...` output.

## Common structural comparison

After generating a scientifically matched Julia run manifest, compare the
shared hierarchy:

```sh
python3 reference/legacy/docker/compare_structures.py \
  /external/capture/plant-summary.json \
  /external/julia-run/run.toml \
  /external/comparison/structure-comparison.json
```

The comparison uses these explicit mappings:

| Legacy MTG | Julia run-manifest summary |
| --- | --- |
| `P` | one selected plant |
| `B` | `legacy_mtg_axis_count` |
| `U` | `legacy_mtg_export_growth_unit_count` |
| `C` | `legacy_mtg_export_growth_cycle_count` |
| `Z` | `legacy_mtg_export_zone_count` |
| `E` | `legacy_mtg_element_count` |
| `DEATH = 0` | `legacy_mtg_active_axis_count` |
| `DEATH = 1` | `legacy_mtg_ended_axis_count` |
| `DEATH = 2` | `legacy_mtg_dead_axis_count` |
| missing or unknown `DEATH` | `legacy_mtg_pruned_axis_count + legacy_mtg_other_axis_state_count` |

The historical MTG writer skips nature-2 axes and their subtrees, as well as
axes without a realized product of their own. Current manifests project
the global level mask of an unsimplified tree for `U`, `C` and `Z`. A level
with at most one child per parent is omitted throughout the tree. The
corresponding native Julia containers remain in the graph. The comparator
also reads older manifests that predate the export projection.
The `DEATH` rows describe the historical assumption behind the default
comparison. Pass `--axis-state-contract raw_only` to retain the observed
histograms and skip the unverified state mapping.

For a multi-plant Julia manifest, select one plant explicitly with
`--plant-index`. The report gives each signed difference and returns success
only when all common metrics match.

Summary-schema-2-or-newer files and current Julia manifests additionally compare each
global branching order. The Julia `legacy_mtg_export_branch_orders` totals
are validated against the global `legacy_mtg_*` counts before comparison.
The archived summaries retain `C` counts only at the whole-plant level.
Older schema-1 summaries and manifests
remain readable for global metrics and report that the stratification is
unavailable.

Both sides also provide complete bearer-rank rows for all lateral axes in the
same export scope. The comparator validates that their totals equal the global
axis count minus the unique primary axis, then zero-fills ranks absent from one
side. Metrics use names such as `bearer_rank.12.axis_count`. The earlier comparison used test positions on the bearer.
For the current comparison, use realized internode ranks. The two
definitions can differ when a developmental test produces no organ.

Julia manifests also stratify every legacy-visible axis by its initialization
physiological age and recorded branch mechanism. Legacy OPF stores the raw
growth-unit `<phyAge>` value directly, but some MTG-visible axes have no own OPF
growth unit. The current authentic Rauh capture therefore has 2,998 observed
and 6,615 unobserved physiological-age axes, while Merisier has 1,332 observed
and 43 unobserved. Comparisons and ensemble criteria may use only the ages
actually observed in a partial capture; absent ages are not treated as zero.
The raw legacy MTG/OPF does not store ramification mechanism, so branch type is
not inferred from OPF class, birth time, branching order, or physiological age.
The comparator supports branch-type rows from a future instrumented capture,
but reports the current legacy branch-type stratum as unavailable.

On the authentic Rauh age-14 pair, all four directly observed axis-age
categories match exactly: age 1 has 1 axis, age 61 has 39, age 71 has 414, and
age 76 has 2,544 in both implementations. Julia additionally has 6,615 axes at
age 78, but the legacy OPF leaves exactly 6,615 axes unobserved; that numerical
agreement is reported as context and is not promoted to an age-78 comparison.
For Merisier age 20, 3 of 28 directly observed age categories match and 25
differ, with a maximum absolute count difference of 85. This refines the
existing stochastic-topology residual without changing its acceptance status.

The default comparison excludes public stage, development time, legacy
`STEP` interpretation, exact random draws, Julia's annual shoots,
phytomers and buds, the private developmental-site ledger and geometry.
Each report lists the comparisons it omits.

After calling [`build_geometry!`](@ref), write the Julia manifest with
`include_geometry=true` and pass an explicitly reviewed tolerance:

```sh
python3 reference/legacy/docker/compare_structures.py \
  /external/capture/plant-summary.json \
  /external/julia-run/run-with-geometry.toml \
  /external/comparison/structure-and-geometry.json \
  --geometry-absolute-tolerance 0.01
```

This opt-in layer compares complete and incomplete `E`-row counts and the
extrema of the tip coordinates (`XX`, `YY`, `ZZ`) and top diameter (`Dia`).
The comparator reads `geometry.legacy_mtg` in current manifests so the
geometry envelope covers exactly the elements in the historical counts.
Older manifests supply a whole-plant envelope under `geometry`. The report
identifies the selected block in `julia.geometry_basis`. Choose a tolerance
in the model's coordinate and diameter units.
To compare every developed primary-axis internode instead of only extrema, pass
a separately reviewed tolerance:

```sh
python3 reference/legacy/docker/compare_structures.py \
  /external/capture/plant-summary.json \
  /external/julia-run/run-with-geometry.toml \
  /external/comparison/primary-axis-geometry.json \
  --primary-axis-geometry-absolute-tolerance 0.01
```

Summary schema 4 retains the schema-3 primary-axis table and enumerates the
unique order-0 axis's legacy `E` rows in source order because the raw `E`
labels restart inside zones. The Julia manifest uses
the explicit contiguous `AxisInternodeIndex` and excludes the one unindexed
initialization scaffold. The comparator checks every `XX`, `YY`, `ZZ`, and
`Dia` cell, records per-field maxima and every failure, and rejects missing or
noncontiguous rows. Lateral axes use the separate schema-4 correspondence below;
mesh comparison is handled by the separate materialized layer below.

The historical Rauh age-14 qualification paired all 238 developed primary-axis
rows after the runtime scaffold was omitted. At that implementation snapshot,
the largest zero-tolerance absolute differences were `0.1184997362` cm for `XX`, `9.59359e-8` cm for
`YY`, `0.0008089483` cm for `ZZ`, and `1.78e-15` cm for `Dia`; an explicit
`0.12`-cm tolerance passed this case. The X residual is cumulative and follows
the inspected C++ `axeInsertionOn` singularity workaround: before each
post-first bending step, a near-vertical frame has its main-vector X component
set to `0.0001` without restoring a proper orthonormal frame. That AMAPSim
snapshot retained PlantGeom's orthonormal frames without the native direction
guard. The current implementation also leaves the direction unperturbed.
The older numbers describe that age-14 snapshot only. See
`dev/parity/KNOWN_DIFFERENCES.md` for the separate stage-two replay with
fixed architectural inputs.

The same historical campaign paired all 505 Merisier age-20 primary-axis rows.
Its maximum absolute differences were `0.0776071147` cm for `XX`, `0.054839`
cm for `YY`, `0.0009047286` cm for `ZZ`, and `1.55e-7` cm for `Dia`, so the
primary-axis layer passed at an explicit `0.08`-cm tolerance. Here the legacy
near-vertical perturbation also interacts with the nonzero geometry-randomness
ratio: even a zero insertion angle can rotate the non-orthonormal main vector
through randomized phyllotaxy. At that snapshot the complete comparison failed
30 higher-order structural metrics; passing its primary-axis geometry layer
did not resolve the separate stochastic-branching residual. These age-20
numbers have not been replaced by the later short-stage qualification.

### Lateral-axis geometry correspondence

Summary schema 4 assigns each axis a recursive botanical path. Each path adds
two integers at every branching step: the bearer axis's one-based legacy `E`
index and the source-order rank of the child among legacy-visible axes attached
at that position. Julia retains the instrumented C++ source convention for
geometry paths. It uses the bearer phytomere's `LegacyAxisTestIndex` and the
MTG child order among siblings. A failed test before the attachment can
make this index larger than the contiguous `BearerAxisInternodeIndex`
used in the structural summary. Check the path sets before comparing
coordinates.

Because all-axis manifests are much larger than primary-axis summaries, the
Julia side requires a second explicit opt-in:

```julia
write_run_manifest(
    "run-with-lateral-geometry.toml",
    model;
    include_geometry=true,
    include_lateral_geometry=true,
)
```

Select a case-specific tolerance independently of the primary-axis value:

```sh
python3 reference/legacy/docker/compare_structures.py \
  /external/capture/plant-summary.json \
  /external/julia-run/run-with-lateral-geometry.toml \
  /external/comparison/lateral-axis-geometry.json \
  --lateral-axis-geometry-absolute-tolerance 0.01
```

The report first compares the exact axis-path sets, then the exact developed
internode-index sets on every common path, and only then applies the tolerance
to `XX`, `YY`, `ZZ`, and `Dia`. An axis with developed legacy test positions
but no realized Julia internode geometry is retained with an empty row set, so
the missing positions are reported rather than silently discarded. Nature-2
subtrees and axes without a developed test position are excluded according to
the already-documented historical MTG export scope. No accepted lateral-axis
tolerance is currently recorded; this layer supplies correspondence evidence
without turning it into a scientific acceptance claim.

The archived Rauh age-14 diagnostic has identical sets of all 9,612 lateral
axis paths. It pairs 46,185 realized lateral internode rows and reports the 627
remaining legacy developed positions explicitly; each belongs to a visible
axis without realized Julia internode geometry. The original generic
secondary-axis bridge produced maximum common-row differences of 652.495 cm in
`XX`, 802.962 cm in `YY`, and 121.829 cm in `ZZ`. Correcting insertion modes 1
and 6 around the bearer normal reduced these intermediate maxima to 52.479,
51.821, and 21.343 cm. In that historical run, the bridge transported the
bearer roll along the bend. The maxima fell to 0.115435 cm in `XX`, 0.030681 cm in `YY`, and 0.046105 cm in
`ZZ`, while `Dia` differs only at floating-point noise. The explicit 0.12-cm
case diagnostic therefore passes every common-row field, but the 627 unrealized
positions keep the overall lateral comparison unequal. This is engineering
evidence for the captured case, not an accepted scientific lateral tolerance.

The archived Merisier age-20 diagnostic reflects its already-established seed-1
higher-order structural residual. Of 1,374 legacy and 1,305 Julia lateral
paths, only 96 are common; 1,278 legacy paths and 1,209 Julia paths remain
unmatched. All 6,781 internode indexes on those common paths pair, but their
maximum absolute coordinate differences reach 331.970 cm in `XX`, 251.086 cm
in `YY`, and 107.411 cm in `ZZ`. These results validate that the comparator
localizes topology and geometry separately. They do not establish a lateral
tolerance for either case.

### Materialized OPF mesh diagnostics

Mesh diagnostics use a separate summary because legacy OPF stores a few shared
reference meshes plus per-node transforms, whereas native AMAPSim OPF can
contain a materialized mesh for every procedural internode. First derive a
read-only summary of the legacy OPF in the case's documented centimetre unit:

```sh
python3 reference/legacy/docker/summarize_opf.py \
  /external/capture/plant.opf \
  /external/capture/plant-mesh-summary.json \
  --coordinate-scale 1.0 \
  --coordinate-unit cm
```

The summarizer applies OPF tapering and each 3-by-4 affine transform before it
counts materialized instances, vertices, and triangles and derives whole-scene
XYZ bounds. It hashes but never modifies the raw OPF. Generate the corresponding
Julia data without serializing another large scene:

```julia
write_run_manifest(
    "run-with-mesh-summary.toml",
    model;
    include_geometry=true,
    include_mesh_summary=true,
)
```

Then select a case-specific bound tolerance explicitly:

```sh
python3 reference/legacy/docker/compare_meshes.py \
  /external/capture/plant-mesh-summary.json \
  /external/julia-run/run-with-mesh-summary.toml \
  /external/comparison/mesh-comparison.json \
  --bounds-absolute-tolerance 0.1
```

Geometry-instance count and the six bound endpoints are required. Vertex and
triangle totals are always reported but affect `all_equal` only with
`--require-exact-discretization`; this separates spatial agreement from the
stronger requirement that two implementations use identical tessellation. A
native stage-2 Rauh OPF round-trip matches its Julia manifest exactly at zero
tolerance, including all 194 meshes, 3,104 vertices, 3,104 triangles, and six
bound endpoints. This independently validates the Python materializer against
PlantGeom's writer and in-memory mesh summary.

The authentic cases remain diagnostics rather than accepted mesh fixtures.
Rauh has 51,154 legacy versus 50,527 Julia geometry instances, the same 627-row
gap already exposed by lateral correspondence. Its bound endpoint differences
range from numerical noise to 70.807 cm. Merisier has 78,467 versus 74,152
instances and bound differences up to 17.858 cm, alongside its known stochastic
topology residual. Both implementations also use different vertex and triangle
totals. No mesh tolerance or exact-discretization requirement is currently
approved.

## Optional population study

The original 32/512 proposal was set aside in favour of controlled
replays. No calibration or holdout sets were generated under that
proposal. Before comparing population distributions, select the
biological quantities of interest, agree on tolerances and freeze
independent calibration and holdout sets.

### Predeclared ensemble comparison

The offline reference layer now includes `compare_ensembles.py`. It accepts a
reviewed TOML criterion plus separate indexes of compact legacy summaries and
Julia run manifests. Before computing any statistic, it verifies that both
indexes name the criterion's case, every sample is below its index directory,
all files have recorded hashes, legacy parameter filename and age match, Julia
parameter hash and development time match, and both ensembles contain exactly
the predeclared calibration and holdout seeds.

Calibration and holdout are evaluated independently. For each selected common
structural metric, including names such as
`branching_order.2.element_count` and `bearer_rank.12.axis_count`, the report records the mean, sample standard
deviation, normal-approximation confidence interval, configured quantiles,
symmetric relative mean and quantile differences, and two-sample empirical-CDF
supremum distance. A report is accepted only when every declared threshold
passes in both partitions. Unknown criterion fields are errors, which prevents
a misspelled threshold from being ignored.

This is comparison infrastructure, not a Merisier acceptance claim. The
metric set covers global and global-branching-order counts, complete local
bearer-rank counts, directly observed physiological-age categories, and
branch-type categories when both inputs contain instrumented rows. Bearer-rank
categories absent from one complete input are zero; a category absent from a
partial legacy OPF age capture is unavailable rather than zero, and current raw
legacy captures contain no branch-type mechanism. Pairwise same-seed
random-draw identity, per-internode
geometry, and meshes remain excluded. The Merisier seed
partitions, effect-size thresholds, and holdout runs must be agreed before data
are inspected. The reference
harness README documents the criterion and index schemas and labels its values
as illustrative rather than approved.

## Fixture promotion

Do not copy an exploratory result into `test/`. A promoted reference artifact
needs a separate review that records:

1. case definition, parameter and resource hashes;
2. executable, image, package inventory, and effective command;
3. seed and raw exit-status classification;
4. immutable raw-output hashes and storage location;
5. the exact canonicalization or summarization schema;
6. redistribution permission and the deliberately committed subset;
7. accepted exact fields, statistical metrics, tolerances, and exclusions.

Raw outputs remain immutable. Canonical or summarized artifacts are separate
derived files and are never regenerated automatically by package tests.

### First hermetic package fixtures

The package suite now consumes twelve authored version-2 cases through the
hashed `test/fixtures/index.toml` registry:

- `synthetic_unbranched_stage1` advances an unbranched plant to legacy
  horizon 1 and pins two apical events;
- `synthetic_immediate_stage1` forces a two-axis immediate whorl in one
  parent event;
- `synthetic_delayed_stage1` suppresses immediate branching and forces two
  delayed axes only when the parent growth unit completes;
- `synthetic_cycle_delayed_stage1` forces one axis at an internal parent
  cycle boundary, before the growth unit ends;
- `synthetic_traumatic_stage1` forces one axis during a fatal parent event
  while retaining the dead parent and active child states.
- `synthetic_dormancy_stage3` delays the first bud for two units, resumes at
  horizon 2.5, and pins the two following apical events;
- `synthetic_immediate_semimarkov_stage1` selects the semi-Markov immediate
  law and forces a two-axis whorl;
- `synthetic_progressive_pruning_stage5` pins two growth-unit completions,
  two terminal growth-unit removals, and final total-axis removal.
- `synthetic_failed_test_stage1` pins one unrealized private developmental
  record, the absence of both phytomere and internode, and the bud's retained
  botanical attachment;
- `synthetic_death_total_pruning_stage1` pins a fatal apical event and the
  same-time total-pruning event that removes the complete dead axis.
- `synthetic_independent_two_plant_stage1` pins independently derived seeds,
  both plants' exact events and complete shared-scene topology, and equivalence
  of each plant's semantic trace, summary, and local topology with an isolated
  run using the same base seed.
- `synthetic_coupled_two_plant_stage1` pins five globally interleaved events,
  including a target-plant event injected at horizon 0.75 by a deterministic
  cross-plant modifier. Its per-event observations prove that the explicit
  PlantSimEngine hard call sees the updated source and target state before the
  coordinator selects the next event.

These historical expectations record complete scene topology, structural
counts, and total internode length with an explicit numerical tolerance. Their
current behavioral scope is declared per test; the older traumatic birth-time
golden is retained as a diagnostic and is superseded by the independent C++
mechanism contract above. The
branching cases deliberately protect the timing and mortality distinctions
between their mechanisms rather than merely checking final axis counts. The
failure and death-pruning cases protect topology absence and same-time event
ordering directly. The independent multi-plant case separates scene-global
node identity from plant-local biological equivalence. The coupled case pins
the event-level scene-observation boundary and the modifier's deterministic
queue mutation. Normalization version 2 pins `missing` and `nothing` as
distinct sentinels in heterogeneous dormancy and pruning rows. Version 3 adds
the canonical MTG v0.3 identities: realized units are `Phytomer` nodes,
failed tests and cycle tails remain private records, public `TestSite` counts
are zero, and developed-length measurements exclude the runtime scaffold.

Every bundle is labelled `synthetic` and
`algorithmic_only_not_calibrated`. None claims biological realism,
legacy-executable parity, or a promoted Rauh or Merisier result. Each fixture
manifest pins both the parameter file and expected result; the fixture index
pins every manifest. Tests validate all hashes and paths before running the
cases, and contain no regeneration path. The stdlib-only
`test/fixture_integrity.jl` command also rejects unregistered reference files,
path escapes, unsupported snapshot schemas, inconsistent provenance or
redistribution fields, and any index, manifest, parameter, expected-output, or
other fixture byte that changes between its pre-test and post-test snapshots.
The reusable Julia 1.10 and current-stable jobs upload that snapshot together
with Julia system information and the complete resolved manifest status as
durable core-environment and fixture-integrity evidence.

!!! warning
    Do not edit the expected TOML to accommodate a failing implementation.
    Diagnose the first trace or topology mismatch. A justified fixture change
    is a separate provenance review with updated hashes.

## Equivalence strategy

Use exact deterministic comparisons for source rules, event order, topology
mutations, and forced branch cases. Use stochastic ensembles for ordinary
sampling when matching the historical random generator is not an accepted
requirement. Geometry validation proceeds from dimensions and transformations
to coordinates, then meshes and images, so a rendering difference cannot hide
a botanical topology error.

The [Release-readiness checklist](@ref release-checklist) turns these evidence
layers into candidate gates. It keeps a passing development test separate from
an immutable dependency graph, an approved scientific claim, and a deployed
release artifact. [Legacy command-line and plugin boundaries](@ref
legacy-boundaries) separately prevents reference-only executables, compiled
modules, and output formats from being inferred from a successful comparison.

For a matched-horizon run, pass the legacy `gaspp` age as the same numeric
`stage` to [`generate_plant`](@ref) and record both values in the comparison
provenance. They name the legacy simulator's virtual developmental horizon,
not calendar age or thermal time. A matching horizon makes the structural
comparison scientifically interpretable, but it does not by itself establish
random-stream, event-trace, topology, or geometry parity.

The native OPF integration is tested independently of same-horizon parity. It
checks missing-geometry rejection, temporary-file publication, embedded OPF 2.0 output,
single- and multi-plant native topology IDs and sibling indices, per-plant
primitive dimensions and geometry, and centimetre-preserving mesh bounds after
`write_plant`/`read_plant`. PlantGeom's
shared OPF suite passes 99 assertions, including uppercase legacy sections,
missing `shapeBDD`, configurable coordinate scaling, and index round-trips.
Both authentic captured OPFs parse through PlantGeom at scale one; this proves
format readability, not scientific equivalence to a Julia simulation.

[`geometry_table`](@ref) supplies deterministic organ owner,
placement, base, tip, direction, and length rows underlying the manifest
summary. The current test suite validates its schema, stable ordering,
multi-plant identity, native-Leaf ownership, missing-geometry policy,
zero-length behavior, and invalid-measure errors. The envelope
comparator is diagnostic infrastructure, not a legacy-geometry parity claim;
that claim still requires a reviewed matched input, stage, tolerance policy,
and, for stronger comparisons, explicit organ correspondence.
