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
    The selected PlantSimEngine and PlantGeom commits are not contained in
    immutable tags. The current scientific evidence also lacks approved
    Merisier ensemble criteria, completed calibration and holdout runs, and
    promoted authentic Rauh and Merisier fixtures. Do not tag or register
    AMAPSim while either boundary remains open.

## Freeze the candidate

Before running any release command:

- [ ] choose the AMAPSim version, commit, and proposed tag;
- [ ] require a clean AMAPSim worktree and record `git status --short`;
- [ ] check out every integration dependency at the exact revision declared in
  `dev/dependencies.toml`, with no uncommitted sibling changes;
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

The integration snapshot is recorded in `dev/dependencies.toml`. This table
captures the current release boundary:

| Package | Selected revision | AMAPSim contract | Immutable status |
| --- | --- | --- | --- |
| PlantSimEngine | `16822f2e96add547e9bf8441efb05a79420ded69` | Direct, `0.15` | **Blocked:** no exact or containing tag |
| PlantGeom | `57408a7261b5488d13729d3c6fa87a0c7a940b9b` | Direct, `0.19.2` | **Blocked:** the repository has `v0.19.2`, but it does not contain this revision |
| MultiScaleTreeGraph | `fe0c875c3d503c35219283188ad5eb60d2d0e4f5` | Direct, `0.15.5` | **Verified:** exact tag `v0.15.5` |
| PlantMeteo | `b6bc3cfc257fa7806559e806b08223b2b1ea2b02` | Developed integration and docs dependency; transitive in the core graph | `v0.8.5` contains the revision; rerun the candidate graph against the tag |

After immutable releases exist:

- [ ] replace development-path resolution with ordinary registered resolution
  in a fresh depot;
- [ ] verify that no manifest contains `path =` entries for AMAPSim or its
  runtime dependencies;
- [ ] run the complete core suite on Julia 1.10 and current stable Julia;
- [ ] build the docs graph on Julia 1.11 or newer with the intended immutable
  dependency versions;
- [ ] confirm that Bonito, WGLMakie, CairoMakie, BenchmarkTools, ArgParse, and
  reference-harness dependencies remain outside the core dependency graph.

## Versioning and serialized contracts

AMAPSim is still below version 1.0. A backward-incompatible public change
therefore requires a minor release, while a compatible correction may use a
patch release. Apply that rule to more than exported Julia names:

| Contract | Compatible change | Breaking or schema-changing action |
| --- | --- | --- |
| Public functions and types | New optional method or documented additive field | Remove, rename, change defaults, or reinterpret arguments or results; require a minor release |
| Version-2 parameter parser | Accept an additional valid representation without changing existing values | Reinterpret an existing positional field or source mode; require a minor release and explicit compatibility note |
| Event, snapshot, summary, and geometry tables | Add an explicitly documented optional downstream view | Remove, rename, reorder where order is contractual, or change a field's meaning; require a minor release |
| Run manifests and materialized mesh summaries | Preserve schema and field meanings | Increment `schema_version`, document migration, and require a minor release for incompatible readers |
| MTG and embedded OPF output | Preserve required topology, units, and reconstruction attributes | Document a format migration and retain a reader path or declare the incompatibility in a minor release |
| Fixture manifests and expected normalization | Add a separately hashed fixture using the existing contract | Increment fixture or normalization schema, review every affected expectation, and update all hashes |
| CLI arguments, filenames, and exit codes | Add an optional flag with unchanged defaults | Rename or remove syntax, change default output, or change an exit code; require a minor release |

- [ ] review the exported symbol list and keep the common high-level API small;
- [ ] compare generated API documentation with the intended public surface;
- [ ] record every deliberate deprecation or breaking change in the changelog;
- [ ] verify that readers reject unsupported future schema versions rather than
  silently interpreting them as the current schema.

## Package fixture ledger

The current package-fixture registry has SHA-256
`4a8e88e5eb0475cdc4f426083831c7840d416af1643ed004f2aeed011d3e1b94`.
It pins these authored, synthetic, non-calibrated bundles:

| Case | Manifest SHA-256 | Parameter SHA-256 | Expected SHA-256 |
| --- | --- | --- | --- |
| `synthetic_unbranched_stage1` | `63ab9036a13877794fefb67cb834129a0097b90d585d2026da62e3e460d91978` | `ef6e4929a301372c0f855c9f4344334d6b7c5c6e0cac522aee285dd2c783e8e3` | `50b050b950b6a7d4221442dc7105e48193a58fb09256d4109b3c26d6ecf1d1f5` |
| `synthetic_immediate_stage1` | `3dbc6bf9c4c49db5f12c2f068c9734b1c25e836e21f9835b43bdaaa81e5da736` | `64f93ae38e7d7785dc90b8981ab62eef59c5726233aafee4a6ada697a263445c` | `309b20dbdcf9bad1236abbce889eb9faef6a362838b23141f64a898e6e299dd1` |
| `synthetic_delayed_stage1` | `b19ebe51a9b11097357d5622599f83ac3fcd6abe9881b581f01ca9cb3218111e` | `f0a06815f2508115f3300384e88a915ccef41f30ae850bf74b2a4caf912f0388` | `9f745a82966303a371f38dbb036b635ab2cf75e417b8163606b09458af12acfc` |
| `synthetic_cycle_delayed_stage1` | `41b7d99cce75ddb903b347777472d9ed46b13b71378e2bdf07a375c7fde60a62` | `e615d493946966804e2cf7e4eff2fa9429eefc3630aef6127f7ea6832b7afb33` | `5b7b4324d8012f6941629bf53f662fd065b84309996be9b662823cbf6f0355fe` |
| `synthetic_traumatic_stage1` | `60ce3824c6d9252c44526a0b5efdd863b04bafc118b2f422f793c12c630a3e0b` | `6376ef29bf83fcb1c3cdc0fbdac8fdd9342188ccccb7dc5f87c789ef4e84e525` | `2e547a9e2ac94d68408d9d90fa51c467e0c0cd16459604ecb358d12e0df31f4c` |
| `synthetic_dormancy_stage3` | `38a6c7824560b68fdbd133fe7857575782d750cb566fef38d24b95f37ee68c74` | `0cad8d2fff66d2414b5a8aa1881b4943ca36ceaa90dd4d9574892423455dbe8a` | `ad94246bf3a1abd1e15315797934136ec9b04a77d8c7c91f614be6e48b276758` |
| `synthetic_immediate_semimarkov_stage1` | `375b5b3cde918e3b5aa880d0f1c26efe51f1c8018fe4c6cac95e8e6d5b089d91` | `43e463d83be4709e23db8f42181bec1b83041602309416e088f93d7eb1368505` | `8eef277e5add1eead69ca5a6d9adfaea2633d66ed2913b6230d6a00a511d2546` |
| `synthetic_progressive_pruning_stage5` | `0c500af1b9fd33cfe110268ff04b2699e8809085cdb224661ea01bc0bcacf09b` | `12c8b2bdd9702f40850e3da698362a0d1970c013e0fe5a0769bcb54b2694b928` | `a44d709462e5584b67d91ac8b67c3cf9dca18dcdaa1047c656bc86fc72275b0e` |
| `synthetic_failed_test_stage1` | `25c9ddfaa08a7f20037131da0bd4dd20b07ff67398a92327644ab92f3bfa2266` | `f2876124451e0fa29625e0fa23ddea5f293e0232b8823bf7e918932162f457b9` | `9da37acc8526841432e912249c7f7e8c1cf5dfea21745609e05a8162815397f4` |
| `synthetic_death_total_pruning_stage1` | `9bc7022ff302f73fd6bb0cd4f604e1959907bcd65f5d631c800b15c95cf5632f` | `2011c686c362ede0a5c06e0744adfdab59407b19fceb1dbc0728073336e68c3e` | `70259c86eafad42d1363613f8bb0cf8b91b685960667eb0553ba33f533f954b3` |
| `synthetic_independent_two_plant_stage1` | `7584ae5e0355e583c10c159c584fac62fe98a48a7125b8eeaef6c35a6dba51c9` | `ef6e4929a301372c0f855c9f4344334d6b7c5c6e0cac522aee285dd2c783e8e3` | `528b8b4d1f59d76b80400f02f89f0b67c9b9e925abf36a9c6596899625a0f5f6` |
| `synthetic_coupled_two_plant_stage1` | `eab5ee75725d6ff1832f7da0f13c50bc475aaae37bba9c375ce1bfaec3cf4f36` | `ef6e4929a301372c0f855c9f4344334d6b7c5c6e0cac522aee285dd2c783e8e3` | `20c977e4c00e4c65dc9a94c2f033373a2af28edd90be6681c29a267916349a7e` |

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
| Rauh structure | Same-horizon global, branching-order, bearer-rank, primary-axis, and path diagnostics are available, with exact common structure; the compact private-fixture proposal passes its read-only technical audit | Review the exact 3,172,640-byte payload before copying it into the fixture tree |
| Merisier structure | The seed-1 comparison retains a localized higher-order stochastic branching residual; the compact private-fixture proposal passes its read-only technical audit | Review the exact 3,583,548-byte payload, then approve calibration and holdout seed partitions and ensemble criteria before inspecting acceptance results |
| Stochastic ensembles | Provenance, criterion, calibration/holdout, summary-statistic, and immutable-report tooling exists | Run both cases, freeze input and report hashes, and pass every approved criterion independently in both partitions |
| Authentic event mechanisms | Raw legacy MTG and OPF do not expose ramification mechanism | Use an instrumented capture or state that exact authentic branch-type event parity is unavailable |
| Lateral coordinates | Rauh path pairing is complete; case-level coordinate acceptance is not approved | Select and justify case tolerances before declaring parity |
| Materialized meshes | Native round-trip diagnostics are exact; authentic mesh counts and bounds remain diagnostic | Approve spatial-envelope and, separately, discretization criteria |

- [ ] write the exact compatibility claim that the release will make;
- [ ] map every word of that claim to one accepted report or test;
- [ ] record calibration seeds, holdout seeds, metric names, tolerances, and
  exclusions before running the final ensembles;
- [x] preserve both raw legacy captures separately from their versioned,
  hash-pinned canonical MTGs and derived reports;
- [ ] record the raw, canonical, parameter, executable, image, and converter
  hashes for every promoted authentic case.

## Test and workflow matrix

The current development checkpoint passes 2,008 core assertions, including
430 package-fixture assertions, 108 manifest assertions, and 35 package-quality
assertions. The offline legacy support suite passes 74 tests, including strict
canonicalization and promotion-audit tamper checks. The checkpoint also passes
the complete local Bonito build and static-export gate. These are
development-graph results and must be repeated from the clean candidate.

| Gate | Candidate command or workflow | Required evidence |
| --- | --- | --- |
| Core, minimum Julia | `Test.yml`, Julia 1.10 | Green workflow URL and manifest |
| Core, current Julia | `Test.yml`, Julia current stable | Green workflow URL, manifest, and coverage artifact |
| Package quality | Included in `Pkg.test()` | Aqua and metadata assertions in the core log |
| Makie extension | `ReusableExtensionTest.yml` | Green headless CairoMakie log |
| CLI | `ReusableCLITest.yml` | Green application test log and stable exit-code checks |
| Legacy support tools | `ReusableReferenceHarnessTest.yml` | Green Python 3.11 canonicalization, comparison, promotion-audit, and summary unit log; no Docker or AMAPStudio execution |
| Documentation | `Docs.yml`, Julia 1.11 | Doctest, Bonito build, static-export log, and deployed URL |
| Benchmarks | Kaimon-controlled `benchmark/` run and strict report comparator | Two comparable runs per selected case, reviewed budget, report hashes, and passing comparison artifact |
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

- [x] `Project.toml` and `CITATION.cff` agree on AMAPSim 0.1.0, while
  `CITATION.cff` and `LICENSE` agree on MIT licensing;
- [x] the selected direct and weak runtime dependencies use MIT-compatible
  licenses;
- [x] committed package fixtures are authored synthetic inputs with explicit
  MIT repository redistribution metadata;
- [x] Bonito, Makie, CLI, benchmark, and reference-harness dependencies remain
  outside the core dependency graph;
- [ ] audit every new documentation asset and any future authentic fixture for
  ownership, license, and redistribution permission;
- [ ] update the changelog date and release comparison link;
- [ ] verify repository URLs, DOI metadata, authors, and the original AMAPSim
  article in `CITATION.cff`;
- [ ] compare the release notes and CLI help with [Legacy command-line and
  plugin boundaries](@ref legacy-boundaries), including unsupported dynamic
  modules and output writers, deferred OPS output, same-seed RNG compatibility,
  physical-time coupling, and known numerical differences;
- [ ] create the tag only after all earlier gates are checked;
- [ ] verify registration, TagBot, release notes, and documentation deployment
  from their resulting URLs.

The release is ready only when no unchecked item affects the advertised
compatibility claim or ordinary installation.
