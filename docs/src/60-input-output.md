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
wrapper.

OPF output requires reconstructed geometry on every internode and reports the
missing node IDs otherwise. AMAPSim passes `coordinate_scale=1.0` to PlantGeom
because AMAPSim's legacy geometry convention is already centimetres. The
selected dialect is a self-contained OPF 2.0 file with embedded mesh, material,
shape, topology, and primitive attribute sections. It does not require a
separate header or OPS file. Procedural tubes are materialized as meshes, so
MTG remains the complete restart and parameter-free reconstruction format. A
single native `:Scene` OPF may contain several `:Plant` subtrees, so a
multi-plant simulation does not by itself require OPS or linked OPF files.

Public `read_plant` accepts only files with AMAPSim's native `:Scene` hierarchy.
Captured legacy OPFs whose root is `:plant` remain valuable reference artifacts
and can be inspected directly with `PlantGeom.read_opf(path;
coordinate_scale=1.0)`, but they are not silently presented as native AMAPSim
state. OPS scene bundles and multiple linked OPF files remain deferred until a
concrete application requires them.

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

## Structural snapshots

[`snapshot_table`](@ref) provides the matching topology-side table. It emits
one row per MTG node in stable node-ID order, with explicit plant, parent,
link, symbol, index, and scale columns. MTG attributes are flattened with an
`attr_` prefix so they cannot be confused with structural columns:

```julia
rows = snapshot_table(
    topology;
    attributes=(:State, :PhysiologicalAge, :Length, :Width),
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
internode with plant, axis, and internode identity; model length and top and
base widths; and reconstructed base, tip, unit direction, and geometric length:

```julia
build_geometry!(topology; parameters)
coordinates = geometry_table(topology)
```

The table deliberately excludes the in-memory PlantGeom object. This makes it
suitable for CSV, Arrow, database, statistical, or legacy-coordinate
comparison workflows chosen downstream. By default every selected internode
must have reconstructed geometry. Use `require_geometry=false` to retain
unbuilt internodes with `missing` coordinate fields. Coincident endpoints for
a zero-length internode remain finite and have a missing direction because no
unit direction exists.

This table remains the deterministic numeric comparison boundary. An OPF import
contains materialized mesh geometry rather than PlantGeom's procedural path;
call [`build_geometry!`](@ref) again before requesting a new `geometry_table`,
or compute mesh-specific summaries with PlantGeom. MTG retains the attributes
needed for parameter-free reconstruction.

## Plant summaries

[`summary_table`](@ref) emits one fixed-schema row per plant. It reports stage,
node and hierarchy counts, axis counts by state, and total realized internode
length:

```julia
summaries = summary_table(topology)
```

Rows are ordered by stable plant node ID and remain self-identifying through
`plant_id` and `plant_index`. The summary is intentionally structural: it does
not expose a public development-time unit while the time and stage mapping is
still deferred.

## Run manifests

[`run_manifest`](@ref) captures reproducibility metadata already owned by a
PlantSimEngine model: Julia and package versions, plant IDs, seeds, RNG types,
parameter source hashes, internal development values, event counts, and the
fixed structural summary. Hash any architectural files after writing them:

```julia
plant_path = write_plant("plant.mtg", topology)
write_run_manifest(
    "run.toml",
    model;
    outputs=(plant_path,),
)
```

[`write_run_manifest`](@ref) publishes atomically and protects existing files
by default. Manifests contain no wall-clock timestamp, so identical model state
and outputs produce identical TOML data. The recorded internal
`development_time` is provenance only and does not decide the future public
stage or calendar-time API.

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

Each plant then records the complete and incomplete internode-row counts plus
the minima and maxima of legacy-compatible `XX`, `YY`, `ZZ`, and `Dia` fields.
Those fields are respectively the reconstructed internode tip coordinates and
top width, matching the inspected legacy MTG writer. No tolerance or parity
claim is embedded in the manifest itself.
