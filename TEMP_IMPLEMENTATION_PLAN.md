# Temporary implementation plan for AMAPSim.jl

Status: active implementation roadmap and decision record. It is not package
documentation and should be retired once its remaining decisions and milestones
have moved into maintained developer documentation and issues.

This file records the analysis of the legacy `thevitisnew` implementation and a staged plan for an equivalent Julia implementation in `AMAPSim.jl`. It should be replaced by maintained developer and user documentation once the corresponding code exists.

## 1. Objective and implementation boundaries

The first implementation should reproduce the architectural development model in the legacy `AmapSimMod` core:

- one developmental automaton per active bud;
- physiological age, or bud vigor, as the state indexing growth, branching, aging, mortality, and geometry parameters;
- discrete events for apical development, lateral production, dormancy, death, and pruning;
- a multiscale plant topology that can grow dynamically;
- geometry derived from the simulated topology and AMAPSim parameters;
- deterministic seeded runs and a path to reference equivalence;
- multiple plants in one PlantSimEngine scene;
- optional visualization through Makie without a hard Makie dependency;
- a small high-level API for reading parameters, generating a plant at a requested stage, writing architectural outputs, and visualizing the result;
- an optional command-line application that exposes the high-level workflow without making CLI dependencies part of the AMAPSim core package.

The first implementation should not attempt to port every historical plugin. Light, wind, biomechanics, whole-plant physiology, root, palm, GUI, and file-format plugins should be treated as later integrations after the architectural kernel has been validated. Generic improvements may be made in PlantSimEngine, PlantGeom, MultiScaleTreeGraph, or PlantMeteo, but AMAPSim-specific rules must stay in AMAPSim.jl.

## 2. Provenance and current repository state

The analysis was performed against these local states:

| Component | Local state inspected | Notes |
| --- | --- | --- |
| Legacy AMAPSim | SVN working copy, repository revision 842 | Repository URL recorded in `.svn/wc.db` as `http://amap-dev.cirad.fr/svn/amapsim`; the `svn` client is not installed locally. |
| AMAPStudio installation | October 2019b installation under `/Users/rvezy/Documents/dev/AMAPSTUDIO/AMAPSTUDIO` | Contains Linux and Windows `gaspp` runtimes, Vitis and AMAPSim shared libraries, output plugins, parameter datasets, and geometry resources. Treat it as a read-only reference distribution. |
| AMAPStudio source | `jeeb/trunk` under `/Users/rvezy/Documents/dev/AMAPSTUDIO/AMAPSTUDIO-source` | Contains the Java AMAPStudio integration, complete AMAPSim sample directories, and archived MTG, OPF, and LineTree examples. It does not replace the C++ AMAPSim source inspected above. |
| AMAPSim.jl | commit `474220f`, branch `main` | Phases 0 through 4, Phase 6, and Phase 10 are committed. Phases 5 through 9 contain the implemented botanical, geometry, validation, table, manifest, MTG, and standalone OPF 2.0 slices described below. The current working tree implements the resolved public advancement contract: `stage` is the requested legacy developmental horizon, `advance_by!` and `advance_to!` advance that coordinate through PlantSimEngine, and `generate_plant` exposes the ordinary topology, model, and simulation. A separate ArgParse application delegates generation, geometry, output, and manifest work to those public APIs; 76 focused library assertions and 42 independent application assertions pass. Mapping calendar, thermal, or other physical time to `development_increment` remains a later coupling decision. Phase 11 includes maintained workflow, modeler, unit, format, CLI, validation, performance, developer, and contributor documentation plus the reproducible legacy harness and benchmark workspace. Commit `3f4c0a5` adopts the passing Bonito v5 docs backend, keeps Bonito out of the main project, and adds a CI static-export integrity gate; commit `f71c2cf` makes that validation run before deployment. Native OPF output is available after geometry reconstruction, including several plants in one self-contained native scene, while MTG remains the complete restart-oriented format and linked OPS bundles remain deferred. Authentic Rauh and Merisier parameters and captures are available for reference work. Rauh now matches all 49 common global and branching-order MTG structure and axis-state metrics exactly at stage 14; Merisier retains a localized higher-order stochastic-branch residual at stage 20, so ensemble acceptance and fixture promotion remain pending. This temporary plan remains deliberately untracked. |
| PlantSimEngine | commit `16822f2e96ad`, branch `multi-plants`, with local modifications | The local path is developed into the AMAPSim environment. The recorded complete ordinary-stdio suite passes 1,903/1,903 assertions in 8m06.5s at exact clean commit `16822f2e96add547e9bf8441efb05a79420ded69`. The current checkout retains that HEAD but modifies `src/PlantSimEngine.jl`, `src/composite_model/registry_topology.jl`, and `test/test-unified-model-object-api.jl`; those uncommitted integration changes are in use but cannot be represented by an immutable commit until they are committed. A fresh full-suite attempt on this dirty checkout reached Kaimon's 10-minute inactivity timeout without returning a test result, so it is not recorded as either a pass or a failure. |
| PlantGeom | commit `57408a7261b5`, branch `plantsimengine-multi-plant` | Contains the generic reconstruction hooks used by AMAPSim plus configurable OPF coordinate scaling, case-tolerant legacy OPF 2.0 parsing, fallback for files without `shapeBDD`, and preservation of MTG sibling indices through native OPF round trips. AMAPSim pins this developed revision in `dev/dependencies.toml`. |
| MultiScaleTreeGraph | commit `fe0c875c3d50`, branch `master`, version 0.15.5 | The previously stale checkout was reviewed and fast-forwarded before selecting the developed integration revision. |
| PlantMeteo | commit `b6bc3cfc257f`, branch `main` | The clean local path is developed into the AMAPSim graph and recorded in `dev/dependencies.toml`. The current manifest resolves HTTP 2.6.3 and Reseau 1.3.4. PlantMeteo remains an indirect AMAPSim dependency through PlantSimEngine; AMAPSim itself does not import it. A fresh Kaimon-controlled full `Pkg.test()` passes at this exact current revision. |

### 2.1 External documentation consulted

The official AMAPStudio site adds several primary sources that were not present in the local source and installation trees. They were reviewed on 2026-08-04:

| Source | Useful evidence for this plan |
| --- | --- |
| [AMAPSim overview](https://amapstudio.cirad.fr/soft/amapsim/start) | Confirms the bud automaton, physiological age as the state indexing apical growth, branching, and ageing, the reference parameter database, script and Xplo workflows, and dynamically attached functions. |
| [Official documentation index](https://amapstudio.cirad.fr/soft/amapsim/g_documentation/start) | Links the reference paper, a five-part synthetic presentation, and the Linux installation guide. |
| [Installing and running](https://amapstudio.cirad.fr/soft/amapsim/b_installing_running/start) | Documents the complete `gaspp` command line, output flags and cadence, simplification ranges, scene files, shared scheduling, plant positions, and output naming. |
| [Barczi et al. reference paper](https://doi.org/10.1093/aob/mcm194) and [AMAPStudio copy](https://amapstudio.cirad.fr/_media/soft/amapsim/ann_bot_2007.pdf) | Defines the reference axis, botanical hierarchy, stochastic laws, event and parameter managers, geometry assumptions, and external-module interaction modes. |
| [Synthetic presentation, parts 1](https://amapstudio.cirad.fr/_media/soft/amapsim/amapsimpresentation1.pdf), [2](https://amapstudio.cirad.fr/_media/soft/amapsim/amapsimpresentation2.pdf), [3](https://amapstudio.cirad.fr/_media/soft/amapsim/amapsimpresentation3.pdf), [4](https://amapstudio.cirad.fr/_media/soft/amapsim/amapsimpresentation4.pdf), and [5](https://amapstudio.cirad.fr/_media/soft/amapsim/amapsimpresentation5.pdf) | Summarizes the mathematical processes, topology and geometry separation, Vitis managers, extension points, branch factorization, and functional-structural examples. |
| [Tools](https://amapstudio.cirad.fr/soft/amapsim/c_tools/start), [screenshots](https://amapstudio.cirad.fr/soft/amapsim/e_screenshots/start), and [download/user roles](https://amapstudio.cirad.fr/soft/amapsim/d_download_charter/start) | Identifies the interactive runner, parameter editor, plugin workflow, a multi-plant competition example, and four historical user groups. |

The AMAPSim wiki pages were last modified mainly in 2021 or 2022 and the reference paper describes the 2007 model. Use them as authoritative conceptual and user-interface documentation, but use the inspected C++ revision as the implementation contract whenever a later source behavior differs. The site still does not provide a field-by-field version-2 `.fpa` parameter manual or reproducible regression cases with commands, seeds, and expected outputs.

The Julia development environment has been verified from Kaimon-managed
processes: `using AMAPSim, PlantSimEngine` succeeds, PlantSimEngine resolves to
the local developed checkout, and the complete package suite passes after the
first Phase 5 kernel slice. This import-and-path check remains the baseline
development gate. The complete architecture file passes 449/449 assertions and
focused output-summary and manifest items pass, together with the previously
recorded 922-assertion broad shard. The separate quality contract passes all 35 assertions in a
Kaimon-controlled ordinary-stdio subprocess, including Aqua's dependency and
compatibility checks. Unfiltered runs that exceeded Kaimon's fixed 300-second reporting
window without returning a final result are not recorded as passes or failures.
The isolated CairoMakie extension suite has 9
recorded passing assertions.

### 2.2 Implementation progress

| Phase | Status | Current evidence |
| --- | --- | --- |
| Phase 0: development baseline | Complete | Commit `6a212d7` establishes isolated core, development, test, and docs environments; commit `43b6f8a` refreshes the earlier sibling revisions, and commit `613ec5b` advances PlantMeteo to tested commit `141c85e7f742` on `main` and develops it as part of the core dependency set required by PlantSimEngine. |
| Phase 1: external reference boundary | Complete for the initial testbed | Commit `9719eab`; Linux runtime harness, manifests, deterministic rerun checks, and separate non-CI fixture boundary. Promotion of private reference assets remains an ongoing validation task. |
| Phase 2: parameters | Complete | Commit `37a4656` adds the complete version-2 schema, typed groups, interpolation, source-aware validation, canonical writing, and full synthetic round trip. Commit `1ee57b6` makes curve and surface records whitespace-delimited across physical lines, preserves the legacy source code `2` with its nonzero/linear behavior, and reproduces the C++ lookup semantics for duplicate curve positions while retaining strict programmatic constructors. The external AMAPStudio Rauh and Merisier files parse as 473 and 353 retained entries respectively, and their canonical write-reparse-rewrite checks are byte-stable. |
| Phase 3: sampling and event queue | Complete | Commit `acd6a2b`; Standard Distributions.jl-backed laws and a DataStructures.jl-backed stable queue, with deterministic edge, statistical, cancellation, rescheduling, and tie-order tests. |
| Phase 4: topology and lifecycle contract | Complete | Commit `0990414` fixes the initial scales, symbols, stable IDs, PlantGeom-backed internode, and MTG round trip. Commit `079cba6` adds the PlantSimEngine model contract, required increments, private per-plant queues, same-step producer binding, diagnostics, and dynamic registry/MTG lifecycle tests. Commit `e8df10f` adds a scene-level coordinator that merges due events chronologically without merging plant queues or RNG state. The current working tree adds explicit coordinator-owned PlantSimEngine hard calls after each event, diagnostics and execution counts, and rejection of a modifier that schedules into the processed past. |
| Phase 5: unbranched apical growth | Complete | Commit `7cc58c5` adds timing, polycyclism, shifted-count, and vigor kernels. Commit `0c83073` adds cycle-family routing and cycle initialization. Commit `c8c3433` adds parameterized per-plant state and live pure-preformed growth. Commits `ff949bd` and `ff5d89d` add and integrate neoformed entry, realized, unrealized, and no-site outcomes under per-plant and coordinated execution. Commit `8612d91` corrects the signed dormancy schema and implements every active initial proleptic-delay law as a pure kernel. Commit `283a37c` evaluates that law at every root and lateral bud's first event, schedules source-specific whole-growth-unit and aggregate or incremental test delays, advances vigor during sleep, and handles fatal dormancy without creating apical topology. Commit `ed189a8` stops continuation at the configured maximum growth-unit count or physiological age and marks the axis and bud ended. Commits `7b9dd9f` and `07d0f4d` add and integrate per-event mortality; commits `041442f` and `1ff0572` reproduce the cycle-end theoretical test-stack loop and its unrealized MTG sites. Natural pruning is implemented in Phase 7. The current working tree adds validated zero, fractional, event-boundary, large, decreasing, negative, and non-finite public advancement boundaries and proves incremental and absolute-horizon equivalence. |
| Phase 6: lateral production | Complete | Commit `b379b79` implements the immediate two-state Markov transition, basal/apical production-window decision, and ordered axillary-whorl sampler. Commit `cf6edd2` adds signed child-vigor jumps, zero-/one-based age conversion, variation, and initial rhythm. Commit `08d8a69` creates immediate child axes and buds through PlantSimEngine, registers and schedules them at parent priority plus 11, and proves they process later events. Commit `eb2772d` adds the pure immediate semi-Markov residence/alternation law and its next-control-point cap; commit `c853d1d` composes it with live lateral-production state and child scheduling; commit `784eaf9` resets both immediate state forms at the first test of the configured topology unit; commit `cf6d134` resets Markov state when the positional initial probability changes; commit `8a5ea93` prunes branches outside apically counted floating windows and removes their runtime state and pending events. Commit `cd8eb68` adds the pure delayed three-state Markov transition, commit `dab8c08` adds type-specific delayed vigor and rhythm, and commit `8867a3e` scans completed growth units in basal or apical order, creates delayed child whorls, and schedules their buds. Commit `5d60578` adds the pure delayed three-state semi-Markov residence process, and commit `54b1dde` composes that flag in the same live growth-unit scan while keeping stock local to the scan. Commit `9d8d444` adds the pure cycle-delayed Markov transition and documents that the inspected reference runtime does not activate its commented semi-Markov alternative; commit `e0151d7` adds its separate child-vigor and rhythm law; commit `4ff2be2` scans internal cycle boundaries in the configured direction, creates and schedules functional cycle-delayed children, preserves occupied sites, and leaves the uncalled semi-Markov flag inactive. Commit `fc0a1f6` adds the pure traumatic two-state Markov transition and its positional reset; commit `e0d526f` adds the dedicated traumatic vigor, variation, rhythm, progression fallback, and inhibition law; commit `58d6220` adds the source-faithful traumatic semi-Markov residence process, including its observable one-position branched-stock assignment. Commit `773bbdc` scans the current growth unit on death, creates traumatic Markov children at the previous event time, and then allows ordinary delayed branching on remaining sites in source order. Commit `8327c6d` activates the traumatic semi-Markov flag in that scan, including its source-defined initial branch and occupied-site behavior. Commit `cb33ac7` adds the pure vigor-based reiteration-order classifier and maximum-order inhibition. Commit `325c1bd` applies it before whorl sampling in every live branch path, inhibits over-limit whorls, and persists `ReiterationOrder` on every axis. |
| Phase 7: pruning and simplification | Natural pruning complete; optional simplification deferred | Commit `26c44ed` pins the progressive action law. Commit `2f7f3aa` schedules death/end pruning from the source lags, applies the `2e-6` end offset and strict progressive gate, removes terminal growth units and borne branches or whole axes, cancels descendant events and bud states through the PlantSimEngine lifecycle, traces each action, and normalizes mixed event-table schemas. The legacy topology-sharing simplifier is deferred to performance work because it is an optional computational/output representation rather than botanical behavior. |
| Phase 8: geometric attributes and PlantGeom | Engineering complete; scientific acceptance pending | The implemented geometry layer covers legacy dimensions, phyllotaxy, all three sympodial modes, insertion modes 1 through 8, proper true- and pseudo-plagiotropic frames, tapered PlantGeom reconstruction, bearer placement, multi-internode bending, terminal straightening, one-internode flexion, ended-axis projection, persisted realized frames, and parameter-free replay. Authentic primary-axis comparisons pair all 238 Rauh and 505 Merisier rows and pass explicit case tolerances of `0.12` cm and `0.08` cm while documenting the legacy C++ near-vertical non-orthonormal artifact. Schema-4 correspondence matches every Rauh lateral path and realized row while exposing 627 unrealized positions, and it localizes Merisier's stochastic topology residual before coordinate comparison. The current working tree corrects modes 1 and 6 around the bearer normal, initializes the primary source phase once, retains PlantGeom's validated gravity-bend plane for the main direction, parallel-transports the complete frame through bending, and conditions only machine-scale inherited drift. In authentic Rauh this reduces whole-plant lateral maxima from `652.495`, `802.962`, and `121.829` cm to `0.115435`, `0.030681`, and `0.046105` cm in `XX`, `YY`, and `ZZ`; first-order first-row azimuth differences average `0.00745°` with a `0.02043°` maximum. The explicit `0.12`-cm case diagnostic passes all common-row fields but does not erase the 627 unrealized positions or establish a scientific lateral tolerance. The new materialized-OPF layer reports geometry, vertex, and triangle counts and whole-scene bounds; a native stage-2 round-trip is exact, while authentic Rauh and Merisier results remain diagnostic. Mode 8 deliberately stops at AMAPSim's generic explicit `light_direction` input. Its directional signal belongs to a light-interception model operating on illumination and scene geometry; PlantMeteo may supply meteorological or radiative forcing to that model but must not be treated as the direction producer. Do not add an AMAPSim PlantMeteo adapter, environment-light model, or automatic `GeneratedPlant` fallback for this input. Reviewed lateral scientific acceptance and mesh criteria remain. |
| Phase 9: public workflows | Complete for MTG, standalone OPF, Julia generation, and the ordinary CLI | Commit `3b4fe7c` adds atomic MTG `write_plant` and `read_plant`; commit `26fc572` extends the same public boundary to standalone embedded OPF 2.0 through PlantGeom, requires reconstructed internode geometry, preserves AMAPSim's centimetre coordinates with `coordinate_scale=1.0`, and pins PlantGeom `57408a7`. Commit `c41d36f` proves that one self-contained native OPF scene round-trips several plants with their stable identities, dimensions, and geometry, so multi-plant output alone does not require OPS. PlantGeom commits `f6b4c4a` and `57408a7` provide the reusable legacy-dialect, coordinate-scale, and MTG-index support. Commits `a7d0470`, `8c06fa8`, `0aa2837`, `85f1d87`, `28ba344`, and `18d4d30` provide deterministic event, snapshot, plant-summary, manifest, geometry-table, and legacy-envelope APIs. The current working tree makes completed simulated MTGs readable by collapsing integer/real occurrences of one feature to `REAL` and excluding process-local status, cache, and mesh objects; adds `GeneratedPlant`, `advance_by!`, `advance_to!`, and `generate_plant`; and adds a separate ArgParse CLI, deterministic synthetic fixture, application tests, pinned setup path, CI job, and guide. MTG remains the complete architectural-state format; OPF is geometry interchange; linked OPS bundles and relocatable application packaging are deferred. |
| Phase 10: optional Makie visualization | Complete | Commit `a0bec0d` declares Makie only as a weak dependency, adds `visualize` through `AMAPSimMakieExt`, delegates rendering to `PlantGeom.plantviz`, rebuilds geometry through the public AMAPSim bridge, proves the ordinary package loads without Makie, and passes a separate headless CairoMakie extension suite. The current working tree adds the first deterministic multi-plant WGLMakie documentation scene and a `geometry_table` fallback in the isolated Bonito docs environment. |
| Phase 11: validation, performance, docs, and release | Engineering infrastructure complete; reviewed release gates pending | The maintained Bonito v5 site now has a native landing page, task navigation, local artwork, interactive WGLMakie example with deterministic fallback, workflow, CLI, validation, performance, developer, contributor, legacy-boundary, and release-readiness documentation, plus a static-export CI gate. The release checklist records selected dependency revisions, exact package-fixture hashes, versioning contracts, scientific acceptance boundaries, clean test environments, benchmark evidence, licensing, and deployment gates. The current working tree adds schema-5 branching-order, complete local bearer-rank, physiological-age, primary-axis, and recursive lateral-axis summaries; complete Julia branch-type strata; read-only materialized OPF mesh diagnostics; a provenance-checked evaluator for predeclared calibration and holdout ensembles; twelve self-contained hashed synthetic package fixtures with exact unbranched, forced immediate Markov and semi-Markov, forced delayed, cycle-delayed, traumatic, initial-dormancy, progressive-pruning, unrealized-test, death-followed-by-total-pruning, independent two-plant, and explicitly coupled two-plant traces and complete topologies; a strict benchmark comparator that pins the reviewed baseline hash, rejects provenance or workload mismatches, and enforces only explicitly supplied relative or absolute limits; explicit future-version rejection across Julia and offline readers; and a reviewed two-tier API with 25 ordinary `AMAPSim` exports and 126 expert aliases under `AMAPSim.Modeling`. The coupled case uses a coordinator-owned PlantSimEngine hard call after every globally ordered event and pins the modifier's updated-scene observations and deterministic event injection. Raw legacy OPF directly exposes only part of the physiological-age population and no ramification mechanism, so those limitations remain explicit rather than inferred. Mode-8 light-direction production is intentionally outside this release slice and belongs to a future light-interception model, not a direct PlantMeteo binding. The offline reference layer now adds strict timestamp-only MTG canonicalization and provenance-audited Rauh and Merisier promotion proposals; their 3,172,640-byte and 3,583,548-byte selected payloads pass every technical check without copying private data, completing scope review, or claiming scientific acceptance. The developed graph uses PlantSimEngine `16822f2e96ad`, PlantMeteo `b6bc3cfc257f`, HTTP 2.6.3, Reseau 1.3.4, and Bonito 5.1.1 in the documentation environment. Fresh post-change checks pass the full 2,084/2,084 TestItemRunner suite on Julia 1.10.11 and Julia 1.12.1 with HTTP 2.6.3, including 148/148 geometry-kernel assertions, 163/163 geometry-reconstruction assertions, all 34 benchmark-harness assertions, the 108/108 manifest-focused item, the 430/430 fixture item, the 11/11 fixture-ledger item, the 13/13 development-setup item, the 8/8 environment-evidence item, 56/56 package-quality assertions, 79/79 offline harness tests, the complete Bonito build, and its static-export gate across six evidence-producing workflows. Rauh matches all shared global, branching-order, bearer-rank, and directly observed physiological-age metrics, all primary rows, every lateral-axis path, and every realized lateral row while exposing 627 unrealized positions. Merisier's structural, rank, physiological-age, and lateral reports retain the documented seed-1 higher-order residual. The native mesh-summary round-trip is exact, while authentic mesh counts and bounds remain diagnostic. Approved ensemble thresholds and seeds, actual calibration and holdout runs, scope-reviewed authentic fixture promotion, lateral scientific acceptance and mesh acceptance, remote CI, approved performance thresholds and candidate comparison runs, and immutable PlantSimEngine and PlantGeom releases remain pending. |

The remaining Phase 8 and Phase 11 items are approval or external-state gates,
not missing implementation: reviewed scientific criteria and seed partitions,
private-fixture scope approval, a performance budget, remote candidate CI, and
immutable dependency releases. Do not convert exploratory evidence into an
accepted release claim, promote private fixture data, choose regression
thresholds, or publish dependency releases merely to make these rows complete.

The current working tree also closes the locally actionable metadata boundary.
`docs/assets.toml` pins every documentation asset by path and SHA-256 and
records its media type, MIT license, original repository provenance, and
redistribution statement. The static-export gate rejects missing, unregistered,
modified, path-escaping, or license-incomplete assets and requires the release
checklist to carry the current hash. Package quality independently checks the
same ledger and pins the repository URL plus the publisher-verified seven-author
AMAPSim article record, *Annals of Botany* 101(8), 1125–1138 (2008), DOI
`10.1093/aob/mcm194`. The landing page links that record directly. Authentic
fixture redistribution remains a separate approval gate.

The optional application's release boundary is now verified in its public help
and tests as well as the maintained guide. Help names only native MTG and
standalone embedded OPF 2.0, rejects calendar, thermal, physiological-age, and
phenological interpretations of `STAGE`, and states that linked OPS, legacy
output modules, and compiled plugins are unsupported. The guide links the full
legacy-command inventory and keeps same-seed C++ identity and known numerical
differences explicit. This closes the local release-notes/CLI audit without
implementing any deferred legacy interface.

The implementation-decision register in Section 10 is now reconciled with the
working tree. The explicit nine-scale MTG schema, native-versus-captured MTG
boundary, statistical-equivalence policy, algorithmic reference suite,
PlantSimEngine event-resolution coupling, shared-scene coordinator,
developmental-horizon and unit policy, ArgParse application, documentation
example, and the deliberate topology-simplification and OPS deferrals are no
longer presented as undecided implementation questions. The only scientific
decision retained as open is the exact release compatibility claim and its
predeclared calibration and holdout criteria; candidate versioning,
performance budgets, immutable dependency releases, and publication evidence
remain release decisions rather than architecture gaps.

The final mesh additions are included in a later full TestItemRunner rerun that
passes in 34.8s in the already-warm test session.

The schema-4 Merisier diagnostic makes the previously known structural
residual explicit in the geometry layer: only 96 lateral paths are common,
1,278 are legacy-only, and 1,209 are Julia-only. All 6,781 internode indexes on
the common paths pair, but their coordinate residuals remain too large for an
accepted tolerance.

The refreshed Bonito v5 documentation graph uses the recorded local
PlantSimEngine and PlantMeteo `main` revisions and currently resolves Bonito
5.1.1, HTTP 2.6.3, Reseau 1.3.4, and Documenter 1.17.0. Bonito's optional
precompile workload still calls HTTP's removed `serve_task` field, so the
isolated docs project disables only the Bonito and WGLMakie PrecompileTools
workloads before loading both packages and passing the complete interactive
static build. Reseau 1.3.4's bundled TLS precompile certificate has also
expired; the local validation environment and CI retain every non-TLS Reseau
workload and skip only that upstream TLS fixture. Bonito and WGLMakie remain
docs-only dependencies; the package project retains only its Makie weak
dependency and adds no HTTP constraint for documentation.

The current package-quality contract passes all 35 assertions. PlantMeteo
remains transitive through PlantSimEngine while its selected local checkout is
developed in the resolved graph; docs isolation and preference assertions pass, and Makie remains
unloaded in the core test process. The final quality result comes from a
Kaimon-controlled ordinary-stdio subprocess, so Aqua's ambiguity, piracy,
persistent-task, dependency, and compatibility checks run without the
capture-file-descriptor artifact seen in an earlier shared-console call.

## 3. Legacy repository analysis

### 3.1 Repository organization

The legacy tree is a C++ and Autotools project. The important directories are:

| Directory | Responsibility |
| --- | --- |
| `src/VitisCore` | Discrete-event scheduler, processes, plants, topology, geometry abstractions, random utilities, and plugin infrastructure. |
| `src/VitisModels/AmapSimMod` | AMAPSim parameter parsing, bud growth, branching, pruning, branch topology, and AMAP geometry. This is the core porting target. |
| `src/VitisPlugins` | Output formats and generic dynamic plugins. |
| `src/AmapSimPlugins` | Optional AMAPSim processes such as light, wind, biomechanical, physiological, pruning, root, and palm-related modules. |
| `src/MIRScript` | Scene/script handling and additional orchestration. |
| `html` | Generated Doxygen documentation. It is extensive as an API listing but is not a maintained tutorial or validation suite. |
| `libs` and bundled source trees | Vendored or built third-party libraries and historical build artifacts. |

The build uses Autotools, libtool, dynamically loaded modules, and a monolithic `gaspp` executable linked to `VitisCore`, `AmapSimMod`, and `MIRScript`.

The main source map for the port is:

| Legacy source | Behavior to port or replace |
| --- | --- |
| `src/gaspp.cpp` | CLI, scene orchestration, seeding, output selection, and simulation horizon. |
| `src/VitisCore/scheduler.cpp`, `Include/scheduler.h`, and `Include/event.h` | Event ordering, process scheduling, signaling, and time progression. |
| `src/VitisCore/mersenne.cpp`, `randomFct.cpp`, and their headers | Random stream and stochastic helper laws. |
| `src/VitisModels/AmapSimMod/AmapSimParamFile.cpp` and `AxisReference.cpp` | Version-2 parameter parsing, interpolation, lookup, and serialization. |
| `src/VitisModels/AmapSimMod/Include/corresp.h` | Positional parameter-index specification. |
| `src/VitisModels/AmapSimMod/PlantAMAP.cpp` and `BrancAMAP.cpp` | Plant initialization and branch topology. |
| `src/VitisModels/AmapSimMod/Bud.cpp` | Bud event lifecycle, end, death, and pruning orchestration. |
| `src/VitisModels/AmapSimMod/GrowthEngineAMAP.cpp` | Apical growth, growth units, cycles, tests, dormancy, mortality, and vigor aging. |
| `src/VitisModels/AmapSimMod/RamifEngineAMAP.cpp` | Lateral-production state, branching modes, child-bud creation, and scheduling. |
| `src/VitisModels/AmapSimMod/GeomBrancAMAP.cpp` | Axis and internode geometry rules. |
| `src/VitisModels/AmapSimMod/SimplifTopoAMAP.cpp` | Optional legacy topology simplification. |
| `src/VitisPlugins/OutputMtgAmapsim` and `OutputLineTreeAmapsim` | Reference output semantics and conversion targets. |

### 3.2 Inputs and invocation

The main entry point is `thevitisnew/src/gaspp.cpp`. Its basic command is:

```text
gaspp plant age [seed] [options]
```

Important options include:

- geometry and topology simplification;
- a topology grouping threshold;
- LineTree, OPF, MTG, NatFX, or custom output plugins;
- output steps and output base name;
- optional processing modules and module data;
- plant translations and a non-zero simulation start time.

The official command-line page sharpens this contract:

- `-s` selects geometric output simplification from 0 to 4, with default 1;
- `-S` selects topological computation simplification from 0 to 3, with default 0, and `-delta` supplies the birth-date threshold used to form simplified classes;
- `-g`, `-gl`, `-a`, and `-n` select LineTree, OPF, MTG, and NatFX output respectively, with an optional cadence appended to the flag and final-age-only output by default;
- `-o` requires a complete output prefix without an extension; documented outputs follow `<prefix>_<age>_<seed>.<extension>`;
- a run with no output flag performs the simulation without writing an architectural output;
- `-c` and `-e` load an external module and its private configuration, while `-fo` and `-fs` select a custom output module and cadence;
- `-begin`, `-posx`, `-posy`, and `-posz` set the absolute start time and plant location, and `-swap` changes binary byte order.

If `plant` is given as a simple name, the legacy runner resolves a `.cfg` file that locates the parameter file; a complete `.fpa` path bypasses that indirection. The reference runner should always record which form was used and hash both `.cfg` and `.fpa` inputs when applicable.

With one positional argument, `gaspp` reads a text scene file. Each non-comment line can contain another `gaspp` invocation or a `MIRScript` command. The official guide states that all plant commands in a scene use the same scheduler, so the legacy semantics are simultaneous chronological growth rather than a sequence of complete single-plant simulations. This matters only when a module can observe or modify more than one plant, but it is an explicit compatibility requirement for future competition models.

The plant argument ultimately selects an AMAPSim parameter file. `AxisReference::readAxis` requires the first line:

```text
#AMAPSIM parameter file Version 2
```

The format is positional rather than self-describing. It contains:

- plant-level scalar settings, including maximum age, initial physiological age, initial orientation, initial length, lateral production count, and initial diameter;
- approximately 127 base parameter functions;
- approximately 120 additional functions for every lateral-production type;
- two hard-coded production zones in several branching laws;
- one-dimensional functions and two-dimensional surfaces indexed by position and physiological age;
- either stepwise or linear interpolation, with endpoint clamping.

The parameter indices are declared in `corresp.h`. They cover growth-unit counts and rhythms, vigor transitions, dormancy, prolepsy, topology counting units, sympodial development, polycyclism, preformation and neoformation, survival, organ dimensions and angles, geometry, lateral-production rules, and Markov or semi-Markov branching parameters.

No `.fpa`, `.cfg`, or `.headeropf` reference input was found in the SVN checkout itself. AMAPStudio provides a separate set of valid version-2 inputs and associated resources, described in Section 3.8.

### 3.3 Outputs

The output manager loads format plugins dynamically. The main architectural outputs are:

| Format | Legacy content | Julia use |
| --- | --- | --- |
| MTG | Branches, growth units, topology links, development step, death state, physiological ages, organ lengths, widths, and optional ring widths | Primary topology reference after validating compatibility with MultiScaleTreeGraph's reader. |
| LineTree | Binary `.lig`, branch relation `.brc`, and metadata `.inf` files with transforms, diameters, symbols, branching relations, parameter identity, bounding box, and seed | Secondary topology and geometry reference; requires a dedicated reader or conversion harness. |
| OPF | Plant geometry plus a copied `.headeropf` definition | Geometry reference and potential direct PlantGeom interoperability. |
| NatFX | Alternative line-tree output | Defer unless a reference dataset relies on it. |
| Custom plugin | User-selected dynamic output | Replace with ordinary Julia functions, Tables-compatible output, or package extensions. |

The MTG exporter documents `DEATH` as 0 for a living growing axis, 1 for a living axis that has ended, and 2 for a dead axis. Physiological age, length, and width are exported in up to four indexed columns.

The SVN checkout has no runnable `gaspp` binary: `thevitisnew/bin` is empty, and its only top-level shared object cannot serve as the simulator. The AMAPStudio installation supplies both 32-bit and 64-bit Linux `gaspp` executables, matching shared libraries, and the MTG, LineTree, and OPF plugins. These binaries are not native macOS executables, so reference generation should run the 64-bit Linux bundle in a pinned `linux/amd64` Docker environment.

### 3.4 Dependencies

The top-level README lists only `libxml2`, but the actual dependency surface is larger:

- C++ standard library and mathematical functions;
- Autotools, libtool, and a C/C++ toolchain;
- `libxml2` and historical `libxml++` code;
- dynamic loading through `dl`;
- OpenMP through `gomp`;
- zlib and other bundled libraries;
- plugin-specific dependencies, including alternate XML readers and graphical or biomechanical stacks.

The Julia core should not reproduce the legacy plugin loader or vendored libraries. Package composition and Julia extensions should replace those mechanisms.

### 3.5 Main algorithms

#### Discrete-event execution

`Scheduler` owns a priority queue of `VProcess` events. Events are ordered by virtual time, numeric priority, and stable process identity. A bud reschedules itself at a fractional future time determined by its current growth rhythm. This is not a fixed daily cellular automaton.

Each plant owns its own random state and starts by creating a main branch, an apical bud, and the first scheduled event. The legacy implementation uses a custom Mersenne Twister and helper laws, so both random-number conversion and draw order affect exact seeded topology.

The reference paper presents the conceptual order within a plastochron as apical-growth tests for the current virtual buds, branching that adds lateral buds, and then physiological-age transition tests for the next step. The inspected C++ source generalizes this into fractional scheduled events, but the published order remains a useful invariant to test inside each bud event. If the paper and source differ, record the difference and follow the selected executable/source revision for numerical parity.

#### Bud state and apical development

`Bud` is a scheduled process containing references to its branch, growth and branching engines, birth and next-event times, end and death flags, ramification type, order, and pruning state.

Its growth state contains, among other values:

- current and reference physiological age;
- current rhythm;
- current growth-unit, cycle, zone, and test position;
- maximum growth-unit, cycle, and test counts;
- dormancy and differentiation stocks;
- immediate-branching state.

At an event, the bud may:

1. finish an initial proleptic sleep;
2. start or continue a growth unit;
3. select the number of cycles and preformed or neoformed positions;
4. create a test position and possibly a realized internode;
5. test mortality and the end of the current growth unit or axis;
6. update vigor after a residence duration using a semi-Markov transition law;
7. trigger branching at relevant boundaries;
8. compute and schedule the next event.

Growth-unit duration is derived from the bud rhythm and a parameterized local rhythm. Time per test position is the growth-unit duration divided by its number of tests.

Physiological-age transitions sample a residence duration and then one of up to five transition frequencies. A signed jump encodes relative versus absolute semantics, and the implementation prevents the reference vigor from decreasing.

The reference paper characterizes this as an oriented left-to-right finite-state automaton. Its state occupancy duration follows a binomial law and transient probabilities choose the jump between physiological-age steps. This supports keeping the state machine explicit in AMAPSim rather than delegating it to a generic Markov package.

Dormancy and proleptic delay use binomial, negative-binomial, and geometric-like laws. Polycyclism uses a two-state Markov step followed by a categorical choice of cycle count. Preformed internode counts and neoformed zones use shifted stochastic distributions.

#### Branching

Branching is evaluated for each lateral-production type in a strict order that distinguishes immediate, delayed, cycle-delayed, traumatic, and reiterative behavior. Every lateral-production type can select Markov or semi-Markov rules for several ramification modes.

The branching engine uses:

- basal or apical production-zone direction;
- axis, growth-unit, cycle, test, or internode counting bases;
- per-lateral-production state stored at the current position;
- boundary-dependent resets;
- transition probabilities or semi-Markov residence stocks;
- axillary occurrence, whorl size, branch nature, and order limits;
- branch-type-specific vigor and rhythm jumps.

When a branch is emitted, the code forks topology at the current internode, creates a new branch and bud, computes the starting physiological age and rhythm, and schedules the bud with a stable lower execution priority than the creating bud.

#### Death and pruning

A bud can end because of mortality, maximum physiological age, or maximum growth-unit count. A dead or completed axis is rescheduled for pruning after a parameterized delay. Pruning can progressively remove a sampled part of the branch or remove the complete branch. Traumatic branching may be evaluated before removal.

#### Topology and geometry

The published botanical decomposition is `Axis -> AnnualShoot -> GrowthUnit -> Zone -> Internode`. It describes an annual shoot as containing up to five growth units and a growth unit as containing up to two zones, typically preformed and neoformed. The inspected implementation additionally represents cycles, test positions, and buds. A failed test may still create a test-position node without an internode, so absence of an internode must not collapse the developmental index. The published maxima should be checked against the selected version-2 parser and parameter sets before they are enforced as Julia validation limits.

Geometry is derived after or alongside topology. The geometry engine computes tapered axes and internodes from length, diameter, insertion angle, phyllotaxy, sympody, deviation, bending, straightening, randomization, and local transformations. The reference paper also states that dimensions can vary with chronological age, physiological age, and position on the annual shoot. Geometry does not determine developmental state in the default core model; topology-to-geometry feedback is an external-module capability.

Topology and geometry simplification are optional output/performance behaviors. They should not be mixed into the first reference kernel because they can erase state needed for comparison.

The presentation describes topological factorization by branch class, with a signature based on physiological age and chronological age and one shared instance per class. The command-line `-delta` threshold groups nearby birth dates for this purpose. Treat that as the intended simplification semantics, but confirm the exact signature and sharing behavior in `SimplifTopoAMAP.cpp` before implementing it.

### 3.6 Tests and documentation

No maintained automated test suite was found in the legacy checkout. There are configure probes, assertions, example executables, and generated Doxygen pages, but no regression fixtures or commands that establish expected simulations. `src/example.cpp` and the axis example are usage examples rather than tests.

The generated Doxygen documentation is useful for tracing classes and call relationships. The official site supplies a reference paper, five presentation parts, a command-line page, a Linux installation guide, and short tool descriptions. Together they are useful for model intent, user workflows, and cross-checking source interpretation. They do not replace the C++ source for revision-specific behavior, and they do not provide a complete positional `.fpa` reference or a maintained validation suite.

The Julia package now contains the typed version-2 parameter system,
stochastic kernels, private per-plant event queues, the PlantSimEngine
lifecycle model and multi-plant coordinator, the explicit MTG hierarchy, live
apical development through mortality, immediate Markov and semi-Markov child
branches, MTG I/O, event tables, and focused user and developer documentation.
The external `reference/legacy/` capture harness is committed but deliberately
remains outside `Pkg.test()`. The current hermetic suite has 776 passing
assertions; the phase table above and the feature traceability records, rather
than this legacy-repository analysis, are the source of truth for ongoing
progress.

### 3.7 Plan tracking and traceability

This file should remain an implementation guide rather than becoming an unstructured activity log. Maintain two compact tracking tables as work starts:

1. a phase-status table with `not started`, `in progress`, `blocked`, or `complete`, the current branch or commit, and the evidence that satisfies the exit test;
2. a legacy-feature traceability matrix mapping each source behavior or parameter group to its Julia implementation, deterministic tests, reference tests, documentation page, compatibility level, and known differences.

The traceability matrix is particularly important for the positional parameter format and its hundreds of indexed functions. It should eventually move to maintained developer documentation, while this temporary file keeps only phase-level status. Update the repository-state table when a referenced branch, commit, or untracked artifact changes so historical inspection state is not mistaken for the current implementation state.

### 3.8 AMAPStudio reference assets

The AMAPStudio installation substantially reduces the reference-data gap. The following assets are locally available:

| Asset | Local evidence | Intended use |
| --- | --- | --- |
| Reference executable | `AMAPSTUDIO/ext/linux64/gaspp`, an x86-64 Linux executable | Run the original simulator through Docker on macOS. Prefer this over the 32-bit Linux and Windows binaries. |
| Core runtime | `libVitisCore.so`, `libAmapSimMod.so`, `libMIRScript.so`, and bundled compatibility libraries under `ext/linux64` | Supply the dynamic runtime through an explicit `LD_LIBRARY_PATH`. |
| Output plugins | `libOutputMtgAmapsim.so`, `libOutputLineTreeAmapsim.so`, and `libOutputOpf.so` | Generate topology, LineTree, and OPF outputs from the same reference run. |
| Installed parameter sets | `data/amapsim/1pinewnewV28.fpa`, `Eucapf1.fpa`, `eucapf2.fpa`, and `merisier.fpa` | Exercise contrasting parameter configurations. All identify themselves as version-2 AMAPSim parameter files. |
| Complete sample bundles | `AMAPSTUDIO-source/jeeb/trunk/samples/amapsim/Merisier` and `samples/amapsim/mod_Rauh.*` | Start reference runs from a directory already containing `.fpa`, `.cfg` where applicable, `.dta`, `.fca`, `.headeropf`, and `.smb` resources. |
| Archived outputs | Examples include `samples/opf/mod_Rauh_14.opf`, `samples/mtg/merisier_20_1-1.mtg`, `samples/lines/Eucapf1Plante_09.lig`, and pine LineTree triplets | Use as orientation and format fixtures. Do not treat them as exact simulation goldens until their command, seed, age, and input provenance are established. |
| Launcher behavior | `src/jeeb/simeo/module/amapsim/model/GasppLauncher.java` and `SimItem.java` | Documents the command construction, working-directory requirement, resource copying, options `-g`, `-gl`, and `-a`, output prefix, and OPF loading. |

The Java launcher supports Linux and Windows, not macOS. It invokes `gaspp` with the parameter path, age, seed, selected output flags, and `-o<output-prefix>`, while using the parameter file's directory as the working directory. The Docker harness should reproduce this contract directly rather than attempting to run the AMAPStudio GUI.

The AMAPStudio integration also warns that `gaspp` may return status 1 after an otherwise successful run. The reference harness must always record the raw exit status and validate success from the expected outputs and logs; it must not silently translate every status 1 into success.

No dedicated field-by-field AMAPSim parameter manual was found in the AMAPStudio trees or on the public documentation page. The remaining external requests are therefore the version-2 parameter reference, known validation cases with recorded commands and seeds, and build provenance for the bundled executable.

## 4. Proposed Julia architecture

### 4.1 Design decision: preserve the event model

The reference algorithm should not initially be approximated with a very small fixed PlantSimEngine timestep. The recommended design is:

1. one independent AMAPSim state, random stream, and stable event queue per plant;
2. one explicit status object per active bud;
3. an MTG-backed PlantSimEngine `CompositeModel` for plant structure and status binding;
4. a plant-level `ArchitectureDevelopment` application that processes all bud events up to the current requested horizon;
5. pure, separately tested functions for vigor, growth, branching, mortality, and pruning transitions;
6. PlantSimEngine lifecycle operations for adding and removing MTG objects;
7. PlantGeom operations for turning simulated structural attributes into geometry.

Use `DataStructures.PriorityQueue` for the event queue instead of implementing a heap. Each event should have a unique `EventID` key and a priority tuple `(time, legacy_priority, sequence)`. The monotonic sequence makes equal-time and equal-priority ordering deterministic because queue stability must not be inferred from the container implementation. AMAPSim remains responsible for event semantics, cancellation, rescheduling, and bud lookup; DataStructures supplies only the generic queue mechanics.

This design preserves fractional legacy time, tie-breaking, and one plant-wide random draw order. It also avoids depending on the iteration order of a `Many(:Bud)` PlantSimEngine application, which would otherwise make seeded results fragile.

The outer PlantSimEngine timeline remains useful for output times, environment sampling, and coupling to other models. At an outer step ending at time `t`, the architecture application advances its internal queue through all events with event time less than or equal to `t`.

Per-plant queues are appropriate for the uncoupled structural kernel and keep random streams isolated, but the official scene documentation establishes a shared-scheduler contract for interacting plants. When any PlantSimEngine model can inspect or change several plants, a scene-level coordinator repeatedly selects the globally earliest pending plant event and advances events in chronological order. Models that require event-resolution feedback are declared as coordinator-owned PlantSimEngine hard calls: each runs after one event has updated the scene and before the next global event is selected. Do not claim parity for competition or other coupled scenes based only on independently advancing every plant to the end of an outer timestep.

### 4.2 PlantSimEngine mapping

Use the current multi-plant API rather than historical `ModelMapping` or `MultiScaleModel` interfaces:

| AMAPSim need | PlantSimEngine mechanism |
| --- | --- |
| Whole scene and several independent plants | `CompositeModel`, `Object`, object instances, and scene or plant selectors |
| Application declaration | `ModelSpec(...; on=..., inputs=..., calls=..., every=...)` |
| Stateful organs | `Status` attached to MTG-adapted objects |
| Model kernel | `run!(model, status, environment, constants, context)` |
| Dynamic growth | `add_organ!` and PlantGeom's PlantSimEngine-aware `emit_internode!`, `emit_leaf!`, and `emit_phytomer!` |
| Death and pruning | `remove_object!` with recursive removal only after the AMAPSim pruning decision |
| Moving or correcting structure | `reparent_object!`, `move_object!`, and `update_geometry!` when needed |
| Environment coupling | PlantSimEngine environment bindings backed by PlantMeteo |
| Diagnostics | schedule, binding, call, and output explanation helpers |

Lifecycle changes made inside a model kernel are refreshed after the application that made the change. A new object may participate in later applications in the same outer timestep, but not in the application currently running. The AMAPSim controller therefore must continue newly scheduled AMAPSim events itself rather than expecting a new bud application to run immediately. A focused lifecycle regression test must confirm this behavior against the exact PlantSimEngine revision selected for development.

Model structs should contain immutable configuration and parameter references. Mutable simulation state, random state, event queues, counters, and bud states belong in per-plant or per-object statuses so several plants and simulations can safely reuse the same model definition.

The published external-module interface provides a compatibility checklist, not an API that should be copied literally:

| Historical capability | Julia mapping |
| --- | --- |
| Modify parameter values at initialization, over time, or for a local plant component | Context-aware AMAPSim parameter lookup plus explicit PlantSimEngine inputs or environment bindings; never mutate the shared base parameter set. |
| Insert synchronized external events | PlantSimEngine calls at the outer level and explicit events in the AMAPSim queue only when sub-step timing is required. |
| Observe component creation and removal | PlantSimEngine lifecycle operations and lifecycle-aware models. |
| Attach module-owned values such as biomass, ring diameter, or crown membership | Typed status or MTG attributes owned by the corresponding model. |
| Inspect or alter topology for pruning, damage, or competition | MultiScaleTreeGraph traversal followed by PlantSimEngine lifecycle mutations. |
| Override dimensions, orientation, or organ shapes | A separate geometry model using PlantGeom. |
| Export a selected level of botanical detail | Tables-compatible summaries and MTG or OPF output functions, without a dynamic output-plugin loader. |

The presentations describe hooks at component creation, parameter lookup, geometry computation, and user-selected event times. PlantSimEngine composition should preserve those scientific extension points while replacing dynamic shared-library callbacks with typed Julia model interfaces.

### 4.3 MultiScaleTreeGraph schema

Start with a schema spike before fixing numerical MTG scales. The logical node kinds should be:

| Logical kind | Purpose |
| --- | --- |
| `Scene` | Shared container and plant positions. |
| `Plant` | Owns parameters, seed, random state, event queue, time, and counters. |
| `Axis` | Corresponds to a legacy branch and stores order, nature, birth, end, and death state. |
| `AnnualShoot` | Preserves the published axis decomposition and annual-shoot boundaries when they are meaningful for the parameter set. |
| `GrowthUnit` | Preserves growth-unit boundaries and exported topology. |
| `GrowthCycle` | Preserves polycyclism boundaries when needed for branching and trace comparison. |
| `Zone` | Marks preformed or neoformed and basal or apical production zones when these cannot be represented unambiguously as attributes. |
| `Metamer` or `TestSite` | Created for every developmental test, including failed tests; stores the realized-internode flag and branching state. |
| `Internode` | A realized structural organ with length, width, orientation, and geometry attributes. |
| `Bud` | An active or dormant automaton with vigor and next-event state. |
| `Leaf` and other organs | Optional geometry or later physiological objects attached to a realized metamer. |

Not every logical kind must have a distinct numerical MTG scale. Symbols and MTG links should follow MTG decomposition, succession, and branching semantics, while PlantSimEngine selectors use node symbols as object scales. The spike must verify:

- how axes fork from metamers;
- where the apical bud is attached;
- whether annual shoots, growth cycles, and zones are nodes or attributes;
- how failed test positions remain addressable;
- whether the produced topology round-trips through MultiScaleTreeGraph's MTG writer and reader;
- whether PlantGeom's geometry reconstruction sees the expected parent and continuation links.

IDs must be monotonic and stable. Reference comparisons should never depend on Julia object addresses or dictionary iteration.

### 4.4 Proposed AMAPSim modules and types

Suggested source layout:

```text
src/
  AMAPSim.jl
  api/
    parameters.jl
    construction.jl
    simulation.jl
    outputs.jl
    visualization.jl
  parameters/
    types.jl
    interpolation.jl
    legacy_fpa.jl
    validation.jl
  stochastic/
    sampling.jl
    standard_sampling.jl
    legacy_sampling.jl
  topology/
    schema.jl
    construction.jl
    signatures.jl
  development/
    state.jl
    event_queue.jl
    growth.jl
    differentiation.jl
    branching.jl
    mortality.jl
    pruning.jl
  models/
    architecture_development.jl
    geometry_development.jl
  geometry/
    attributes.jl
    plantgeom.jl
  outputs/
    tables.jl
    mtg.jl
    opf.jl
    traces.jl
ext/
  AMAPSimMakieExt.jl
app/
  Project.toml
  src/
    AMAPSimApp.jl
```

Core types should include:

- typed one-dimensional curves and physiological-age surfaces with explicit interpolation modes;
- grouped parameter structs named by botanical meaning, plus a lossless legacy-index representation during parser validation;
- `BudState`, `AxisState`, and per-lateral-production `BranchingState`;
- `PlantDevelopmentState` containing time, seed, RNG, stable ID counters, and queue;
- `BudEvent` and a narrow `BudEventQueue` wrapper around `DataStructures.PriorityQueue`;
- an abstract sampling policy with `StandardSampling` and, when justified by the reference requirements, `LegacySampling` implementations;
- event and snapshot trace records for validation;
- an `ArchitectureDevelopment` PlantSimEngine model;
- a separate `GeometryDevelopment` model or geometry service;
- a small result or view type only if it adds a stable convenience boundary over PlantSimEngine's `Simulation`, MTG, and output APIs.

Avoid exposing the historical numeric parameter indices as the primary Julia API. Parse them losslessly, validate them, and convert them to named grouped structs. Preserve the original values and source metadata so a normalized parameter set can be traced back to its `.fpa` file.

Use `Interpolations.jl` behind the AMAPSim curve types for irregular-grid linear interpolation, previous-neighbor step interpolation, and endpoint clamping. AMAPSim wrappers must preserve the legacy position offsets, interpolation flags, source values, and provenance. The physiological-age surfaces can be ragged, so they should be represented as age-indexed one-dimensional interpolants with the outer interpolation between age levels implemented by AMAPSim. If reference tests expose a boundary or rounding mismatch, keep the package-backed normal path and implement the discrepant legacy behavior only in the compatibility path.

### 4.5 Pure developmental kernels

The following functions should be implemented as deterministic transformations given explicit state, parameters, and random draws:

- interpolate a positional or physiological-age parameter;
- compute growth-unit duration and next event time;
- sample dormancy and proleptic delay;
- sample cycle count, preformed positions, and neoformed positions;
- update physiological-age residence stock and transition;
- realize or reject a test position;
- evaluate survival and axis termination;
- advance Markov and semi-Markov branching state;
- compute a new bud's initial vigor and rhythm;
- sample whorl size and axillary occurrence;
- schedule a child bud with stable priority;
- compute progressive or total pruning.

The orchestration layer may mutate MTG and statuses, but the botanical decisions should remain callable without PlantSimEngine. This separation makes the old formulas testable before dynamic topology is involved and provides a narrow place to diagnose reference differences.

Do not add a general Markov-chain or state-machine package. The legacy helpers are small two-state or short categorical transitions, while the scientifically meaningful behavior is AMAPSim-specific: probabilities depend on physiological age, position, branching type, topology boundaries, and parameter functions, and semi-Markov behavior adds a residence counter before topology-changing actions. Implement explicit `advance_markov` and `advance_semimarkov` kernels over typed AMAPSim state so transition semantics and random draw consumption remain visible in tests.

### 4.6 Random-number and sampling strategy

Make statistical equivalence the primary implementation target, consistent with the requirement for approximately the same results. `StandardSampling` should use `Distributions.jl` for standard Bernoulli, binomial, negative-binomial, and categorical laws rather than reimplementing them. AMAPSim should still compute botanical probabilities, deterministic edge cases, shifts, and state transitions explicitly.

Keep exact legacy draw compatibility as a separate, evidence-driven policy:

1. `StandardSampling` uses an explicit Julia `AbstractRNG` and `Distributions.jl`. This is the default scientific implementation and is validated with deterministic edge cases and stochastic ensembles.
2. `LegacySampling` is implemented only if the acquired reference fixtures require same-seed event traces. It ports the legacy generator, floating-point conversion, per-trial binomial behavior, inverse-CDF negative-binomial helper, deterministic no-draw branches, and exact draw order.

The public API should accept an RNG object or seed. A single plant-level RNG must be used because the reference draws from a plant stream while events are processed in scheduler order. Multi-plant runs should have independent derived streams whose derivation is recorded.

Use `StableRNGs.jl` in the test environment for stable synthetic tests, not as an implicit scientific default. Julia's standard RNG and higher-level distribution algorithms may evolve, so published simulations must record the Julia version, package manifest, RNG type, seed, parameter hashes, and relevant output hashes. Do not infer legacy parity from matching Mersenne Twister names alone.

### 4.7 Geometry and PlantGeom

Keep topology and geometry as separate validation layers:

1. the architecture kernel emits topological nodes and geometric attributes such as length, diameter, insertion angle, phyllotaxy, azimuth, sympodial state, and bending parameters;
2. PlantGeom constructs or rebuilds meshes and transformations from those attributes;
3. geometry is updated only after the corresponding structural event or in a batch at an output boundary.

Prefer existing PlantGeom capabilities:

- `emit_internode!`, `emit_leaf!`, and `emit_phytomer!` for MTG plus PlantSimEngine lifecycle creation;
- `ExtrudedTubeGeometry` and geometry-from-attributes functions for axes and internodes;
- `rebuild_geometry!`, `grow_length!`, and `grow_width!` for later continuous growth;
- `plantviz` for rendering the resulting MTG.

The first validated geometry should use simple tapered internodes and deterministic transformations. Add sympody, mechanical bending, stochastic deviation, crowns, leaves, and specialized organ prototypes only after the topology and basic dimensions match the reference.

### 4.8 Makie extension

Makie must not appear in AMAPSim's `[deps]`. If AMAPSim defines package-specific plotting methods, add Makie only as a weak dependency and extension:

```toml
[weakdeps]
Makie = "ee78f7c6-11fb-53f2-987a-cfe4a2b5a57a"

[extensions]
AMAPSimMakieExt = "Makie"
```

The core result is an ordinary MTG that can already be rendered by `PlantGeom.plantviz` after a Makie backend is loaded. Add `AMAPSimMakieExt` only when AMAPSim owns a result or wrapper type that benefits from convenience methods such as `plantviz(::AMAPSimulationResult)`. The extension must delegate mesh rendering to PlantGeom. PlantGeom already keeps its own Makie support in `PlantGeomMakie`, so AMAPSim must not duplicate its mesh-merging or rendering code. A backend such as GLMakie or CairoMakie belongs in examples, documentation, or the test environment, not the core package.

### 4.9 PlantMeteo and later model coupling

The historical architecture kernel is not intrinsically weather-driven. PlantMeteo should initially provide:

- an optional simulation calendar and time axis;
- environment tables and atmosphere objects for models that need them;
- consistent sampling when an AMAPSim event occurs between outer output steps;
- future inputs for light, wind, temperature, or stress effects.

Do not add a weather dependency to bud vigor merely to use PlantMeteo. Environment variables should enter only through explicitly documented biological processes. Later light or wind integrations should use PlantSimEngine environment bindings and the appropriate generic packages rather than porting the old plugin mechanism.

The historical documentation distinguishes three scopes for parameter effects: a site effect applied at initialization, a time-varying climate effect, and a local effect that can differ between physiologically equivalent buds. Preserve this distinction in the Julia API by making parameter evaluation accept an explicit context containing plant, target component, event time, and available environment. The first kernel can return the immutable base `.fpa` value, while later PlantSimEngine models provide typed modifiers. This prevents environmental coupling from becoming hidden global parameter mutation.

PlantMeteo should be present in the developed integration environment from the start, but it does not need to be a hard AMAPSim dependency until AMAPSim directly imports its types or defines package-specific weather coupling. Prefer PlantSimEngine's generic environment bindings when no AMAPSim-specific adapter is needed.

### 4.10 Public API and application boundary

The core public API should make the common workflow short while keeping the PlantSimEngine composition layer available to advanced users. Exact names should be confirmed with small executable prototypes, but the intended capabilities are:

```julia
parameters = read_parameters("species.fpa")
plant = generate_plant(parameters; stage=20, seed=1)
write_plant("plant.mtg", plant)
build_geometry!(plant; parameters)
write_plant("plant.opf", plant)
visualize(plant)
```

The high-level surface should provide:

- `read_parameters(path)` for legacy `.fpa` files, with typed validation errors and source provenance;
- typed constructors for programmatic or normalized Julia parameter sets;
- `build_model(...)` or an equivalent constructor returning the composable PlantSimEngine `CompositeModel` for one or several plants;
- `generate_plant(parameters; stage, seed, position, ...)` as the one-call path that initializes, runs, and returns a result from which the MTG, PlantSimEngine simulation, traces, and geometry attributes can be obtained;
- ordinary PlantSimEngine `run!`, `step!`, and `continue!` workflows for users who need coupling, output routing, or incremental control;
- `write_plant(path, result; format=...)` or format-dispatched methods for supported architectural outputs;
- `visualize(result; kwargs...)` as an optional convenience method loaded through the Makie extension and delegated to PlantGeom.

Do not hide the underlying `CompositeModel` or MTG behind an opaque application object. A convenience result may own metadata such as parameter provenance, seed, requested stage, and output manifest, but it should expose or contain the ordinary PlantSimEngine `Simulation` and MultiScaleTreeGraph object.

Use MTG with explicit geometry attributes as the complete restart-oriented
output because MultiScaleTreeGraph supplies its round-trip contract. The
separate geometry-interchange slice is now fixed as standalone embedded OPF
2.0 delegated to PlantGeom. AMAPSim requires reconstructed geometry for every
internode and passes `coordinate_scale=1.0` because its internal legacy lengths
are already centimetres. PlantGeom materializes procedural geometry, embeds
mesh, material, shape, topology, and primitive attributes, and preserves native
MTG IDs and sibling indices. Public `read_plant` validates the native `:Scene`
schema, and one such self-contained scene may contain several `:Plant`
subtrees. Use PlantGeom directly to inspect captured legacy OPFs whose root is
`:plant`. Multi-plant output therefore does not itself require OPS. OPS scene
bundles, linked OPFs, and separate header resources remain a later
interoperability decision for concrete multi-file workflows rather than a
requirement of the selected standalone dialect.

The command-line interface should be an optional Julia application in a separate `app/Project.toml` workspace environment, not a core dependency. Its first intended command is conceptually:

```text
amapsim PARAMETER_FILE STAGE --seed 1 --format mtg --output plant.mtg
```

It should call the same high-level library functions as Julia users, support deterministic output naming, return conventional success and failure codes, and emit a machine-readable run manifest when requested. Evaluate a small CLI parser such as ArgParse.jl against a Julia application framework such as Comonicon.jl before choosing one; do not add either to the main package. Packaging as a relocatable standalone application is a later decision after the ordinary Julia CLI is stable.

### 4.11 Developmental horizon, physical time, units, and numerical policy

The public advancement contract is resolved and is no longer an implementation
gate. AMAPSim preserves the legacy simulator's real-valued virtual developmental
coordinate. The public terms have these precise meanings:

- `development_time` is the plant-local current position on that coordinate;
- `development_increment` is the amount added during one execution of the
  PlantSimEngine architecture application;
- `advance_by!(state, increment)` advances by an amount on that coordinate;
- `advance_to!(state, target_development_time)` advances to an absolute target;
- `stage` in `generate_plant(parameters; stage=...)` and in the CLI is the
  requested legacy AMAPSim developmental horizon and is passed to
  `advance_to!`.

Here `stage` does **not** mean a bud's discrete physiological age, a calibrated
phenological stage, a calendar age, or thermal time. The initial high-level API
requires a non-negative integer `stage` to match the legacy command-line
workflow, while the lower-level advancement functions accept validated real
values so fractional internal event horizons remain representable.

The only open time question is an optional physical-time mapping. A future
coupling model may convert dates, elapsed seconds, degree-days, stress, or
another driver into `development_increment`. That conversion and its scientific
unit must be documented by the producer; it is not required to implement
`advance_by!`, `advance_to!`, `generate_plant`, matched-horizon legacy runs, or
the CLI. Do not relabel the internal coordinate as days, years, or thermal time
without evidence. Continue to record the legacy horizon and interpretation for
every captured reference case.

`ArchitectureDevelopment` consumes a real-valued `development_increment`. It
is not a number of PlantSimEngine steps or a number of bud events, and it may be
fractional. The model contract is conceptually equivalent to:

```julia
PlantSimEngine.inputs_(::ArchitectureDevelopment) = (
    development_increment=Required(Real),
)

PlantSimEngine.outputs_(::ArchitectureDevelopment) = (
    development_time=0.0,
)
```

For a constant progression rate, the scenario initializes `development_increment` in the plant `Status`. For dynamic progression, another PlantSimEngine model may produce the same variable from temperature, thermal time, stress, phenology, or another process, and an ordinary `ModelSpec(...; inputs=...)` binding supplies it to `ArchitectureDevelopment`. Keep the input required so coupled workflows choose their progression rate explicitly. A convenience generator may advance directly to its requested `stage` and therefore does not need to invent a per-step default.

The pure architecture API should expose both `advance_by!(state, increment)` and `advance_to!(state, target_development_time)`. The PlantSimEngine model uses `advance_by!`, while `generate_plant(parameters; stage=...)` uses `advance_to!`. Each advancement must:

- reject negative, non-finite, or otherwise invalid increments;
- treat zero as a valid pause in architectural development;
- compute a monotonic target from the plant's current `development_time`;
- process every queued bud event up to the target in strict chronological and priority order, even when one large increment crosses many events;
- update `development_time` only after the advancement succeeds;
- keep accumulated time and all other mutable progression state in the per-plant status rather than the shared model object.

Different plants may receive different increments in the same scene. A large increment is valid for uncoupled generation because the internal event queue preserves event order. Ordinarily scheduled PlantSimEngine models observe only the architecture published at the outer application boundary, so their coupling still requires an outer timestep fine enough for the intended interaction. Coordinated models may instead declare `after_event_calls` for the narrower case that requires every intermediate event: those manual-call-only targets observe the updated scene before the next event selection and may schedule events at the current or a later global time. Scheduling into the already processed past is rejected.

Independently of later physical-time coupling, document the legacy units for length, diameter, angle, age, and positional parameters. Decide whether validated scalar units are sufficient or whether Unitful.jl materially improves safety without obstructing legacy parity or PlantGeom interoperability. Do not add Unitful.jl by default. Keep parameter and status values generic where practical, while allowing an explicitly documented floating-point compatibility path when reference behavior requires it.

### 4.12 Package adoption decisions

Use packages for established generic mechanics and keep only botanical or legacy-specific semantics in AMAPSim:

| Concern | Package decision | Dependency level |
| --- | --- | --- |
| Simulation composition, status, lifecycle, and outer time | PlantSimEngine | Core dependency, developed path |
| Multiscale plant topology and MTG files | MultiScaleTreeGraph | Core dependency, developed path |
| Geometry construction and mesh attributes | PlantGeom | Core dependency, developed path |
| Standalone embedded OPF 2.0 read/write | PlantGeom with AMAPSim's explicit scale-one and native-schema boundary | Core dependency, developed path; do not implement another OPF parser or writer in AMAPSim |
| Event storage and priority updates | DataStructures | Core dependency |
| Standard stochastic laws | Distributions | Core dependency |
| Step and linear parameter interpolation | Interpolations | Core dependency behind AMAPSim wrappers |
| Tabular event, snapshot, and summary interfaces | Tables | Core dependency |
| Weather and environment coupling | PlantMeteo | Core developed sibling because PlantSimEngine depends on it; direct AMAPSim dependency only when AMAPSim imports its API |
| Interactive or static rendering | Makie through PlantGeom and, if needed, `AMAPSimMakieExt` | Weak dependency only |
| Stable synthetic random streams | StableRNGs | Test dependency |
| Distribution comparison | HypothesisTests and `Statistics` | Test/reference dependencies |
| Fixture serialization | CSV and/or JSON3, selected after the trace format is fixed | Test/reference dependencies |
| Quality and performance gates | Aqua and BenchmarkTools | Test/development dependencies |
| Interactive documentation and static site rendering | Documenter.jl with Bonito v5 through `Bonito.DocumenterBonito()` | Documentation dependency only; the Bonito 5.1.1, Documenter 1.17.0, and HTTP 2.6.1 spike passes, Bonito requires Julia 1.11 or newer, and it must never enter the core dependency graph |
| Optional command-line application | ArgParse.jl, selected for explicit parsing, help, and exit-code control without application-generation machinery | Separate `app/Project.toml`; never a core AMAPSim dependency |

Do not add a general Markov-chain package, a state-machine framework, Agents.jl, ConcurrentSim.jl, DiscreteEvents.jl, Graphs.jl, DifferentialEquations.jl, or DataFrames.jl to the initial kernel. These packages either duplicate responsibilities already owned by PlantSimEngine and MultiScaleTreeGraph or solve a substantially broader problem than AMAPSim needs. Revisit a candidate only when a concrete AMAPSim requirement and a focused prototype show that it reduces code or risk without obscuring reference semantics.

## 5. Development dependency policy

AMAPSim.jl should declare every package whose API it directly imports in `Project.toml`. The planned initial direct dependencies are PlantSimEngine, PlantGeom, MultiScaleTreeGraph, DataStructures, Distributions, Interpolations, and Tables, plus imported standard libraries such as Random and TOML. PlantMeteo becomes direct only when its API is imported by AMAPSim. Makie remains a weak dependency. StableRNGs, HypothesisTests, CSV or JSON3, Aqua, BenchmarkTools, and any Makie backend belong in test, reference, docs, or development environments according to their use. Bonito belongs only in `docs/Project.toml`, and the selected CLI framework belongs only in `app/Project.toml`.

During local and agent-driven development:

1. start or connect Julia processes through Kaimon; this requirement controls local development and does not make Kaimon a package or CI dependency;
2. fetch and inspect the relevant remotes, then intentionally update PlantSimEngine to the latest tested `multi-plants` commit while preserving unrelated local changes;
3. review the intended current branch for each other sibling package rather than assuming that its default branch is the integration branch;
4. use `Pkg.develop(path=...)` for PlantSimEngine, PlantMeteo `main`, PlantGeom, and MultiScaleTreeGraph in the AMAPSim package environment, and develop the same exact siblings into the docs environment before resolving Bonito;
5. verify the resolved source paths and versions from the active Julia process;
6. record branch and commit IDs in a small dependency snapshot used by reference manifests;
7. keep machine-specific path manifests out of the library repository, consistent with the existing `.gitignore`;
8. document a reproducible setup command or `dev/setup.jl` that develops configurable sibling paths;
9. do not silently pull or switch a sibling repository, especially the currently lagging MultiScaleTreeGraph checkout;
10. add explicit `[compat]` bounds as each direct dependency is introduced and test both the lower supported bound and the selected development revision.

Keep three dependency-resolution contracts distinct:

1. **Local development:** configurable `Pkg.develop(path=...)` checkouts managed through Kaimon, with no personal absolute paths committed.
2. **CI integration:** a clean checkout that resolves reproducibly without relying on the developer's filesystem. While required APIs exist only on development branches, the workflow may check out or develop exact repository tree revisions recorded in a machine-readable integration lock. It must never follow an unpinned branch head silently.
3. **Release installation:** ordinary `Pkg.add("AMAPSim")` or `Pkg.instantiate()` resolution using tagged or registered dependency versions and declared compatibility bounds. A release is blocked until the required PlantSimEngine, PlantGeom, and MultiScaleTreeGraph APIs are available from immutable versions.

The package test and documentation workflows must prove the clean CI contract. The docs environment may require Julia 1.11 or newer for Bonito v5 even while the core package continues to support Julia 1.10. The core test matrix must still exercise the declared minimum Julia version without loading Bonito.

The Phase 0 spikes on 2026-08-04 and earlier on 2026-08-06 found resolver and
precompile failures in older sibling graphs. Those results are superseded.
PlantSimEngine commit `16822f2e96ad` accepts HTTP 1 or 2, and PlantMeteo commit
`141c85e7f742` on `main` accepts HTTP 1 or 2.6. A fresh isolated Julia 1.12.1
spike develops both exact checkouts, resolves Bonito 5.1.1, Documenter 1.17.0,
and HTTP 2.6.1, loads AMAPSim, and writes a minimal static site using
`Bonito.DocumenterBonito()`.

The maintained workflow therefore adds Bonito and WGLMakie only to
`docs/Project.toml`, uses `dev/setup.jl --docs` to develop the exact sibling
revisions with `Pkg.develop`, and validates the complete static export in CI.
Do not constrain HTTP to an older patch, patch package internals, or add an
alternate Julia launch path. The tracked docs preferences only skip the two
optional workloads that enter Bonito's broken server helper; the actual
renderer and deterministic WGLMakie example remain required by the clean test.

If AMAPSim reveals a generic missing capability:

- demonstrate it with a minimal test in the owning package;
- implement it on a dedicated branch in that repository;
- run that package's tests through its required tooling;
- commit the generic change separately;
- update the AMAPSim dependency snapshot only after the upstream commit is green;
- keep AMAPSim-specific parameter names, event rules, and botanical concepts out of the generic package.

Potential generic needs to evaluate, rather than assume, are efficient batches of lifecycle additions, checkpoint-safe mutable status payloads, and event-timestamp environment sampling. An AMAPSim event scheduler should stay local unless at least one other PlantSimEngine model demonstrates the same general requirement.

## 6. Reference-equivalence strategy

Reference generation and package testing must be separated into three layers:

| Layer | Purpose | Allowed dependencies | CI status |
| --- | --- | --- | --- |
| External legacy testbed | Run the archived `gaspp` executable, capture raw evidence, and diagnose repeatability | Docker, the external AMAPStudio installation and source trees, and an explicit writable output directory | Manual and opt-in; never called by `Pkg.test()` |
| Promoted reference fixture | Preserve a reviewed input, expected output, and minimal provenance manifest independently of the executable | Immutable private fixture files with recorded hashes; large fixtures may be content-addressed artifacts | May be consumed by package tests after promotion |
| Julia package tests | Run AMAPSim.jl deterministically and compare its results with synthetic or promoted expectations | The Julia test environment and fixture files only | Hermetic CI gate; no Docker, `gaspp`, AMAPStudio path, or network requirement |

The external testbed makes the execution conditions and evidence capture reproducible. It does not make the archived executable an ordinary reproducible test dependency: the binary revision is unknown, the assets are external to the test environment, and the MTG exporter writes a wall-clock timestamp into otherwise repeatable output. Package reproducibility begins only after a fixture has been promoted across the boundary below. A promoted fixture should contain the input, the expected raw or derived output needed by the test, and a small provenance manifest; inputs and outputs without provenance are insufficient to establish what they represent.

This repository is private, so `mod_Rauh` and `Merisier` inputs and selected outputs may be retained as private test fixtures without making redistribution permission a current implementation blocker. Mark them as private reference data in their manifests. If the repository is ever made public, review or remove these fixtures before changing its visibility.

### 6.1 Required reference assets

The AMAPStudio installation already provides the executable, output plugins, several version-2 `.fpa` files, their associated resources, and archived outputs. Phase 1 should first inventory and hash these assets rather than requesting replacements.

Before claiming numerical equivalence, still establish:

- that `AMAPSTUDIO/ext/linux64/gaspp` runs successfully with its bundled shared libraries in a pinned Docker image;
- at least two self-contained parameter bundles, beginning with `mod_Rauh` and `Merisier`;
- newly generated MTG, OPF, and LineTree outputs for recorded commands, ages, and seeds;
- whether archived outputs such as `mod_Rauh_14.opf` and `merisier_20_1-1.mtg` correspond to reproducible commands;
- the exact relationship between the bundled binary and the SVN source revision, or an explicit statement that the binary revision is unknown;
- the exact private fixture subset to retain for `mod_Rauh` and `Merisier`, including which raw outputs are useful enough to justify their size;
- the parameter reference manual or equivalent expert documentation if it can be obtained.

Create reference material without modifying the SVN or AMAPStudio trees. Any minimal C++ trace instrumentation should be kept as a documented patch under `reference/legacy/` in AMAPSim.jl, with the source revision it applies to.

### 6.2 External legacy reference testbed

Maintain the narrowly scoped testbed under `reference/legacy/`. It runs the archived simulator to acquire reference evidence; it must not build, load, or modify the Julia package. Nothing under `test/runtests.jl` should invoke it, even conditionally. The testbed must:

1. pin an x86-64 Linux base image by digest and invoke Docker with `--platform=linux/amd64`;
2. mount the AMAPStudio installation and source trees read-only instead of copying proprietary binaries or inputs into the repository or image;
3. stage the selected sample bundle into an ephemeral writable container directory so legacy relative resource lookups work without writing to the host source tree;
4. set `LD_LIBRARY_PATH` explicitly to the AMAPStudio `ext/linux64` directory;
5. disable networking during reference execution, drop unnecessary capabilities, and use a read-only container filesystem except for temporary storage and the mounted output directory;
6. invoke `gaspp` directly with an explicit `.fpa` path, age, seed, `-g`, `-gl`, `-a`, and output prefix;
7. capture standard output, standard error, raw exit status, elapsed time, and the complete effective command, recognizing the documented status-1 quirk only when all expected outputs pass validation;
8. record hashes for the image, executable, every loaded or bundled library used for the run, input resources, and generated outputs;
9. record architecture, kernel, C library, container image, and Docker version information in a machine-readable case manifest;
10. run each initial case twice in fresh directories and compare hashes to establish whether the archived executable is deterministic for a fixed seed;
11. keep generated outputs outside ordinary package tests until their size, provenance, and private-fixture scope have been reviewed;
12. make case definitions data-driven so additional `.fpa`, age, seed, and output combinations do not require editing the runner.

The current `mod_Rauh` and `Merisier` captures show why this is a testbed rather than a package test. For both fixed-seed pairs, the LineTree triplet, OPF, and copied OPF header are byte-identical, while the raw MTG differs only in its first-line generation timestamp. The comparator must continue to report the raw mismatch and preserve both files. It may also create a separate derived comparison that identifies the timestamp field and proves that the remaining MTG bytes match. It must never rewrite the raw MTG or silently ignore the difference.

The first smoke case should use the complete `mod_Rauh` sample bundle, age 14, and an explicitly recorded seed, followed by a Merisier case at age 20. These choices exercise known sample resources, but their shipped OPF and MTG files must remain orientation artifacts until exact provenance is demonstrated.

The Dockerfile, runner, case definitions, and manifest schema may be committed. Exploratory manifests and complete repeated captures should remain external because they contain machine- and run-specific evidence. The private repository may contain reviewed `mod_Rauh` and `Merisier` fixture inputs and selected expected outputs, but it must not contain the AMAPStudio executable or shared libraries. A configurable `AMAPSTUDIO_ROOT` should replace personal absolute paths in committed scripts.

### 6.3 Fixture provenance and promotion boundary

Every external testbed capture should have a manifest containing:

- case name and biological purpose;
- hashes of every input and generated output;
- SVN revision and any instrumentation patch hash;
- compiler, platform, dependency versions, and build flags;
- complete command line and environment;
- seed, start time, final age, and output cadence;
- expected output filenames;
- conversion-tool version and command, if a legacy binary format is normalized.

The external testbed output is candidate evidence, not automatically a package fixture. Promote a candidate only through a separate review that verifies:

1. the input bundle is self-contained and all files required by relative lookups are present;
2. the exact `gaspp` binary, image, command, seed, and input and output hashes are recorded;
3. two fresh runs have been compared and every raw difference is either absent or precisely identified;
4. any normalization is deterministic, versioned, and produces a new derived file without modifying the raw output;
5. the input and selected expected output are small enough for the repository, or have a content-addressed artifact plan;
6. the fixture is marked `private_reference = true` when it comes from AMAPStudio;
7. the fixture has a clear test purpose and is not merely a large whole-plant snapshot that duplicates narrower tests.

Promote both authentic cases as candidates because they are complementary rather than redundant:

| Candidate | Proposed test role | Selected expected evidence |
| --- | --- | --- |
| `mod_Rauh`, age 14, seed 1 | Primary private end-to-end architecture case with a compact six-file input bundle and strong branching development | Canonical MTG for topology, selected geometry summary derived from OPF, and hashes for the complete raw LineTree, OPF, and MTG capture |
| `Merisier`, age 20, seed 1 | Contrasting private end-to-end case with a richer symbol set and different architectural behavior | Canonical MTG for topology, selected geometry summary derived from OPF, and hashes for the complete raw LineTree, OPF, and MTG capture |

The raw OPF files are tens of megabytes and the binary LineTree files add several more megabytes. Do not duplicate both repeated runs in Git. Prefer one reviewed input bundle, one selected raw reference capture if its format is directly tested, compact canonical outputs used by ordinary package tests, and hashes pointing back to the two external acquisition runs. If retaining the complete raw capture would make repository history unnecessarily large, store it as a checksum-pinned private Julia artifact while keeping the small canonical expectations in the repository.

Add freely authored synthetic parameter fixtures as a separate category. Their values should be valid and botanically possible, but they do not need to be fitted to observations or represent a named species. Label them `synthetic = true` and document that they validate algorithms, parsing, event order, and topology rather than biological realism. Use deterministic or boundary-valued probabilities where possible to force one behavior at a time, including:

1. an unbranched axis with no dormancy, mortality, or pruning;
2. one forced immediate branch;
3. one forced delayed branch;
4. one forced two-cycle growth unit;
5. one failed test position without an internode;
6. deterministic death followed by total pruning;
7. a small multi-plant case with independent seeds;
8. a coupled two-plant case with a deterministic synthetic cross-plant modifier.

A small promoted fixture should use a structure such as:

```text
test/fixtures/reference/<case-name>/
  fixture.toml
  input/
    <self-contained private-reference or synthetic inputs>
  expected/
    <raw or explicitly derived expected outputs>
```

`fixture.toml` should contain the fixture schema version, purpose, input and output hashes, source capture manifest hash, `gaspp` and image hashes when applicable, normalization tool and version, `private_reference` or `synthetic` classification, and the expected comparison mode. Large private fixtures should be stored as checksum-pinned Julia artifacts with a small index in the repository; small fixtures should be committed directly so core tests remain runnable offline.

Package reference tests then implement the reproducible direction `fixture input -> AMAPSim.jl -> actual output -> comparison with fixture expected output`. They never implement `fixture input -> gaspp` during the test run. Regenerating or promoting expected output is a manual testbed operation and a separate reviewable change.

Reference files are immutable evidence. Never edit a fixture to make a Julia failure pass. A fixture update must be reviewed as a separate provenance change with an explained reason, a new source-capture hash, and an updated normalization record when applicable.

### 6.4 Three validation levels

#### Level A: deterministic unit equivalence

Use synthetic parameter sets and controlled random draws to test individual formulas and state transitions exactly. These tests do not require a runnable legacy program once expected values have been independently recorded.

Test at least:

- AMAPSim wrappers around Interpolations for step and linear interpolation, endpoint clamping, legacy position offsets, and physiological-age interpolation;
- every parsed scalar and indexed parameter group;
- growth-unit duration and time-per-test calculations;
- the documented apical-growth, branching, then differentiation order within a bud step;
- vigor residence and signed jump semantics;
- dormancy, preformation, neoformation, polycyclism, survival, and pruning laws;
- Markov and semi-Markov branching transitions;
- starting vigor and rhythm for every branch type;
- event ordering at equal time and priority;
- stable ID allocation and queue cancellation.

#### Level B: exact seeded trace equivalence when required

If the reference requirements justify `LegacySampling`, compare one event at a time. This level is optional for the initial statistically equivalent implementation but mandatory before claiming same-seed legacy parity. The preferred normalized trace has:

- event time, priority, process ID, bud ID, and event kind;
- parent axis and attachment-site IDs;
- physiological age before and after;
- annual-shoot, growth-unit, cycle, zone, test, and internode indices;
- residence stocks and branching states;
- random draw index and normalized value where practical;
- nodes created, ended, killed, or pruned;
- next scheduled time.

Find and fix the first divergent event. Do not debug final tree differences before event traces agree.

#### Level C: statistical and structural equivalence

The reference paper states that distributions of shoots, internodes, and branch numbers are fitted from field measurements with stochastic processes. This makes ensemble-level distributions, rather than identity of one default-seed individual, the primary scientific equivalence target unless exact compatibility has been explicitly requested.

Run seed ensembles for several parameter sets and ages. Compare:

- active, ended, dead, and pruned axis counts;
- branching counts by order, branch type, physiological age, and height or rank;
- annual-shoot, growth-unit, cycle, test-site, and realized-internode counts;
- distributions of branch birth time, lifespan, and vigor;
- total and per-order length, diameter, surface, and volume;
- plant height, crown width, bounding box, and path-length distributions;
- topology signatures and parent-child relations;
- geometry point or segment distances only after topology agrees.

Use tolerances derived from the reference ensemble and biological relevance. Record means, quantiles, confidence intervals, and distribution distances, using HypothesisTests.jl where an established test matches the comparison. Keep at least one parameter set and several seeds as holdout validation cases so thresholds are not tuned against all available references.

### 6.5 Test suite structure

Suggested layout:

```text
test/
  runtests.jl
  fixtures/
    synthetic/
      <small deterministic authored cases>
    reference/
      <promoted private input/expected-output bundles>
    index.toml
  unit/
    interpolation.jl
    legacy_parameters.jl
    invalid_parameters.jl
    standard_sampling.jl
    legacy_sampling.jl
    event_queue.jl
    vigor.jl
    growth.jl
    branching.jl
    pruning.jl
    geometry_attributes.jl
  integration/
    public_api.jl
    plantsimengine_contract.jl
    diagnostics.jl
    unbranched_axis.jl
    immediate_branching.jl
    delayed_branching.jl
    polycyclic_axis.jl
    death_and_pruning.jl
    multiscale_topology.jl
    dynamic_lifecycle.jl
    stepping_and_continuation.jl
    multiple_plants.jl
    shared_scene_scheduling.jl
    mtg_output_roundtrip.jl
    output_cadence.jl
  reference/
    event_traces.jl
    topology_snapshots.jl
    stochastic_ensembles.jl
  extensions/
    makie_loading.jl
    makie_smoke.jl
  quality/
    aqua.jl
    allocations.jl
```

The files under `test/reference/` are Julia tests that consume committed or content-addressed fixtures. They must pass without Docker, the legacy executable, an `AMAPSTUDIO_ROOT`, or access to the AMAPStudio trees. The external testbed remains under `reference/legacy/` and is not included from `test/runtests.jl`. A separate manual workflow may refresh candidate captures, but it must not be a required CI check or share the package test environment.

The first deterministic integration fixtures should isolate one behavior each:

1. one unbranched, non-dormant, non-dying axis;
2. one forced immediate branch;
3. one forced delayed branch;
4. a forced two-cycle growth unit;
5. a failed test position without an internode;
6. deterministic death followed by total pruning;
7. two plants with independent seeds in a shared scene;
8. two coupled plants with interleaved events and a deterministic synthetic cross-plant modifier.

Core invariants should be tested on every simulated snapshot:

- the MTG is acyclic and every non-root node has one valid parent;
- event times never decrease and queue ties are stable;
- IDs are unique and do not change after creation;
- a child cannot predate its attachment site or parent axis;
- reference physiological age does not decrease under the legacy rules;
- test-site, internode, growth-unit, annual-shoot, and cycle counters agree with topology;
- dead or removed buds leave no executable queue entries;
- lengths and diameters are finite and non-negative;
- a repeated run with the same parameter hash and seed produces the same trace;
- one uncoupled plant's addition to a scene does not change another plant's results;
- coupled plant events are processed in globally non-decreasing time order and observe the correct preceding scene state.

Add explicit failure and isolation coverage:

- empty, truncated, shifted, overlong, non-finite, and out-of-range parameter files fail with typed errors that identify the source field or legacy index;
- empty queues, zero-event plants, boundary-valued probabilities, equal-time events, cancelled events, and requests before or after the supported stage behave deliberately;
- `inputs_`, `outputs_`, process identity, a direct `run!`, and composed `ModelSpec` behavior are tested for every PlantSimEngine model;
- `Diagnostics.explain_initialization`, applications, bindings, schedule, writers, execution plan, and output retention show the intended contract for representative scenarios;
- `step!` followed by `continue!` produces the same state and retained outputs as the equivalent uninterrupted run for the same sequence of validated `development_increment` values;
- repeated construction from the same immutable model definition does not leak RNG, queue, MTG, output, or status state between simulations;
- invalid output paths, unsupported formats, and missing internode geometry for OPF fail before partially publishing a result;
- the optional CLI translates library errors into stable non-zero exit codes and does not contain a second simulation implementation.

Makie tests should first verify extension loading and that the core package loads without Makie. Prefer deterministic mesh counts, bounds, and attributes over brittle pixel snapshots. Add at most a small image smoke test in a separate optional job.

### 6.6 Comparison formats

Expose event and snapshot records through Tables.jl. Use human-readable normalized traces and tables for diagnostics, with JSON Lines or CSV selected as test/reference serialization after comparing readability, numeric fidelity, and file size. MTG is the complete topology, state, and reconstruction interchange. Standalone embedded OPF 2.0 is the materialized geometry interchange, while normalized geometry tables remain the deterministic numeric comparison boundary. The binary `.lig` format should be decoded only if it contains reference information unavailable elsewhere.

Keep raw legacy captures external until promotion. When a raw format contains volatile metadata, such as the MTG generation timestamp, preserve the raw file and generate a separate canonical comparison artifact that removes only documented non-model fields. The converter and its tests belong in the repository; the raw and canonical hashes, converter version, and excluded fields belong in the fixture manifest.

Store large promoted reference outputs as content-addressed artifacts if repository size becomes material, but keep the fixture index, hashes, private or synthetic classification, and at least one small deterministic synthetic fixture in the repository. Core offline tests must not require downloading a large optional reference artifact.

### 6.7 CI and package-quality gates

CI should distinguish fast required checks from expensive or optional evidence:

| Job | Required behavior |
| --- | --- |
| Core package tests | Run hermetically on the minimum supported Julia version and the current stable Julia release, without Docker, Bonito, Makie, or external artifacts. |
| Integration dependency job | Resolve the exact selected sibling revisions from the integration lock and verify the current multi-package API contract. |
| Package quality | Run Aqua checks, dependency and compatibility checks, method-ambiguity checks, and doctests that do not need optional visualization. |
| Documentation | Use Julia 1.11, provision and develop the exact recorded siblings into `docs/`, build with `Bonito.DocumenterBonito()`, run doctests, and fail on broken links, missing public docstrings, missing local assets, missing serialized Bonito state, or server-backed rather than static sessions. |
| Makie extension | Use a headless backend, preferably CairoMakie for deterministic CI, and prove both that core loading excludes Makie and that extension methods become available when requested. |
| Reference tests | Consume only small committed or already available checksum-pinned fixtures; large private-artifact and ensemble jobs may be scheduled or manually dispatched. |
| CLI application | Instantiate `app/Project.toml`, test argument parsing and exit codes, and run one small end-to-end case through the public library API. |

The former placeholder micro-timing assertion around `hello_world` was removed
in Phase 0; performance coverage must use representative model operations.
Test failures must never regenerate fixtures automatically. Statistical tests
should use a fixed, reviewed seed set and acceptance regions based on effect
sizes or confidence intervals, not a single fragile p-value. Record the
ensemble size and thresholds before examining holdout results.

### 6.8 Performance and allocation policy

Define benchmarks before optimizing, with separate measurements for parameter parsing, model construction, event-queue operations, steady event processing, lifecycle refresh after organ creation, pruning, geometry construction, output materialization, and full-plant runs. Include at least a small deterministic case, a realistic single plant, and a multi-plant scene.

Each benchmark should report runtime, allocations, peak or retained memory where practical, event and node counts, Julia and dependency revisions, and output-retention mode. Establish initial baselines rather than arbitrary aspirational limits, then approve explicit regression budgets for hot kernels and full cases. Cheap allocation gates should run in development for operations expected to be allocation-stable; longer BenchmarkTools suites should run only after correctness gates pass. Do not improve performance by changing event ordering, RNG draw consumption, topology, or requested outputs.

## 7. Implementation sequence and commit checkpoints

Each phase ends with passing relevant tests and a small coherent commit. The suggested commit messages are examples, not a requirement to use these exact words.

### Phase 0: establish a reproducible development baseline

- preserve existing AMAPSim and sibling-repository changes;
- fetch and verify the remote head of PlantSimEngine's `multi-plants` branch, then select and record the latest tested commit;
- develop PlantSimEngine, PlantMeteo `main`, PlantGeom, and MultiScaleTreeGraph in the package and docs environments while keeping PlantMeteo non-direct in AMAPSim unless its API is imported;
- add DataStructures, Distributions, Interpolations, and Tables to the package environment, with test and docs dependencies kept in their own environments;
- record selected branches and commits;
- add a dev-environment setup note or script without hard-coded personal paths;
- define the machine-readable integration lock and CI strategy for exact sibling revisions;
- add `[compat]` bounds and identify which dependency versions must be tagged before an AMAPSim release;
- replace the initial `hello_world` implementation and placeholder timing test with the first real smoke API (complete);
- use a docs-specific Julia version, keep Bonito and WGLMakie out of the core project, and require both the passing `Bonito.DocumenterBonito()` build and the complete static-export gate before adopting the backend (complete, including the first deterministic interactive WGLMakie example and fallback in the current working tree);
- verify that the complete core package graph loads, then verify AMAPSim and PlantMeteo together in the integration environment;
- verify a clean CI-style instantiation that does not depend on personal paths or Kaimon internals.

Exit test: a clean Kaimon session can load the local development graph and report the expected developed paths; a separate clean CI-style environment can instantiate the pinned integration graph; the minimum-Julia core environment does not resolve Bonito; and the Julia 1.11-or-newer documentation environment builds a Bonito-rendered static site from the exact developed siblings.

Commit checkpoints:

- `chore: configure AMAPSim development dependencies` (complete as `6a212d7`);
- `chore: refresh developed dependency revisions` (complete as `43b6f8a`;
  `dev/setup.jl` and all 20 package-quality assertions pass).
- `chore: track PlantMeteo main revision` (complete as `613ec5b`; exact
  revision `141c85e7f742` on `main`, with 337/337 PlantMeteo assertions passing).

### Phase 1: establish the external reference testbed and fixture boundary

- inventory and hash the AMAPStudio Linux64 runtime, plugins, inputs, and sample outputs;
- add the pinned `linux/amd64` external testbed without vendoring AMAPStudio assets or connecting it to `Pkg.test()`;
- reproduce one `mod_Rauh` run and one `Merisier` run with explicit ages, seeds, and all three output modes;
- verify the documented `<prefix>_<age>_<seed>` naming and final-only versus periodic output cadence;
- run each case twice from fresh directories, compare every raw output hash, and identify the MTG timestamp as a volatile field without changing the raw files;
- investigate whether the shipped `mod_Rauh_14.opf` and `merisier_20_1-1.mtg` can be linked to exact commands;
- record the bundled executable's revision as unknown unless it can be tied to source evidence;
- request the parameter manual and known validation cases from AMAP if available;
- define the candidate-capture manifest and fixture-promotion schema, including hashes, private or synthetic classification, intended test purpose, and normalization provenance;
- promote reviewed private fixture subsets for both `mod_Rauh` and `Merisier`, retaining compact canonical expectations in Git and using a private content-addressed artifact for large raw files if needed;
- author the smallest feasible synthetic fixtures with valid but deliberately constructed parameter values for isolated deterministic behaviors;
- write and test a deterministic MTG or event-trace canonicalizer before promoting any output with volatile metadata;
- keep all `gaspp` execution manual and external, while package tests consume only already promoted inputs and expected outputs.

Exit test: the pinned container runs both initial cases twice; every command, input, runtime, image, raw status, and output hash is recorded; every repeat difference is identified; the AMAPStudio and SVN trees remain unchanged; and no Julia package test requires Docker or an external legacy asset. Phase 1 does not require claiming raw byte identity when the only demonstrated difference is preserved timestamp metadata.

Commit checkpoints:

- `test: add external legacy reference testbed`;
- `test: define reference fixture promotion metadata`;
- `test: add deterministic reference canonicalizer`;
- `test: add private mod_Rauh and Merisier fixtures`, after their promotion checks pass;
- `test: add synthetic deterministic parameter fixtures`.

### Phase 2: implement typed parameters and the legacy parser

Current checkpoint: commit `1ee57b6` validates the completed parser against
the read-only AMAPStudio `mod_Rauh.fpa` and `merisier.fpa` examples. Their
logical curve and surface records may cross physical lines; Rauh also contains
a duplicate curve coordinate, while Merisier contains three surfaces whose
outer interpolation source code is `2`. The inspected C++ evaluator treats
zero as previous-step and every nonzero outer code as linear, and it preserves
duplicate coordinates in source order. The Julia parser now mirrors those
behaviors without weakening the ordinary programmatic grid constructor. Rauh
parses to 473 retained legacy entries with one duplicate-position curve and
nine wrapped records; Merisier parses to 353 entries with three mode-`2`
surfaces and 81 wrapped records. Canonical write, reparse, and rewrite is
byte-stable for both external files. These files remain external validation
inputs and were not copied into the repository.

- wrap Interpolations.jl for legacy step, linear, irregular-grid, and endpoint semantics;
- implement AMAPSim's outer physiological-age interpolation for ragged surfaces;
- parse the full positional version-2 format losslessly;
- translate legacy indices into named parameter groups;
- validate counts, ranges, interpolation modes, and trailing data;
- add a normalized, documented Julia representation without dropping legacy provenance;
- expose `read_parameters(path)` and programmatic constructors with typed, source-aware validation errors;
- document every currently known parameter unit and mark unresolved units explicitly rather than guessing.

Exit test: the real file round-trips to an equivalent normalized representation and all index mappings are covered.

Commit checkpoints:

- `feat: add AMAPSim parameter interpolation`;
- `feat: parse legacy version 2 parameter files`;
- `fix: read authentic legacy parameter records` (complete as `1ee57b6`);
- `test: cover parameter validation and mapping`.

### Phase 3: implement stochastic primitives and the event queue

- implement `StandardSampling` with Distributions.jl and explicit deterministic edge cases;
- implement the stable bud event key and a `DataStructures.PriorityQueue` wrapper;
- make cancellation and rescheduling explicit;
- add distribution-property, controlled-draw, cancellation, rescheduling, and equal-time ordering tests;
- implement `LegacySampling` and its golden sequences only if Phase 1 establishes a same-seed compatibility requirement.

Exit test: standard laws pass deterministic and statistical checks, and event ordering matches the legacy `(time, priority, process identity)` contract. If legacy sampling is in scope, raw values and helper distributions also match recorded C++ results.

Commit checkpoints:

- `feat: add standard stochastic sampling`;
- `feat: add stable bud event queue`.

Optional checkpoint: `feat: add legacy-compatible sampling`.

### Phase 4: define the MTG schema and PlantSimEngine lifecycle contract

- construct a minimal scene, plant, axis, annual shoot, growth unit, test site, internode, and bud;
- confirm symbols, numerical scales, links, and round-trip behavior;
- add and remove organs from a running MTG-backed `CompositeModel`;
- verify when newly created objects join later applications;
- prototype global chronological coordination across two per-plant queues without merging their RNG state;
- define stable ID and status initialization rules;
- declare the PlantSimEngine process and implement the first `ArchitectureDevelopment` model contract with explicit `inputs_`, `outputs_`, and `run!`;
- make `development_increment` an explicit per-plant input and `development_time` per-plant state, supporting both a constant status value and a same-step value produced by another PlantSimEngine model;
- define the application selector, mutable status ownership, output routing, and any justified model traits using the resolved internal developmental-coordinate contract without assigning it an unsupported physical unit;
- validate the scenario with PlantSimEngine diagnostics and test direct model execution as well as composed execution;
- establish the high-level `build_model` boundary for one and several plants.

Exit test: a dynamic unbranched topology round-trips, lifecycle bindings refresh as expected, and a deterministic two-plant scene respects the shared-scheduler ordering contract.

Commit checkpoints:

- `feat: define the AMAPSim multiscale topology`;
- `test: cover dynamic PlantSimEngine lifecycle`.

### Phase 5: implement the unbranched apical-growth slice

Current checkpoints: commit `7cc58c5` implements and tests the pure growth-unit
timing, polycyclism, shifted-count, and vigor-transition kernels. Commit
`0c83073` adds cycle initialization, including preformation, neoformation,
cycle-family selection, and the exact reference capping behavior. The complete
package suite passes 264 assertions after commit `c8c3433`, which composes the
pure kernels with PlantSimEngine and PlantGeom for deterministic
pure-preformed cycles. It creates growth units, cycles, zones, test sites, and
internodes in the live registry and MTG, reparents the stable bud, advances
vigor, reschedules continuation, and records an event trace. Neoformed-zone
progression is implemented by commits `ff949bd` and `ff5d89d`: the former pins
the nested entry and resampled stopping laws, and the latter creates the second
zone, supports realized and unrealized tests, preserves the entry outcome with
no test site, and verifies private state under multi-plant coordination. The
current complete package suite now passes 776 assertions. Commit `8612d91` additionally
pins the active initial dormancy laws without assigning the internal coordinate
an unsupported physical unit, and commit `ed189a8` implements time-independent axis-end
limits. Commit `7b9dd9f` implements the zero-based basal-position calculation
for every configured test-site/internode and growth-unit/cycle/axis counting
mode, plus survival sampling from the two-dimensional parameter surface. It
also proves that the legacy `-1` position survives without consuming the RNG.
Commit `07d0f4d` integrates the survival draw into the apical event transaction,
maintains the six required test-site and realized-internode count scopes, ends
the current growth unit on mortality, leaves the dead bud unscheduled, marks
the bud and axis MTG states `"dead"`, and records the mortality outcome in the
event trace. Commit `041442f` isolates the cycle-end mortality tail as a pure
kernel, including the reference rule that test-stack filling continues after
the first death while survival testing does not. Commit `1ff0572` integrates
that result by creating the remaining unrealized `TestSite` nodes, reparenting
the bud to the completed stack, and tracing both filled and tested counts.
Commit `283a37c` completes live initial proleptic dormancy for every root and
lateral bud. The first development event samples the already-pinned law in
source event order. Whole-growth-unit sleep uses the source's absolute delay;
test sleep is aggregated only for the non-aging, no-growth-unit-sleep path and
otherwise stays one event per test so vigor and timing can change at a
growth-unit boundary. Sleeping buds remain topology-free and visibly
`"dormant"`, resume as `"active"`, or mark their unsprouted axis dead for the
fatal law. Growth-unit and per-test aging, root and child scheduling, death,
and zero-delay same-event growth are covered by the package suite. The
then-current Kaimon-controlled sharded validation covered all 1,259 assertions
after the later live-geometry and deterministic-output checkpoints.
The current working tree corrects the live growth-unit clock transition found
by the first authentic same-horizon run. When the last configured cycle ends
before the theoretical test stack, the next unit now starts only after the
current unit's planned end, followed by the next unit's first test interval,
matching the inspected legacy `GrowthEngineAMAP::endGu()` sequence. A focused
early-cycle regression fails under the former immediate rescheduling and passes
under the corrected transition.
Commit `26c44ed` additionally pins the progressive-pruning action selector
without choosing a time representation: the coefficient's fractional part is
the probability of switching to total pruning, otherwise one terminal growth
unit is selected for removal, and an empty axis selects total pruning without
consuming randomness. Commit `2f7f3aa` completes the live scheduling and
topology-removal work in Phase 7.

- initialize the main axis and bud;
- implement annual-shoot, growth-unit, cycle, zone, test-site, and internode advancement;
- implement vigor residence and transitions;
- implement dormancy, polycyclism, preformation, neoformation, death, and axis end without lateral branches;
- expose event and snapshot tracing;
- implement `advance_by!` and `advance_to!`, including zero, fractional, large, invalid, and event-boundary increments;
- implement the first vertical high-level path from typed parameters through `generate_plant(...; stage, seed)` to a returned MTG and PlantSimEngine simulation;
- prove that incremental stepping and continuation agree with the equivalent uninterrupted unbranched run on the resolved developmental coordinate;
- prove that a constant `development_increment` and an equivalent increment produced through a PlantSimEngine binding generate the same trace, and that plants with different increments advance independently;
- add the first runnable quickstart and execute its non-visual code in tests and documentation.

Exit test: the deterministic unbranched cases match exactly and the first real standard-sampling case meets its structural and stochastic reference criteria. If `LegacySampling` is in scope, the corresponding seeded unbranched trace also matches through its final event.

Commit checkpoints should follow individual green behaviors, for example:

- `feat: add apical development kernels` (complete as `7cc58c5`);
- `feat: initialize AMAPSim growth cycles` (complete as `0c83073`);
- `feat: grow preformed apical units` (complete as `c8c3433`);
- `feat: add neoformed zone kernel` (complete as `ff949bd`);
- `feat: grow neoformed apical zones` (complete as `ff5d89d`);
- `feat: add initial dormancy laws` (complete as `8612d91`);
- `feat: end apical axes at configured limits` (complete as `ed189a8`);
- `feat: add legacy mortality kernels` (complete as `7b9dd9f`);
- `feat: integrate apical bud mortality` (complete as `07d0f4d`);
- `feat: add cycle-tail mortality kernel` (complete as `041442f`);
- `feat: complete cycle-tail mortality` (complete as `1ff0572`);
- `feat: schedule initial bud dormancy` (complete as `283a37c`);
- `feat: add progressive pruning kernel` (prerequisite complete as `26c44ed`);
- `feat: initialize AMAPSim plants and buds`;
- `feat: simulate growth units and cycles`;
- `feat: add physiological-age transitions`;
- `feat: add bud dormancy and mortality` (complete through `283a37c`,
  `07d0f4d`, and `1ff0572`).

### Phase 6: implement lateral production

Current checkpoint: commit `b379b79` implements and tests the pure immediate
Markov transition, including state-dependent stay probabilities and
deterministic no-draw edges; the basal production-window offset and apical
floating-window eligibility; and per-slot axillary-whorl sampling that retains
stable slot identities. No generic Markov dependency is needed for these small
AMAPSim-specific processes. Commit `cf6edd2` adds the immediate child
initialization kernel, explicitly returning zero-based parameter age and
one-based MTG physiological age while preserving signed absolute jumps,
relative lower bounds, variation, and rhythm. Commit `08d8a69` composes the
pure laws with PlantSimEngine: it creates stable whorl slots as child
`Axis → AnnualShoot → Bud` structures, registers child states in the bearer
plant, schedules their first event at parent priority plus 11, and verifies
that the children subsequently grow. Unbranched fixtures now inhibit lateral
production explicitly rather than relying on a missing implementation.
Commit `eb2772d` pins the immediate semi-Markov alternative as explicit state
plus remaining positional stock, including deterministic initialization,
alternation at stock expiry, the shifted residence law, and the cap at the next
probability control point. Commit `c853d1d` stores that state per
lateral-production type in live buds, uses the legacy branching-model flag,
and proves residence persistence, branch creation, and child-event priority.
Commit `784eaf9` implements the `testInitialState` topology-unit reset scope for
both Markov state and semi-Markov residence stock. Commit `cf6d134` additionally
discards the previous Markov state when the initial-probability surface changes
between evaluated positions. Commit `8a5ea93` completes the floating apical
window: expired immediate branches are removed recursively from PlantSimEngine
and the MTG, their bud states and pending events are deleted, and the bearer
test-site state is repaired. Commit `cd8eb68` adds the pure delayed
three-state Markov transition and explicit semantic outcome probabilities;
commit `dab8c08` adds the type-specific delayed child vigor and rhythm laws,
including the progression fallback and inhibited-age sentinel. Commit
`8867a3e` composes these kernels at growth-unit completion, records explicit
test-site topology indices, respects immediate-branch occupancy, and creates
and schedules delayed child buds through PlantSimEngine.
Commit `5d60578` adds the alternative delayed three-state semi-Markov process,
including state-specific residence laws and control-point caps. Commit
`54b1dde` composes it in the live scan and persists only the final categorical
state across growth units, matching the source's scan-local residence stock.
Commit `9d8d444` implements the distinct two-state cycle-delayed Markov
transition, including its dedicated probability surfaces and positional reset.
The inspected wrapper only calls this Markov form; its semi-Markov call is
commented out, so the Julia implementation deliberately does not invent that
behavior.
Commit `e0151d7` adds the dedicated cycle-delayed signed vigor jump, variation,
zero-jump fallback, boundary sentinel, and initial-rhythm law without routing
those parameters through the ordinary delayed type-1 initializer.
Commit `4ff2be2` composes those laws at internal cycle boundaries, resets state
per cycle, respects basal/apical scan direction and already occupied sites,
creates and schedules child buds at parent priority plus 11, and preserves the
reference's inactive cycle-delayed semi-Markov flag.
Commit `9258e1e` fixes a behavior exposed only by authentic parameter sets:
the legacy `cumulativeLaw` applies probabilities in source order and truncates
later categories to the remaining probability mass instead of requiring their
raw sum to be at most one. Delayed state rows retain source order before being
mapped to the public state representation. Deterministic overlaps and partial
overlaps are pinned by unit tests, and both authentic Rauh and Merisier inputs
now complete a one-step architecture run.
Commit `fc0a1f6` begins traumatic branching with its dedicated pure two-state
Markov transition, including deterministic edges and the positional reset when
the traumatic initial-probability surface changes.
Commit `e0d526f` adds traumatic child initialization with its separate signed
jump, variation, initial rhythm, progression-driven zero jump, post-vigor
fallback, and physiological-age-one inhibition boundary.
Commit `58d6220` adds the traumatic semi-Markov alternative. It deliberately
preserves the pinned source assignment that leaves each new branched residence
at one position, while sampling unbranched residence and applying both
stay-probability control-point caps normally. This behavior must be listed in
the maintained compatibility/known-differences documentation.
Commit `773bbdc` composes the traumatic Markov path on bearing-axis death. It
uses the previous parent event time for child birth and first scheduling,
creates children at parent priority plus 11, protects occupied sites, and
restores the reference ordering in which ordinary delayed branching still
scans the remaining growth-unit sites after traumatic branching.
Commit `8327c6d` composes the traumatic semi-Markov flag in the same scan. It
preserves the source's initial branch without an initial-probability draw and
its ability to add a traumatic whorl at a site already occupied by an earlier
branching mode.
Commit `cb33ac7` adds the pure reiteration classifier used after branch vigor is
known: ordinary children receive reiteration order zero, near-vigor children
increment the parent axis's reiteration order, and a parent already at the
configured maximum inhibits the new whorl. Commit `325c1bd` integrates that
classification into immediate, ordinary delayed, cycle-delayed, and traumatic
branch creation before axillary-slot sampling. It stores `ReiterationOrder` on
every realized axis, verifies both reiterative and ordinary child orders, and
proves that an over-limit qualifying whorl creates no child topology or event.

- add lateral-production state per type;
- implement immediate, delayed, cycle-delayed, traumatic, and reiterative rules;
- implement production zones, direction, topology counting bases, resets, and whorls;
- compute child vigor, rhythm, order, and stable scheduling.

Exit test: each forced branching case passes before stochastic mixed cases are enabled.

Commit checkpoints:

- `feat: add immediate branching kernels` (complete as `b379b79`);
- `feat: initialize immediate branch vigor` (complete as `cf6edd2`);
- `feat: add immediate Markov branches` (complete as `08d8a69`);
- `feat: add immediate semi-Markov kernel` (complete as `eb2772d`);
- `feat: add immediate semi-Markov branches` (complete as `c853d1d`);
- `feat: reset immediate branching state` (complete as `784eaf9`);
- `feat: reset Markov state on probability changes` (complete as `cf6d134`);
- `feat: prune floating immediate branches` (complete as `8a5ea93`);
- `feat: add delayed Markov branching kernel` (complete as `cd8eb68`);
- `feat: initialize delayed branch vigor` (complete as `dab8c08`);
- `feat: add delayed Markov branches` (complete as `8867a3e`);
- `feat: add delayed semi-Markov kernel` (complete as `5d60578`);
- `feat: add delayed semi-Markov branches` (complete as `54b1dde`);
- `feat: add cycle-delayed Markov kernel` (complete as `9d8d444`);
- `feat: initialize cycle-delayed branch vigor` (complete as `e0151d7`);
- `feat: add cycle-delayed branches` (complete as `4ff2be2`);
- `feat: add traumatic Markov kernel` (complete as `fc0a1f6`);
- `feat: initialize traumatic branch vigor` (complete as `e0d526f`);
- `feat: add traumatic semi-Markov kernel` (complete as `58d6220`);
- `feat: add traumatic Markov branches` (complete as `773bbdc`);
- `feat: add traumatic semi-Markov branches` (complete as `8327c6d`);
- `feat: classify reiterative branches` (complete as `cb33ac7`);
- `fix: preserve ordered delayed probabilities` (complete as `9258e1e`);
- `feat: integrate reiteration order` (complete as `325c1bd`).

### Phase 7: implement pruning and topology simplification

Current checkpoint: commit `2f7f3aa` evaluates the first simulated growth
unit's physiological age exactly as the source does, schedules total pruning at
the applicable death/end lag with the historical `2e-6` normal-end offset, and
uses the strict `current + 1 < total` gate for progressive pruning. Progressive
events apply the already pinned fractional-coefficient draw, remove the
terminal growth unit and every branch borne in its subtree, preserve and
reparent the ended parent bud for the next event, and finally remove the empty
axis. Total pruning removes the complete axis immediately. Both paths remove
PlantSimEngine runtime objects, cancel descendant events, delete descendant bud
states, prune the MTG, bump scene geometry state, and emit auditable trace rows.
Regressions cover death and end lags, child cancellation, two successive
growth-unit removals, empty-axis total pruning, and mixed apical/pruning table
normalization. This is internal scheduler behavior on the resolved
developmental coordinate; it does not define a calendar or thermal-time
conversion.

The source's separate topology simplifier shares equivalent branch instances
for computational and output reduction. It is not required for botanical
parity and remains an optional Phase 11 performance/post-processing evaluation,
after reference outputs and profiling justify its complexity.

- implement end and death delays;
- implement total and progressive pruning;
- cancel all removed-bud events safely;
- add traumatic response before removal;
- only then evaluate legacy topology simplification as an optional post-process, using physiological age and chronological-age classes as the documented starting hypothesis.

Exit test: no dangling object or event remains after every pruning case.

Commit checkpoint: `feat: schedule and apply natural pruning` (complete as
`2f7f3aa`).

### Phase 8: implement geometric attributes and PlantGeom construction

Current checkpoint: commit `95a13cf` adds the pure
[`internode_dimensions`](@ref) law. It separates AMAPSim-specific dimension
equations from PlantGeom construction, combines initial axis dimensions with
current-age positional surfaces and theoretical-tip maturation, and preserves
the source rule in which the sign of diameter evolution selects initial-axis
or current-growth-unit parameter ages. Exact young, growing, mature, signed,
and invalid-coordinate cases are covered. The live architecture still uses its
initial organ dimensions until a whole-axis update can supply the theoretical
test count and geometry-counting position consistently.

Commit `51b6586` supplies those live coordinates. Each apical event recomputes
the affected axis in stable test order, uses the MTG counting base, unit, and
geometry direction to reproduce `calcPosElem`, updates dimensions through
`PlantGeom.set_growth_attributes!`, and bumps the scene only once. Internodes
retain `GeometryPosition` and `IndexFromTheoreticalEnd` for output auditing.
The same checkpoint completes one-based growth-unit, cycle, axis, and
internode indices on unrealized mortality-tail sites so apical counts remain
well-defined.

Commit `3d24b0b` adds pure cumulative phyllotaxy and branch-azimuth kernels,
including the lateral-production phase and equal within-whorl rotation. The
live materializers reconstruct the bearer's angle from preceding realized
internodes, store normalized `Phyllotaxy` on immediate, ordinary delayed,
cycle-delayed, and traumatic child axes, and copy it to each child's first
realized internode for PlantGeom. Tests cover whorl spacing, accumulation,
legacy degree conversion, and inheritance.

Commit `1303b71` adds the pure insertion-angle maturation law with the source's
clamped linear interpolation and immediate-branch growth-unit offset. The live
axis update recomputes each lateral child's `YInsertionAngle` as its bearer
extends and propagates both that angle and `InsertionPositionFromTip` to the
child's first internode. Tests cover the young, interpolated, mature, delayed,
and live bearer-extension cases.

Commit `41a5952` adds the source's two distinct sympodial transition paths.
The `.fpa` schema now retains the historical signed-probability convention:
the magnitude is a Bernoulli probability and the negative sign requests a
planar deviation. Growth-unit trials are sampled after polycyclism and persist
to the unit's first realized internode; cycle trials are sampled after cycle
initialization and apply only if the cycle's first test realizes its temporary
internode, matching the shorter source flag lifetime. The pure
`sympodial_angle` kernel matures initial to final deviation against
`IndexFromTheoreticalEnd`. Applicable MTG boundaries retain
`SympodialBoundary`, `SympodialTransition`, `SympodialPlanar`, and
`SympodialAngle`. The actual direction draw and orientation transform remain
deferred so this checkpoint does not conflate botanical RNG with the legacy
geometry stream.

Commit `1a9b992` adds the first concrete PlantGeom reconstruction boundary.
Because the simulation MTG retains the full botanical hierarchy rather than a
flat organ chain, `build_geometry!` derives a temporary organ-only MTG whose
successor internodes use `:<` and whose lateral axes attach with `:+` to their
recorded bearer internode. PlantGeom reconstructs procedural tapered tubes in
radians, using the plant position, live internode lengths and top diameters,
the predecessor diameter at each segment base, and the first-internode branch
insertion attributes. The resulting geometry is copied back without changing
the source topology. Regression tests verify root position, dimensions, mesh
materialization, topology preservation, exact bearer-tip attachment, and that
insertion is applied once rather than compounded over child internodes. The
validated scope at that checkpoint keeps each axis straight between insertion
boundaries; orientation work follows in later checkpoints.

Commit `7f26d53` implements the planar subset of sympodial orientation. The
pure `sample_sympodial_direction_sign` kernel reproduces the source's one
equiprobable sign draw per realized deviation. `build_geometry!` accepts a
dedicated geometry RNG and sampling policy, keeping those draws separate from
bud development. A newly sampled sign is copied back as
`SympodialDirectionSign` only after the complete temporary reconstruction has
succeeded; later rebuilds reuse it even when passed a different RNG. The
signed `SympodialAngle` is applied around the inherited local transverse axis,
which keeps successive planar deviations in one plane. Tests cover angular
magnitude, persistence, reconstruction idempotence, and the absence of a
partially persisted sign when geometry validation fails. At that checkpoint,
the source's spatial direction construction and bending stages remained
separate work.

Commit `6515df3` implements the positive-probability spatial subset without a
new dependency or a PlantGeom modification. Inspection of the reference
geometry branch confirmed that the sign draw is made for both signed
probability modes: a negative probability requests the persistent planar
frame, whereas a positive probability recomputes the deviation from the
current local transverse frame. PlantGeom's existing local Euler-angle
composition already provides that latter contract, so `build_geometry!` now
samples, validates, persists, and applies the direction sign for both modes.
Tests cover the signed-probability mode attribute, angular magnitude, persisted
sign and direction, idempotent reconstruction, and unchanged botanical
topology. At that checkpoint, the complete local package suite
passed 1,031 assertions. The distinct source branch that rotates a nonplanar
negative-angle case around a fixed near-vertical world axis remained deferred
together with bending and the remaining insertion modes.

PlantGeom commits `963ddca` and `eb635d5` add a generic optional
world-axis-angle reconstruction stage with degree or radian input, normalized
arbitrary axes, explicit malformed-axis failures, and the same missing-column
semantics as its other optional stages. Its focused reconstruction suite
passes 81 assertions. AMAPSim commit `2dc94c3` stores
`SympodialInitialAngle` at each realized boundary and uses that stage for the
reference branch selected by a nonplanar transition with negative initial
angle. The regression applies Rodrigues' formula independently to the fixed
`(0.05, 0.05, 0.9)` axis, checks the complete resulting direction, and repeats
the persistence, idempotence, and topology-preservation gates. The complete
AMAPSim suite passes 1,043 assertions. A complete PlantGeom sibling-package
test remains a separate release integration gate.

Commit `aefb338` ports the source's multi-internode mechanical-bending
calculation as two pure kernels before live reconstruction. The
`initialize_axis_bending` result retains the legacy target world-Z direction
and per-internode conicity, including the weak closed-form shortcut and the
strong half-degree numerical integration. `axis_bending_increment` reproduces
the direction gap, Young-modulus and conicity scaling, division across the
current growth unit, and truncated inflexion-position sign reversal. Tests
compare the weak branch analytically, the strong branch against the equivalent
PlantGeom numerical solver configuration, both sides of the reversal, and
invalid domains. The complete suite passes 1,056 assertions. Live sequential
application, terminal straightening, and the source's separate
single-internode flexion law remain later checkpoints.

Commit `e8936ae` completes the remaining pure bending laws without claiming
live geometry. `single_internode_bending_angle` reproduces the signed
`rgflexion` shortcut used when an axis contains one internode.
`initialize_terminal_straightening` preserves the first-internode calculation
from the smaller of the theoretical remainder and configured zone.
`apply_terminal_straightening` preserves the source's stateful ordering: the
stored increment is recalibrated at the actual terminal-zone boundary while
the ordinary mechanical increment still applies there, then overrides it only
at positions nearer the tip. Tests cover both one-internode sign branches,
short and disabled zones, boundary recalibration, near-tip override, and
invalid domains. The complete suite passes 1,078 assertions. At that
checkpoint, live sequential application, reconstruction-time geometric
randomness, remaining insertion modes, and reference-geometry comparisons
remain later work.

PlantGeom commit `4ec127b` adds the generic reconstruction hook needed for
sequential mechanical effects. The callback receives each node and its current
world-Z direction after insertion and azimuth but before the later orientation
stages. A finite returned radian angle rotates the current segment in its
gravity plane toward world +Z; `nothing` leaves unrelated nodes unchanged. The
focused PlantGeom Kaimon reconstruction suite passes 87 assertions. AMAPSim
commit `348b190` uses that hook to initialize the multi-internode bending target
from the inherited first-segment frame, evaluate every later segment from the
direction produced by its predecessor, preserve reversal and terminal-zone
ordering, and apply the separate nature-2 one-internode shortcut. Lateral axes
initially persisted a bending-only random draw. Each realized rotation is
copied back as `GravityBendingAngle`, and a parameter-free rebuild consumes
those angles to reproduce the bent frames. Commit `0d05081` later replaces the
bending-only name with the source-faithful shared `GeometryRandomDraw` contract.

Commit `477ba3a` reproduces the source's ended-axis geometry horizon without
requiring a physical-clock adapter. The pure `projected_axis_test_count` law
starts from realized axis tests and, after the retained current-unit end, adds
that unit's realized test count once per hypothetical unit duration until the
internal PlantSimEngine output clock. Ended axes retain the audited end,
duration, and count attributes; later runs refresh dimensions, sympodial
maturation, and terminal-straightening inputs without creating botanical nodes
or events. Active axes remain unchanged, and imported MTGs without those live
attributes retain the explicit realized-remainder fallback. Broad concurrent
testing also showed that callback writes to a result dictionary were unsafe.
The final bridge preallocates one result slot per view internode before
PlantGeom starts, then copies those indexed results to source nodes only after
successful reconstruction.

PlantGeom commit `2f4ddbf` makes a returned `0.0` or `-0.0` gravity-bending
angle a true no-op on the complete frame. This prevents a mathematically zero
rotation from re-orthogonalizing the frame and introducing a spurious
quarter-turn that becomes visible on downstream lateral axes. Its focused
reconstruction suite passes 89 assertions; the complete PlantGeom suite remains
a separate release integration gate.

AMAPSim commit `0d05081` ports source insertion mode 1. The dedicated geometry
RNG advances four times per randomized lateral axis and retains the fourth
draw. Its centered value scales insertion angle and perturbs phyllotaxy, while
the same raw draw scales lateral Young modulus. The axis persists
`GeometryRandomDraw`; its first internode persists `GeometryInsertionAngle`
and `GeometryPhyllotaxy`. Parameter-free and later parameter-aware rebuilds
reproduce the same frame. At that checkpoint modes 2 through 8 failed
explicitly.
Because concurrent reconstruction exposed callback and wrapper identity as
unsafe persistence carriers, the final bridge retains one mutable bending
result cell per view internode and ordered exact source references for both
bending and insertion results, then mutates source attributes only after
PlantGeom succeeds.

Commit `3646778` adds source insertion mode 3. This straight mode ignores
nonzero insertion-angle and phyllotaxy inputs, preserves the bearer direction,
and stores zero realized angles for parameter-free reconstruction. A nonzero
geometric-randomness ratio still advances to and persists the shared fourth
axis draw because the source uses it for the lateral Young-modulus multiplier.
Commit `77af3b7` adds source insertion mode 6 without expanding PlantGeom's
public API. It first applies mode 1's insertion angle, phyllotaxy, shared fourth
draw, and lateral Young-modulus multiplier. PlantGeom's existing generic
plagiotropy projection then preserves the realized branch direction while
directing the local secondary axis toward world `+Z`, matching the source's
post-insertion `determine_plagio` call. The first lateral internode persists
`GeometryInsertionMode` and `GeometryPlagiotropy` in addition to the realized
angles, so a parameter-free reconstruction restores the complete frame. The
same result path now persists unrandomized base angles explicitly when the
geometric-randomness ratio is zero. Mode 2 and modes 4, 5, 7, and 8 remain
explicit unsupported boundaries; mode 8 additionally depends on the deferred
light/environment contract.

The current working tree replaces the earlier mode-1 and mode-6 generic
secondary-axis insertion with the source's bearer-normal rotation. If the
bearer has passed through the source bending step, the bridge restores
`determine_plagio`'s secondary and normal axes, including its `0.01`
near-vertical fallback to world `+X`, before applying insertion and phyllotaxy.
PlantGeom transform composition exposed 22 inherited frames just beyond the
strict `1e-10` orthonormality check; their worst Gram-matrix deviation was
`5.7061e-10` and every determinant was exactly `1.0`. The bridge therefore
conditions only drift bounded by `sqrt(eps(Float64))` and still rejects larger
shear or improper frames. Focused kernel and reconstruction coverage passes
63/63 assertions, including complete-frame parameter-free replay.

PlantGeom commit `cd60732` adds the next generic reconstruction boundary: an
optional callback may replace the current orientation with a finite proper
orthonormal `3 × 3` frame after local insertion and before sequential bending.
The focused Kaimon reconstruction suite passes 97 assertions, including
no-op, successful replacement, invalid size, non-finite, non-orthonormal, and
reflection cases. The callback has no AMAPSim-specific mode or attribute names.

AMAPSim commit `fe47a30` uses that hook for source insertion modes 4 and 7.
Mode 4 applies the ordinary randomized insertion and phyllotaxy relative to the
absolute gravity frame instead of the bearer. Mode 7 ignores the configured
angles and uses the same centered fourth source draw for `π * (0.5 - u)`
insertion and `2π * (0.5 - u)` phyllotaxy; unlike the other randomized modes,
it requires that draw even when the geometric-randomness ratio is zero. Both
modes persist their complete pre-bending direction, secondary, and normal
vectors on the first lateral internode. A parameter-free build restores that
frame before replaying persisted bending and later orientation stages. The
columnar-MTG implementation treats `nothing` values as absent because schema
columns are global even when a particular node has no realized frame.

Commit `6d29ea3` extracts the remaining unambiguous scalar insertion laws,
which are now available through the explicit `AMAPSim.Modeling` implementer
namespace. `plagiotropic_phyllotaxy` reproduces mode 2's ordinary
order-zero/one angle and its higher-order replacement by `π` times the
zero-based source bearer-internode index plus the centered perturbation.
`pseudo_plagiotropic_phyllotaxy` reproduces mode 5's near-horizontal threshold,
logarithmic power, and compression toward the zero and `π` vertical planes.
`random_absolute_insertion_angles` owns the mode-7 formula used by the live
bridge. Twenty-three focused assertions and all 105 geometry-kernel assertions
pass. These pure kernels do not enable the unresolved mode-2 or mode-5 frame.

Commit `cfc0dc8` implements source insertion mode 8 without introducing a
PlantMeteo dependency. The `AMAPSim.Modeling.light_directed_insertion_frame`
pure law
projects an explicit light vector into the plane normal to the inherited branch
direction, applies the configured insertion angle, and then projects the
secondary axis toward world `+Z`. It retains the source's `1e-4` squared-norm
threshold and deterministic `+X` fallback, with a `+Y` fallback only for the
otherwise singular `+X`-parallel case. Parameter-aware `build_geometry!`
requires `light_direction` when a lateral mode-8 axis is encountered, records
all three supplied components and the complete realized frame, and leaves a
later parameter-free reconstruction independent of a live environment. The
untouched legacy configuration default `(0, 0, 100)` is documented but is not
selected silently. A light-interception model may later produce the same
explicit keyword from illumination and scene geometry. PlantMeteo may provide
forcing to that model, but radiation values are not themselves the local light
direction consumed by mode 8. Focused Kaimon validation passes 116 pure
geometry-kernel assertions and 114 geometry-reconstruction assertions.

Decision: leave this boundary alone in AMAPSim. Do not add
`LightDirectionFromEnvironment`, PlantMeteo weather-component conventions, or
an automatic `build_geometry!(::GeneratedPlant)` fallback. Such a binding would
mistake meteorological radiation forcing for the locally intercepted direction
and place light-interception semantics in the architecture package. A future
coupled scenario should use a dedicated light-interception model, normally with
an explicit previous-step or deliberately iterative geometry-light contract,
and pass its resulting vector through the existing `light_direction` keyword.
If the current working tree contains the direct environment implementation or
its tests and documentation, remove that slice before continuing other plan
work.

The current working tree exposes `synthesize_projection_metadata!` through
`AMAPSim.Modeling` for native imported or hand-built ended axes. It infers the
realized count only from the
axis's unique contiguous one-based `AxisTestIndex` sequence, requires an
explicit current-unit count, unit end, unit duration, and output horizon in one
caller-owned internal clock, and accepts only axes marked `"ended"` or
`"dead"`. It reuses the live dimension and maturation path to refresh
`IndexFromTheoreticalEnd`, dimensions, sympodial angles, and lateral insertion
angles without adding botanical nodes or events. It deliberately does not
infer calendar time or thermal time; the caller supplies the explicit output
horizon on the resolved internal developmental coordinate. A native-MTG regression
round-trips a completed simulated axis, removes its live projection fields,
synthesizes them explicitly, confirms unchanged topology and reconstructed
geometry, and rejects a duplicate index sequence and unsupported axis state.

A Kaimon-controlled audit parsed every `.fpa` found in both the archived
AMAPStudio source tree and installation tree, ten files across the two scans.
Every insertion-type curve evaluated only to mode 1 over physiological ages
zero through 50. The local authentic inputs therefore do not supply a mode-2
or mode-5 frame fixture, so neither convention was enabled from source reading
alone.

The current working tree closes that gate with two reviewed synthetic legacy
captures made from the same `mod_Rauh`, age-6, seed-1 case. The temporary FPA
files change only `rgtypins`; every case runs twice through the hermetic pinned
container with network disabled, and both are repeatable after the identified
MTG timestamp field is excluded. Mode 2 and mode 5 retain identical botanical
counts (`B=1369`, `U=1662`, `Z=2484`, `E=6648`) but distinct geometry
envelopes. Compact frame evidence from OPF hashes
`a0accedfb8f3d48da72e7e213c2ba3ae37d268d57908d5097f77c6c5ddf6bb61`
and `9aa7b8037682150514947fbdca88d2eb6b08e48b2df84aadcef9664616e43466`
pins the source sequence without promoting proprietary raw files.
`plagiotropic_insertion_frame` levels the bearer, rotates around its original
secondary and main directions, and levels the branch again.
`pseudo_plagiotropic_insertion_frame` uses the leveled secondary for insertion
but retains the final roll after the compressed phyllotaxy rotation. Their
strict proper orthonormal frames match the slightly non-orthogonal legacy
directions within `2e-4`. The live bridge now supports both modes, computes
mode-2 global branching depth from bearer relationships, converts the stored
one-based bearer index to the source's zero-based position, computes mode 5's
compression from the reconstructed bearer direction, and persists the complete
frame plus realized compressed phyllotaxy for parameter-free replay.

At that checkpoint the core package had 1,259 assertions. Because unfiltered
runners can exceed Kaimon's fixed 300-second result window, validation was completed
through exhaustive shards: 430 architecture assertions, 809 non-architecture
non-quality assertions, and 20 package-quality and precompilation assertions.
The broad 809-assertion shard covers the complete geometry integration,
deterministic geometry-table output, and single- and multi-plant native OPF
round trips. The geometry callback tests previously
reproduced the unsafe callback handoff and now pass with the
per-internode result cells and ordered source references.

- port length, diameter, insertion, phyllotaxy, sympody, and orientation formulas;
- create tapered internode geometry with PlantGeom;
- verify basic bounds and segment transformations against reference outputs;
- implement live insertion modes 2 and 5 only after their frame and random-law
  behavior is pinned against reference geometry (complete in the current
  working tree against the reviewed synthetic captures above).

Exit test: topology remains identical with geometry enabled, and deterministic dimensions meet documented tolerances.

Commit checkpoints:

- `feat: compute AMAPSim organ dimensions` (complete as `95a13cf`);
- `feat: update live internode dimensions` (complete as `51b6586`);
- `feat: add branch phyllotaxy attributes` (complete as `3d24b0b`);
- `feat: mature branch insertion angles` (complete as `1303b71`);
- `feat: add sympodial development attributes` (complete as `41a5952`);
- `feat: build AMAPSim geometry with PlantGeom` (complete as `1a9b992`);
- `feat: orient planar sympodial growth` (complete as `7f26d53`);
- `feat: orient spatial sympodial growth` (positive-probability local-frame
  subset complete as `6515df3`);
- `feat: reproduce horizontal sympodial rotation` (complete as `2dc94c3`,
  using PlantGeom `963ddca` and `eb635d5`);
- `feat: port mechanical bending kernels` (pure multi-internode target and
  flexion/reversal subset complete as `aefb338`);
- `feat: port terminal bending laws` (pure one-internode flexion and stateful
  terminal-straightening laws complete as `e8936ae`);
- `feat: add sequential gravity bending hook` (generic PlantGeom stage complete
  as `4ec127b`);
- `feat: reconstruct live mechanical bending` (complete as `348b190`).
- `feat: project ended-axis geometry horizon` (complete as `477ba3a`).
- `fix: preserve frames for zero gravity bending` (generic PlantGeom fix
  complete as `2f4ddbf`).
- `feat: randomize mode-one branch insertion` (complete as `0d05081`).
- `feat: support straight branch insertion` (complete as `3646778`).
- `feat: orient branches with secondary axis up` (complete as `77af3b7`).
- `feat: reconstruct absolute insertion frames` (complete as `fe47a30`, using
  PlantGeom `cd60732`).
- `feat: port remaining insertion angle laws` (complete as `6d29ea3`).
- `feat: orient branches toward explicit light` (complete as `cfc0dc8`).
- `feat: reconstruct plagiotropic insertion frames` (implemented and tested
  for live modes 2 and 5 in the current working tree against reviewed
  synthetic legacy captures).
- `feat: synthesize imported projection metadata` (implemented and tested in
  the current working tree).

### Phase 9: implement public input, output, and command-line workflows

Current checkpoint: commit `3b4fe7c` establishes atomic MTG I/O, and commit
`26fc572` extends the same `write_plant`/`read_plant` boundary to standalone
embedded OPF 2.0. MTG delegates complete state to MultiScaleTreeGraph. OPF
delegates to PlantGeom with `coordinate_scale=1.0`, requires geometry on every
internode, materializes procedural meshes, preserves native topology IDs and
sibling indices, and rejects non-native root schemas through AMAPSim's public
reader. Commit `c41d36f` adds a two-plant round trip that checks the complete
native topology signature, stable plant identities, primitive dimensions, and
materialized geometry for both plants. This proves that one standalone native
OPF scene covers ordinary multi-plant output without an OPS bundle. PlantGeom
commits `f6b4c4a` and `57408a7` supply the generic coordinate scale,
case-tolerant legacy reader, missing-`shapeBDD` fallback, and index round-trip;
the latter is pinned in `dev/dependencies.toml`. Linked OPS bundles remain
deferred. Commit `a7d0470` adds `event_table(model)`, which deterministically
orders normalized trace rows by plant node ID and local event order while
prepending stable `plant_id`, `plant_index`, and `event_index` fields.

The current working tree closes a native-MTG round-trip gap exposed by the
imported-axis regression. AMAPSim now supplies MultiScaleTreeGraph with one
feature declaration per attribute, promoting mixed integer/real occurrences
such as `PhysiologicalAge` to `REAL`. Process-local PlantSimEngine status,
scene-cache, and materialized-geometry objects are excluded while scalar
botanical, provenance, and reconstruction attributes are retained. A completed
simulated plant now writes and reads successfully before parameter-aware
geometry reconstruction.

Commit `8c06fa8` adds `snapshot_table(source)` as the topology-side Tables.jl
boundary. It emits one row per node in stable node-ID order and records plant,
parent, link, symbol, index, and scale explicitly. Selected MTG attributes are
flattened into `attr_` columns; the default discovers all attributes in the
scope but excludes the potentially large in-memory `geometry` object unless
the caller opts in. Multi-plant, missing-attribute, deterministic-column, and
geometry-selection cases are covered without adding a concrete table or file
serializer dependency.

Commit `0aa2837` adds `summary_table(source)` with one fixed-schema row per
plant. It records stable plant identity, the architecture-stage attribute,
total node and botanical hierarchy counts, axis counts partitioned into the
known state labels plus an explicit other-state count, and total realized
internode length. Scene input returns all plants in stable node-ID order while
an `AMAPSimTopology` or descendant node selects its one containing plant.
Non-finite and negative lengths fail explicitly. Development time is omitted
because this botanical summary should not conflate the stored architecture
`Stage` attribute with a calendar, thermal, or phenological age.

Commit `85f1d87` adds `run_manifest(model; outputs=...)` and the atomic
`write_run_manifest` boundary. The deterministic TOML-compatible structure
records Julia and package versions, stable plant identities, seeds and RNG
types, parameter source path and SHA-256, current internal increment and
development values, event counts, the fixed plant summary, and hashes and byte
sizes for selected already-written outputs. It has no wall-clock timestamp,
protects existing destinations by default, validates unique existing output
paths before publication, and labels internal development values as the legacy
developmental coordinate rather than a calendar or thermal-time unit.

Commit `28ba344` adds `geometry_table(source)` as a deterministic numeric
geometry boundary for comparisons and downstream serialization. It emits one
row per internode in stable node-ID order, with plant, axis, and internode
identity; model length and taper dimensions; base and tip coordinates; unit
direction; and realized geometric length. It never exposes in-memory geometry
objects. Geometry is required by default, while `require_geometry=false`
returns `missing` derived coordinates for unreconstructed internodes. The
defined zero-length case uses equal finite endpoints and a missing direction.
Invalid coordinates and invalid length or diameter measures fail explicitly.

Commit `18d4d30` connects that numeric boundary to the external reference
harness without adding a serializer dependency. `run_manifest` and
`write_run_manifest` accept `include_geometry=true` only after complete
reconstruction and store, per plant, complete and incomplete row counts plus
the extrema of `XX`, `YY`, `ZZ`, and `Dia`. Inspection of the legacy MTG writer
pins those fields to internode tip coordinates and top diameter. The existing
structure comparator remains structure-only by default; an explicit
`--geometry-absolute-tolerance` opts into envelope comparison, validates that
the tolerance is finite and nonnegative, and still excludes per-internode
correspondence and meshes. The tool supplies no scientific default tolerance.

- implement `advance_by!` and `advance_to!` as validated thin advancement
  boundaries over the existing event-processing path, including zero,
  fractional, event-boundary, and large horizons plus decreasing, negative,
  and non-finite rejection;
- implement `generate_plant(parameters; stage, seed, position, ...)` by treating
  `stage` as the requested legacy developmental horizon, advancing to it with
  `advance_to!`, and returning or exposing the ordinary PlantSimEngine model or
  simulation and MTG rather than an opaque duplicate runtime;
- stabilize the high-level parameter-reading, model-building, plant-generation, output-writing, and visualization entry points;
- implement MTG output with selected topology, state, provenance, and geometry attributes using MultiScaleTreeGraph's writer;
- round-trip the emitted MTG and confirm that geometry attributes remain sufficient to reconstruct the validated PlantGeom representation;
- implement Tables-compatible event, snapshot, and summary outputs with explicit output cadence and multi-plant identifiers;
- retain standalone OPF 2.0 as the selected single- or multi-plant geometry-interchange dialect and defer OPS or header resources until a concrete linked multi-file scene workflow requires them;
- define format dispatch, output naming, overwrite behavior, atomic publication, run manifests, and typed failures;
- create the optional `app/Project.toml`, select the CLI framework after a focused ArgParse.jl versus Comonicon.jl prototype, and implement a thin command that calls the public library API;
- test the CLI's help, parsing, deterministic seed handling, output selection, success path, and failure exit codes;
- document both the short Julia workflow and the equivalent CLI invocation,
  stating explicitly that `stage` is a legacy developmental horizon rather
  than a calendar, thermal, physiological-age, or calibrated phenological unit.

Exit test: a user can read a parameter file, generate a plant at a requested stage, write and re-read MTG or standalone OPF 2.0, and invoke the same workflow through the optional CLI without loading Makie or duplicating simulation logic. MTG remains the full-state output; OPF remains the embedded-mesh output; OPS is explicitly deferred.

Commit checkpoints:

- `feat: add high-level MTG plant IO` (complete as `3b4fe7c`);
- `feat: expose multi-plant event tables` (complete as `a7d0470`);
- `feat: expose structural snapshot tables` (complete as `8c06fa8`);
- `feat: expose plant summary tables` (complete as `0aa2837`);
- `feat: write reproducible run manifests` (complete as `85f1d87`);
- `feat: expose deterministic geometry tables` (complete as `28ba344`);
- `feat: compare legacy geometry envelopes` (complete as `18d4d30`);
- `fix: round-trip completed native MTGs` (implemented and tested in the
  current working tree);
- `feat: support native OPF plant output` (complete as `26fc572`, with
  PlantGeom support commits `f6b4c4a` and `57408a7`);
- `test: cover multi-plant OPF round trips` (complete as `c41d36f`; 30 focused
  high-level output assertions and the 809-assertion broad shard pass);
- `feat: add high-level AMAPSim simulation API` (implemented and covered by 76
  focused assertions in the current working tree);
- `feat: add optional AMAPSim command-line application` (implemented with
  ArgParse in `app/`, covered by 42 independent assertions, documented, and
  connected to pinned setup and CI in the current working tree);
- optional `feat: write AMAPSim OPS scene bundles`, only after a concrete
  multi-file scene contract is selected.

### Phase 10: add the optional Makie interface

Current checkpoint: commit `a0bec0d` adds the exported `visualize` generic to
the core and its only methods in `AMAPSimMakieExt`. Makie is declared under
`[weakdeps]` and `[extensions]`, never `[deps]`. The extension optionally
rebuilds geometry through `build_geometry!` and delegates rendering to
`PlantGeom.plantviz`, so AMAPSim contains no mesh-rendering implementation.
The ordinary package suite proves the extension is absent and Makie remains
unloaded; a separate relative-path development environment loads CairoMakie
and the selected sibling packages, then verifies extension activation,
headless figure creation, and geometry keyword forwarding. The core gate
passes 846 assertions and the extension gate passes 5 assertions. The current
working tree adds a deterministic three-plant WGLMakie scene to the Bonito docs
environment, with coordinates and geometric lengths from `geometry_table` as
the non-WebGL fallback. The clean docs test verifies the bundled WGLMakie
module, canvas, serialized state, fallback, and all ordinary static assets.

- first verify that the core MTG is rendered directly by PlantGeom's existing Makie extension;
- declare Makie only under `[weakdeps]` and `[extensions]` if an AMAPSim-specific result type needs plotting methods;
- add only thin AMAPSim-specific methods that delegate to PlantGeom;
- add a static documentation fallback and an interactive Bonito/WGLMakie example in the docs environment (complete in the current working tree);
- test core loading without Makie and extension loading with Makie.

Exit test: `using AMAPSim` does not load Makie, while loading a Makie backend makes the AMAPSim visualization method available.

Commit checkpoint: `feat: add optional Makie visualization` (complete as
`a0bec0d`).

### Phase 11: reference validation, performance, documentation, and release readiness

Current checkpoint: commit `bd0add4` replaces stale README and architecture
claims with the current implemented boundary, adds an executable getting-started
page for topology inspection and PlantGeom reconstruction, and adds a maintained
matrix separating supported library behavior from live dormancy, pruning,
spatial geometry, OPF, stage-driven generation, CLI, and reference-validation
work. The guide documents the current PlantSimEngine execution path without
equating its step count or internal scheduler clock with a calendar, thermal,
physiological-age, or phenological stage. The earlier controlled Julia 1.12 docs environment completed the full
Documenter HTML build, including doctests, examples, and cross-references, and
the hermetic package suite remained green at 894 assertions. The refreshed
clean spike now passes with Bonito 5.1.1 and `Bonito.DocumenterBonito()`, so the
maintained docs environment adopts Bonito while the core project remains
unchanged.

Commit `b553f83` closes the clean-runner path gap created by the intentional
developed sibling dependencies. `dev/setup.jl --clone-missing` now provisions
only absent checkouts from the one `dev/dependencies.toml` snapshot, checks out
the recorded commit in detached state, refuses every existing target, and keeps
the ordinary local setup non-networked by default. Core, docs, and extension CI
jobs call that same setup before instantiation, and pushes and pull requests now
run the isolated headless CairoMakie suite. A hermetic temporary-Git-repository
test pins the provisioning safety contract. Local validation passes all
900 core assertions and all 5 extension assertions; this does not claim that
the newly configured remote jobs have run yet.

Commit `9258e1e` preserves the source's ordered cumulative probability law for
delayed branching. Authentic one-step Rauh and Merisier runs now complete with,
respectively, 216 nodes and 20 axes, and 3,596 nodes and 339 axes. These runs
are parser and execution smoke evidence, not yet same-horizon scientific
equivalence claims, and they predate live dormancy scheduling. Repeat them at
the next agreed internal time or stage before using their counts as current
end-to-end evidence.

Commit `66bd239` adds a separate `benchmark/` project using BenchmarkTools,
leaving the core package dependency set unchanged. It measures queue
operations, minimal topology construction, parameter parsing, model
construction, single- and multi-plant execution, geometry reconstruction, and
snapshot and summary materialization. Reports are TOML with median time,
allocated bytes, allocation, machine, package, workload, path, and input-hash metadata;
safe smoke defaults avoid committing private fixtures. A controlled local
Rauh smoke run completed all nine benchmark categories. The harness is
now extended with deterministic node, plant, axis, internode, row, and
processed-event counts for applicable workloads. Two warmed complete-suite
baselines on authentic Rauh and Merisier inputs identified repeated
geometry-position scope traversal as the dominant architecture allocation
source. The current working tree caches those invariant per-axis counts,
reducing Merisier one-plant allocations from 29.30 million to 12.58 million
and coordinated two-plant allocations from 60.98 million to 26.08 million,
while preserving the exact workload counts. Repeated times improve by at least
18% and 22% respectively, but approved performance thresholds remain pending.
The current working tree adds schema-versioned Git source-state and manifest
provenance plus a separate strict comparator. A comparison budget must pin the
exact baseline report hash and review reference, explicitly choose its clean
source policy, and declare every relative or absolute limit. The comparator
rejects mismatched machine, sampling, dependency, parameter, workload, or
benchmark metadata before evaluating those limits. No threshold is supplied
by the implementation, so reviewed candidate budgets and runs remain pending.

The benchmark environment is now an explicit setup target. Because
`benchmark/` belongs to the root Julia workspace, it shares the root manifest
and its local `[sources]` paths are interpreted from the package root. The
previous paths could therefore resolve stale sibling checkouts from an
ancestor manifest. `dev/setup.jl --core-only --benchmark` now develops
AMAPSim into that graph after the root setup pins the complete core dependency
set. A reusable CI smoke workflow provisions this graph, records the resolved
environment, runs the deterministic queue and minimal-topology cases, validates
the schema-1 provenance, and archives both artifacts. The smoke workflow has
no timing, allocation, or memory threshold and is not a release baseline.

Commit `a340c85` updates the README, changelog, supported-feature matrix,
development-kernel guide, and architecture guide for live initial dormancy.
The prose records the aggregate-versus-incremental test-delay distinction,
dormancy-time vigor aging, visible bud state, fatal unsprouted-axis outcome,
and root/lateral scheduling boundary. The later complete Documenter build at
`f8ed9e9` covers this accumulated documentation.

Commit `099adad` updates the README, changelog, geometry-kernel guide,
developer architecture, and supported-feature matrix after the
positive-probability spatial-sympody checkpoint. It distinguishes the
implemented current-local-frame composition from the still-deferred fixed
near-vertical world-axis branch and bending. The later complete Documenter
build at `f8ed9e9` covers this accumulated documentation.

Commit `23a6db1` updates the README, changelog, geometry-kernel guide,
developer architecture, and supported-feature matrix after the fixed
world-axis checkpoint. The public boundary now identifies all three inspected
sympodial modes as supported and leaves bending, other geometric randomness,
remaining insertion modes, and reference-geometry comparison pending. The
later complete Documenter build at `f8ed9e9` covers this accumulated
documentation.

Commit `b057287` documents the pure mechanical-bending target and reversal
kernels without claiming live bent geometry. It names terminal straightening,
the single-internode shortcut, sequential reconstruction, remaining insertion
modes, and reference-geometry comparison as the maintained boundary. The later
complete Documenter build at `f8ed9e9` covers this accumulated documentation.

Commit `f42be6d` documents the pure single-internode flexion and stateful
terminal-straightening laws without claiming live bent geometry. The supported
boundary now leaves sequential reconstruction, reconstruction-time geometric
randomness, remaining insertion modes, and reference-geometry comparison
pending. The later complete Documenter build at `f8ed9e9` covers this
accumulated documentation.

Commit `03a9095` updates the changelog, getting-started workflow,
geometry-kernel guide, and supported-feature matrix after live bending was
coupled to PlantGeom. It documents parameter-aware reconstruction, persisted
`GravityBendingAngle` and then-current bending-draw attributes, parameter-free
MTG reconstruction, source-ordered sequential and terminal behavior, and the
realized-remainder fallback that, at that checkpoint, remained pending exact
legacy output-clock parity. The draw contract is superseded by the shared
`GeometryRandomDraw` in `0d05081`. The later complete Documenter build at
`f8ed9e9` covers this accumulated documentation.

Commit `99a2600` updates the changelog, geometry guide, developer architecture,
supported-feature matrix, and validation evidence after ended-axis geometry
projection. It documents the internal output-clock law without assigning it a
calendar or thermal-time unit, the audited MTG projection attributes, the
preallocated concurrent bending-result handoff, the imported-MTG fallback, and
the then-current 1,110-assertion sharded result. The later complete Documenter
build at `f8ed9e9` covers this accumulated documentation.

Commit `86d3755` updates the changelog, getting-started workflow,
geometry-kernel guide, developer architecture, supported-feature matrix, and
validation evidence after insertion mode 1 was coupled live. It documents the
fourth shared geometry draw, the `GeometryRandomDraw`,
`GeometryInsertionAngle`, and `GeometryPhyllotaxy` persistence contract,
parameter-free reconstruction, explicit modes-2-through-8 boundary, generic
PlantGeom zero-angle fix, concurrency-safe result cells and ordered source
references, and the current 1,128-assertion sharded result. Static checks pass;
the later complete Documenter build at `f8ed9e9` covers this accumulated
documentation.

Commit `26766f6` updates the changelog, getting-started workflow,
geometry-kernel guide, developer architecture, supported-feature matrix, and
validation evidence after straight insertion mode 3. It records the ignored
angle and phyllotaxy inputs, bearer-direction preservation, zero realized
insertion attributes, continued shared-draw use by lateral Young modulus, the
modes-2-and-4-through-8 boundary, and the current 1,135-assertion sharded
result. The later complete Documenter build at `f8ed9e9` covers this accumulated
documentation.

Commit `37be769` updates the same maintained documentation boundary after
source insertion mode 6. It records the mode-1 insertion followed by the
world-up secondary-axis projection, the persisted insertion mode and
plagiotropy attributes, the remaining modes 2, 4, 5, 7, and 8, and the current
1,148-assertion sharded result. The later complete Documenter build at
`f8ed9e9` covers this accumulated documentation. PlantGeom commit
`c7e67d1` separately corrects the generic gravity-bending callback docstring so
both positive and negative zero are documented as complete frame-preserving
no-ops.

Commit `83f506b` updates the maintained geometry, workflow, validation,
developer, supported-feature, and changelog boundaries after absolute modes 4
and 7. It documents PlantGeom's generic validated frame hook, AMAPSim's owned
absolute-frame equations and draw order, the nine persisted direction,
secondary, and normal components, the remaining modes 2, 5, and 8, and the
current 1,160-assertion sharded result. The later complete Documenter build at
`f8ed9e9` covers this accumulated documentation.

Commit `020244c` documents the pure mode-2, mode-5, and mode-7 angle kernels,
their separation from the unresolved live mode-2 and mode-5 frames, and the
current 1,183-assertion sharded result. The later complete Documenter build at
`f8ed9e9` covers this accumulated documentation.

Commit `8921af7` documents the live mode-8 boundary added by `cfc0dc8`: the
explicit `light_direction` keyword, legacy default as an opt-in value rather
than an implicit environment, source projection threshold, persisted light
and frame attributes, parameter-free replay, and the remaining live modes 2
and 5. Commit `4a3ece6` records the subsequent exhaustive validation: 756
broad, 430 architecture, and 20 quality assertions, for 1,206 total. A complete
Documenter HTML build passes with that evidence; the package environment was
verified restored afterward. This supersedes the historical pending-build
notes above.

Commit `4fe772e` adds the maintained biologist-modeler parameterization guide.
It documents source-file and measurement provenance, named botanical groups,
curve and process inspection, stochastic ensemble discipline, canonical
round-trip review, immutable parameter editing, and the current stage and
output boundaries. Its deterministic example is executed by the full
Documenter HTML build. This closes the generic modeler-guide deliverable;
The current working tree supersedes that boundary with the stage-driven Julia
workflow and the separate CLI application guide.

Commit `0c2c793` brings the repository README to the same geometry boundary.
Its shortest workflow now performs parameter-aware reconstruction, explains
mode 8's explicit light input and future light-interception-model producer role, and no
longer lists implemented mechanical bending as deferred.

Commit `e6c639d` documents `geometry_table` in the README, getting-started,
input/output, supported-feature, validation, and changelog pages. Commit
`ec70b57` records the complete current validation result: 780 broad, 430
architecture, and 20 quality assertions, for 1,230 total. The full Documenter
HTML build passes at that commit through the controlled package-session
activation path, and the root package environment is restored afterward.

Commit `70bb182` documents the optional geometry-envelope manifest and
comparison path supplied by `18d4d30`, including the exact inspected legacy
field mapping, case-specific tolerance requirement, and remaining organ-pairing
and mesh exclusions. Current local validation passes 793 broad,
430 architecture, and 20 quality assertions, for 1,243 total; the hermetic
Python harness passes 21 tests. The complete Documenter HTML build passes and
the root package environment is restored afterward.

Commit `9192b95` closes the independent parameter-unit documentation
deliverable. It records legacy geometry lengths and coordinates as centimetres,
source `.fpa` angles as degrees converted with the exact historical factor to
normalized radians, physiological age as an ordinal vigor state, and internal
development time as the legacy virtual coordinate whose physical unit remains
unresolved. It names `young_modulus` as the one unresolved
mechanical unit, documents the geometry-table and MTG consequences, and keeps
Unitful at downstream conversion boundaries instead of adding a core
dependency. The complete Documenter HTML build passes.

PlantGeom commit `f6b4c4a` adds a generic positive finite
`coordinate_scale` to OPF read/write while retaining the existing
metres-to-centimetres default, accepts case variants used by captured legacy
OPF 2.0 files, and maps mesh IDs directly when `shapeBDD` is absent. Both
authentic captured OPFs parse with `coordinate_scale=1.0`: Rauh contains 70,556
nodes, 51,154 geometry-bearing nodes, and six reference meshes; Merisier
contains 96,139 nodes, 78,467 geometry-bearing nodes, and eleven reference
meshes. Commit `57408a7` writes and reads an optional topology `index` attribute
so native MTG sibling indices survive OPF round trips while old files fall back
to their existing ID behavior. PlantGeom's focused OPF group passes 99
assertions. A clean complete sibling-package run remains a release integration
gate and must use the ordinary developed dependency graph without compatibility
workarounds.

AMAPSim commit `26fc572` selects standalone embedded OPF 2.0 as the public
geometry-interchange format. It validates complete internode geometry, delegates
to PlantGeom at scale one, preserves atomic and overwrite behavior, supports
extension inference and explicit format selection, and keeps native `:Scene`
validation on read. MTG remains the full restart-oriented format, OPF imports
contain materialized meshes, and OPS bundles remain deferred. Commit `c41d36f`
proves that the same standalone native scene preserves two plants with distinct
identities, primitive dimensions, and geometry without requiring OPS. Commit `9bb430c`
documents this boundary throughout the README, getting-started,
parameterization, I/O, validation, architecture, supported-feature, and
changelog pages. Commit `f8ed9e9` documents the tested multi-plant standalone
scene boundary and updates the evidence count. Commit `613ec5b` originally
moved the recorded PlantMeteo dependency to tested `main` commit
`141c85e7f742`; the current snapshot is `b6bc3cfc257f`. The refreshed docs
graph develops that checkout together with PlantSimEngine `16822f2e96ad` and
currently resolves Bonito 5.1.1, Documenter 1.17.0, HTTP 2.6.3, and Reseau
1.3.4. The earlier exact sibling verification passes 1,903/1,903
PlantSimEngine assertions at that clean commit and 337/337 PlantMeteo
assertions at `141c85e7f742`. The current PlantMeteo snapshot passes a fresh
full `Pkg.test()`; the dirty PlantSimEngine checkout reached Kaimon's
10-minute inactivity timeout without a result. At the earlier checkpoint,
recorded AMAPSim validation passed 809 broad, 430 architecture, and 20 quality
assertions, for 1,259 total. The
complete Bonito docs build and its static-export integrity check replace the
earlier Documenter HTML-only gate.

Fresh Kaimon validation before the schema-4 additions passes the complete
1,493/1,493 package suite through ordinary `Pkg.test()`. The current
post-fixture TestItemRunner package run passes 1,986/1,986 in 4m17.3s, with the
fixture item at 430/430 and manifest item at 108/108. The aggregate includes
128/128 geometry-kernel, 157/157 geometry-reconstruction, 462/462 architecture,
and 35/35 package-quality assertions. The isolated Makie extension passes 9/9 and the
offline legacy support suite now passes 79/79. The complete Bonito documentation build and
static-export integrity gate pass 3/3 after the performance, landing-page,
public-workflow, CLI, plagiotropic-frame, and validation-evidence changes. The
development setup helper now captures Git command output through
explicit temporary files, and its regression item passes directly under
Kaimon. Authentic one-step
workload metadata records 217 nodes and 43 processed events for Rauh, 3,597
nodes and 1,340 processed events for Merisier, 433 nodes and 86 events for two
coordinated Rauh plants, and 7,229 nodes and 2,596 events for two coordinated
Merisier plants.

The latest Kaimon-controlled runs pass the complete 2,084/2,084 package suite
on Julia 1.10.11 with HTTP 2.6.3 in 3m05.1s and on Julia 1.12.1 with HTTP
2.6.3 in 7m24.1s after the benchmark-workspace correction,
two-tier API review, and fixture-ledger addition. This includes 148/148
geometry-kernel, 163/163 geometry-reconstruction, 11/11 fixture-ledger, 13/13
development-setup, and 56/56 package-quality assertions. The fixture verifier validates twelve
registered fixtures and snapshots all 38 fixture files before tests; the
reusable workflow verifies those bytes afterward and uploads the snapshot
with Julia and complete manifest-status evidence. A shared versioned
`dev/record_environment.jl` writer now records system information and the full
manifest-mode status for the core, Makie-extension, CLI, and Bonito-docs
graphs, including the benchmark smoke graph; each workflow archives that
report, while the stdlib-only Python job archives equivalent interpreter and
platform metadata. The static-export gate checks all six evidence-producing
workflows. These are local path-developed
graph results, not remote candidate or registered-installation evidence. The quality
item pins the 25-name ordinary export set, the 126-name implementer namespace,
their disjointness, and identity of every implementer alias. The complete
Bonito 5.1.1 documentation build and built-in static-export integrity gate
pass on this source. These engineering gates do not establish a scientific
lateral-geometry or mesh acceptance tolerance.

The matched-horizon diagnostic runs the public Julia workflow against the exact
captured parameter hashes at Rauh age/stage 14 and Merisier age/stage 20, seed
1. It exposed and fixed the missing public `zone_count`, premature next-unit
scheduling after early cycle completion, shared lateral-site occupancy across
different productions, branching from nature-2 simple organs, and delayed
branch birth at the processing event rather than the bearer's theoretical
growth-unit end. Source inspection also established that `OutputMtgAmapsim`
omits nature-2 subtrees and that legacy `E` rows represent developed test
positions, including positions whose internodes were unrealized. The comparator
and Julia manifest now reproduce this scope without hiding the complete native
topology counts.

At stage 14, Rauh matches all nine global structural and axis-state metrics:
9,613 axes, 12,299 developed growth units, 17,983 developed zones, 47,050 `E`
elements, 1,708 active axes, and 7,905 ended axes, with zero dead or unclassified
axes in both runs. Schema-2 summaries and current Julia manifests extend this
to eight metrics at every global branching order from zero through four, for
49/49 exact metrics. This is exact shared MTG structural parity at the selected
horizon, not exact event, random-number, geometry, or mesh parity. At stage 20,
Merisier remains unequal: legacy versus Julia counts are 1,375 versus 1,306
axes, 4,910 versus 5,200 growth units, 7,652 versus 7,549 zones, and 67,038
versus 65,333 `E` elements. Its primary axis is exact at 20 growth units and 505
internodes. Of the 49 global and per-order metrics, 30 differ: order zero is
exact; orders one and two are larger in Julia; and orders three and four are
smaller. This directly measures the higher-order stochastic redistribution.
Because the package deliberately uses the documented Julia random stream rather
than the historical generator, the next scientific gate is an agreed ensemble
criterion and holdout cases, not seed-1 topology forcing.
Schema-5 summaries add a deliberately partial physiological-age comparison.
Rauh's four directly observed categories, ages 1, 61, 71, and 76, match exactly;
the 6,615 Julia age-78 axes are not asserted against the 6,615 legacy axes whose
OPF branches have no own `<phyAge>`. Merisier matches 3 of 28 directly observed
age categories, with a maximum absolute count difference of 85. The raw legacy
MTG/OPF has no ramification-mechanism field, so Julia's complete branch-type
manifest rows remain unavailable for authentic comparison rather than being
inferred from OPF class or branching order.
The current summaries and manifests also provide a complete attachment-rank
stratum for every lateral axis at every branching order. Rank is the positive
one-based local `E` or test-position index on the immediate bearer axis; it is
not geometric height or a whole-plant primary-axis rank. The comparator
validates that each rank table sums to the visible axis count minus the unique
primary axis and zero-fills absent categories. Rauh matches all 157 union-rank
metrics with 9,612 lateral axes on each side. Merisier matches 27 of 301
union-rank metrics, has a maximum absolute count difference of 41, and retains
the known total difference of 1,374 legacy versus 1,305 Julia lateral axes.
Schema-4 summaries and manifests retain the schema-3 order-0 geometry
row by row. After classifying the parameter-derived initial internode as a
runtime-only scaffold, all 238 Rauh and 505 Merisier rows pair without gaps.
Rauh passes an explicit `0.12`-cm case tolerance and Merisier passes `0.08` cm.
The remaining submillimetre-to-millimetre coordinate drift is traced to the
legacy C++ `0.0001` near-vertical frame perturbation, which deliberately leaves
the frame non-orthonormal; AMAPSim documents that artifact instead of weakening
PlantGeom's proper-frame invariant. These case tolerances do not replace the
still-unapproved ensemble criteria, lateral-geometry acceptance, or mesh-acceptance gate.
The derived manifests, summaries, and reports remain external exploratory
evidence, and no reference fixture is promoted by this diagnostic alone.

The same schema now assigns every historical-MTG-visible axis a recursive path
of bearer-axis internode index and local visible-child rank. The opt-in Julia
manifest reconstructs that identity without process-local MTG IDs and retains
visible axes without realized geometry as empty tables. In the authentic Rauh
stage-14 case, all 9,612 lateral-axis paths match and all 46,185 realized
lateral internode rows pair; 627 legacy developed positions remain explicit
unmatched entries because the corresponding Julia axes have no realized
internode. The original secondary-axis bridge produced maximum absolute
differences of 652.495 cm in `XX`, 802.962 cm in `YY`, and 121.829 cm in `ZZ`.
Correcting insertion modes 1 and 6 around the bearer normal and then rephasing
every bent bearer reduced those intermediate maxima to 52.479 cm, 51.821 cm,
and 21.343 cm. The remaining depth-3 reversal began on the first segment and
shared a constant roll offset across every child of the same bearer. Raw OPF
matrices confirm the cause: on path `[15, 1, 64, 1]`, minimal rotations between
successive main directions reconstruct the authentic secondary and normal axes
within `2.6e-6`, whereas PlantGeom's generic bending stage rebuilt them from
world up. The inspected revision-842 C++ tree still calls its final leveling
helper after mode-8 flexion, so the transported-roll rule is attributed to the
authentic binary capture; that binary's exact source revision remains unknown.

AMAPSim now establishes the legacy primary phase once, retains PlantGeom's
validated gravity-bend plane for the main direction, and applies each bending
rotation to all three frame axes. The primary maxima remain unchanged at
0.118500 cm, `9.59e-8` cm, and 0.000809 cm in `XX`, `YY`, and `ZZ`. Lateral
maxima fall to 0.115435 cm, 0.030681 cm, and 0.046105 cm, with only numerical
noise in `Dia`. Across depths 1 through 4, mean first-segment direction errors
range from `0.00607°` to `0.01368°`; the largest is `0.15163°`. The explicit
0.12-cm case diagnostic passes all common-row fields, but the overall lateral
comparison remains unequal because of the 627 explicit unrealized positions.
No scientific lateral tolerance is accepted and mesh acceptance remains
separate. The fresh external Julia manifest is 12,515,117 bytes with SHA-256
`6bf0ead20ed3672d80adae215a031fe5558946da3f186e1308ef41cc022639f8`;
the compact 130,543-byte derived report has SHA-256
`f2864eef50f4725b3f295f959e30937d54b328ee81b14b17eba8645e7b59b61e`.

Merisier's age-20 report exposes the independent stochastic topology residual
before applying any coordinate criterion. The legacy and Julia results contain
1,374 and 1,305 lateral paths respectively; 96 paths are common, 1,278 are
legacy-only, and 1,209 are Julia-only. All 6,781 internode indexes on common
paths pair. Their maximum absolute differences are 331.970 cm in `XX`,
251.086 cm in `YY`, 107.411 cm in `ZZ`, and `7.64e-8` cm in `Dia`. The
authentic computation published its manifest after Kaimon's ten-minute
inactivity timeout, so the artifact and report were validated from disk while
the timeout itself is not classified as a pass or failure.

The working tree also adds a read-only OPF mesh materializer, a provenance
summary, an explicit bound comparator, and the matching opt-in Julia manifest
layer. A native stage-2 Rauh OPF round-trip matches all 194 geometry instances,
3,104 vertices, 3,104 triangles, and six XYZ bound endpoints exactly at zero
tolerance, validating the independent Python and PlantGeom paths. Authentic
Rauh has 51,154 legacy versus 50,527 Julia geometry instances, exactly the 627
unrealized-position gap above; its bound endpoint differences reach 70.807 cm.
Merisier has 78,467 versus 74,152 instances and bound differences up to
17.858 cm. Vertex and triangle counts are reported separately because the
implementations use different tessellations. The diagnostic layer is complete,
but no mesh-bound tolerance or exact-discretization requirement is accepted.

The current working tree adds a hermetic ensemble evaluator for the next gate.
It accepts immutable indexes of legacy summaries and Julia run manifests,
verifies parameter, horizon, embedded seed, relative-path, and file-hash
provenance, and requires exact predeclared calibration and holdout seed sets.
Each partition independently reports means, sample standard deviations,
normal-approximation confidence intervals, configurable quantiles, symmetric
relative mean and quantile differences, and empirical-CDF distances. Every
declared threshold must pass in both partitions. Global,
`branching_order.<order>.<metric>`, directly observed
`bearer_rank.<rank>.axis_count`, `physiological_age.<age>.axis_count`, and instrumented
`branch_type.<type>.axis_count` criteria are supported. Julia manifests provide
complete physiological-age and branch-type rows. Legacy OPF supplies raw
first-growth-unit `<phyAge>` values for 2,998 of 9,613 Rauh axes and 1,332 of
1,375 Merisier axes; absent ages remain unknown. The raw legacy MTG/OPF does
not expose ramification mechanism, so current branch-type comparison remains
unavailable rather than inferred. The evaluator deliberately does not select
Merisier thresholds or claim acceptance: reviewed seed partitions,
biologically meaningful limits, actual ensemble capture and Julia runs, and
holdout evaluation remain pending. The complete offline support suite passes
79/79 tests. It now includes explicit future-version rejection, a version-1
canonical MTG converter that removes
only a strictly recognized line-1 generation timestamp into a new file and a
read-only promotion auditor that rejects changed inputs, raw outputs, capture
metadata, normalization, summaries, or unreviewed proposal fields.

The current Rauh and Merisier promotion proposals pin both fresh-run
manifests, the raw comparison, image and `gaspp` hashes, both normalization
manifests, one identical canonical MTG hash, the schema-5 structural summary,
and the compact mesh summary. Fresh audits against the external 2026-08-04
captures and read-only source bundles pass every technical check. The proposed
payloads are 3,172,640 bytes for Rauh and 3,583,548 bytes for Merisier: the
complete staged input, one canonical MTG, one normalization record, and one
mesh summary. Full 12,036,334-byte and 13,032,253-byte schema-5 diagnostic
summaries remain external and hash-pinned. No private file has been copied into
`test/fixtures`; exact scope review and scientific acceptance remain separate
pending gates.

The current working tree also promotes the first twelve hermetic package
reference bundles. `synthetic_unbranched_stage1` contains a complete
version-2 input, fixture and expected-output hashes, an exact two-event trace,
and the complete 17-row scene topology.
`synthetic_immediate_stage1` forces a two-axis immediate whorl in one parent
event and pins its complete 21-row topology.
`synthetic_immediate_semimarkov_stage1` selects the immediate semi-Markov
residence law, forces a two-axis whorl in one parent event, and pins the same
complete 21-row topology under a distinct deterministic seed.
`synthetic_delayed_stage1` forces two delayed axes only at parent
growth-unit completion and pins its complete 23-row topology.
`synthetic_cycle_delayed_stage1` forces one axis at an internal cycle
boundary in a three-event parent trace and pins its complete 25-row topology.
`synthetic_traumatic_stage1` forces one axis during a fatal parent event and
pins its complete 18-row topology.
`synthetic_dormancy_stage3` pins the root bud's two-unit initial dormancy,
wake-up time, and resumed apical events.
`synthetic_progressive_pruning_stage5` pins two terminal-growth-unit removals,
the subsequent whole-axis removal, and the final scene-plus-plant topology.
`synthetic_failed_test_stage1` pins an unrealized test site with no internode
and the bud retained at that site.
`synthetic_death_total_pruning_stage1` pins deterministic apical mortality and
the same-time total-pruning event that removes the complete dead axis.
`synthetic_independent_two_plant_stage1` pins a complete shared scene with
independently derived seeds and proves each plant's semantic event trace,
summary, and node-ID-independent local topology match its isolated run.
`synthetic_coupled_two_plant_stage1` pins five globally interleaved events and
the exact observations made by a deterministic cross-plant modifier after each
event. The modifier observes the updated source and target state, then injects
a target-plant `:noop` event at legacy horizon 0.75 through its private queue.
Every manifest labels its case as authored synthetic, algorithmic-only, and
not calibrated; `test/fixtures/index.toml` pins all twelve fixture manifests.
Normalization version 2 retains the version-1 event contract while encoding
`missing` and `nothing` distinctly and admitting mechanism-specific dormancy
and pruning fields. The 430/430 focused assertions validate path
containment, all hashes, immutable read-only consumption, normalized
structural summaries, event rows, topology rows, explicit length tolerances,
and the timing, mortality, dormancy, semi-Markov, pruning, unrealized-site,
same-time death/pruning, and per-plant independence distinctions among the
covered mechanisms. This closes twelve deterministic exact-trace cases,
including all eight integration-fixture roles enumerated in Section 6.5;
authentic Rauh or Merisier promotion remains.

A local exact-tag audit finds the selected MultiScaleTreeGraph revision at
`v0.15.5`. The selected PlantSimEngine and PlantGeom revisions have no exact or
containing local tag, so ordinary release installation remains blocked on
immutable releases of those required APIs. PlantMeteo `v0.8.5` contains, but
is not exactly equal to, the selected tested revision.
On 2026-08-08, a read-only `git ls-remote --tags origin` refresh likewise
found no remote tag pointing at the selected PlantSimEngine or PlantGeom
revision, so the immutable-release blocker is current rather than inherited
only from the local tag cache.

The maintained Bonito manual now includes
`docs/src/92-release-checklist.md`. It records the current dependency and
fixture hashes, the below-1.0 versioning contract, the scientific acceptance
ledger, clean core/extension/CLI/docs/reference/benchmark jobs, direct-license
and redistribution checks, and the final tag, registration, and deployment
evidence. It deliberately leaves dependency releases, authentic acceptance,
candidate benchmarks, clean registered installation, and remote candidate
workflow entries unchecked.

- extend event-level exact comparisons beyond the initial synthetic
  unbranched and four branch-timing cases to dormancy, semi-Markov, pruning,
  and reviewed authentic fixtures where supported;
- run stochastic ensembles and holdout cases from immutable private or synthetic fixture inputs;
- verify that the complete Julia package test suite passes without Docker, `gaspp`, `AMAPSTUDIO_ROOT`, or network access;
- keep legacy capture refreshes in the external testbed and review fixture promotions separately from implementation changes;
- profile event processing, lifecycle refresh, topology mutation, and geometry rebuilding;
- batch mutations only when it leaves event semantics unchanged;
- complete the README, user, modeler, contributor, and API documentation begun in earlier phases;
- verify all documentation links, the selected Bonito build, and static export in the docs CI job; test interactive examples separately and keep ordinary non-interactive fallbacks for essential scientific results;
- document unsupported legacy options and plugins explicitly (implemented in
  the current working tree as a maintained command-line, callback, and plugin
  boundary page; its documentation gate inventories 20 historical command
  markers and all 39 archived process and output plugin directory names);
- run the CI matrix, package-quality checks, extension job, CLI job, docs build, and benchmark baselines;
- close every unchecked release-checklist item for `[compat]`, CHANGELOG,
  CITATION, LICENSE, fixture redistribution, public exports, dependency
  releases, clean environments, scientific acceptance, benchmarks, and
  deployment before registration or tagging.

Exit test: the agreed equivalence targets, complete test suite, documentation build, and selected performance cases pass from a fresh environment.

Commit checkpoints:

- `test: validate AMAPSim reference simulations` (the current working tree
  adds the first hashed, self-contained synthetic exact-trace and topology
  fixture; authentic reference promotion remains pending);
- `test: summarize legacy MTG structure` (support tool complete as `11db6f1`;
  the current working tree adds schema-5 counts by FORM-A global branching
  order, complete local bearer-axis test-position ranks, and directly recorded
  first-axis-growth-unit OPF physiological ages; reviewed case-summary
  promotion remains pending);
- `test: compare legacy and Julia structure` (comparison tool complete as
  `9e4ce75`; the current working tree adds source-aware export scope and
  branching-order and bearer-rank strata, reaches 49/49 exact global/order
  metrics plus 157/157 exact rank metrics for Rauh, and localizes 30 Merisier
  global/order differences plus its rank distribution; ensemble acceptance,
  event-level comparison, and reviewed fixture promotion remain pending);
- `test: compare stochastic reference ensembles` (hermetic criterion, index,
  provenance, calibration/holdout, summary-statistic, and immutable-output
  support is implemented in the current working tree for global,
  global-branching-order, complete local bearer-rank, directly observed
  physiological-age, and instrumented branch-type metrics; the raw legacy
  output has no branch mechanism, and reviewed thresholds and seeds, actual
  runs, and acceptance remain pending);
- `fix: preserve ordered delayed probabilities` (complete as `9258e1e`);
- `perf: add reproducible benchmark suite` (complete as `66bd239`);
- `perf: reduce architecture simulation overhead` (implemented in the current
  working tree by caching invariant geometry-position scope counts; authentic
  Merisier allocations fall by about 57% with unchanged workload counts);
- `perf: record benchmark workload counts` (implemented in the current working
  tree with deterministic topology, event, and output-row metadata);
- `docs: document current AMAPSim workflows` (complete as `bd0add4`);
- `docs: explain botanical and developer architecture` (complete as `b8b4ccb`);
- `docs: document validation evidence` (complete as `5d74c54`);
- `docs: document live bud dormancy` (complete as `a340c85`);
- `docs: document spatial sympodial orientation` (complete as `099adad`);
- `docs: complete sympodial orientation boundary` (complete as `23a6db1`);
- `docs: document mechanical bending kernels` (complete as `b057287`);
- `docs: document terminal bending kernels` (complete as `f42be6d`);
- `docs: document live mechanical bending` (complete as `03a9095`);
- `docs: document ended-axis geometry projection` (complete as `99a2600`);
- `docs: document mode-one geometry randomness` (complete as `86d3755`);
- `docs: document straight insertion mode` (complete as `26766f6`);
- `docs: document secondary-up insertion mode` (complete as `37be769`);
- `docs: document absolute insertion frames` (complete as `83f506b`);
- `docs: document remaining insertion angle laws` (complete as `020244c`);
- `docs: document light-directed insertion` (complete as `8921af7`; full
  Documenter HTML build passed);
- `docs: record light insertion validation` (complete as `4a3ece6`; full
  Documenter HTML build and 1,206-assertion sharded validation passed);
- `docs: guide species parameterization` (complete as `4fe772e`; full
  Documenter HTML build passed);
- `docs: align readme geometry boundary` (complete as `0c2c793`);
- `feat: expose deterministic geometry tables` (complete as `28ba344`);
- `docs: document geometry table output` (complete as `e6c639d`; full
  Documenter HTML build passed);
- `docs: record geometry table validation` (complete as `ec70b57`; full
  Documenter HTML build and 1,230-assertion sharded validation passed);
- `feat: compare legacy geometry envelopes` (complete as `18d4d30`; focused
  Julia manifest tests and all 22 hermetic harness tests passed);
- `docs: document geometry envelope comparison` (complete as `70bb182`; full
  Documenter HTML build and 1,243-assertion sharded validation passed);
- `docs: define parameter unit conventions` (complete as `9192b95`; full
  Documenter HTML build passed);
- `feat: support native OPF plant output` (complete as `26fc572`; 26 focused
  high-level output assertions and the exhaustive shards pass);
- `docs: document native OPF workflow` (complete as `9bb430c`; full Documenter
  HTML build and 1,255-assertion sharded validation passed);
- `test: cover multi-plant OPF round trips` (complete as `c41d36f`; 30 focused
  output assertions and 809 broad assertions passed);
- `docs: clarify multi-plant OPF output` (complete as `f8ed9e9`; full
  Documenter HTML build passed and the root environment was restored);
- `chore: refresh developed dependency revisions` (complete as `43b6f8a`;
  setup validation and all 20 package-quality assertions passed);
- `docs: record Bonito precompile gate` (complete as `1d4fcfd`; isolated
  dependency resolution reached Bonito 5.1.1 and HTTP 2.6.1, Bonito failed to
  precompile on `serve_task`, and the full Documenter HTML build passed; this
  historical gate is superseded by the passing refreshed graph);
- `chore: track PlantMeteo main revision` (complete as `613ec5b`; PlantMeteo
  `141c85e7f742` on `main`, with 337/337 assertions passing);
- `docs: adopt Bonito v5 renderer` (complete as `3f4c0a5`; clean minimal spike,
  complete docs build, static-export integrity check, and 26/26 focused setup
  and package-quality assertions pass; Bonito remains absent from the main
  project);
- `docs: add interactive WGLMakie visualization` (implemented in the current
  working tree; clean docs test passes in 50.3s with an explicit numerical
  fallback and static-export assertions);
- `docs: add Bonito landing page` (implemented in the current working tree with
  native hero, actions, feature cards, a local architecture illustration, and
  explicit task-oriented navigation; the rebuilt page passes the 3/3 docs gate
  and a browser check confirms one hero, six feature cards, three actions, the
  local SVG, and no console warnings or errors);
- `ci: validate docs before deployment` (complete as `f71c2cf`; the complete
  Bonito build and static-export check pass before `deploydocs` can run);
- `ci: validate pinned development environments` (complete as `b553f83`);
- `ci: test legacy harness support code` (complete as `f1e85ff`);
- `chore: prepare AMAPSim release metadata and compatibility` (metadata and
  compat audit complete as `99df370`; immutable dependency release availability
  remains a registration gate).
- `docs: add release-readiness checklist` (implemented in the current working
  tree; exact dependency and fixture revisions, versioning, scientific,
  environment, benchmark, licensing, registration, and deployment gates are
  recorded while unresolved candidate entries remain explicitly unchecked).
- `docs: record legacy command-line and plugin boundaries` (implemented in the
  current working tree; exact `gaspp` option mappings, the no-binary-ABI rule,
  typed Julia composition points, known intentional differences, and all 39
  archived plugin directory names are checked by the Bonito documentation
  gate).

## 8. Commit discipline during implementation

Commit regularly after each independently testable, green slice. In particular:

- include regression tests in the same commit as the behavior they protect;
- keep parser, RNG, topology, botanical rules, geometry, and visualization changes separable;
- never mix regenerated reference fixtures with the code change being evaluated against them;
- never execute the external legacy testbed from `test/runtests.jl` or make it a required CI gate;
- never update expected package-test outputs automatically during a test run;
- promote input and expected-output fixtures only in a separate provenance and fixture-scope review;
- inspect `git status` and the staged diff before every commit so existing user changes are not captured accidentally;
- do not commit `.DS_Store`, build outputs, generated documentation, local manifests, or large exploratory traces;
- avoid WIP commits with failing tests unless explicitly requested;
- make changes in sibling packages as separate commits in those repositories;
- record the tested sibling commit in AMAPSim only after its own test suite passes;
- do not rewrite history or squash the incremental implementation commits without an explicit request.

The pre-existing `Project.toml` edit and dependency setup were reviewed before
the first implementation commit. Continue the same explicit-scope review for
every checkpoint. This temporary plan itself can remain untracked and be
removed once its content is migrated into maintained docs and issues.

## 9. Documentation deliverables

Documentation must be implemented with each public feature rather than postponed until final validation. Phase checkpoints should add or revise the relevant page, its public docstrings, and at least one tested example in the same commit as the feature whenever practical.

Use Documenter.jl for page structure, doctests, cross-references, and API generation, with Bonito v5 as the documentation renderer. The clean 2026-08-06 spike resolved Bonito 5.1.1, Documenter 1.17.0, and HTTP 2.6.1 together with the recorded local PlantSimEngine and PlantMeteo `main` revisions and completed a minimal `Bonito.DocumenterBonito()` static build. The [Bonito v5 announcement](https://discourse.julialang.org/t/ann-bonito-v5/138058), [release description](https://bonito.sh/dev/v5-release.html), and [Bonito repository](https://github.com/SimonDanisch/Bonito.jl) describe the format as retaining ordinary Documenter Markdown while allowing interactive examples to be exported to static HTML. Configure it only in the documentation environment:

```julia
using AMAPSim
using Bonito
using Documenter

makedocs(
    modules=[AMAPSim],
    sitename="AMAPSim.jl",
    format=Bonito.DocumenterBonito(),
    pages=[...],
)
```

Bonito and WGLMakie must appear only in `docs/Project.toml`, never in AMAPSim's `[deps]`, `[weakdeps]`, or extension triggers. Bonito v5 requires Julia 1.11 or newer, so the docs workflow uses Julia 1.11 while core package tests continue to cover the declared Julia 1.10 minimum. `dev/setup.jl --docs` must use `Pkg.develop` for the exact recorded sibling checkouts, including PlantMeteo `main`, before resolving the docs environment. The first interactive example is a small deterministic multi-plant scene accompanied by a numerical `geometry_table` result from the same reconstruction. Future examples must retain an equivalent static image or deterministic non-interactive result so the scientific content remains useful when WebGL is unavailable. Build the complete site and run `docs/check_static_export.jl` in CI; the check requires local assets, serialized Bonito state, static rather than server-backed session initialization, and the WGLMakie bundle, canvas, and fallback markers. The tracked docs preferences disable the Bonito and WGLMakie optional precompile workloads that currently enter Bonito 5.1.1's incompatible HTTP server helper; they do not disable either package or the clean executed example.

Organize the maintained documentation explicitly as:

1. **Home:** purpose, supported compatibility level, and links to the shortest workflows.
2. **Getting started:** read a parameter file, generate a plant at a stage, inspect the MTG, write an output, and visualize it.
3. **User guides:** Julia high-level API, CLI application, multiple plants, output formats, and visualization.
4. **Parameterization:** botanical concepts, `.fpa` format, normalized Julia parameters, units, validation, and parameter provenance.
5. **Model composition:** PlantSimEngine integration, coupling to other models, PlantMeteo boundaries, lifecycle behavior, and output routing.
6. **Validation:** reference cases, statistical equivalence, exact compatibility modes, tolerances, fixture provenance, and known differences.
7. **Developer documentation:** architecture, event scheduling, MTG mutation, RNG semantics, performance, traceability matrix, and contribution workflow.
8. **Reference:** curated public API, models and processes, configuration and file formats, then generated docstrings.

As features become real, migrate this plan into at least:

- a getting-started simulation tutorial;
- a botanical concepts page explaining physiological age, bud automata, growth units, cycles, zones, and lateral production;
- a legacy `.fpa` parameter reference and conversion guide;
- a PlantSimEngine composition guide for multiple plants and other models;
- a PlantGeom and optional Makie visualization guide;
- a developer architecture page for event scheduling, MTG mutation, and RNG semantics;
- a validation and provenance report with cases, seeds, metrics, tolerances, and known differences;
- an unsupported and planned legacy-feature matrix;
- a public API guide for `read_parameters`, model construction, plant generation, output writing, and visualization;
- an application guide documenting CLI arguments, exit codes, output naming, manifests, and examples;
- a file-format page stating exactly which MTG, OPF, OPS, or related dialects are read or written;
- a contributor setup page distinguishing local Kaimon/path development, pinned CI integration, and release installation.

Organize the maintained documentation for the four audiences identified by the historical project: end users who run simulations and inspect plants, biologist-modelers who derive and edit species parameters, model contributors who couple functional or environmental processes, and core developers who maintain the scheduler, topology, and compatibility layer. The common path should remain short, while parameter provenance and extension contracts receive dedicated technical pages.

Doc examples should run in tests where practical. Pure simulation and output examples should be doctested or shared with package tests. Interactive Bonito/WGLMakie examples should use small deterministic synthetic plants and have a separate static-export smoke test rather than making the core doctest job load a graphical backend. The public API reference should be generated from docstrings after the placeholder API is removed.

## 10. Risks and explicit decision gates

| Risk | Consequence | Mitigation or gate |
| --- | --- | --- |
| AMAPStudio supplies reference assets but no native macOS runtime | Reference execution depends on an old Linux binary and its dynamic libraries | Run the Linux64 bundle in a pinned `linux/amd64` Docker environment with read-only source mounts and recorded hashes. |
| Bundled binary revision is not yet tied to the SVN source | A mismatch may be mistaken for a Julia translation error | Record the binary hash, treat its revision as unknown, and ask AMAP for build provenance before claiming source-level parity. |
| Archived AMAPStudio outputs lack complete command and seed provenance | They cannot yet serve as exact golden fixtures | Regenerate new cases with explicit commands and use archived files only for orientation until independently reproduced. |
| The private repository is later made public | Private AMAPStudio-derived fixture inputs or outputs may be exposed unintentionally | Mark authentic fixtures `private_reference = true` and audit or remove them before changing repository visibility. |
| The external legacy testbed is treated as a package test | `Pkg.test()` becomes dependent on Docker, proprietary files, host paths, emulation, and legacy runtime behavior | Keep the testbed under `reference/legacy/`; package tests consume only promoted fixtures and never invoke `gaspp`. |
| Legacy output contains volatile metadata | Fixed-seed raw hashes differ even when model content is unchanged | Preserve both raw outputs, identify the exact field, and generate a separate versioned canonical artifact for comparison. |
| A fixture is copied without its capture provenance | A passing comparison cannot be traced to an executable, command, seed, or normalization rule | Require a promotion manifest with input, raw, derived, binary, image, and converter hashes. |
| Exact RNG and draw order are undocumented | Same seed may produce a different tree despite equivalent probability laws | If same-seed parity is required, port and test the generator and helpers, then compare event traces from the first draw onward. |
| Standard distribution samplers change draw consumption between package versions | A fixed seed can generate a different individual plant while ensemble behavior remains equivalent | Treat standard mode as statistical equivalence, record manifests and hashes, and use `LegacySampling` only for declared same-seed compatibility. |
| Positional parameter format is large and brittle | A one-line shift can silently map every later parameter incorrectly | Lossless parser, explicit expected counts, named mapping table, and full coverage for every index. |
| A package abstraction changes legacy boundary semantics | Interpolation or queue behavior can diverge at edge cases | Keep narrow AMAPSim wrappers and test position offsets, endpoint clamping, deterministic probabilities, tie ordering, cancellation, and rescheduling explicitly. |
| MTG schema overuses scales or loses failed tests | Branching ranks and exported topology can diverge | Complete the schema spike and retain one `TestSite` or `Metamer` for every developmental test. |
| Lifecycle refresh changes event semantics | New buds may run too early or too late | Keep the AMAPSim event loop plant-scoped and add an exact lifecycle timing test. |
| Mutable state is placed in shared model objects | Plants or simulations contaminate each other | Keep all runtime state in statuses and add multi-plant independence tests. |
| Per-plant queues lose the legacy shared-scene order | Competition or other cross-plant feedback observes a different scene state | Retain the scene coordinator, explicit after-event hard-call contract, past-event guard, and hashed coupled two-plant trace. |
| Geometry differences obscure topology errors | Debugging starts at the wrong layer | Validate events and topology before dimensions, then meshes, then rendered images. |
| Development branches drift | A result cannot be reproduced later | Record local path, branch, commit, Julia version, and parameter hashes for every reference run. |
| Path-developed sibling packages are mistaken for an installable release | CI or users cannot resolve the package outside the developer machine | Maintain separate local, pinned integration, and tagged release contracts; block release until required upstream APIs exist in immutable versions. |
| Public documentation describes an older model version | A published conceptual rule may not match the selected executable | Record the source for every compatibility claim and prefer the pinned source or executable behavior for numerical parity. |
| A generic package is modified for an AMAPSim special case | Upstream APIs become coupled to one model | Require a generic minimal test and separate upstream commit before accepting such a change. |
| Optional Makie code leaks into core dependencies | Package load and installation become unnecessarily heavy | Enforce weak dependency and extension tests in CI. |
| Bonito or WGLMakie leaks into the core package | Users pay documentation and browser dependencies merely to simulate a plant | Keep them in `docs/Project.toml`, use a docs-specific Julia version, and test that the minimum-Julia core environment resolves without them. |
| The docs resolver substitutes an older registered PlantMeteo or PlantSimEngine revision | Bonito's HTTP graph fails even though the reviewed local branches are compatible | Provision the recorded commits, use `Pkg.develop` through `dev/setup.jl --docs`, and verify exact revisions before resolving and building docs. |
| Interactive documentation fails after static deployment | Tutorials build locally but plots or widgets are unusable on the published site | Add static-export CI, small deterministic examples, and a non-interactive fallback for essential scientific results. |
| The high-level API hides PlantSimEngine or duplicates its runtime | Simple and advanced workflows diverge and fixes must be implemented twice | Make high-level functions thin constructors and orchestrators that return or expose ordinary `CompositeModel`, `Simulation`, and MTG objects. |
| Standalone OPF is mistaken for complete restart state or for a matched legacy result | Materialized meshes are treated as procedural reconstruction data, or format readability is overstated as scientific parity | Keep MTG as the complete restart format, require native `:Scene` validation and reconstructed internodes, document scale one and the embedded OPF 2.0 dialect, and keep matched-stage reference claims separate. |
| OPS bundles are added without a concrete scene contract | Linked files, paths, prototypes, and ownership become ambiguous | Defer OPS until a real multi-object or multi-file application supplies naming, relocation, and round-trip requirements. |
| CLI logic becomes a second implementation | Julia API and command-line results diverge | Keep the CLI in a separate environment and call only public AMAPSim library functions in end-to-end tests. |
| The internal developmental horizon is mistaken for physical or botanical time | Users interpret a legacy virtual stage as days, thermal time, physiological age, or calibrated phenology | Keep the resolved `stage`/`development_time` advancement contract explicit, document physical units separately, and require any PlantMeteo or other physical-time producer to own and document its conversion to `development_increment`. |
| `development_increment` is confused with a PlantSimEngine step count or event count | Coupling models silently advance plants at the wrong rate or assume that intermediate structures were externally visible | Define it as a real increment in AMAPSim development time, validate it, preserve internal event ordering, and document the outer-timestep resolution limit. |

The implementation decisions originally left open by this plan now have the
following status. `Resolved` means the public contract and its regression
evidence exist. `Deferred` means the feature is deliberately outside the first
equivalent implementation, not an unfinished prerequisite. `Open` is reserved
for a decision that must still be approved before its result can support a
release claim.

| Original decision | Status | Current contract and evidence |
| --- | --- | --- |
| Numerical MTG scales and explicit developmental nodes | **Resolved** | `src/topology/schema.jl` fixes scales 0 through 8 for `Scene`, `Plant`, `Axis`, `AnnualShoot`, `GrowthUnit`, `GrowthCycle`, `Zone`, `TestSite`, and organs. Topology and fixture tests retain explicit `GrowthCycle`, `Zone`, and unrealized `TestSite` nodes. |
| Direct handling of legacy MTG output | **Resolved boundary** | Native AMAPSim MTG is written and read as an ordinary MultiScaleTreeGraph. Captured legacy MTG remains an external reference artifact handled by the provenance-preserving canonicalization and comparison tools; `read_plant` does not claim it as native restart state. |
| Exact seeded parity versus statistical parity | **Open scientific release decision** | `StandardSampling` and ensemble equivalence are the default target. Exact synthetic traces are pinned, but the package does not claim the historical C++ random stream. Before release, approve the exact compatibility wording, calibration and holdout seeds, metrics, tolerances, and exclusions; implement `LegacySampling` only if that approved claim requires same-seed C++ parity. |
| Smallest reference suite covering branching modes | **Resolved for algorithmic coverage; authentic acceptance remains open** | Twelve hashed synthetic bundles cover unbranched, immediate Markov and semi-Markov, delayed, cycle-delayed, traumatic, dormancy, pruning, unrealized-test, mortality, independent-plant, and coupled-plant behavior. Rauh and Merisier remain the two authentic end-to-end cases whose promotion and scientific acceptance require review. |
| Event-timestamp environment sampling ownership | **Resolved for the first implementation** | AMAPSim does not own a separate physical-environment sampler. PlantSimEngine applications may produce `development_increment`; event-resolution cross-plant feedback uses coordinator-owned hard calls after each globally ordered event. Any physical-time or meteorological adapter owns and validates its conversion outside the botanical kernel. |
| Legacy topology simplification | **Deferred** | The first implementation retains the explicit native hierarchy. A future simplification mode must have a concrete performance or output requirement and prove unchanged event, topology, geometry, and output semantics; it is not silently enabled as an optimization. |
| Uncoupled queues versus shared-scene scheduling | **Resolved** | Independent plants retain private queues and RNGs. `ArchitectureCoordinator` is included for interacting scenes, merges events chronologically, runs declared PlantSimEngine hard calls after each event, and is pinned by the coupled two-plant fixture. |
| Meaning and physical unit of developmental time | **Resolved boundary** | `stage`, `development_time`, `advance_by!`, and `advance_to!` use the real-valued legacy virtual developmental coordinate. No calendar, thermal, physiological-age, or phenological unit is claimed. A future physical-time producer must declare and validate its conversion to `development_increment`. |
| Unit policy and Unitful dependency | **Resolved** | Lengths and positions use centimetres, normalized angles use radians, dimensionless and ordinal fields keep explicit provenance tags, and unresolved quantities remain labelled unresolved. Unitful stays at downstream conversion boundaries rather than entering the core dependency graph. |
| OPS scene bundles | **Deferred** | MTG is the complete architectural-state format and standalone embedded OPF 2.0 is the materialized geometry-interchange format for one or several plants. Linked OPS is deferred until a concrete multi-file application supplies naming, relocation, ownership, and round-trip requirements. |
| ArgParse versus Comonicon and application packaging | **Resolved for the CLI; packaging deferred** | The separate `app/` environment uses ArgParse and delegates to public AMAPSim APIs. Relocatable standalone packaging remains a later application decision and is not part of the first package release. |
| First interactive documentation example | **Resolved** | The maintained Bonito site uses the deterministic three-plant scene and exposes the same reconstruction through WGLMakie and a numerical `geometry_table` fallback. Larger presentation defaults remain optional documentation refinement. |

The remaining approvals are therefore not hidden architecture choices: select
the scientific compatibility claim and ensemble criteria, review authentic
fixture scope and redistribution, approve lateral and mesh acceptance, approve
performance budgets, freeze the release candidate, and wait for immutable
PlantSimEngine and PlantGeom releases before registered installation evidence.

## 11. Release and maintenance readiness

Before tagging or registering the first release:

- verify that all direct dependencies have compatible tagged or registered versions and that no local path is required for ordinary installation;
- test the declared minimum Julia version and current stable Julia version, while documenting the separate Julia requirement of the docs environment;
- review exported symbols and keep the common high-level API deliberately
  small (complete in the current working tree: 25 ordinary `AMAPSim` exports,
  with 126 expert aliases isolated in `AMAPSim.Modeling` and pinned by package
  quality tests and the generated API reference);
- document semantic-versioning expectations for parameter types, output schemas, trace schemas, and serialized fixture metadata;
- update CHANGELOG, CITATION, README, compatibility matrix, and known-differences documentation;
- audit LICENSE compatibility and redistribution permission for every bundled or artifact-backed input and output;
- verify package, docs, extension, CLI, quality, benchmark, and offline-reference jobs from clean environments;
- maintain the release checklist that records dependency revisions, parameter
  and fixture hashes, accepted equivalence metrics, benchmark baselines, and
  documentation deployment evidence (implemented in the current working tree;
  candidate-specific results remain pending).

The first registered release need not include every historical plugin, exact same-seed compatibility, OPS output, standalone application bundling, or PlantMeteo coupling unless their decision gates place them in scope. It must state omissions explicitly and must not advertise a compatibility level that has not passed its corresponding tests.

## 12. Definition of done for the first equivalent implementation

The first implementation is complete when:

- a valid version-2 parameter file is parsed into named Julia parameters with provenance;
- the public API can read a parameter file, build the PlantSimEngine model, generate one or more plants at a requested stage, and return an inspectable simulation and MTG;
- one or more plants can be initialized and advanced through the PlantSimEngine API;
- the `ArchitectureDevelopment` process, `inputs_`, `outputs_`, `run!`, lifecycle behavior, output routing, and representative diagnostics are tested directly and in composition;
- `development_increment` can be supplied as a constant plant status or by another model, `development_time` remains plant-local and monotonic, and `advance_by!` and `advance_to!` preserve identical event semantics for equivalent horizons;
- each plant has independent deterministic random and event state;
- standard stochastic laws use Distributions.jl through an explicit sampling policy, with legacy sampling available when required by the agreed compatibility target;
- apical growth, vigor aging, dormancy, polycyclism, all required branching modes, mortality, and pruning are implemented;
- the MTG preserves annual-shoot and other required developmental boundaries, failed test positions, and dynamically added or removed organs;
- PlantGeom constructs the reference-level geometry;
- Makie visualization is available only after loading the extension;
- the supported architectural output can be written and read back without losing required topology, provenance, state, or geometry attributes;
- MTG with geometry attributes is supported as the complete state format, standalone embedded OPF 2.0 is tested as the materialized geometry-interchange format for one or several plants in a native scene, and linked OPS bundles are explicitly deferred;
- the optional CLI can execute the high-level generation and output workflow from its separate environment without duplicating model logic;
- deterministic kernels and isolated integration cases pass;
- selected exact event traces and stochastic reference ensembles meet agreed criteria;
- the external legacy reference cases can be recaptured with the pinned Docker testbed without modifying the AMAPStudio or SVN trees;
- the full Julia package test suite passes without Docker, `gaspp`, `AMAPSTUDIO_ROOT`, AMAPStudio files, or network access;
- every package reference test consumes an immutable synthetic or promoted private input/expected-output bundle with hashes and provenance;
- `mod_Rauh` and `Merisier` are covered as private end-to-end reference cases with compact canonical expectations and a deliberate large-file storage decision;
- synthetic fixtures use valid but explicitly non-calibrated parameter values and are labelled as algorithmic tests rather than biological validation;
- raw legacy outputs and any canonical derived outputs remain distinct and both have immutable manifests and hashes;
- multiple plants do not affect each other's seeded results;
- coupled multi-plant simulations, if included in the first-release scope, process events in the documented shared-scene order;
- the resolved developmental-horizon contract is documented consistently, and any physical-time conversion actually exposed by the release has an explicit scientific unit, owner, and validation evidence;
- local development loads from a freshly configured Kaimon environment using the recorded developed package revisions;
- the package instantiates and passes its core tests in a clean CI-style environment without Kaimon, local paths, Docker, Bonito, Makie, or legacy assets;
- the Bonito documentation environment remains isolated in `docs/Project.toml`, builds with its documented Julia version, passes the static-export integrity gate, and supplies non-interactive fallbacks for essential interactive results;
- an ordinary release installation resolves only immutable compatible dependency versions;
- unsupported legacy plugins and known numerical differences are documented rather than hidden.
