# [Release-readiness checklist](@id release-checklist)

Use this page for a release candidate, not as evidence that the current
development checkout is ready to register. A checked item needs a durable
artifact: a commit, tag, workflow run, report, or checksum that another person
can inspect.

Status terms on this page have narrow meanings:

- **verified** means the named evidence exists for the exact candidate;
- **recorded checkpoint** means the repository documents a passing development
  result that must be repeated for the candidate;
- **pending** means evidence has not yet been produced or approved;
- **blocked** means a prerequisite outside AMAPSim is not yet immutable.

!!! warning "The first release is not ready yet"
    Repeat the checks below on the frozen candidate with registered
    dependencies. The [scientific evidence](@ref release-evidence) covers
    specific growth decisions and dimensions. Review the reports, scope
    and use of archived references before tagging or registering.
    Merisier and Rauh are historical examples. Rubi is a calibration
    example. None of these comparisons demonstrates predictive accuracy
    on an independent field sample.

## Freeze the candidate

Before running any release command:

- [ ] choose the AMAPSim version, commit, and proposed tag;
- [ ] require a clean AMAPSim worktree and record `git status --short`;
- [ ] resolve registered runtime dependencies in fresh environments and record
  their exact versions and Git tree hashes; keep sibling experiments separate;
- [ ] make `Project.toml`, `CITATION.cff`, the changelog heading, and the
  proposed tag agree on the version;
- [ ] archive the complete `Pkg.status(mode=PKGMODE_MANIFEST)` output for each
  tested environment;
- [ ] record the Julia version, operating system, architecture, thread count,
  and workflow-run URL for every result below.

The release pull request should contain a compact evidence table:

| Field | Required value |
| --- | --- |
| AMAPSim commit and tree status | Full commit hash and clean status |
| Proposed version and tag | Matching `Project.toml`, `CITATION.cff`, changelog, and tag |
| Dependency revisions | Full hashes plus exact containing tags |
| Core environments | Julia 1.10 and current stable manifests |
| Optional environments | CLI, Makie extension, benchmark, and docs manifests |
| Reference evidence | Fixture index hash and approved authentic reports |
| CI and docs | Workflow run URLs and deployed documentation URL |

## Immutable dependency gate

The normal dependency contracts use registered versions. The optional
`dev/dependencies.toml` snapshot supports experiments with reviewed checkouts;
it does not establish release acceptance for these environments.

| Package | AMAPSim contract | Candidate acceptance |
| --- | --- | --- |
| PlantSimEngine | Direct, `0.16` | Version 0.16.0 is registered; record fresh AMAPSim test and documentation results |
| PlantGeom | Direct, `0.21.1` | Record fresh test and documentation results with the registered version |
| MultiScaleTreeGraph | Direct, `0.16, 0.17` | Record the resolved version and tree hash |
| PlantMeteo | Integration and docs, `0.9`; transitive in the core graph | Version 0.9.0 is registered; record the resolved tree hash |

Before accepting the candidate:

- [ ] resolve ordinary registered dependencies in a fresh depot;
- [ ] verify that runtime dependencies have no sibling `path =` overrides;
  local AMAPSim itself remains the source under test;
- [ ] run the complete core suite on Julia 1.10 and current stable Julia;
- [ ] build the docs graph on Julia 1.11 or newer with the recorded immutable
  dependency versions;
- [ ] confirm that Bonito, WGLMakie, CairoMakie, BenchmarkTools, ArgParse, and
  reference-harness dependencies remain outside the core dependency graph.

## Versioning and serialized contracts

During prototyping we update calls, examples and tests together and remove
superseded Julia interfaces. We retain the historical C++ input formats
and the numerical evidence used to check the port. The table below applies
to releases after the first published version.

| Contract | Compatible change | Breaking or schema-changing action |
| --- | --- | --- |
| Public functions and types | New optional method or documented additive field | Remove, rename, change defaults, or reinterpret arguments or results; require a minor release |
| Version-2 parameter parser | Accept an additional valid representation without changing existing values | Reinterpret an existing positional field or source mode; require a minor release and explicit compatibility note |
| Event, snapshot, summary, and geometry tables | Add an explicitly documented optional downstream view | Remove, rename, reorder where order is contractual, or change a field's meaning; require a minor release |
| Run manifests and materialized mesh summaries | Preserve schema and field meanings | Increment `schema_version`, document migration, and require a minor release for incompatible readers |
| MTG and embedded OPF output | Preserve required topology, units, and reconstruction attributes | Document a format migration and retain a reader path or declare the incompatibility in a minor release |
| Fixture manifests and expected normalization | Add a separately hashed fixture using the existing contract | Increment fixture or normalization schema, review every affected expectation, and update all hashes |
| CLI arguments, filenames, and exit codes | Add an optional flag with unchanged defaults | Rename or remove syntax, change default output, or change an exit code; require a minor release |

- [x] review the exported symbol list and keep the common high-level API small:
  `test/test-quality.jl` checks the workflow names separately from the
  expert bindings in `AMAPSim.Modeling`.
- [x] compare generated API documentation with the intended public surface:
  the reference page lists the complete user tier, explains the implementer
  tier, and passes the Bonito cross-reference and static-export gates;
- [x] record every deliberate deprecation or breaking change in the changelog:
  the unreleased section records the current plotting, file and table APIs.
- [x] verify that readers reject unsupported future schema versions rather than
  silently interpreting them as the current schema: the Julia parameter,
  benchmark-report, and benchmark-budget readers and the offline capture-manifest,
  mesh, structure, ensemble-criterion, ensemble-index, and promotion-proposal
  boundaries all have explicit future-version regressions.

## Package fixture ledger

The current package-fixture registry has SHA-256
`4df980bb9abf55490a268e59a38faa60053d4d346e150449677b9cfc5fa80776`.
It pins these authored, synthetic, non-calibrated bundles:

| Case | Manifest SHA-256 | Parameter SHA-256 | Expected SHA-256 |
| --- | --- | --- | --- |
| `synthetic_unbranched_stage1` | `85bf5bd0ed7de27baa5bf102f6a96cace9651e843db926b0f66256500557a6af` | `ef6e4929a301372c0f855c9f4344334d6b7c5c6e0cac522aee285dd2c783e8e3` | `0b77c7dfbeab78114b07384e296c16f6a75b644f6fc8be39de5b5c3a0459ffc8` |
| `synthetic_immediate_stage1` | `6743a22026330dbe7090eb5543e82f831f30a05328c35a0f83d145bb7e99bc7d` | `64f93ae38e7d7785dc90b8981ab62eef59c5726233aafee4a6ada697a263445c` | `4bc48d1f4fd6e7472d89a14c063a194c76cc9b6a401382b22bd7ccaa1b3b26ac` |
| `synthetic_delayed_stage1` | `a8248f141f45076a9f00c90a8e9721285f0c09d6690a110dee6f4e293cd529eb` | `f0a06815f2508115f3300384e88a915ccef41f30ae850bf74b2a4caf912f0388` | `f70b0e8cef81e3793e48127d8ef7f4f9af2a8b8d974e511405c134c43fff62d6` |
| `synthetic_cycle_delayed_stage1` | `7dfd43abcb9d6939d70c2056738ebd31e6ae7c382f6d8baf5531a2cc653b204c` | `e615d493946966804e2cf7e4eff2fa9429eefc3630aef6127f7ea6832b7afb33` | `966a94054cbf8547c80815dcce05812465e93a80d8f5da271e7979c5755d5485` |
| `synthetic_traumatic_stage1` | `b660fbd35b6754c2e336de9840e40001c7959585d68414848a2feec17d309871` | `6376ef29bf83fcb1c3cdc0fbdac8fdd9342188ccccb7dc5f87c789ef4e84e525` | `bbbbf73911c9d1c4336da3add0069e2c155e0211fe8a8ef3350bdf6052e90ba8` |
| `synthetic_dormancy_stage3` | `176290a8c4d4fcd1092de33b71725c27b92d849cc419f1f9fac84d062fe0573f` | `0cad8d2fff66d2414b5a8aa1881b4943ca36ceaa90dd4d9574892423455dbe8a` | `3dd754351586e2c212f95f6583653b415f898be12f0a2d5b59fd61ed8c703347` |
| `synthetic_immediate_semimarkov_stage1` | `66df35138114f5683bb24765b15281840219d19f1f08860d5f47b6d4e461baf1` | `43e463d83be4709e23db8f42181bec1b83041602309416e088f93d7eb1368505` | `4bc48d1f4fd6e7472d89a14c063a194c76cc9b6a401382b22bd7ccaa1b3b26ac` |
| `synthetic_progressive_pruning_stage5` | `78f978e12a450facfacdf3f067e48389e64f4aac135a6f229d20147968b74e8f` | `12c8b2bdd9702f40850e3da698362a0d1970c013e0fe5a0769bcb54b2694b928` | `835406c59b57fbbbacd43f7d3c9a1b1211d48c4debbb44f270122abf17964136` |
| `synthetic_failed_test_stage1` | `815ec78052f6792422493bf3f33e44a48875e3c36468929b153db165142ec72d` | `f2876124451e0fa29625e0fa23ddea5f293e0232b8823bf7e918932162f457b9` | `0e45b1d889b618e6425abb68fef02128d760012c1b906c86f86c67cd622b7aa7` |
| `synthetic_death_total_pruning_stage1` | `6bfe857b6a2fd0eec11794d03f8bcc9da967e99908dce27825b71ede80625cf5` | `2011c686c362ede0a5c06e0744adfdab59407b19fceb1dbc0728073336e68c3e` | `6bb69770448641846949eb05713ff70a33963ab1de782875f4cb89af04d4086e` |
| `synthetic_independent_two_plant_stage1` | `b3302bf847a7d641ce5dfaa7c21a5a5928caaf31a572fad25b8f4f021c928c2a` | `ef6e4929a301372c0f855c9f4344334d6b7c5c6e0cac522aee285dd2c783e8e3` | `b846d2d3d34590b40144bcab4c7ecfa606e746895de0a401420cbd8abf517b15` |
| `synthetic_coupled_two_plant_stage1` | `11598466d5da25b70d7274d0a06176f09dbf4c921f09c96e45919da11f04834e` | `ef6e4929a301372c0f855c9f4344334d6b7c5c6e0cac522aee285dd2c783e8e3` | `eeae359792559ace417f33291f67e5f40a0dc4fae7be625db6d630e71d0e7b3e` |

The reusable Julia-version jobs run the stdlib-only fixture-integrity command
before and after `Pkg.test()`. It validates all 38 files, rejects unregistered
reference content and inconsistent synthetic provenance, and uploads the
complete pre-test SHA-256 snapshot together with Julia system information and
the resolved manifest status. This makes the candidate checks below repeatable,
but does not check them for a still-dirty development worktree.

For the release candidate:

- [ ] recompute the index, manifest, parameter, and expected-output hashes;
- [ ] run the complete fixture suite without Docker, `gaspp`, AMAPStudio,
  private paths, or network access;
- [ ] prove that package tests do not rewrite any fixture;
- [ ] review fixture redistribution fields and retain the
  `algorithmic_only_not_calibrated` limitation;
- [ ] keep any authentic private bundle out of a public release unless its
  redistribution and storage decision is explicit.

Never regenerate an expected output merely to clear a test failure. A changed
expectation is a separate provenance decision.

## Scientific acceptance ledger

| Evidence layer | Current state | Release gate |
| --- | --- | --- |
| Synthetic exact traces | Twelve hashed traces and complete topologies pass, including dormancy, immediate semi-Markov branching, progressive pruning, independent plants, and deterministic event-level cross-plant coupling | Verified only as algorithmic behavior; do not claim biological calibration or legacy parity |
| Controlled growth | Stage 2 matches the recorded events, draws, selected decisions and shared final state for Rauh and Merisier | Repeat both profiles on the frozen candidate. Report unobserved mechanisms separately. |
| Geometry | Lengths and diameters pass for 300 internodes. Some coordinates and directions differ. | Preserve tolerances and report residuals. Limit the claim to the dimensions checked. |
| Mature crowns | The public engine and the unsimplified C++ exports differ at seed 1, including the first branch order of Merisier | Retain both simplification settings and report differences by order. Technical repeats count as one realization. |
| Rubi calibration | The S3 measurements helped tune the example. Empty leaf positions affect the interpretation of counts. | Check all 20 seeds, leaf count and area together. Report discrepancies with the retained record. |
| Population predictions | The proposed Merisier and Rauh ensemble study was set aside. No holdout was evaluated. | Before claiming agreement between distributions, predeclare calibration and holdout seeds, metrics, tolerances and exclusions. Freeze inputs and reports and pass every criterion independently in both partitions. |
| Authentic event mechanisms | Raw legacy MTG and OPF do not expose ramification mechanism | Use an instrumented capture or state that exact authentic branch-type event parity is unavailable |
| Lateral coordinates | Rauh path pairing is complete; case-level coordinate acceptance is not approved | Select and justify case tolerances before declaring parity |
| Materialized meshes | Native round-trip diagnostics are exact; authentic mesh counts and bounds remain diagnostic | Approve spatial-envelope and, separately, discretization criteria |

- [ ] reproduce the C++ reference of 48 organs at stage 5 in the
  [fractional age test](@ref fpa-age-limit). Check the original Merisier
  at stage 20 with the LP64 test adapter. Record the public Xoshiro
  results separately.
- [ ] compare final geometry with and without intermediate reconstructions.
  On the same trees and weather, compare absorbed light for each leaf as
  well as the total. Record the reconstruction schedule and any differences.
- [ ] write the exact compatibility claim that the release will make;
- [ ] map every word of that claim to one accepted report or test;
- [ ] identify each FPA, sampler, seed or recorded draw sequence, stage and
  simplification setting in the report;
- [ ] approve the exclusions and archive the reviewed reports. Keep private
  captures outside the package unless redistribution is explicitly approved.
  Before promoting either compact fixture, review the exact proposed
  payload (3,172,640 bytes for Rauh and 3,583,548 bytes for Merisier).
- [x] preserve both raw legacy captures separately from their versioned,
  hash-pinned canonical MTGs and derived reports;
- [ ] record the raw, canonical, parameter, executable, image, and converter
  hashes for every promoted authentic case.

## Test and workflow matrix

The revised Task 13 native-organ Phase A snapshot passed 6,426/6,426
assertions across 214/214 unique testitems in 35 files on Julia 1.12.1, with
zero failures, errors, or broken tests. Its hash-pinned inventory is
`6166d0db6eb12151ce847b66209293efef1f49fa9733bac9f542077febee5de3`.
The same guarded source snapshot also passed the maintained ecophysiology H1
test (527/527), a refreshed H2 oracle with 182 native Leaves, and the
workflow-equivalent six-case benchmark smoke. These are local
development-graph results, not clean-checkout or registered-installation
release evidence. Recording them changes documentation, so package quality,
the documentation build, and the independent static-export checker are rerun
as a separate post-edit Phase B before handoff. Julia 1.10 and remote workflow
coverage remain pending for the exact candidate commit.

Every candidate Julia validation workflow must write the same versioned
environment report with system information and complete manifest-mode package
status. The core, extension, CLI, documentation, and benchmark-smoke jobs must
archive those reports; the stdlib-only Python job must archive equivalent
interpreter and platform metadata. The documentation integrity gate must then
verify all six evidence-producing workflows so the release record cannot
silently regress to transient logs.

| Gate | Candidate command or workflow | Required evidence |
| --- | --- | --- |
| Core, minimum Julia | `Test.yml`, Julia 1.10 | Green workflow URL and manifest |
| Core, current Julia | `Test.yml`, Julia current stable | Green workflow URL, manifest, and coverage artifact |
| Package quality | Included in `Pkg.test()` | Aqua and metadata assertions in the core log |
| Makie extension | `ReusableExtensionTest.yml` | Green headless CairoMakie log and archived extension manifest |
| CLI | `ReusableCLITest.yml` | Green application test log, stable exit-code checks, and archived application manifest |
| Legacy support tools | `ReusableReferenceHarnessTest.yml` | Green Python 3.11 canonicalization, comparison, promotion-audit, and summary unit log plus archived interpreter metadata; no Docker or AMAPStudio execution |
| Documentation | `Docs.yml`, Julia 1.11 | Doctest, Bonito build, static-export log, archived documentation manifest, and deployed URL |
| Benchmark smoke | `ReusableBenchmarkTest.yml` | Green deterministic queue/topology run, validated schema-1 report, and archived benchmark environment; no acceptance threshold |
| Candidate performance | Kaimon-controlled `benchmark/` runs and strict report comparator | Two comparable runs per selected case, reviewed budget, report hashes, and passing comparison artifact |
| Registered installation | Fresh depot, no path development | Successful instantiate, load, smoke generation, MTG round trip, and OPF round trip |

- [ ] run all jobs for the exact candidate commit;
- [ ] require green remote results rather than projecting local success;
- [ ] verify the public documentation URL after deployment, including the home
  page, local assets, API links, interactive serialized state, and numerical
  fallback;
- [ ] archive logs or durable workflow URLs in the release pull request.

## Benchmark record

No approved release threshold or committed candidate baseline exists yet.
Before setting one:

1. run the same Rauh and Merisier inputs twice with identical workload
   metadata;
2. retain the generated TOML reports without private absolute paths;
3. verify identical node, axis, internode, row, and processed-event counts;
4. record Julia, CPU, operating system, threads, package revisions, parameter
   hashes, sample count, and sampling duration;
5. compare median time, allocated bytes, and allocation count;
6. approve budgets only after repeatability is demonstrated.

Performance acceptance must never change event ordering, random draws,
topology, or retained outputs. Store each accepted report hash in the release
pull request and link it from the candidate evidence table.

## Metadata, licenses, and publication

The schema-2 documentation-asset ledger governs the exact union of
`docs/src/assets` and `docs/src/coffee-assets`: 97 files, with no unregistered
file permitted in either root. Every row records its SHA-256, media type,
redistribution basis, provenance kind, and publication status. The static gate
also rejects absolute or escaping paths and follows resolved paths to prevent a
symlink from bypassing either root.

The gallery serves one 3D plant at a time. Historical organ drawings are credited below.

| Asset | SHA-256 | Origin and redistribution |
| --- | --- | --- |
| `docs/src/assets/rubi/plots.css` | `2e018ab892256555c7697f16a62c14ab6cde020fe451821a7cbe4c9cd0032f98` | Responsive layout for the Rubi calibration plots. MIT. |
| `docs/src/assets/rubi/explore.mjs` | `b7fcbb3e7dde850772f38cf7afcefceb98b11d2bdc25df6883e01a89747ea922` | Interactive comparison of blade area, leaf history, diameter laws, stem profiles and wood mass. MIT. |
| `docs/src/assets/rubi/s3.mjs` | `7a6b3be55aa62507dbe00d0d00cdcfe94164152dd3f663a7b3c365beb9fb7537` | Group summaries and fitted predictions from examples/coffee/calibration/replay.jl for irrigated Rubi S3 and the 20 simulated trees. Individual field records are excluded. MIT. |
| `docs/src/assets/coffee-light/data.js` | `a52c1dbbdbd225e2518ee59c326c37f5b4c86746826f4452b0d00eb70053bf96` | Twelve Rubi shoot growth scenarios from docs/coffee_light.jl using AMAPSim and ArchimedLight. MIT. |
| `docs/src/assets/coffee-light/viewer.js` | `0906c3e0ab00b680e553fb95c6eedf797fc9c9456af1d972328410a7220e0d7a` | Interactive replay and projected coffee shoot geometry for the Rubi light experiment. MIT. |
| `docs/src/assets/coffee-light/viewer.css` | `b8f9b3288cfbcfc7420809169d28c3a8e7df15f7e1c56c52542ac0d1c8056364` | Responsive layout for the Rubi light experiment. MIT. |
| `docs/src/assets/historical/growth.wasm` | `02d7a797e78de4d49ec4caa16c2ea397603ea21863591e8470eea24ceae3306d` | Compiled from docs/wasm/historical.jl and dev/native using WasmTarget 0.5.3. LP64 routines derive from Agner Fog and AMAPSim by Jean-François Barczi and contributors. GPL-3.0-or-later. |
| `docs/src/assets/historical/merisier.json` | `bc9c41d2534f7e85e59c69860e42ba87a9ded31973a92e9127c5cea1d2ea2e0c` | Age and branching laws extracted from merisier.fpa by docs/wasm/historical_profile.jl. MIT. |
| `docs/src/assets/historical/rauh.json` | `3d2c81be07694af92b3988bfecd2ba43a5eb82122be6adf0d8d1d1f42fbcf726` | Age and branching laws extracted from mod_Rauh.fpa by docs/wasm/historical_profile.jl. MIT. |
| `docs/src/assets/historical/model.mjs` | `e01bb9a7fde80590e4da0bc94f4037f6ce659ba73f84be385cdbc7461f784bc9` | Browser interface and organ placement for the two historical profiles. MIT. |
| `docs/src/assets/historical/feumeri2.json` | `24d7aa049e567c031c0d5fa7de6e8b5ce7740c314b32612ed83176a96cc21a5a` | AMAPSim symbol library, AMAP (CIRAD), through PlantGeom. Converted LineTree axes, winding and coordinates by docs/wasm/historical_meshes.jl. CC BY 4.0 (https://creativecommons.org/licenses/by/4.0/). |
| `docs/src/assets/historical/feulit2.json` | `494abb28641bc32e0610fc87094535b6f13160ed392b02ed65144277761ea372` | AMAPSim symbol library, AMAP (CIRAD), through PlantGeom. Converted LineTree axes, winding and coordinates by docs/wasm/historical_meshes.jl. CC BY 4.0 (https://creativecommons.org/licenses/by/4.0/). |
| `docs/src/assets/historical/fleu101.json` | `9dc88cd62bda22791f4a7038abd7794fe2a4c4afc8e4d943b199bdac50f52dcf` | AMAPSim symbol library, AMAP (CIRAD), through PlantGeom. Converted LineTree axes, winding and coordinates by docs/wasm/historical_meshes.jl. CC BY 4.0 (https://creativecommons.org/licenses/by/4.0/). |
| `docs/src/assets/calibration.csv` | `56d76d107b095974d70882d3785a4fd88d62064b86074295c16dab0b83eacc57` | Invented plant-level measurements for the guided calibration exercise. MIT. |
| `docs/src/assets/tree-fitted.fpa` | `f658d459c7c4090f25518626575a2ea3e241c7c2475730f5ab8e739d61409607` | Third-order workshop model edited in calibrate.md to use a 1.4 cm internode and a 48 degree insertion. MIT. |
| `docs/src/assets/branching/apex.mjs` | `379e26d34316563dab073b29c06760719f58ed59f06e547ac3bb42ff924c6986` | Original illustrations of a continuing apex and successive lateral relays. MIT. |
| `docs/src/assets/branching/reading.css` | `43bd95ec7e8d7cd3879d498703867839d734063e4c423f0f0a097940f5f4bfef` | Responsive layout for the botanical observations. MIT. |
| `docs/src/assets/branching/lesson.mjs` | `068f8c53087818b83a36a240a50235461242a444d99f336f7ea35231515bbd2c` | Shoot history controls, local field counts and Wasm comparison. MIT. |
| `docs/src/assets/branching/reading.mjs` | `e4dac129f7b7b7be876b180541732d14102c348b477488628b9718c5c73e4042` | Projection of woody axes and comparison of plant counts. MIT. |
| `docs/src/assets/branching/trace-sheet.csv` | `db48f7e9349ae26c259f8777d62128fb48fb6c89c252479447070392a8af067c` | Fictional practice records for reading botanical marks. MIT. |
| `docs/src/assets/branching/coffee-skeletons.mjs` | `d58ca398f55cb6b2db20cf2d4e4ca91672659ffda524a773ee0c6bee29b86b1e` | Woody axis attachments and event times exported by docs/coffee_skeletons.jl from the Julia coffee example for seeds 2026 to 2045. MIT. |
| `docs/src/assets/branching/calibration.mjs` | `f297b62a2388cf44e27dd57ac611242eb0d50d9f4b49976286373d5850e9c9e6` | Field sheet, live measurement and controls for the guided calibration exercise. MIT. |
| `docs/src/assets/branching/calibration.css` | `4535bf840a19df675bde32d507a66ef3bd87b099eda02c57fd80a4bb275baa2f` | Layout and colors for the guided calibration exercise. MIT. |
| `docs/src/assets/branching/organs.json` | `62fa459ff16081438bc679f2251d0fc957658019959217035ae38eac2342c9a5` | Unit meshes from PlantGeom 0.21.0 built by docs/wasm/meshes.jl. PlantGeom attribution and license are embedded in the file. MIT. |
| `docs/src/assets/branching/geometry.mjs` | `ae48844fd6a867159b3d4a17ea4654eece25cd72bec74dafc8ccd9f55b729d42` | Local placement of PlantGeom organ templates on the simulated field tree. MIT. |
| `docs/src/assets/motion/surface.js` | `eb95d2674bb5d3bb949c0857dd602462c96c785dd7034fca2fd4a6a62b069e62` | Shared WebGL renderer for the AMAPSim gallery and branching lab. MIT. |
| `docs/src/assets/motion/timeline.js` | `ad149c9a99fb3e0a88c4c9d1f349dc64b0f8fc20549de24932c7e1a2e2860b88` | Shared stage limits and playback controls for the AMAPSim gallery and branching lab. MIT. |
| `docs/src/assets/branching/lab.css` | `8821a4a4b11c107ed16aecc9975171f4287b2eddd3920ccba2d86153441fa9f3` | Original styling for the interactive branching lab. MIT. |
| `docs/src/assets/branching/lab.js` | `bafb02b7e2e8165a82ec31e99ebcbda480b03ced408e599e27c9ab8f29ed647d` | Original controls and 3D projection of simulated internodes. MIT. |
| `docs/src/assets/branching/model.mjs` | `37c4c53052c3a3cb29f92f10156aa10c667c47c40ec3c171de78ec737fc1f9f4` | Original JavaScript interface to the Julia field tree kernel. MIT. |
| `docs/src/assets/branching/tree.wasm` | `6e2b1c320395900398c3d56474d80f225b3abe46f6b555deb1ee931eb182e2d5` | Compiled from docs/wasm/field_tree.jl and AMAPSim.jl using WasmTarget 0.5.3. See docs/wasm/README.md. MIT. |
| `docs/src/assets/motion/CheryTree.js` | `722d01dfe0e0150a01446035ff5dada86797a47acb8ba75b65687ed458647b2e` | Stages 1–6 exported by docs/plant_motion.jl. AMAPSim scales and places PlantGeom drawings from the AMAPSim symbol library, AMAP (CIRAD). CC BY 4.0 (https://creativecommons.org/licenses/by/4.0/). |
| `docs/src/assets/motion/Coco.js` | `8c05f6c0a15c11407bb5cf4e748409f64e6cf11835d8a3857c717846d5b8a09d` | Stages 1–4 exported by docs/plant_motion.jl. AMAPSim scales and places PlantGeom drawings from the AMAPSim symbol library, AMAP (CIRAD). CC BY 4.0 (https://creativecommons.org/licenses/by/4.0/). |
| `docs/src/assets/motion/coffee.js` | `245d1c2efef04d8525cf1aca0cd8c28306a44759a196593ec89a8d45d0d03160` | Stages 1–6 exported by docs/plant_motion.jl. Sampled coffee blades from the teaching model. Included under the repository MIT license. |
| `docs/src/assets/motion/eucapf2.js` | `582004e53d85fb6380582cce4cebb65086c8b7f66cc3bf276ba4b40f161ab94d` | Stages 1–40 exported by docs/plant_motion.jl. Generic PlantGeom broadleaves. Included under the repository MIT license. |
| `docs/src/assets/motion/fagus.js` | `0b6cceec03d5c8f52ebc3d0f80ec38d5b35a337c3e8b025237c002b2cefcd6fb` | Stages 1–10 exported by docs/plant_motion.jl. AMAPSim scales and places PlantGeom drawings from the AMAPSim symbol library, AMAP (CIRAD). CC BY 4.0 (https://creativecommons.org/licenses/by/4.0/). |
| `docs/src/assets/motion/merisier.js` | `e2f0b6b866ea127a853ecb2ff73dde1f90d6765d89f83355c68c158bf37250b9` | Offline stage 6 exported by docs/plant_motion.jl. AMAPSim scales and places PlantGeom drawings from the AMAPSim symbol library, AMAP (CIRAD). CC BY 4.0 (https://creativecommons.org/licenses/by/4.0/). |
| `docs/src/assets/motion/pinmar.js` | `7fd946ffcc3fdb51ef952979d7904d91106121da6dc7cf638467c5dc2d667504` | Stages 1–4 exported by docs/plant_motion.jl. AMAPSim scales and places PlantGeom drawings from the AMAPSim symbol library, AMAP (CIRAD). CC BY 4.0 (https://creativecommons.org/licenses/by/4.0/). |
| `docs/src/assets/motion/pinoir.js` | `51280f275d1f1bb4b92137e57e8bd7f61e8e1609d6fdff1918085ae23993042a` | Stages 1–8 exported by docs/plant_motion.jl. AMAPSim scales and places PlantGeom drawings from the AMAPSim symbol library, AMAP (CIRAD). CC BY 4.0 (https://creativecommons.org/licenses/by/4.0/). |
| `docs/src/assets/motion/rauh.js` | `760c03d024f7f718cc68d620069c7afefc60709a242a9f0cb05f2563bb231f7f` | Offline stage 4 exported by docs/plant_motion.jl. AMAPSim scales and places PlantGeom drawings from the AMAPSim symbol library, AMAP (CIRAD). CC BY 4.0 (https://creativecommons.org/licenses/by/4.0/). |
| `docs/src/assets/motion/viewer.css` | `f041e78cdca22b7afab61aa724d9369270c26d50012a5a5aa1dfca1ec97d1371` | Original controls and WebGL rendering for the AMAPSim gallery. Included under the repository MIT license. |
| `docs/src/assets/motion/viewer.js` | `bc26eb99f9be43570eab8f6815cbafd14f4c58795b2038433bb1e24b142b7837` | Original controls and WebGL rendering for the AMAPSim gallery. Included under the repository MIT license. |
| `docs/src/assets/CheryTree-final.webp` | `6e1b4ae2f897dec182cd770b8a8e008c4715cfeee97b8407a5e8686bea99b4d7` | Rendered with docs/archived_growth.jl, docs/growth.jl and docs/encode_growth.py. AMAPSim positions, scales and shades the organ drawings from the AMAPSim symbol library, AMAP (CIRAD), via PlantGeom ([CC BY 4.0](https://creativecommons.org/licenses/by/4.0/)). |
| `docs/src/assets/CheryTree.webp` | `f979dfa8a8f7cdc04c312b09e557a12cd75926171989d1e5a1c955b7113627c7` | Rendered with docs/archived_growth.jl, docs/growth.jl and docs/encode_growth.py. AMAPSim positions, scales and shades the organ drawings from the AMAPSim symbol library, AMAP (CIRAD), via PlantGeom ([CC BY 4.0](https://creativecommons.org/licenses/by/4.0/)). |
| `docs/src/assets/Coco-final.webp` | `9858ce1610de2757a31fc2f2d74651b80341619408ff9929f766fcfccc185a41` | Rendered with docs/archived_growth.jl, docs/growth.jl and docs/encode_growth.py. AMAPSim positions, scales and shades the organ drawings from the AMAPSim symbol library, AMAP (CIRAD), via PlantGeom ([CC BY 4.0](https://creativecommons.org/licenses/by/4.0/)). |
| `docs/src/assets/Coco.webp` | `8d4c2d96f189d602770e92bd2a1a50f0de2b6b8790d90f03d471f0b42f353841` | Rendered with docs/archived_growth.jl, docs/growth.jl and docs/encode_growth.py. AMAPSim positions, scales and shades the organ drawings from the AMAPSim symbol library, AMAP (CIRAD), via PlantGeom ([CC BY 4.0](https://creativecommons.org/licenses/by/4.0/)). |
| `docs/src/assets/coffee-final.webp` | `b3e70b1a7041110158729c4a9f2c20e9cb9d82e606583c9e104554972a2905b6` | Original rendered growth sequence or final view generated by docs/growth.jl, docs/archived_growth.jl and docs/encode_growth.py. |
| `docs/src/assets/coffee.webp` | `b008e7b2c92bdee8123af523377af7fa8d91f7d0850d59a5553bca33139ae07b` | Original rendered growth sequence or final view generated by docs/growth.jl, docs/archived_growth.jl and docs/encode_growth.py. |
| `docs/src/assets/eucapf2-final.webp` | `2c7a49d6365e31f8c9dc4bec953059fd156308d9ef5571d0b8a0a149d501c006` | Original rendered growth sequence or final view generated by docs/growth.jl, docs/archived_growth.jl and docs/encode_growth.py. |
| `docs/src/assets/eucapf2.webp` | `5f711d4333ddc2e0975f917d568ac7a1fd824c6542ccbcd179d0fc3aed11ff7d` | Original rendered growth sequence or final view generated by docs/growth.jl, docs/archived_growth.jl and docs/encode_growth.py. |
| `docs/src/assets/fagus-final.webp` | `b96f21c24f6174db7c14f4dd26eb557ae8312da54d6458043d71a9fcea208a36` | Rendered with docs/archived_growth.jl, docs/growth.jl and docs/encode_growth.py. AMAPSim positions, scales and shades the organ drawings from the AMAPSim symbol library, AMAP (CIRAD), via PlantGeom ([CC BY 4.0](https://creativecommons.org/licenses/by/4.0/)). |
| `docs/src/assets/fagus.webp` | `66dafac73a817b253eda22a5821147aba822a804060ef6721137a54647081c36` | Rendered with docs/archived_growth.jl, docs/growth.jl and docs/encode_growth.py. AMAPSim positions, scales and shades the organ drawings from the AMAPSim symbol library, AMAP (CIRAD), via PlantGeom ([CC BY 4.0](https://creativecommons.org/licenses/by/4.0/)). |
| `docs/src/assets/field.csv` | `68b97a450269c4cb913b3f621cbaf8bc26aca0576e25ada300047d4655d883fc` | Illustrative field observations invented for the calibration exercise. |
| `docs/src/assets/guide.css` | `e893fc2d6a301e047423817d6ee07638532a447149b0c9dfc15d00f1e6c799aa` | Original styles for the botanical guide. |
| `docs/src/assets/guide.js` | `89d96e89fc4b6430ba37ee217eb735e1ec3c80a87a9047daabb8a605d703197d` | Original controls for growth plates, parameter lookup and the PlantGeom gallery frame. |
| `docs/src/assets/merisier-final.webp` | `b822bac1b34b0bcabd2ce9d5151f3d2d5d78c4197914094df6110b5677a18103` | Rendered with docs/growth.jl and docs/encode_growth.py. AMAPSim positions, scales and shades the organ drawings from the AMAPSim symbol library, AMAP (CIRAD), via PlantGeom ([CC BY 4.0](https://creativecommons.org/licenses/by/4.0/)). |
| `docs/src/assets/merisier.webp` | `18d011519cda226558d99135d9fdd0ace49e818f1a152ff1810d198161621366` | Rendered with docs/growth.jl and docs/encode_growth.py. AMAPSim positions, scales and shades the organ drawings from the AMAPSim symbol library, AMAP (CIRAD), via PlantGeom ([CC BY 4.0](https://creativecommons.org/licenses/by/4.0/)). |
| `docs/src/assets/pinmar-final.webp` | `dd0e3a4be5d854bcc150133a8bdbf58f2060f43c1bb19eb381edad979ace0980` | Rendered with docs/archived_growth.jl, docs/growth.jl and docs/encode_growth.py. AMAPSim positions, scales and shades the organ drawings from the AMAPSim symbol library, AMAP (CIRAD), via PlantGeom ([CC BY 4.0](https://creativecommons.org/licenses/by/4.0/)). |
| `docs/src/assets/pinmar.webp` | `9a07e22669a79166e352a28b65c1c414049c69241a97481b1c25952d5ce46edd` | Rendered with docs/archived_growth.jl, docs/growth.jl and docs/encode_growth.py. AMAPSim positions, scales and shades the organ drawings from the AMAPSim symbol library, AMAP (CIRAD), via PlantGeom ([CC BY 4.0](https://creativecommons.org/licenses/by/4.0/)). |
| `docs/src/assets/pinoir-final.webp` | `c05f631301db9acc3254a0cab83c8e2f4964af35b418ebf7e3f6264de97bb73e` | Rendered with docs/archived_growth.jl, docs/growth.jl and docs/encode_growth.py. AMAPSim positions, scales and shades the organ drawings from the AMAPSim symbol library, AMAP (CIRAD), via PlantGeom ([CC BY 4.0](https://creativecommons.org/licenses/by/4.0/)). |
| `docs/src/assets/pinoir.webp` | `aa6c2d35e5aee979ce17115722796f957fb7812c2be6869ac7489cb9059f6201` | Rendered with docs/archived_growth.jl, docs/growth.jl and docs/encode_growth.py. AMAPSim positions, scales and shades the organ drawings from the AMAPSim symbol library, AMAP (CIRAD), via PlantGeom ([CC BY 4.0](https://creativecommons.org/licenses/by/4.0/)). |
| `docs/src/assets/rauh-final.webp` | `8210d8cc2ac68531a45f59f9d45c1c00bbf5c822cafc341ab4a64be62c7caf09` | Rendered with docs/growth.jl and docs/encode_growth.py. AMAPSim positions, scales and shades the organ drawings from the AMAPSim symbol library, AMAP (CIRAD), via PlantGeom ([CC BY 4.0](https://creativecommons.org/licenses/by/4.0/)). |
| `docs/src/assets/rauh.webp` | `ea9714c7093cc84d5475e3effbc29d2c7e46a83b85cf87617074cae0336fd953` | Rendered with docs/growth.jl and docs/encode_growth.py. AMAPSim positions, scales and shades the organ drawings from the AMAPSim symbol library, AMAP (CIRAD), via PlantGeom ([CC BY 4.0](https://creativecommons.org/licenses/by/4.0/)). |
| `docs/src/assets/tree-axis.fpa` | `4df5222552e6edaf25fbedd834fafef7c32372658dab07d1a61b6561eb2fbb03` | Teaching model from the reference-axis workshop. See the steps in axes.md. |
| `docs/src/assets/tree-delayed.fpa` | `96f1c642248cbd813491be019e11567c43065892d05d30d3ff36679bdf4dff5f` | Teaching model from the reference-axis workshop. See the steps in axes.md. |
| `docs/src/assets/tree-immediate.fpa` | `24fc0e582683f6c72ff5571096c7a77407030a3c5dcc1ef7c2e725643d3b59e5` | Teaching model from the reference-axis workshop. See the steps in axes.md. |
| `docs/src/assets/tree-tertiary.fpa` | `b760bf68787b613eb1887c6353e55fbb9f760833f393a60e5d75a5722d47cd1d` | Teaching model from the reference-axis workshop. See the steps in axes.md. |
| `docs/src/assets/amapsim-architecture.svg` | `73d7b37c4a59402a51d0fcb7c368838f5476562ca7a61fc7fe6e6da4dae5fd05` | Original vector artwork created for AMAPSim.jl in commit `474220f`; included under the repository MIT license |
| `docs/src/assets/botanical-building-blocks.svg` | `fe95ca17d22594d4996cc14333ab4096bfd4e3504bb0a876ccc3837cd066767c` | Original vector artwork generated for the AMAPSim.jl botanical foundations; included under the repository MIT license |
| `docs/src/assets/growth-and-branching.svg` | `0045cf04f9b28c8492bdd6dfc27488e44156a22e061c733c90d09f376a1560a2` | Original vector artwork generated for the AMAPSim.jl botanical foundations; included under the repository MIT license |
| `docs/src/assets/architecture-ontogeny.svg` | `7cfa71896a5c3b3165316ddc04ecb7ddcebab9f9a0006b4c75367e1137425412` | Original vector artwork generated for the AMAPSim.jl botanical foundations; included under the repository MIT license |
| `docs/src/assets/amapsim-botany-map.svg` | `3475be21081c7b83272e9646f1196a6158fd74b1a18900498744e5ec966fbf3a` | Original vector artwork generated for the AMAPSim.jl botanical foundations; included under the repository MIT license |
| `docs/src/assets/amapsim-archimedlight-year-daily.csv` | `9df0a50d093074b88894d910b1ef265f17ea253dd9005dce898c1e64950f6199` | Original 365-day synthetic coupling output generated by the reviewed example; included under the repository MIT license |
| `docs/src/assets/amapsim-archimedlight-year-poster.png` | `e7366ca108efd209182761c455443116c48eaf1240e53ad723431dd4dd2f7e63` | Original poster rendered from the validated yearly coupling run; included under the repository MIT license |
| `docs/src/assets/amapsim-archimedlight-year.mp4` | `a50d70eba2025a2427438e5d281759fb3b53c1eed030913fbe475aef38a2c99d` | Original 365-frame animation rendered from the validated yearly coupling run; included under the repository MIT license |
| `docs/src/assets/amapsim-archimedlight-year-run.toml` | `6390ff7a1e1fcc0378a7802c9d0d294129f60752a6a6a4f245b3b1a52934ef49` | Original run record containing options, bounds, versions, and output hashes; included under the repository MIT license |

### [Rubi geometry after removing the historical tilt](@id coffee-frame-refresh)

The current projections show a tree grown without the small artificial
tilt on vertical axes. Removing that tilt moved some organs without
changing the number of leaves. The [previous record](https://github.com/VEZY/AMAPSim.jl/blob/d21dc278231427f296841265ec49221c15def58c/docs/src/coffee-assets/coffee-example-record.toml)
preserves the original measurements and file hashes.

We reran the Rubi example for seed 2026 at horizon 3 on
`00e2b65` and `dd78341` with Julia 1.13.3 on macOS arm64, PlantSimEngine
0.16.2, PlantGeom 0.21.5 and MultiScaleTreeGraph 0.17.1. Both runs produced
613 active leaves with an estimated area of 1.5858864465371052 m². The mesh
height changed from 96.46132840239626 to 96.4610124829827 cm. The test
keeps the same numerical tolerance.

The complete examples on these two commits passed their internal checks.
The CSVs for the 20 seeds, parameters, topology and horizon-8 continuation
were byte-identical. Of the 924 final organs, the largest change in a base
or tip coordinate was 0.0924 mm. The strict comparison reports differences
in final geometry, in the horizon-5 comparison with PlantGeom and in the
11 AMAPSim SVGs. Both PlantGeom reference SVGs were unchanged.

We repeated the full example at `ba8de75` on the same Mac configuration.
All seven CSVs, all 13 SVGs and the scientific record fields matched
`dd78341`.

On 1 January 2027, two independent Linux runs on [main](https://github.com/VEZY/AMAPSim.jl/actions/runs/53146884127)
and [the qualification branch](https://github.com/VEZY/AMAPSim.jl/actions/runs/53145710571)
generated the same 24 files byte for byte for seeds 2026–2045.
Both passed the example checks and failed the strict comparison against
the previous record. The same 18 values differed in two sections
(`final_geometry` and `plantgeom_comparison`), along with the same
11 projections. These changes were already present on `main` before the
fixes to FPA age limits and geometry sampling.

The table below records the Linux output with Julia 1.13.1, PlantSimEngine
0.16.0, PlantGeom 0.21.1 and MultiScaleTreeGraph 0.16.0. All 13 scientific
sections and all 13 SVGs matched the macOS run of the qualification branch.
Raw CSV, MTG and OPF files can differ across platforms. We reviewed the
11 updated projections and three replacement PNG previews. The two
PlantGeom reference projections and previews are unchanged.

### Coffee environment update for PlantSimEngine 0.16

A local run with Julia 1.13.1, registered PlantSimEngine 0.16.0 and PlantGeom
0.21.1 reproduced the 20-seed scenario (2026–2045). The strict comparison
with the prior record passed. All 13 SVGs, seven CSVs, the MTG and the OPF
retained their recorded SHA-256 hashes. The environment and run manifest
changed. The [local generation record](https://github.com/VEZY/AMAPSim.jl/blob/3e7d7543d484adaa75621aa2e8868189f0089628/docs/src/coffee-assets/coffee-example-record.toml)
preserves this result.

The previous record came from the Linux CI environment.
Two independent runs on [AMD](https://github.com/VEZY/AMAPSim.jl/actions/runs/52067799358)
and [Intel](https://github.com/VEZY/AMAPSim.jl/actions/runs/52068719225) used
the Haswell target for Julia and OpenBLAS. Both produced the same 24 files
byte for byte. Both failed the strict comparison against the local record on
one field at horizon 5. The median primary insertion angle was
51.443739675807585° on the Mac and 51.44373967580759° on Linux. These
are adjacent Float64 values. The comparator and all 13 SVGs are unchanged.

The local and CI runs agreed on topology, organ counts and individual organ
records. Seven CSV cells differed across platforms, covering four metamer
curve RMSEs, one surface area, the median angle and its relative difference
from the measured tree. Differences in the MTG and OPF were confined to
geometry. Repeat the strict check on a clean release candidate with the CI
target.

### Earlier coffee environment update for PlantGeom 0.21

The [18 December 2026 run](https://github.com/VEZY/AMAPSim.jl/actions/runs/50362520700)
used commit `b03645248fcace6f9e8242ed9de716e1718f2961`, Julia 1.12.1 and
registered PlantGeom 0.21.0. All 20 seeds (2026–2045) passed the scenario
checks. Each of the 13 generated SVGs matched the October file byte for
byte. That update kept the figures and previews unchanged.

The strict comparison with October failed on one recorded value at horizon 5.
The median primary insertion angle was 51.443739675807585° in October and
51.44373967580759° in this run. The two values are adjacent Float64 numbers.
All other fields tested by the comparator matched. Several raw file hashes
also changed, including the final MTG and OPF. The comparison does not establish
byte identity for those files or isolate the cause of the numerical difference.

[The original record and strict comparison report](https://github.com/VEZY/AMAPSim.jl/tree/edb99263499a51b5bf2c9891756753142a997b85/dev/evidence/coffee-plantgeom-021)
preserve the October baseline and the observed difference.

**October 2026 generation history**

On 2026-10-24, the complete coffee scenario was regenerated through
Kaimon from clean source checkpoint
`ca8fc4637f744696f0caccf57bfb211744a8635d` with Julia 1.12.1 and the unchanged
coffee Project and Manifest. All twenty seeds and horizons 1/2/3/5/8 passed
the example's scientific validators. The controlled child completed in
445.230508459 s within its 600 s limit, without timeout; scientific generation
took 364.836075541 s, including 326.100375868 s of compilation.

The unchanged strict comparator against the previously retained documentation
**fails**: those assets describe 601 horizon-3 leaves and a 96.0 cm plant, whereas
the scenario at that checkpoint had 613 leaves and a height of
96.46132840239626 cm. The 613-leaf expectations already existed before branch
cleanup; this refresh does not attribute that biological difference to merging
or deleting branches. Four scientific record sections and eleven AMAPSim SVGs
differ; the two PlantGeom reference SVGs are byte-identical. No exact identity
or RNG equivalence with the old documented scenario is claimed, no generated
number was edited, and the failed historical comparison remains explicit.

The October update retained the generated schema-3 record and thirteen SVGs. Three
replacement Quick Look PNG previews were visually reviewed before promotion;
the two unchanged PlantGeom PNGs keep their original bytes and provenance.
Raw CSV, MTG and OPF outputs remain external. A compact receipt is retained in
`dev/parity/coffee-refresh.json`; full generation, preflight and failed strict
comparison records remain under
`/private/tmp/amapsim-branch-cleanup-20261024/`.

**Earlier dependency-migration campaign (historical, before this refresh):**

The preceding 21 coffee assets reflected the coffee source and numerical tests
already accepted in commit `67d8671f90368a730154dab3e4d6dfeb597ab0ff`
(C++ branching order and geometry). The earlier documentation had retained
pre-change inputs and images; refreshing it does not change the model,
scenario, seeds, or acceptance criteria.

That preceding schema-3 record was regenerated from clean source checkpoint
`e8239784900b35910d99e74ac44e698c14b24220` in
[run 35596109686](https://github.com/VEZY/AMAPSim.jl/actions/runs/35596109686),
after correcting the Pkg API capability check for Julia 1.10. The coffee
Project and Manifest remain byte-identical. The full twenty-seed scenario
and all original numerical and source-cleanliness checks were retained.
Against the predeclared original base `08eac7b`, the unchanged strict
scientific comparator passes: all seven CSVs, thirteen SVGs, the MTG and the
OPF are byte-identical (22 outputs). The run manifest differs only in eight
filesystem paths and the recorded PlantGeom version. Existing SVGs and PNGs
retain their actual bytes and rendering provenance.

The strict comparison against the intermediate `d7b035d` generation still
fails on the reverse of the two small geometry differences described below;
that result is preserved separately from the final original-base pass.
No generated number was rounded or edited, and no tolerance was widened.
The exact runtime cause of the intermediate differences remains unresolved.
The final strict report, file hashes and run-manifest differences are retained
alongside the earlier evidence in `dev/evidence/coffee-pse015/`.

The first migration generation used clean candidate
`d7b035d6cdd6ef13df520b0200ae44c29db65d8e`, Julia 1.12.1 on Linux, and the
registered dependencies recorded below. Its provenance and the original
stale-document comparison are retained in
[run 35581762091](https://github.com/VEZY/AMAPSim.jl/actions/runs/35581762091).
Before promotion, an independent full generation from base
`08eac7b55b181d74428f3bfaca5964ba8896cf03` and its exact declared development
dependency revisions matched all 13 SVG hashes and four scientific CSVs
byte for byte: all twenty ensemble rows, topology, parameters, and continuation.
The unchanged strict comparator reported a failure for two derived geometry
summary values. A supplemental comparison using the existing geometry-test
precision (`atol = rtol = 1e-12`) accepted those values and 470 floating-point
cells in the other three CSVs. The differences are confined to transformed
coordinates, unit directions, geometric lengths, surface areas, and median
leaf elevation plus its derived comparison. IDs, counts, model values,
scenario inputs, seeds, row coverage, and every other scientific field are
exact. The largest coordinate difference is `7.11e-15 cm`; the largest surface-
area difference is `3.64e-12 cm²` (one ULP), and median leaf elevation differs
by `8.88e-15°`. Original numerical bytes and the strict failure are retained;
no values were rounded to force equality. The precise runtime origin remains
unresolved because transitive dependency versions and CI machines differed.
The only base source-tree change was a genuine resolver-generated Manifest,
committed as a clean evidence checkpoint. See the
[base parity evidence](https://github.com/VEZY/AMAPSim.jl/actions/runs/35585232984).
The full twenty-seed ensemble and horizons 1, 2, 3, 5 and 8 were retained. The
unchanged strict report, complete changed-cell report, and repeatable
supplemental comparator are retained in `dev/evidence/coffee-pse015/`.

**Earlier coffee environment update on 21 December 2026**

Regenerating the example with Julia 1.13.1 after declaring EzXML in
AMAPSim reproduced all 13 SVGs byte for byte. The 20-seed ensemble passed.
The final architecture and geometry summaries and the horizon-8 audit match
the previous record. Five floating-point values in the horizon-5 comparison
changed by at most `7.11e-15` in their respective units. The December record
preserves the output hashes and unrounded values.

**Retained coffee assets and fingerprints (1 January 2027)**

The [Rubi comparison](@ref coffee-frame-refresh) documents the two
Linux runs that produced the current figures.

The 13 generated SVGs are byte-pinned by the schema-3 record. The two
explanatory diagrams remain authored artwork. Their ledger status is
`reviewed`; documentation review alone is not a release approval.

| Asset | SHA-256 | Provenance kind |
| --- | --- | --- |
| `docs/src/coffee-assets/coffee-comparison-front.svg` | `fe43bcd4979fc1ddcef478bd9680ea9a099579e47539d6264a5500d77629e733` | Generated vector |
| `docs/src/coffee-assets/coffee-comparison-perspective.svg` | `734219438bcfa3144a90a53b6902b33836c237f86c3c8d991157512988c71311` | Generated vector |
| `docs/src/coffee-assets/coffee-comparison-side.svg` | `fafb288ec10c3c341e38935cde09a9d852213b1d74c4f049532fceb3649b1cf8` | Generated vector |
| `docs/src/coffee-assets/coffee-comparison-top.svg` | `40023cc3e5df3dffc5caa3f0e725e02a2a7d6b0dc388e4c78de5c229db3b38ff` | Generated vector |
| `docs/src/coffee-assets/coffee-final-front.svg` | `80a800eee77e3b829b03e0adba1d9f3051eccd101553743c1cf030e0d84a5b4e` | Generated vector |
| `docs/src/coffee-assets/coffee-final-perspective.svg` | `a6b42033bf7988c0a83f7b9b2e084faf572b9a429b86a68620314d3acc0213cf` | Generated vector |
| `docs/src/coffee-assets/coffee-final-side.svg` | `7ef2b3c0b38d0d45eb63e3db88dfeffb96a22f20bfe1028548fb70245fb091c4` | Generated vector |
| `docs/src/coffee-assets/coffee-final-top.svg` | `6151c9b9327e5cbcdfc5f5b89068e97dbfe6c0461a75c99b36f09fdf6166ce0f` | Generated vector |
| `docs/src/coffee-assets/coffee-horizon-1.svg` | `085afb3e9d7e2d9d58486e54ab5782fdd81f43dce4ab696c7b5788de951c1c0a` | Generated vector |
| `docs/src/coffee-assets/coffee-horizon-2.svg` | `0c1f41bcc0a384c5c6357524e532122c331f7f0d01a2c3720fe6613ccd52856d` | Generated vector |
| `docs/src/coffee-assets/coffee-horizon-3.svg` | `a6b42033bf7988c0a83f7b9b2e084faf572b9a429b86a68620314d3acc0213cf` | Generated vector; intentionally identical to the final perspective at horizon 3 |
| `docs/src/coffee-assets/coffee-plantgeom-reference-front.svg` | `3f15b802ed75110c15e30752992f0673b01c65b4e6c3f335b1917bab5f01dcc4` | Generated PlantGeom reference vector |
| `docs/src/coffee-assets/coffee-plantgeom-reference-perspective.svg` | `b9965c775d062393f7cb8f85c30c9b9b5ff70d3b14adc13b82af1f28ff6d0969` | Generated PlantGeom reference vector |
| `docs/src/coffee-assets/coffee-observation-to-geometry.svg` | `36c97c93992cee06ba45c21fceb075280a1247eebc0a44adb136dffa4f2912e2` | Authored vector |
| `docs/src/coffee-assets/coffee-parameter-curves.svg` | `d5775e153b2ab329f4271ab5662853832864ab825886b9f15a023c460e380212` | Authored vector |
| `docs/src/coffee-assets/coffee-example-record.toml` | `cf642f5c920c7b68f0cd9cbc132b1cd359f498087c7184c3266ba5317d325604` | Schema-3 generation record |

The generation-record gate verifies the exact 13-SVG artifact set, 820 × 900
dimensions, renderer, seed, horizon, and named camera coordinates. It also
checks the effective developmental symbols `[Internode, Internode, Leaf]` and
resolves PlantGeom from the active environment and checks the installed OPF
against its recorded content hash. Its live source evidence is:

| Source | SHA-256 |
| --- | --- |
| `examples/coffee/driver.jl` | `7380fd623002b9d5f653f50ca6f344ac721416f557f56fb5ba9022aaf515a08a` |
| `examples/coffee/workflow.jl` | `692846683fbee7fe1a35da2568101e07b021c442cbe0de7ec40e442f793ec36e` |
| `examples/coffee/run.jl` | `6ac2773f4012889520a14eacec2db505bcd3da9e9ab60499090498b3c8bd6a0e` |
| `examples/coffee/coffee_profile.jl` | `33ce306c2ab7b75fa55d29acb469ac0fb2dcd6bb0e24a3d61ce27d4051077c7c` |
| `examples/coffee/coffee_traits_geometry.jl` | `99831afe800702c56d7e5dacd06de40490ac442a7afc15f82e32c4d82d132242` |
| `examples/coffee/coffee_validation.jl` | `a1fadcc4e53013556372c90ce9bba66b17516760f75497ed0774b4fefc722aee` |
| `examples/coffee/coffee_report.jl` | `4bae982589b963f8c13841a10958e9c330a4ed81e96e1f4b14fad253d040b9c9` |
| `examples/coffee/Project.toml` | `1abdcccb50ebd4d66291e9c921b846a29c1fe2e248d4473a401b688356c4d595` |
| `examples/coffee/Manifest.toml` | `621dacbac5cdae5dd4822b3bce04b59bb1d117219e54bda0e7795c1d330dba8a` |
| `examples/coffee/geometry/coffee_leaf_reference.jl` | `bfecbb6dff9d544e4fd78bdc71722dff24dd15e4ee0c44c9ad3d02ba7d858b80` |
| PlantGeom `test/files/coffee.opf` | `fed3516a8292a605f6b3f7cf801ea1cd2df1d8422ad7cf42ab100ea483547694` |

Five reviewed PNGs are retained for consumers that do not display SVG.
The three refreshed AMAPSim/comparison previews were rasterized on macOS 27.0.1.
The two byte-identical PlantGeom reference SVGs retain their existing PNGs
and original macOS 26.5.2 provenance. The exact invocations are:

```sh
/usr/bin/qlmanage -t -s 1600 -o /private/tmp/amapsim-pr35.bzi3p57D/visual/proof /private/tmp/amapsim-pr35.bzi3p57D/visual/inputs/coffee-comparison-front.svg
/usr/bin/qlmanage -t -s 1600 -o /private/tmp/amapsim-pr35.bzi3p57D/visual/proof /private/tmp/amapsim-pr35.bzi3p57D/visual/inputs/coffee-comparison-perspective.svg
/usr/bin/qlmanage -t -s 1600 -o /private/tmp/amapsim-pr35.bzi3p57D/visual/proof /private/tmp/amapsim-pr35.bzi3p57D/visual/inputs/coffee-final-perspective.svg
/usr/bin/qlmanage -t -s 1600 -o /private/tmp/amapsim-coffee-pa1-4-png-review /private/tmp/amapsim-coffee-pa1-4-direct-assets/coffee-plantgeom-reference-front.svg
/usr/bin/qlmanage -t -s 1600 -o /private/tmp/amapsim-coffee-pa1-4-png-review /private/tmp/amapsim-coffee-pa1-4-direct-assets/coffee-plantgeom-reference-perspective.svg
```

Quick Look created one 1600 × 1600 `<source>.svg.png` file per invocation;
each reviewed output was promoted and renamed to the corresponding ledger PNG.
Quick Look output is platform- and version-specific, so these PNGs are
explicitly **not** claimed to be byte-reproducible. Their own hashes and the
hashes of their registered SVG sources are nevertheless exact:

| Derived PNG | SHA-256 | Registered SVG source |
| --- | --- | --- |
| `docs/src/coffee-assets/coffee-comparison-front.png` | `2af2bf3264f8268f28651844995478acdfeb9fe0bf56a529a2a7564c5884a1bb` | `docs/src/coffee-assets/coffee-comparison-front.svg` (`fe43bcd4979fc1ddcef478bd9680ea9a099579e47539d6264a5500d77629e733`) |
| `docs/src/coffee-assets/coffee-comparison-perspective.png` | `b5214994b4d43b7fcd3195c442d80a783f8462a5fc49a007dd0a66e72b0080fd` | `docs/src/coffee-assets/coffee-comparison-perspective.svg` (`734219438bcfa3144a90a53b6902b33836c237f86c3c8d991157512988c71311`) |
| `docs/src/coffee-assets/coffee-final-perspective.png` | `6b902dd91688f32a883c4fdd4be46d96349e77dce1c7a4aeeae39440444c152d` | `docs/src/coffee-assets/coffee-final-perspective.svg` (`a6b42033bf7988c0a83f7b9b2e084faf572b9a429b86a68620314d3acc0213cf`) |
| `docs/src/coffee-assets/coffee-plantgeom-reference-front.png` | `0170436f77ef259b5a83a0fea1c25ab17d4142c5e199869a7a6781e99e70e527` | `docs/src/coffee-assets/coffee-plantgeom-reference-front.svg` (`3f15b802ed75110c15e30752992f0673b01c65b4e6c3f335b1917bab5f01dcc4`) |
| `docs/src/coffee-assets/coffee-plantgeom-reference-perspective.png` | `5edef5acf6fe06387e62298fa69eabb98dbca3b0401f3f31a5cffc34895d7137` | `docs/src/coffee-assets/coffee-plantgeom-reference-perspective.svg` (`b9965c775d062393f7cb8f85c30c9b9b5ff70d3b14adc13b82af1f28ff6d0969`) |

The three replacement PNG previews were visually reviewed before promotion.
The two byte-identical PlantGeom SVGs and their two unchanged PNGs retain their
prior review; the eleven current AMAPSim SVGs come directly from the validated
generation. The unreferenced `coffee-late-front` and
`coffee-late-perspective` SVG/PNG pairs were superseded and are not retained in
either governed root.

- [x] `Project.toml` and `CITATION.cff` agree on AMAPSim 0.1.0, while
  `CITATION.cff` and `LICENSE` agree on MIT licensing;
- [x] the selected direct and weak runtime dependencies use MIT-compatible
  licenses;
- [x] committed package fixtures are authored synthetic inputs with explicit
  MIT repository redistribution metadata;
- [x] Bonito, Makie, CLI, benchmark, and reference-harness dependencies remain
  outside the core dependency graph;
- [x] audit every file governed under `docs/src/assets` and
  `docs/src/coffee-assets` for provenance, license, and redistribution
  permission, and require the same fields for future files through the hashed
  ledger and static-export gate;
- [x] regenerate and visually review the direct-Leaf coffee assets, remove the
  four unreferenced superseded files, and extend the hashed ledger and
  static-export gate to every retained file under `docs/src/coffee-assets`;
- [ ] audit any future authentic fixture for ownership, license, storage, and
  redistribution permission before promotion;
- [ ] update the changelog date and release comparison link;
- [x] verify repository URLs, DOI metadata, authors, and the original AMAPSim
  article in `CITATION.cff`: the local `origin` is
  `https://github.com/VEZY/AMAPSim.jl.git`, and the publisher and PubMed records
  confirm the seven authors, *Annals of Botany* 101(8), 1125–1138 (2008), and
  DOI `10.1093/aob/mcm194`;
- [x] compare the release notes and CLI help with [Legacy command-line and
  plugin boundaries](@ref legacy-boundaries): the tested help names only MTG
  and standalone embedded OPF 2.0, rejects physical-time interpretations, and
  states that linked OPS, legacy output modules, and compiled plugins are not
  supported; the CLI guide and unreleased notes separately record same-seed RNG
  and known numerical boundaries;
- [ ] create the tag only after all earlier gates are checked;
- [ ] verify registration, TagBot, release notes, and documentation deployment
  from their resulting URLs.

The release is ready only when no unchecked item affects the advertised
compatibility claim or ordinary installation.
