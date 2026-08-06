# [Supported and deferred features](@id supported-and-deferred)

AMAPSim is being implemented in independently testable slices. The table below
is the public compatibility boundary for the current development version. A
pure helper being available does not mean that its complete live architecture
effect is supported.

| Area | Current support | Boundary still to validate or implement |
| --- | --- | --- |
| Parameters | Complete version-2 `.fpa` positional parser, validation, canonical writer, provenance, and legacy index lookup | Other historical parameter versions and lossless preservation of comments or formatting |
| Scheduling | Stable per-plant event queues, legacy priority ordering, cancellation, rescheduling, and coordinated multi-plant ordering | Public calendar, thermal-time, or stage semantics |
| Apical development | Source-timed initial proleptic dormancy, including whole-growth-unit and aggregate or incremental per-test delays, dormancy aging, fatal dormancy, preformed and neoformed cycles, unrealized tests, growth-unit and axis limits, vigor changes, and complete apical mortality test stacks | Promoted reference-fixture parity for dormancy and apical event sequences |
| Branching | Immediate, ordinary delayed, cycle-delayed, traumatic, and reiterative paths for source-activated Markov and semi-Markov modes | Promoted reference-fixture parity for every combination |
| Pruning | Source-timed total and progressive events, terminal growth-unit and borne-branch removal, whole-axis removal, lifecycle cleanup, and trace output | Promoted reference-output parity and optional external pruning plugins |
| Geometry | Live dimensions and maturing insertion attributes, phyllotaxy, insertion-mode-1 shared randomness, straight insertion mode 3, absolute-gravity mode 4, world-up secondary-axis mode 6, random-absolute mode 7, explicit light-directed mode 8, pure mode-2 and mode-5 phyllotaxy laws, all three inspected sympodial modes, tapered PlantGeom reconstruction, bearer-tip placement, sequential multi-internode mechanical bending, terminal straightening, the one-internode flexion shortcut, ended-axis theoretical geometry projection, persisted bending, light inputs, complete realized insertion frames, and repeatable lateral Young-modulus draws | Optional projection-metadata synthesis for imported MTGs, live insertion modes 2 and 5, PlantMeteo production of mode-8 light direction, and reference-geometry comparisons |
| Visualization | Optional Makie extension delegating to PlantGeom | Interactive documentation example and validated presentation defaults |
| Architecture files | Atomic MTG read/write for complete structural, state, provenance, and reconstruction attributes; atomic standalone OPF 2.0 read/write for single- or multi-plant native scenes with embedded materialized meshes and centimetre-preserving PlantGeom delegation | OPS scene bundles, linked multi-file OPF packages, and treating non-native legacy OPFs as restartable AMAPSim state |
| Tables and provenance | Deterministic event, node snapshot, reconstructed geometry-coordinate, plant summary, and TOML run-manifest APIs, including opt-in legacy-compatible geometry envelopes | Concrete CSV, Arrow, or database serializers, which intentionally remain downstream choices |
| Convenience API | Explicit parameter, topology, model, geometry, and output functions | `generate_plant(...; stage=...)` after the time decision |
| Application | Library components only | Optional CLI that delegates to the future high-level generation API |
| Reference validation | Hermetic unit and integration tests, an opt-in legacy-capture testbed, structural comparison, and tolerance-based tip-coordinate and top-diameter envelope comparison | Reviewed fixture promotion, matched-stage comparisons, exact event comparisons where possible, per-internode geometry correspondence, ensemble equivalence, and holdout cases |

## Time and stage are deliberately unresolved

The initial topology stores an integer `stage` request attribute, and the live
model records an internal `development_time` driven by an explicit
`development_increment`. Neither is currently advertised as a calendar or
thermal duration, nor as the argument of a public stage-driven generator. Run
manifests label the internal values as provenance for this reason.

The future high-level Julia API and CLI must share one explicit advancement
contract. Until that decision is made, counting PlantSimEngine steps or
comparing the internal scheduler clock to a requested stage would create an
unsupported semantic shortcut.

## Output formats

MTG is the complete architecture and restart-oriented interchange format. It
retains AMAPSim's botanical hierarchy and the attributes needed to reconstruct
the currently validated PlantGeom representation. Standalone OPF 2.0 is the
geometry-interchange format: AMAPSim delegates to PlantGeom with a coordinate
scale of one, embeds materialized meshes, and preserves the native hierarchy,
IDs, sibling indices, and primitive attributes. It requires geometry on every
internode before writing. One self-contained native scene may contain several
plants without requiring an OPS bundle.

OPS scene bundles and linked multi-file OPF packages are not yet public output
formats. Captured legacy OPFs can be parsed by PlantGeom for reference work,
but `read_plant` deliberately rejects their non-native root schema.

## Documentation renderer

The maintained documentation uses `Bonito.DocumenterBonito()` with Documenter
for Markdown expansion, doctests, cross-references, and API generation. Bonito
is present only in `docs/Project.toml`, not in AMAPSim's main project, weak
dependencies, or extension triggers. A clean 2026-08-06 spike resolved Bonito
5.1.1, Documenter 1.17.0, and HTTP 2.6.1 with the recorded local
PlantSimEngine and PlantMeteo `main` revisions and completed a minimal static
build. The docs CI job uses Julia 1.11 and validates local assets and serialized
static Bonito sessions after the complete build. Interactive WGLMakie plant
examples and their deterministic non-WebGL fallbacks remain to be added.
