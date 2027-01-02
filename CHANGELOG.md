# CHANGELOG

All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog],
and this project adheres to [Semantic Versioning].

## [0.1.0] - 2027-01-01

Grow a plant from a version-2 FPA file, inspect its architecture and
reconstruct its geometry. A plant can grow independently or exchange
light and carbon with other models through PlantSimEngine.

**Upgrading from a development snapshot**

- Rerun growth if the maximum axis age (`rtmaxetap`) can be fractional
  after interpolation or exceed 9,999. Both Merisier examples are affected.
- Rebuild stochastic geometry and repeat calculations that depend on organ
  positions, even if you drew each plant only once. If light or carbon
  feeds back into growth, restart the coupled simulation.

See the [validation guide](docs/src/70-validation.md) for the historical
comparisons and the limits of the Rubi calibration.

### Dependencies

AMAPSim now uses registered PlantSimEngine 0.16 and PlantGeom 0.21.1
or later in the 0.21 series. The optional palm example uses XPalm 0.8.
AMAPSim supports MultiScaleTreeGraph 0.16 and 0.17. The three light examples
support ArchimedLight 0.5 and retain support for 0.4 from 0.4.1 onward.
Version 0.5 changes the default projected-area weighting and bounds
`sky_fraction` to [0, 1], so interception and leaf energy balances can
change.

The ecophysiology and interactive growth examples use PlantBiophysics 0.19
and PlantSimEngine 0.16.1 or later in the 0.16 series. Run `Pkg.instantiate()`
in the example project to install them.

### Added

- Run the Rubi example's leaf energy balance on a GPU by passing
  `leaf_executor=PlantSimEngine.GPU(strict=true)` to `CoffeeCarbon.run_example`
  after loading a GPU driver. CPU execution remains the default.

- Fit primary branch diameters to irrigated Rubi at the third harvest with
  `WoodConstruction(branch_diameter=:rubi_s3)`. Compare wood stocks across
  the same trees. `apply_pipe_model!` now accepts a custom `section_law`.

- Let Rubi internodes pay for elongation and thickening with
  `CoffeeCarbon.WoodConstruction()`. Track new wood volume, dry mass,
  structural carbon and growth respiration per internode.

- Let Rubi coffee leaves pay for additional blade area with
  `CoffeeCarbon.LeafConstruction()`. Track organ births and expansion
  separately and feed the funded dimensions back to wood growth and light.

- Drive Rubi development with air temperature in the optional PlantSimEngine
  example. Compare daily metamer counts by branch order, set phyllochrons
  separately and reuse the clock with hourly light and carbon exchange.

- Couple two Rubi coffee trees in `examples/ecophysiology/coffee_carbon.jl`.
  The trees share a light calculation. Each pays for new leaves and
  internodes from its own reserve and net leaf carbon exchange.

- Read historical C++ FORM-A MTG and embedded OPF 2.0 trees with
  `read_legacy_plant` for inspection. The files omit the state needed
  to resume development.
- Resolve companion DTA drawing tables against PlantGeom and record
  their provenance. Botanical product declarations remain independent
  of the selected drawing.
- Follow two Rubi coffee trees through a light and growth experiment.
  The optional PlantSimEngine example sends absorbed light to the leaves
  and incident PAR and its mean direction to the buds. The guide replays
  twelve controlled simulations under four light beams.
- Keep procedural geometry until scene insertion in the annual and
  ecophysiology examples. Conversion from centimetres to metres occurs
  when the radiative scene is assembled.
- Optional `product_symbols` declarations for FPA input, plant generation
  and template import, including child-axis age rules and examples for
  Rauh and wild cherry. The MTG and PlantSimEngine can distinguish
  inflorescences from individual flowers.
- Historical MTG counts and geometry now follow realized elements
  independently of their botanical symbols. The run manifest records
  the visible geometry under `geometry.legacy_mtg`.
- PlantGeom's `plantviz` accepts AMAPSim topologies and generated plants
  after loading a Makie backend.
- Native `AxisCategory` definitions with user-owned stable identifiers and a
  required immutable initial physiological age, without built-in
  trunk/primary/secondary semantics.
- Explicit `InitialPhysiologicalAge` axis state and
  `CurrentPhysiologicalAge` apical-meristem state. Growth units and products
  keep their production-time `PhysiologicalAge`.
- Named `Apply` declarations and ownership-aware botanical selectors that
  lower directly to PlantSimEngine `ModelSpec` targets.
- Reusable native `PlantTemplate` and `PlantInstance` definitions plus
  heterogeneous `SceneDefinition` compilation to one PlantSimEngine
  `CompositeModel`, with fresh instance-local state, scoped overrides, and
  lifecycle-aware category labels.
- Reusable child-axis category-initiation models with explicit bearer,
  growth-unit, position, branching, time, environment, and RNG context;
  emitted axes receive one stable category and derive consistent axis and
  meristem initial physiological ages from it.
- A safe versioned model registry and deterministic native TOML scene format
  for templates, categories, selectors, registered applications, parameters,
  instance-local stochastic seeds, and instance overrides, with strict
  validation and no Julia source evaluation while loading.
- A one-way `import_fpa` adapter that turns legacy numeric physiological ages
  into explicit neutral axis categories (or a complete user mapping), retains
  all source provenance, and compiles through the same native PlantSimEngine
  scene path.
- Immutable `replace_model` operations for template defaults, plant-instance
  overrides, and exceptional objects, with eager PlantSimEngine contract
  checks and transactional compiled-definition edits.
- A contract-checked `SwitchingModel` and extensible selection rule for
  predeclared biological algorithm changes without rebuilding the compiled
  application graph or pretending to migrate arbitrary live state.
- An optional Bonito v5 native-scene editor with guided category, template,
  application, selector, model-parameter, plant, and instance-override edits;
  model choices come from `ModelRegistry`, invalid candidates leave the last
  valid scene unchanged, and native TOML can be loaded or downloaded.
- A reusable clean-checkout benchmark smoke workflow that provisions the
  workspace graph, validates deterministic queue, topology, native two-plant,
  and synthetic branching workloads, and archives compilation, runtime,
  allocation, and full environment evidence without imposing an unreviewed
  performance budget.
- A hashed documentation-asset ledger with explicit origin, media type,
  license, and redistribution fields; the static-export and package-quality
  gates reject unregistered or modified assets. The landing page now links the
  publisher-verified original AMAPSim article recorded in `CITATION.cff`.
- Complete read-only reader, validator, and provenance model for version-2
  AMAPSim `.fpa` parameter files. FPA output and historical-software
  round-trip compatibility are deliberately not part of the public API.
- Explicit stochastic kernels and stable per-plant bud event queues.
- PlantSimEngine-backed initial proleptic dormancy, apical development,
  mortality, all source-activated lateral-production modes, reiteration order,
  and natural pruning.
- Dynamic MultiScaleTreeGraph topology with PlantSimEngine lifecycle
  synchronization and coordinated multi-plant event ordering.
- PlantGeom reconstruction for implemented internode dimensions, phyllotaxy,
  branch insertion, planar sympodial orientation, and positive-probability
  sympody in either the current local frame or the reference's fixed
  near-vertical world-axis mode.
- Pure source-faithful multi-internode mechanical-bending initialization,
  per-internode flexion/reversal, terminal straightening, and signed
  one-internode flexion kernels.
- Parameter-aware sequential mechanical bending during PlantGeom
  reconstruction, with persisted internode rotations and repeatable lateral
  Young-modulus draws for parameter-free MTG reconstruction.
- Source insertion-mode-1 geometric randomization and normal-axis frame
  sequence, with one persisted axis draw shared by insertion angle, phyllotaxy,
  and the lateral Young-modulus multiplier, plus straight insertion mode 3,
  source-sequenced world-up secondary-axis mode 6, and deterministic
  parameter-free reconstruction for all three modes.
- Absolute-gravity insertion mode 4 and random-absolute insertion mode 7,
  using PlantGeom's validated generic frame hook and persisted complete frame
  vectors for deterministic parameter-free reconstruction.
- Source insertion modes 2 and 5, combining the higher-order phyllotaxy and
  nonlinear pseudo-plagiotropy laws with reviewed bearer-dependent frame
  sequences, compact legacy-capture regressions, persisted realized frames,
  and deterministic parameter-free replay.
- Light-directed insertion mode 8 with an explicit reconstruction-time light
  vector, source-threshold projection behavior, and persisted light and frame
  attributes for parameter-free reconstruction.
- Source-ordered ended-axis geometry projection against the internal output
  clock, refreshing dimension and terminal-straightening attributes without
  adding botanical events or assigning a physical-time meaning to the legacy
  developmental coordinate.
- MTG input and output, standalone embedded OPF 2.0 geometry interchange
  delegated to PlantGeom with centimetre-preserving coordinates,
  including multi-plant native scenes in one self-contained OPF,
  readable numeric-feature normalization for completed simulations, and
  exclusion of process-local status, cache, and materialized-mesh objects,
  Tables-compatible event, structural, and reconstructed geometry-coordinate
  results, and deterministic TOML run manifests with opt-in legacy-compatible
  geometry envelopes.
- Validated `advance_by!` and `advance_to!` boundaries for the legacy virtual
  developmental coordinate, plus `generate_plant` and a transparent
  `GeneratedPlant` result exposing its ordinary topology, model, and
  simulation.
- A reviewed two-tier public surface: `using AMAPSim` imports 55 ordinary
  composition, generation, inspection, geometry, and exchange names, while
  `using AMAPSim.Modeling` explicitly imports the parameter, stochastic,
  event, developmental, topology, and geometry kernels used by model
  implementers.
- Strict unsupported-future-version rejection for parameter files, benchmark
  reports and budgets, legacy capture manifests, mesh and structure
  comparisons, ensemble criteria and indexes, and fixture-promotion proposals,
  including direct programmatic comparison calls that bypass file loaders.
- A separate ArgParse command-line application with deterministic output
  naming, MTG and OPF generation, optional manifests, stable exit codes, a
  synthetic end-to-end fixture, pinned dependency setup, and an isolated CI
  job.
- Optional Makie visualization through a package extension, with an isolated
  headless CairoMakie test environment.
- Hermetic package tests and an opt-in, provenance-preserving legacy reference
  capture testbed with structural and tolerance-based geometry-envelope
  comparison.
- A stdlib-only fixture-ledger verifier that validates every registered hash,
  rejects unregistered or misclassified reference content, snapshots all
  fixture bytes before the package suite, verifies them afterward, and uploads
  the immutable snapshot and resolved environment status from each core
  Julia-version workflow job.
- Versioned environment-evidence reports for the core, Makie extension, CLI,
  Bonito documentation, and benchmark-smoke Julia graphs, plus equivalent
  interpreter metadata for the stdlib-only Python reference-harness job. Every
  workflow archives its report as a required artifact for release-candidate
  review.
- Schema-5 legacy summaries and opt-in primary- and lateral-axis per-internode
  geometry comparison. Primary rows pair source-ordered order-0 `E` elements
  with Julia's contiguous `AxisInternodeIndex` while excluding the unindexed
  initialization scaffold. Lateral rows use recursive bearer-internode and
  local-child paths, expose unmatched axes and internodes before applying a
  tolerance, and never use process-local node IDs as cross-run identity.
- Read-only OPF mesh summaries and an opt-in Julia materialized-mesh manifest
  layer that compare geometry-instance counts and whole-scene XYZ bounds with
  an explicit case tolerance, while keeping exact vertex/triangle
  discretization as a separate stronger gate.
- A hermetic ensemble comparator that verifies legacy and Julia parameter,
  horizon, seed, index, and file-hash provenance; evaluates predeclared
  calibration and holdout partitions independently; and records means,
  quantiles, confidence intervals, relative effects, and empirical-CDF
  distances without choosing scientific acceptance thresholds. Legacy summary
  schema 5 and Julia run manifests additionally expose export-compatible axis,
  growth-unit, zone, element, and state counts by global branching order.
- Complete Julia run-manifest axis strata by initialization physiological age
  and recorded branch mechanism. An optional companion legacy OPF supplies raw
  first-growth-unit `<phyAge>` values, while axes without that value remain
  explicitly unobserved. The structural and ensemble comparators support
  physiological-age and instrumented branch-type criteria without inferring
  missing legacy categories.
- A deterministic legacy-MTG canonicalizer that removes only the documented
  line-1 generation timestamp into a new derived artifact, plus strict Rauh
  and Merisier promotion proposals and a read-only technical auditor covering
  source inputs, raw outputs, two-run repeatability, image and executable
  provenance, normalization, selected payload size, and review boundaries.
- Complete legacy-summary and Julia run-manifest counts for every lateral axis
  by its positive one-based local test-position rank on the immediate bearer
  axis. Structural and ensemble comparators validate the stratum totals,
  zero-fill absent ranks, and expose `bearer_rank.<rank>.axis_count` metrics
  without treating rank as geometric height.
- Twelve self-contained hashed synthetic reference fixtures that pin exact
  unbranched, forced-immediate Markov and semi-Markov, forced-delayed,
  cycle-delayed, traumatic, initial-dormancy, and progressive-pruning event
  traces, an unrealized test site without an internode, and deterministic
  mortality followed by total-axis pruning. Every case includes the complete
  scene topology, structural counts, and an explicitly tolerant length
  expectation. A shared-scene two-plant case pins independently derived seeds
  and verifies per-plant trace, summary, and local-topology equivalence against
  isolated runs. A second two-plant case pins global event interleaving and a
  deterministic cross-plant modifier invoked through an explicit
  coordinator-owned PlantSimEngine hard call after each event. Normalization
  version 2 records heterogeneous event-field absence explicitly. Package tests
  validate the fixture index and every artifact hash without a regeneration
  path.
- Explicit `after_event_calls` on coordinated architecture models. Named
  PlantSimEngine hard-call targets run after each globally ordered event has
  updated the scene and before the coordinator selects the next event, with
  diagnostics, execution counts, and rejection of newly scheduled past events.
- Maintained parameter-unit documentation covering centimetres, source-degree
  to normalized-radian conversion, physiological age, the legacy virtual
  developmental coordinate, unresolved physical-time mapping and mechanical
  units, and the current no-Unitful core boundary.
- Bonito v5 documentation rendering in the isolated docs environment, with
  pinned developed sibling packages and a CI static-export integrity check.
- A deterministic interactive WGLMakie documentation scene with a numerical
  `geometry_table` fallback, while keeping WGLMakie outside the core project.
- A Bonito-native documentation landing page with a responsive hero,
  architecture illustration, task-oriented actions, feature cards, and
  intentionally grouped navigation.
- A maintained release-readiness checklist that records dependency revisions,
  exact fixture hashes, versioning expectations, scientific acceptance gates,
  clean test environments, benchmark evidence, licensing, and deployment
  requirements without treating a development checkpoint as release proof.
- A maintained legacy-boundary guide that classifies 20 historical `gaspp`
  command markers, inventories all 39 archived process and output plugin
  directories, and separates supported Julia replacements, composition points,
  deferred work, unsupported interfaces, and reference-only artifacts.
- Explicit ended-axis projection metadata synthesis for imported native MTGs,
  including topology-sequence validation and dimension/maturation refresh.
- Docs-local preferences that bypass the Bonito and WGLMakie optional
  precompile workloads affected by Bonito 5.1.1's HTTP server incompatibility,
  while retaining clean-process interactive builds.

### Changed

- The FPA reader now uses `π / 180` for angular inputs and preserves zero
  and signed near-zero initial angles. Reload existing FPA files to use
  this conversion. The old factor placed a 90° straightening target
  slightly beyond vertical, which can reverse branch orientation.
- Geometry reconstruction now uses double-precision orthonormal frames.
  A zero bend preserves the stem direction, an exactly zero mode-4 insertion
  stays at zero, and scaling the light vector leaves mode-8 orientation
  unchanged. Near vertical, a small tilt can change branch azimuth and
  shift descendant organs. To update previous simulations, regenerate
  geometry from the original parameters and inputs, then rerun any light
  or growth calculations that used those positions. A parameter-free
  rebuild reuses the saved insertion frames. The geometry draw sequence
  is unchanged.
- Ten synthetic C++ cases show the previously documented drift on vertical
  stems. The tests check the original bounds and independently compute
  Julia tip coordinates. The Rubi example at horizon 3 is about 3.16 µm
  shorter, with the same 613 leaves and estimated leaf area. The coffee
  tutorial now shows the updated geometry for this tree.
- Require registered PlantGeom 0.21 for the organ library and skeleton editor.
- Use registered ArchimedLight 0.4 in the three optional light examples
  (Julia 1.12 or later). The dynamic energy balance uses the isotropic
  longwave sky view, including at night. The Rubi example accepts an
  `interception_backend` for CPU or GPU rasterization.

- Native MTG and OPF I/O accepts only AMAPSim.jl schema v0.3. Use
  `Phytomer` for realized units and `DevelopmentSiteCount` for attempts.
  Workshop projects use version 2 with an explicit `product_symbols` table.
  The C++ FPA and CFG readers keep their own format versions.
- Native scene TOML requires the seed for each plant. Register each Julia
  model type once with an explicit versioned reference.
- Event and geometry rows identify all products by `organ_id` and
  `organ_symbol`. Summary rows count realized phytomers. Numerical
  attempts remain in the private ledger.
- The immediate Markov sampler takes the previous site's branching
  parameters and position. Neoformation reports `created_site` and
  `realized`. Carbon allocation batches include exchange losses explicitly.
- Benchmark setup now provisions `benchmark/` explicitly and records its
  workspace-root-relative local source paths, preventing a stale ancestor
  manifest from silently selecting unrelated sibling checkouts.
- Clarify the optional CLI help and guide: only native MTG and standalone
  embedded OPF 2.0 are written, the stage argument has no physical-time
  interpretation, and linked OPS, legacy output modules, compiled plugins, and
  same-seed C++ compatibility are not claimed.

- Refresh the developed PlantMeteo snapshot to commit `b6bc3cfc257f`; the
  AMAPSim environment now resolves HTTP 2.6.3 and Reseau 1.3.4 while Bonito
  remains optional through the editor extension and documentation project.
- Keep CI precompilation reproducible after Reseau 1.3.4's bundled TLS
  certificate expired by selecting all of its non-TLS precompile workloads;
  runtime TLS behavior and AMAPSim tests are not disabled.
- Cache invariant geometry-position scope counts during each ended-axis
  dimension refresh. Authentic Merisier benchmarks retain identical workload
  counts while reducing one- and two-plant architecture allocations by about
  57%.
- Include deterministic node, plant, axis, internode, and processed-event
  counts in benchmark reports, and describe BenchmarkTools memory estimates as
  allocated bytes.
- Version benchmark reports with Git source-state and active-manifest
  provenance, and add a strict comparator that pins a reviewed baseline hash,
  rejects incomparable reports, and enforces only explicitly supplied relative
  or absolute budgets.

### Fixed

- With the default geometry generator and named Xoshiro streams, drawing
  an intermediate stage no longer changes later branch orientations or
  sympodial signs. The stream uses stable MTG node IDs and leaves the
  supplied Xoshiro unchanged. Stored draws still take precedence.
  Regenerate randomized geometry and dependent light or carbon results
  when moving from an earlier development snapshot, even for one final
  reconstruction. Other generator types keep their sequential behavior.

- Growth from legacy FPA files now uses the integer physiological age limit
  from the historical growth engine. The curve retains its original values.
  Rerun simulations where the evaluated limit has a fractional part or
  exceeds 9999. The change can affect later branching and organ counts.

- Keep Rubi internode rotations within `max_turn` when converting a light-driven
  heading back into an angle for PlantGeom.

- Keep the native photosynthesis model's outputs aligned with PlantBiophysics
  0.19. A leaf with zero area now clears both CO₂ and water vapour conductance.

- Apply insertion modes 1 and 6 around the bearer normal. Level the
  transverse axis toward world up after bending and correct small
  inherited frame drift before the PlantGeom orientation check.
- Retain the parameter-derived truncated internode as a runtime-only scaffold
  while excluding it from developed-axis reconstruction, coordinate tables,
  geometry manifests, and OPF geometry validation. This restores the legacy
  seed contract in which the plant begins with a branch and bud and creates its
  first geometric internode during development.
- Schedule delayed child buds from the bearer's theoretical growth-unit end,
  matching the legacy `previousInstant` transition when a cycle finishes before
  that boundary.
- Compare only axes visible to the historical MTG writer: nature-2 axes and
  axes without a developed test position, together with their descendants,
  remain in Julia's native summary but are excluded from the new
  `legacy_mtg_*` compatibility counts. Map legacy `E` elements to developed
  test positions, including positions whose internodes were not realized.
- Track lateral-site occupancy independently for every lateral production and
  prevent nature-2 simple immediate organs from producing child axes.
- Preserve the theoretical growth-unit end before scheduling the next unit
  when a cycle finishes early, matching the legacy `endGu()` clock transition
  and preventing compressed growth-unit succession and premature pruning.
- Include `zone_count` in the fixed plant-summary schema so generated run
  manifests satisfy the documented legacy structural-comparison contract.
- Report developed hierarchy counts separately from the initialized root
  scaffold, and use them for legacy structural comparison when available.
- Treat `nothing` or `missing` projection-count cells on active axes as absent
  optional metadata during bending reconstruction. This supports columnar MTGs
  in which ended axes cause the optional column to exist scene-wide.
- Capture Git command output through explicit temporary files in the
  development setup helper so checkout validation remains reliable in managed
  Julia sessions.

### Scope and limitations

- The reference harness can compare
  opt-in tip-coordinate and top-diameter envelopes and every developed
  primary-axis internode, while lateral-axis and mesh comparisons and
  validation against promoted whole-plant legacy fixtures remain incomplete.
  Insertion modes 2 and 5 use compact numeric regressions
  derived from reviewed synthetic legacy captures; raw proprietary outputs
  remain outside the package. Ensemble-comparison infrastructure is available,
  global branching-order, complete local bearer-rank, and directly observed
  physiological-age metrics are available. Current raw legacy captures do not
  expose branch mechanism, and the Merisier thresholds, seed partitions, any
  instrumented branch-type capture, and actual legacy and Julia ensemble runs
  still require scientific review.
- Stage-driven Julia generation and the separate CLI target the resolved legacy
  virtual developmental horizon. No calendar, thermal, physiological-age, or
  calibrated phenological interpretation is implied; relocatable application
  packaging remains deferred.
- MTG is the complete architectural and restart-oriented interchange format;
  standalone OPF 2.0 is supported for embedded materialized geometry, including
  several plants in one native scene. OPS scene bundles and linked multi-file
  OPF packages remain deferred.
- Bonito v5 remains optional: it activates the native-scene editor through a
  package extension and renders the maintained documentation through
  `Bonito.DocumenterBonito()`. The recorded documentation environment resolves
  Bonito 5.1.1 and HTTP 2.6.3; the isolated editor suite also validates against
  Bonito 5.2.0. The first interactive WGLMakie scene, its deterministic
  numerical fallback, and a read-only native-editor export are included in the
  maintained documentation.

<!-- Links -->

[keep a changelog]: https://keepachangelog.com/en/1.1.0/
[semantic versioning]: https://semver.org/spec/v2.0.0.html

<!-- Versions -->

[0.1.0]: https://github.com/VEZY/AMAPSim.jl/releases/tag/v0.1.0
