# [Plant input and output](@id plant-input-output)

AMAPSim supports two complementary architectural outputs. MTG stores the full
botanical hierarchy, scientific state, provenance, and attributes needed to
reconstruct geometry. Standalone OPF 2.0 stores the same native hierarchy with
embedded, materialized PlantGeom meshes for exchange and visualization.
MultiScaleTreeGraph and PlantGeom supply the maintained parsers and writers, so
AMAPSim adds only a small format and unit boundary:

```julia
parameters = read_parameters("species.fpa")
topology = build_initial_topology(parameters)
write_plant("plant.mtg", topology)
restored = read_plant("plant.mtg")

build_geometry!(topology; parameters)
write_plant("plant.opf", topology)
restored_geometry = read_plant("plant.opf")
```

[`write_plant`](@ref) infers `.mtg` or `.opf`, refuses to replace an existing
file unless `overwrite=true`, and publishes through a temporary file in the
destination directory. Pass `format=:mtg` or `format=:opf` when the path has no
extension. [`read_plant`](@ref) returns the ordinary MultiScaleTreeGraph root,
so traversal and attribute access remain available without an opaque AMAPSim
wrapper. MTG output retains scalar botanical, provenance, and reconstruction
attributes while omitting process-local PlantSimEngine status objects, scene
caches, and materialized meshes. Rebuild the model and geometry explicitly
after import. Numeric features used as both counts and continuous ages are
declared as real-valued columns so a completed simulation remains readable.
MTG itself assigns dense node IDs in serialization order. If the live graph has
sparse IDs, AMAPSim projects the following topology-local references onto those
dense serialization IDs:
`InitializationBearerID`, `BearerPhytomerID`, `BearerAxisID`,
`BearerInternodeID`, and `BendingAxisID` while writing, and leaves
`SourceNodeID` and `EventID` unchanged in their provenance namespaces. The
projection does not copy or mutate the live graph, but raw node IDs are not a
round-trip identity for sparse graphs.

OPF output requires reconstructed geometry on every active drawable organ,
including internodes, leaves, flowers, inflorescences and fruits. The writer
reports the IDs of any nodes missing geometry. Inactive
organs remain in the botanical topology without a mesh; writing refuses stale
geometry on them so an abscised Leaf cannot reappear visually. A native Leaf
owns its reconstructed mesh directly; its developmental axis and bearer IDs
remain topology and provenance rather than alternative geometry owners. The
parameter-derived `RuntimeScaffold=true` initialization node remains in the
topology but does not represent a developed legacy `E` element, so it neither
requires nor emits an internode mesh. AMAPSim passes `coordinate_scale=1.0` to
PlantGeom because
AMAPSim's legacy geometry convention is already centimetres. The selected
dialect is a self-contained OPF 2.0 file with embedded mesh, material, shape,
topology, and primitive attribute sections. It does not require a separate
header or OPS file. Procedural tubes are materialized as meshes, so MTG remains
the complete architectural reconstruction format rather than a serialization
of live Julia runtime objects or an exact simulation checkpoint. A single native
`:Scene` OPF may contain several `:Plant` subtrees, so a multi-plant simulation
does not by itself require OPS or linked OPF files.

Public `read_plant` accepts only files with AMAPSim's native `:Scene` hierarchy.
Captured legacy OPFs whose root is `:plant` remain valuable reference artifacts
and can be inspected directly with `PlantGeom.read_opf(path;
coordinate_scale=1.0)`, but they are not silently presented as native AMAPSim
state. OPS scene bundles and multiple linked OPF files remain deferred until a
concrete application requires them.

## Convert a native MTG to OPF

The reader and writer use AMAPSim.jl schema v0.3 for both file formats.
Reconstruct the geometry before writing the OPF.

```julia
scene = read_plant("plant.mtg")
build_geometry!(scene)
write_plant("plant.opf", scene)
```

## Event tables

[`event_table`](@ref) collects the normalized per-plant traces from a
PlantSimEngine model into an ordinary Tables.jl row table. Rows are ordered by
plant MTG node ID and processing order, and prepend `plant_id`, `plant_index`,
and `event_index` to every event. This keeps multi-plant exports
self-identifying while allowing downstream packages to choose their own CSV,
Arrow, database, or data-frame representation.

Different event kinds expose different trace fields. `event_table` constructs
their deterministic union and fills non-applicable cells with `missing`, so a
mixed apical-growth and pruning trace retains one concrete table schema.
For an apical event, `phytomer_id` identifies the realized botanical result or
is `nothing` when no phytomere was produced. Use `organ_id` and `organ_symbol`
to find the product created below that phytomere. For example, select
`row.organ_symbol === :Leaf` to inspect leaf creation. The matching
`snapshot_table` row has `node_id == row.organ_id` and `symbol === :Leaf`.

## Structural snapshots

[`snapshot_table`](@ref) provides the matching topology-side table. It emits
one row per MTG node in stable node-ID order, with explicit plant, parent,
link, symbol, index, and scale columns. MTG attributes are flattened with an
`attr_` prefix so they cannot be confused with structural columns:

```julia
rows = snapshot_table(
    topology;
    attributes=(
        :State,
        :InitialPhysiologicalAge,
        :CurrentPhysiologicalAge,
        :PhysiologicalAge,
        :Length,
        :Width,
    ),
)
```

The default `attributes=:all` discovers the union of attributes in the
selected MTG scope. In-memory geometry objects are excluded by default because
they are large and unsuitable for most tabular serializers; opt in with
`include_geometry=true`. The result remains an ordinary Tables.jl row table,
so AMAPSim does not impose DataFrames, CSV, Arrow, or database dependencies.

## Geometry coordinate tables

[`geometry_table`](@ref) provides a compact numeric view after
[`build_geometry!`](@ref). It emits one stable node-ID-ordered row per
drawable organ, with plant, owning-axis, product identity and
symbol, the owning axis's bearer-internode rank, model length and top and base
widths, and reconstructed base, tip, unit direction, and geometric length:

```julia
build_geometry!(topology; parameters)
coordinates = geometry_table(topology)
```

The table deliberately excludes the in-memory PlantGeom object, every
parameter-derived runtime scaffold, and every non-geometric developmental
node. Use `organ_id` to locate any of these organs. A leaf row has
`organ_symbol === :Leaf` and `axis_internode_index === nothing`. This
makes the table suitable for CSV, Arrow, database, statistical, or
legacy-coordinate comparison workflows chosen downstream. By default every
selected developed geometric organ must have reconstructed geometry. Use
`require_geometry=false` to retain unbuilt organs with `missing` coordinate
fields. Coincident endpoints for a zero-length organ remain finite and have a
missing direction because no unit direction exists.

This table remains the deterministic numeric comparison boundary. An OPF import
contains materialized mesh geometry rather than PlantGeom's procedural path;
call [`build_geometry!`](@ref) again before requesting a new `geometry_table`,
or compute mesh-specific summaries with PlantGeom. MTG retains the attributes
needed for parameter-free reconstruction.

## Plant summaries

[`summary_table`](@ref) emits one fixed-schema row per plant. It reports stage,
node and hierarchy counts, including zones, axis counts by state, native Leaf
lifecycle counts, and total realized internode length:

```julia
summaries = summary_table(topology)
```

Rows are ordered by stable plant node ID and remain self-identifying through
`plant_id` and `plant_index`. The summary is intentionally structural: it does
not reinterpret the legacy developmental horizon as a physical-time unit.
The parameter-derived hierarchy includes the initialized root growth unit,
zone, and internode scaffold, but no false root phytomere. The corresponding
`developed_*_count` fields exclude nodes below a growth unit without a
physiological age. `phytomer_count` counts realized botanical units.

### Why do the C++ and botanical counts differ?

The historical MTG writer calls the product of a successful growth event
an element (`E`). AMAPSim computes `legacy_mtg_element_count` from the same
graph you inspect in Julia. It counts the product under each developed
`Phytomer` on a visible axis, regardless of the product's botanical symbol.
It skips runtime scaffolds, axes without their own developed products and
the entire subtree of any axis with `Nature = 2`.

For example, in the Rauh model the `inflo` program produces inflorescences
on visible axes. Declaring them as `:Inflorescence` reduces the botanical
internode count and leaves the historical `E` count unchanged. The `feuille`
program produces leaves on nature-2 axes. You can count those `:Leaf` nodes
in Julia even though the historical writer skips their axes.

Use `DevelopmentSiteCount` to include failed and cycle-tail attempts.

Canonical imports may omit every legacy modular container. In that case the
ordinary botanical counts remain valid, while growth-unit/zone-dependent
`legacy_mtg_*` strata are not synthesized and can be empty.

## Run manifests

[`run_manifest`](@ref) captures reproducibility metadata already owned by a
PlantSimEngine model: Julia and package versions, plant IDs, seeds, RNG types,
parameter source hashes, internal development values, event counts, and the
fixed structural summary. The parameter-source entry also records ordered
`effective_lateral_productions` rows containing each production's one-based
index, name, default `organ_symbol` and any `by_initial_age` overrides.
This keeps the raw FPA hash stable
while making a species-scoped mapping such as the coffee profile's third
program to `Leaf` explicit. Each plant also carries
`legacy_mtg_branch_orders`, whose ordered rows stratify the export-compatible
axis, growth-unit, zone, realized-element, and state counts by global topological
branch depth. Their totals reproduce the corresponding global `legacy_mtg_*`
fields. `legacy_mtg_bearer_ranks` counts each visible lateral axis by the
one-based rank of its attachment among realized elements on the immediate
bearer axis. Failed attempts do not increase that rank. For a plant with a
visible primary axis, the counts sum to `legacy_mtg_axis_count - 1`.
`legacy_mtg_physiological_ages` counts the same
visible axes by their one-based initialization age, and
`legacy_mtg_branch_types` counts them by the recorded ramification mechanism.
The unique order-0 axis uses the explicit
`primary` category; a lateral axis without mechanism metadata is retained as
`unclassified`, not guessed from order or age. The physiological-age and
branch-type tables each reproduce `legacy_mtg_axis_count`. Hash any
architectural files after writing them:

```julia
plant_path = write_plant("plant.mtg", topology)
write_run_manifest(
    "run.toml",
    model;
    outputs=(plant_path,),
)
```

[`write_run_manifest`](@ref) writes through a temporary file in the destination
directory and protects existing files by default; it does not coordinate
concurrent writers. Manifests contain no wall-clock timestamp, so identical
model state and outputs produce identical TOML data. The recorded internal
`development_time` is the legacy virtual developmental coordinate and remains
provenance rather than calendar or thermal time.

Geometry summaries are opt-in because they require a completed reconstruction:

```julia
build_geometry!(topology; parameters)
write_run_manifest(
    "run-with-geometry.toml",
    model;
    outputs=(plant_path,),
    include_geometry=true,
)
```

Each plant records separate counts for native internodes and leaves.
`geometry.ranges` gives the minimum and maximum tip coordinates (`XX`, `YY`,
`ZZ`) and top width (`Dia`) across all reconstructed organs. To compare with
an archived MTG, use `geometry.legacy_mtg`. Its counts and ranges cover only
the visible `E` elements. The complete and incomplete row counts in this
block add up to `legacy_mtg_element_count`.

The compact default also includes the developed primary-axis rows. Reference
work that needs lateral-axis correspondence can opt into the larger recursive
axis table:

```julia
write_run_manifest(
    "run-with-lateral-geometry.toml",
    model;
    include_geometry=true,
    include_lateral_geometry=true,
)
```

In `geometry.axis_internodes`, each visible axis contains the ordered
positions of its developed products, including typed organs such as
inflorescences. For comparisons with the instrumented C++ source, each
step along the axis path uses the bearer's `LegacyAxisTestIndex` and
the child's local rank. The `bearer_axis_internode_index` field in this
geometry table therefore includes failed attempts preceding the attachment.
Use `BearerAxisInternodeIndex` on the MTG for the contiguous realized rank.
Process-local node IDs are not part of that identity. The manifest records
geometry and provenance only; reviewed tolerances and comparison outcomes
belong in a separate reference report.

Materialized mesh diagnostics are a separate opt-in that does not require
writing a potentially very large OPF:

```julia
write_run_manifest(
    "run-with-mesh-summary.toml",
    model;
    include_geometry=true,
    include_mesh_summary=true,
)
```

The nested mesh summary records the number of geometry instances, the total
vertex and triangle counts after materialization, and whole-plant XYZ bounds
in centimetres. It materializes each geometry-bearing node through PlantGeom,
so procedural and reference-mesh-backed geometry share one comparison layer.
The default manifest remains compact and does not perform this work.
