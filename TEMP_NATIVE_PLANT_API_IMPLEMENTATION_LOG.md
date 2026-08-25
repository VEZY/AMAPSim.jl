# Native plant API implementation log

This implementation log is temporary and intentionally untracked.

## 2026-08-21 baseline

- AMAPSim.jl: `fc5296e8cd1a7ba6389747df06a5c03dca87db4e`, branch `main`.
- PlantSimEngine: `7e37edb31fb9f10433b62ba093b68968566274e1`, branch `compile-models`, clean checkout.
- Julia: 1.12.1.
- Resolved AMAPSim environment: PlantSimEngine 0.15.0, PlantGeom 0.19.2,
  MultiScaleTreeGraph 0.15.5, PlantMeteo 0.8.4, HTTP 2.6.3; all four
  project dependencies are path-developed from the recorded sibling checkouts.
- AMAPSim focused baseline: initial-topology and `ArchitectureDevelopment`
  package test items completed without failure through Kaimon.
- PlantSimEngine focused baseline: `test-model-api-stabilization.jl` passed
  611/611 assertions in 93.9 seconds through Kaimon.
- Worktree after catch-up commits: only `TEMP_*.md` files are untracked; no
  tracked modifications remain.

## Validation convention

Each implementation checkpoint records focused tests before commit. The full
package, documentation, Bonito, PlantSimEngine, and performance validations
remain final-goal checks and are not implied by a focused pass.

## Task 1 - stable axis categories

- Commit: `0949187 feat: add stable axis category definitions`.
- Focused category and package-quality test items passed through Kaimon.
- Complete Bonito/Documenter build and static-export gate passed through
  Kaimon.

## Task 2 - scale-specific physiological age

- Native topology stores `AxisCategory` and `InitialPhysiologicalAge` on axes,
  `CurrentPhysiologicalAge` on apical buds, and production snapshots on growth
  units. The legacy alias remains checked and readable without mutating an old
  graph.
- Focused native-state, legacy-reader, initial-topology, parameter-topology,
  differentiation, immediate-branch, gravity-bending, and pipe-model test
  items passed through Kaimon.
- All 13 immutable reference-fixture items completed without failure in 2m20s.
- The differentiation regression produced successive growth-unit snapshots
  `[1.0, 2.0, 3.0]`; the axis remained category `:orthotropic` with initial age
  1 while the apical meristem advanced to age 4.
- Complete Bonito/Documenter build and static-export gate passed through
  Kaimon.

## Task 3 - botanical applications and selectors

- Commit: `cd4dd32 feat: lower botanical applications to ModelSpec`.
- Added `Apply` plus `Plant`, `Axes`, `ApicalMeristems`, `GrowthUnits`, and
  `Leaves` selectors, with explicit bearer/axis ownership for organ selectors.
- Lowering produces native PlantSimEngine `ModelSpec` values; cadence,
  environment, routing, update, and direct PlantSimEngine selector options are
  preserved without introducing a reserved `function` field.
- Focused application, selector, duplicate-name, invalid-category, and package
  quality tests passed through Kaimon, including compilation of a real
  heterogeneous PlantSimEngine object hierarchy.
- Complete Bonito/Documenter build and static-export gate passed through
  Kaimon.

## Task 4 - reusable templates and heterogeneous scenes

- Commit: `af7edca feat: compile heterogeneous plant scenes`.
- Added `PlantTemplate`, `PlantInstance`, `SceneDefinition`,
  `compile_plant_template`, and `compile_scene` as a botanical authoring layer
  that lowers to PlantSimEngine templates, object instances, and one composite
  model.
- A three-plant regression uses two coffee instances sharing one compiled
  template and one shade-tree instance using a different template. The second
  coffee's application override changes only that plant.
- Fresh compilation produces distinct MTG nodes and status objects per
  instance. A leaf added through PlantSimEngine lifecycle inherits its owning
  axis category and instance species, then joins only its instance-scoped
  application.
- All 99 native-layer assertions and all 107 package-quality assertions passed
  through Kaimon. The complete Bonito/Documenter build and static-export gate
  also passed.

## Task 5 - one-time child-axis category assignment

- Commit: `5a2d430 feat: assign axis categories at child initiation`.
- Added a reusable initiation interface with explicit bearer-axis category,
  bearer meristem age, growth-unit age, position, zone, branching path, time,
  environment, and optional RNG access. Script rules accept one, two, or three
  arguments without a reserved `function` field.
- Immediate, delayed, cycle-delayed, and traumatic branch paths select a
  category only for emitted whorl slots, derive both child-axis and apical-bud
  initial ages from it, and retain the pre-existing numeric path when native
  categories are not configured.
- The integration regression verified two different child categories from one
  stable bearer as its current meristem age advanced, stable category identity
  on the first child, consistent axis/bud initialization, and no selection or
  partial topology for a reiteration-inhibited branch.
- The correctly rooted Kaimon test selection passed 1,134/1,134 assertions in
  4m37.1s: all native tests, the complete architecture model file, all 430
  immutable reference-fixture assertions, and all 107 package-quality
  assertions. The first broad command was intentionally discarded because it
  targeted `test/` instead of the package root and therefore omitted the
  runner's implicit `using AMAPSim` setup.
- A fresh Bonito/Documenter documentation build completed successfully through
  Kaimon after the `PlantTemplate` layout change.

## Task 6 - safe registry and native TOML exchange

- Commit: `981bb7a feat: add versioned native TOML exchange`.
- Added `ModelRegistry`, versioned `Namespace.Name@version` references,
  `ModelParameterSpec`, and explicit registered constructors/extractors. The
  default registry contains only the parameter-free
  `PhysiologicalAgeInitiation`; closures and other script-only models are not
  registered implicitly.
- Added deterministic schema-version-1 scene TOML I/O for heterogeneous
  templates, categories, botanical selectors, named applications,
  registry-backed model parameters, plant initialization, scene environment,
  and instance overrides. Path writes use atomic publication.
- Loading validates document fields, schema and model versions, model roles,
  duplicate names, selectors, required/unknown parameters, types, ranges, and
  template references without evaluating Julia source.
- The round-trip regression compiled the reloaded three-plant/two-template
  scene through PlantSimEngine and observed instance-local model replacement;
  unchanged input serialized byte-for-byte identically after reload.
- All 254 native-layer and package-quality assertions passed through Kaimon in
  41.9 seconds. A fresh Bonito/Documenter build, including executable registry
  and native-scene examples plus the schema reference, completed successfully.

## Task 7 - FPA import boundary

- Added one-way `import_fpa` methods for parsed parameters, paths, and streams.
  The adapter creates stable neutral categories for the bounded legacy
  physiological-age domain unless a complete age-to-category mapping is
  supplied, while retaining the original `AMAPSimParameters` and all source
  provenance on the native template.
- Imported templates run the existing `ArchitectureDevelopment` model through
  the same `PlantTemplate`/`PlantInstance`/`SceneDefinition` compilation path.
  Legacy order, nature, bearer rank, and branch mechanism remain runtime axis
  attributes rather than being relabeled as universal botanical categories.
- Added plant-instance seeds and versioned TOML seed exchange, including a
  validated non-executable representation for the part of `UInt64` outside
  TOML's signed integer range.
- Removed `write_parameters` from the public API and documentation. A private
  serializer remains only for lossless-reader regression tests; FPA is
  documented as import-only with no RAP/historical round-trip promise.
- The 36 FPA-import assertions passed through Kaimon. Immediate, delayed, and
  traumatic fixtures reproduced the legacy event tables, summary tables, and
  topology signatures exactly with their recorded seeds. Affected native
  template, TOML, parameter, generation, and coffee-example selections also
  completed without failure; the coffee example took 4m16s.
- A broader targeted run recorded 214 passing assertions and two unrelated
  Aqua process-spawn errors caused by Kaimon's captured stream exposing file
  descriptor `-1`. Re-running the functional selection without Aqua passed.
  A fresh Bonito/Documenter build and static-export gate completed through
  Kaimon after redirecting documentation logs to `devnull` to avoid the same
  IOCapture/Kaimon stream incompatibility.

## Task 8 - scoped replacement and runtime switching

- Commit `7296843 feat: expose scoped plant model overrides` added immutable
  `replace_model` methods for template defaults, plant-instance overrides,
  precompiled exceptional-object declarations, and transactional
  PlantSimEngine `CompositeModel` instance/object graph edits.
- Replacement contracts are checked eagerly against PlantSimEngine process,
  input, output, environment-input, and environment-output names. Tests cover
  carbon-allocation replacement on one of two plants, leaf-growth template
  replacement, axis-orientation replacement on one object, wrong-instance
  ownership, incompatible contracts, and unchanged input definitions.
- Commit `a2b7612 feat: add predeclared runtime model switching` added
  `SwitchingModel` plus the extensible `select_model_variant` rule. All
  variants are contract-checked, share the declared object status semantics,
  and execute behind one unchanged compiled application.
- The switching regression selected juvenile and adult carbon-allocation
  algorithms at successive PlantSimEngine times while retaining the same
  application tuple. Unknown variants and incompatible variant contracts fail
  explicitly.
- The final Task 8 selection passed 76/76 assertions through Kaimon. Fresh
  Bonito/Documenter builds and static-export gates completed after each commit.

## Task 9 - Bonito v5 native scene editor

- Commit `881bc38 feat: expose registered model metadata` added the stable,
  presentation-only `registered_models` view used to construct an editor
  palette without exposing registry constructors or extractors.
- Commit `576f85f feat: edit native plant templates with Bonito 5` added the
  optional `AMAPSimBonitoExt` weak-dependency extension and public editor
  accessors. The core package remains Bonito-free.
- The editor reconstructs immutable candidates and validates compilation plus
  registry-backed TOML before publishing a new scene. Invalid form or TOML
  drafts preserve the previous valid scene and retain local error state.
- Guided forms cover categories and initial physiological ages, templates,
  applications, selectors, registered model parameters, plants, instance
  overrides, and TOML loading/download. Template defaults, instance overrides,
  and script-only object overrides use visually distinct badges.
- The editor lists unavailable tropism, biomechanics, and arbitrary hot-swap
  extension points explicitly rather than fabricating implementations.
- Extension tests passed 9/9 Makie assertions and 31/31 Bonito assertions with
  Bonito 5.2.0. A focused package/API/weak-dependency selection passed 125/125.

## Task 10 - native documentation and landing page

- Commit `7d4a0aa docs: add native plant modeling guide and landing page`
  replaced the legacy-first home with a native-first landing page, generated
  plant illustration, executable scene example, and paths for new users,
  model authors, editor users, and one-way FPA import users.
- Added an executable native API quickstart, scoped replacement and switching
  guide, Bonito editor guide with static fallback, registry palette reference,
  corrected import-only legacy boundaries, and updated public API/support
  tables.
- Examples identify local illustrative models separately from implemented,
  external, and planned capabilities. They do not claim built-in heliotropism,
  gravitropism, or biomechanics.
- The complete DocumenterBonito build and static-export gate completed through
  Kaimon. The landing page was checked in the in-app browser at 1440x1000 and
  390x844 with six feature cards and no horizontal overflow. The editor page
  exported one read-only application with explicit availability information,
  and the browser console reported no warnings or errors.

## Task 11 - compatibility, performance, and handoff validation

- Relevant PlantSimEngine tests ran from its Kaimon-controlled checkout at
  commit `7e37edb31fb9f10433b62ba093b68968566274e1` on branch
  `compile-models`. Eight focused suites passed 1,678/1,678 assertions:
  unified Model/Object API, API stabilization, hard calls, output boundaries,
  binding inference, multirate integration, configuration errors, and model
  graph views/transactional edits. PlantSimEngine remained clean and was not
  modified or committed.
- The benchmark harness now includes separate compilation and execution cases
  for a small two-plant native scene and the hashed synthetic immediate-
  branching scene. Workload metadata records model instances, model objects,
  nodes, plants, axes, internodes, and processed events. The branching probe at
  horizon 1 produced one plant, three axes, two internodes, and one processed
  event.
- The complete AMAPSim suite passed 2,613/2,613 assertions in 16m47s, including
  34/34 benchmark-harness assertions and 109/109 package-quality assertions.
- A three-sample local BenchmarkTools report on Apple M3 / Julia 1.12.1
  recorded: small compilation 252,958 ns, 2,994 allocations, 172,416 bytes;
  small execution 34,875 ns, 183 allocations, 12,192 bytes; branching
  compilation 393,291 ns, 2,029 allocations, 717,736 bytes; and branching
  execution 1,245,084 ns, 5,135 allocations, 492,704 bytes. The report is a
  diagnostic snapshot, not a regression comparison: no reviewed baseline
  exists, AMAPSim was dirty with the pending final commit and temporary files,
  and PlantGeom had pre-existing dirty state. PlantSimEngine was clean.
- Commit `95850ce test: validate native plant definition workflow` added the
  durable native small/branching benchmark cases, workload assertions, direct
  benchmark dependency declaration, and corrected release notes.
- Post-commit `git diff --check` passed. The AMAPSim worktree contains only the
  four intentionally untracked `TEMP_*.md` planning/log files; no temporary
  file appears anywhere in the implementation commit range.
