# [Supported and deferred features](@id supported-and-deferred)

AMAPSim is being implemented in independently testable slices. The table below
is the public compatibility boundary for the current development version. A
pure helper being available does not mean that its complete live architecture
effect is supported.

| Area | Current support | Boundary still to validate or implement |
| --- | --- | --- |
| Parameters | Complete read-only version-2 `.fpa` positional parser, validation, provenance, legacy index lookup, and one-way import to on-demand neutral or explicitly mapped native categories | The workshop exports edited FPA files. Arbitrary native templates have no general reverse conversion. RAP and historical executable round-trip guarantees, and other historical parameter versions |
| Native authoring and exchange | Stable axis categories, named applications and selectors, reusable templates, heterogeneous scenes, scoped model overrides, predeclared switching, explicit model registry, and deterministic schema-version-1 TOML | Arbitrary Julia code in TOML, unregistered scene objects, serializable object selectors, and arbitrary live-state migration |
| Native editor | Optional Bonito v5 extension for guided categories, templates, applications, selectors, model parameters, plants, instance overrides, safe TOML loading/download, and read-only static export | Editing script-only object overrides in TOML and pretending unregistered tropism or biomechanics implementations exist |
| Scheduling | Stable per-plant event queues, legacy priority ordering, cancellation, rescheduling, coordinated multi-plant ordering, explicit PlantSimEngine hard calls after each globally ordered event, rejection of cross-plant modifiers that schedule into the processed past, and validated relative or absolute legacy-horizon advancement | Optional calendar, thermal-time, or other physical-time coupling |
| Apical development | Source-timed initial proleptic dormancy, including whole-growth-unit and aggregate or incremental per-test delays, dormancy aging, fatal dormancy, preformed and neoformed cycles, unrealized tests, growth-unit and axis limits, vigor changes, and complete apical mortality test stacks | Promoted reference-fixture parity for dormancy and apical event sequences |
| Branching | Immediate, ordinary delayed, cycle-delayed, traumatic, and reiterative paths for source-activated Markov and semi-Markov modes; exact hermetic synthetic fixtures for forced immediate, ordinary delayed, cycle-delayed, and traumatic timing | Promoted reference-fixture parity for the remaining mechanism combinations and authentic cases |
| Pruning | Source-timed total and progressive events, terminal growth-unit and borne-branch removal, whole-axis removal, lifecycle cleanup, and trace output | Promoted reference-output parity and optional external pruning plugins |
| Geometry | Live dimensions and maturing insertion attributes, phyllotaxy, lateral insertion modes 1 through 9 including reviewed true- and pseudo-plagiotropic frames for modes 2 and 5, radial attachment in mode 9, primary insertion modes 1 through 9 and companion DTA drawings, all three inspected sympodial modes, tapered PlantGeom reconstruction, bearer-tip placement, sequential multi-internode mechanical bending, terminal straightening, the one-internode flexion shortcut, ended-axis theoretical geometry projection, explicit projection-metadata synthesis for imported ended axes, persisted bending, explicit mode-8 light input, complete realized insertion frames, repeatable lateral Young-modulus draws, authentic primary-axis comparison for Rauh and Merisier, recursive bearer-path correspondence for legacy-visible lateral axes, and materialized OPF mesh-count and whole-scene-bound diagnostics | Local light sensing during growth and broader native leaf/other-kind and mesh qualification; removal of temporary numerical emulation before release. Bounded stage-two Rauh/Merisier cone qualification is accepted, with explicit coordinate/frame residuals |
| Visualization | Optional Makie extension delegating to PlantGeom, plus a deterministic interactive WGLMakie documentation example with a numerical fallback | Validated presentation defaults for larger simulated architectures |
| Architecture files | Native MTG schema v0.3; same-directory temporary-file MTG writing for complete scalar structural, scientific-state, provenance, and reconstruction attributes while excluding process-local status and mesh objects; sparse live IDs are compacted in a private serialization copy with topology-local references remapped and provenance IDs preserved; standalone OPF 2.0 read/write for single- or multi-plant native scenes with embedded materialized meshes and centimetre-preserving PlantGeom delegation | Exact runtime checkpointing of event queues, RNG, private bud state, or the development-site ledger; concurrent-writer coordination; OPS scene bundles; linked multi-file OPF packages; and treating non-native legacy OPFs as restartable AMAPSim state |
| Tables and provenance | Deterministic event, node snapshot, reconstructed geometry-coordinate, plant summary, and TOML run-manifest APIs, including complete legacy-visible axis strata by local bearer-axis test-position rank, initialization physiological age, and recorded branch mechanism, opt-in legacy-compatible geometry envelopes, indexed developed primary-axis rows, and a separate larger all-axis correspondence table | Concrete CSV, Arrow, or database serializers, which intentionally remain downstream choices |
| Convenience API | `generate_plant(...; stage, seed, position)`, transparent topology/model/simulation access, and delegated geometry, table, manifest, and output functions | Additional ensemble and multi-plant conveniences driven by concrete workflows |
| Application | Separate ArgParse CLI delegating to generation, geometry, output, and manifest APIs with deterministic naming and stable exit codes | Relocatable standalone application packaging |
| Reference validation | Hermetic unit and integration tests, hashed exact synthetic fixtures for unbranched, forced-immediate Markov and semi-Markov, forced-delayed, cycle-delayed, traumatic, initial-dormancy, progressive-pruning, unrealized-test, death-followed-by-total-pruning, independent two-plant, and coupled two-plant traces and topologies; the coupled case pins an explicit deterministic after-event modifier contract; an opt-in legacy-capture testbed, structural comparison with global-branching-order and complete local bearer-rank strata, partial raw-OPF physiological-age strata, schema-ready instrumented branch-type comparison, tolerance-based tip-coordinate and top-diameter envelope comparison, indexed per-internode comparison on the unique primary axis, recursive lateral-axis path and internode correspondence that exposes unmatched structure before applying a tolerance, materialized OPF mesh summaries with separate spatial-envelope and exact-discretization gates, case-tolerance agreement for all 238 Rauh and 505 Merisier primary-axis rows, a provenance-checked evaluator for predeclared calibration and holdout seed partitions, exact common-structure and bearer-rank parity for same-horizon Rauh, and a localized Merisier stochastic-branch residual | Reviewed authentic fixture promotion, approved Merisier thresholds and seed partitions, instrumented legacy branch-mechanism capture, actual ensemble or holdout runs, further exact mechanism comparisons, and reviewed lateral-axis and mesh acceptance criteria |

## Developmental horizon is resolved; physical time is optional

The live model records a plant-local `development_time` driven by an explicit
`development_increment`. Both are positions or amounts on AMAPSim's legacy
virtual developmental coordinate. [`advance_by!`](@ref) advances by an amount,
[`advance_to!`](@ref) targets an absolute value, and [`generate_plant`](@ref)
uses the latter to reach its nonnegative integer `stage` request.

This contract does not relabel the coordinate as days, years, degree-days,
physiological age, or calibrated phenology. PlantSimEngine steps remain outer
application executions rather than stage values. A future coupling may map a
physical-time driver to `development_increment`, but that producer must define
and document the mapping.

## Output formats

MTG is the complete architectural reconstruction format, not an exact live
simulation checkpoint: event queues, RNG, private bud state, and the private
development-site ledger are not serialized, their prior contents cannot be
recovered from MTG, and a new run must initialize them explicitly. It
retains AMAPSim's botanical hierarchy and the attributes needed to reconstruct
the currently validated PlantGeom representation. Standalone OPF 2.0 is the
geometry-interchange format: AMAPSim delegates to PlantGeom with a coordinate
scale of one, embeds materialized meshes, and preserves the native hierarchy,
IDs, sibling indices, and primitive attributes. It requires geometry on every
developed internode before writing; a runtime scaffold remains in the OPF
topology but intentionally carries no mesh. One self-contained native scene may contain several
plants without requiring an OPS bundle.

OPS scene bundles and linked multi-file OPF packages are not yet public output
formats. [`read_legacy_plant`](@ref) reads archived C++ FORM-A MTG and
embedded OPF files for [inspection](@ref legacy-architecture).
[`read_plant`](@ref) requires the native root schema.

The historical command line and shared-library inventory have a narrower
compatibility boundary than these feature families. See [Legacy command-line
and plugin boundaries](@ref legacy-boundaries) for the exact `gaspp` option,
callback, plugin, and output-module statuses.

## Documentation renderer

The maintained documentation uses `Bonito.DocumenterBonito()` with Documenter
for Markdown expansion, doctests, cross-references, and API generation. Bonito
is an AMAPSim weak dependency used by the optional native-editor extension and
is also installed directly by `docs/Project.toml`; it remains outside the core
dependency set. The resolved documentation environment records its concrete
Bonito, Documenter, HTTP, PlantSimEngine, and PlantMeteo revisions. The docs CI
job uses Julia 1.11 and validates local assets and serialized static Bonito
sessions after the complete build. The first deterministic
WGLMakie scene is built on [Interactive visualization](@ref
interactive-visualization), with a `geometry_table` result as its non-WebGL
fallback. The home page uses Bonito's native hero and feature-card layout with
an explicit task-oriented navigation rather than exposing numbered source
filenames. A docs-local preference disables Bonito's optional HTTP precompile
workload, together with the WGLMakie workload that
exercises the same server path. They do not disable either package or the
executed static-export test. CI additionally omits Reseau 1.3.4's expired
bundled TLS precompile fixture while retaining its other precompile workloads
and all runtime TLS behavior.
