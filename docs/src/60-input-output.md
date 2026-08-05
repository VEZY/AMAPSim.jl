# [Plant input and output](@id plant-input-output)

AMAPSim uses MTG with explicit structural, state, provenance, and geometry
attributes as its first supported architectural output. MultiScaleTreeGraph
already supplies the parser, writer, and round-trip contract, so AMAPSim adds
only a small user-facing boundary:

```julia
parameters = read_parameters("species.fpa")
topology = build_initial_topology(parameters)
write_plant("plant.mtg", topology)
restored = read_plant("plant.mtg")
```

[`write_plant`](@ref) infers MTG from the `.mtg` extension, refuses to replace
an existing file unless `overwrite=true`, and publishes through a temporary
file in the destination directory. Pass `format=:mtg` when the path has no
extension. [`read_plant`](@ref) returns the ordinary MultiScaleTreeGraph root,
so traversal, attribute access, and downstream PlantGeom reconstruction remain
available without an opaque AMAPSim wrapper.

OPF and OPS+OPF are deliberately not advertised yet. Supporting them requires
a selected historical dialect, reviewed reference files, a defined treatment
of organ prototypes and meshes, and exact round-trip or compatibility tests.
Requests for `.opf` currently fail explicitly instead of silently writing an
MTG under the wrong extension.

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
