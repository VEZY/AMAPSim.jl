# [Getting started](@id getting-started)

AMAPSim currently exposes the composable library layers needed to read legacy
parameters, construct one or more plants, run the architecture model through
PlantSimEngine, inspect the result, reconstruct geometry, and write MTG or OPF
output.
The future stage-driven convenience function and command-line application are
not yet part of the public API because the meaning of public time and stage is
still a deliberate decision gate.

## Inspect a plant without a parameter file

The smallest topology is useful for learning the data and output APIs. This
example is executed when the documentation is built:

```@example getting-started
using AMAPSim

topology = build_initial_topology(
    physiological_age=1,
    position=(0.0, 0.0, 0.0),
    internode_length=0.1,
    internode_width=0.01,
)

(nodes=length(snapshot_table(topology)), summary=only(summary_table(topology)))
```

The returned [`AMAPSimTopology`](@ref) keeps handles to the seed hierarchy and
its ordinary MultiScaleTreeGraph scene. [`snapshot_table`](@ref) and
[`summary_table`](@ref) return Tables.jl row tables, so a downstream package
can select its own table or file representation.

Geometry reconstruction is a separate, explicit step:

```@example getting-started
build_geometry!(topology; internode_sides=8)
topology.internode[:geometry] !== nothing
```

## Run a parameterized architecture

Read an AMAPSim version-2 `.fpa` file and pass the normalized parameters to
both topology construction and model construction:

```julia
using AMAPSim
using PlantSimEngine: run!

parameters = read_parameters("my_species.fpa")
topology = build_initial_topology(parameters)
model = build_model(
    topology;
    development_increment=0.25,
    parameters,
    seed=42,
)

run!(model; steps=10, outputs=:none)
```

`steps` is a PlantSimEngine execution count, not a public botanical stage.
Likewise, `development_increment` is currently an explicit model input whose
physical unit has not been selected. This interface makes the unresolved
choice visible rather than silently equating a stage, calendar duration, and
the legacy scheduler clock.

Pass several topologies to `build_model` for independent plants. Use
`coordinate_plants=true` when their private queues must be processed in one
globally ordered event stream. See
[PlantSimEngine architecture model](@ref architecture-model) for composition
details.

## Inspect, write, and reproduce the result

After running the model, the current supported output workflow is:

```julia
events = event_table(model)
nodes = snapshot_table(topology)
plants = summary_table(topology)

build_geometry!(topology; parameters)
coordinates = geometry_table(topology)
plant_path = write_plant("plant.mtg", topology)
opf_path = write_plant("plant.opf", topology)
write_run_manifest("run.toml", model; outputs=(plant_path, opf_path))
```

Passing `parameters` enables the currently supported mechanical bending and
insertion modes 1, 3, 4, 6, 7, and 8. Mode 8 additionally requires the
plant-level light vector to be explicit:

```julia
build_geometry!(
    topology;
    parameters,
    light_direction=(0.0, 0.0, 100.0),
)
```

`(0, 0, 100)` is the untouched legacy runtime default, not an AMAPSim or
PlantMeteo assumption. A later PlantMeteo coupling can supply the same keyword
without changing the geometry law. Reconstruction stores each realized radian
rotation as `GravityBendingAngle`, any shared axis draw as
`GeometryRandomDraw`, and the realized insertion values and frame mode on the
first lateral internode.
Absolute and light-directed modes also store their complete pre-bending frame
as direction, secondary, and normal vectors. Mode 8 records the three supplied
light-direction components as well. A later `build_geometry!(topology)` call
reconstructs the same frames from MTG attributes alone.

[`geometry_table`](@ref) converts the in-memory PlantGeom result into ordinary
Tables.jl rows with internode identity, model dimensions, and base, tip, unit
direction, and geometric-length columns. It does not serialize geometry
objects, so it is suitable for diagnostics and future reference-coordinate
comparisons.

`write_plant` publishes atomically and refuses accidental overwrite. MTG is the
complete architecture and restart-oriented output. OPF 2.0 materializes the
current PlantGeom geometry into a standalone file with embedded meshes for
exchange and visualization. The run manifest records parameter, RNG,
plant-state, and output provenance without a wall-clock timestamp. See
[Plant input and output](@ref plant-input-output) for the schemas and format
boundary.

## Optional visualization

Install and load the Makie backend appropriate for the current environment,
then call AMAPSim's extension:

```julia
using CairoMakie

figure, axis, plot = visualize(topology)
```

AMAPSim delegates rendering to PlantGeom. Makie and its concrete backends are
therefore absent from the main project and loaded only when visualization is
requested.

## What is not implied by this workflow

There is not yet a supported call such as
`generate_plant(parameters; stage=...)`, and the package does not yet ship a
CLI. Both must call the same future high-level library function after the time
and stage contract is selected. MTG and standalone OPF 2.0 are the advertised
architectural file dialects; OPS scene bundles remain deferred. See [Supported
and deferred features](@ref supported-and-deferred) before using the package
for compatibility claims.
