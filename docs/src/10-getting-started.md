# [Getting started](@id getting-started)

[Install AMAPSim](@ref install-amapsim) once in your Julia environment
before running the examples below.

AMAPSim currently exposes the composable library layers needed to read legacy
parameters, construct one or more plants, run the architecture model through
PlantSimEngine, inspect the result, reconstruct geometry, and write MTG or OPF
output. [`generate_plant`](@ref) is the short one-plant workflow; the topology,
model, and simulation it returns remain ordinary ecosystem objects.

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

## Generate a parameterized architecture

Read an AMAPSim version-2 `.fpa` file and advance directly to a requested
legacy developmental horizon:

```julia
parameters = read_parameters("my_species.fpa")
plant = generate_plant(
    parameters;
    stage=20,
    seed=42,
    position=(0.0, 0.0, 0.0),
)

plant.topology
plant.model
plant.simulation
```

`stage=20` means target value 20 on AMAPSim's legacy virtual developmental
coordinate. It does not mean 20 days, degree-days, years, physiological-age
classes, or a calibrated phenological stage. Generation accepts a nonnegative
integer horizon for parity with the historical command-line workflow.

The result also delegates the common inspection and output operations:

```julia
events = event_table(plant)
nodes = snapshot_table(plant)
plants = summary_table(plant)

plant_path = write_plant("plant.mtg", plant)
build_geometry!(plant)
coordinates = geometry_table(plant)
opf_path = write_plant("plant.opf", plant)
write_run_manifest(
    "run.toml",
    plant;
    outputs=(plant_path, opf_path),
    include_geometry=true,
)
```

The parameter path itself can be passed when no intermediate parameter
inspection is needed:

```julia
plant = generate_plant("my_species.fpa"; stage=20, seed=42)
```

## Compose the PlantSimEngine model directly

Model composers can construct and advance the same runtime explicitly:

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

`steps` is a PlantSimEngine execution count. `development_increment` is the
amount added to the legacy virtual coordinate during each execution. It has no
implicit physical unit. A coupled model may produce this input from calendar,
thermal, stress, or phenological drivers, but that producer owns and documents
the mapping.

For explicit horizon control, use [`advance_by!`](@ref) or
[`advance_to!`](@ref):

```julia
simulation = advance_by!(model, 0.5)
advance_to!(simulation, 2.0)
```

Both calls perform one outer PlantSimEngine execution and process every AMAPSim
event due through the resulting target. Large increments preserve event-queue
order. Ordinarily scheduled coupled models observe only the state published at
that outer execution boundary; a coordinated model may opt into the explicit
`after_event_calls` contract when event-resolution feedback is required.

Pass several topologies to `build_model` for independent plants. Use
`coordinate_plants=true` when their private queues must be processed in one
globally ordered event stream. See
[PlantSimEngine architecture model](@ref architecture-model) for composition
details.

## Inspect, write, and reproduce an explicit model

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

Passing `parameters` enables mechanical bending and insertion modes 1 through
9 on the primary axis and lateral branches. Mode 9 uses the rotation of mode 1
and shifts the base of a lateral with a nonzero nominal insertion angle
away from the bearer's centreline. For mode 8, supply a plant-level light
vector explicitly.

```julia
build_geometry!(
    topology;
    parameters,
    light_direction=(0.0, 0.0, 100.0),
)
```

`(0, 0, 100)` is the untouched legacy runtime default, not an AMAPSim or
PlantMeteo assumption. AMAPSim deliberately does not infer the vector from
meteorological variables or simulation status: an upstream light-interception
model must compute it from illumination and scene geometry, then pass it
explicitly. Reconstruction stores each realized radian
rotation as `GravityBendingAngle`, any shared axis draw as
`GeometryRandomDraw`, and the realized insertion values and frame mode on the
first internode of the axis. With the default generator you can
[preview the tree between growth steps](@ref preview-a-tree) without
changing the random choices assigned to later branches.
Bearer-dependent plagiotropic modes 2 and 5, absolute modes 4 and 7, and
light-directed mode 8 also store their complete pre-bending frame as
direction, secondary, and normal vectors. Mode 5 stores its realized compressed
phyllotaxy, and mode 8 records the three supplied light-direction components as
well. A later `build_geometry!(topology)` call reconstructs the same frames
from MTG attributes alone.

[`geometry_table`](@ref) converts the in-memory PlantGeom result into ordinary
Tables.jl rows with internode identity, model dimensions, and base, tip, unit
direction, and geometric-length columns. It does not serialize geometry
objects, so it is suitable for diagnostics and future reference-coordinate
comparisons.

`write_plant` publishes through a same-directory temporary file and refuses
accidental overwrite. MTG is the
complete architectural reconstruction output, not an exact checkpoint of
event queues, RNG, private bud state, or the private development-site ledger.
OPF 2.0 materializes the
current PlantGeom geometry into a standalone file with embedded meshes for
exchange and visualization. The run manifest records parameter, RNG,
plant-state, and output provenance without a wall-clock timestamp. See
[Plant input and output](@ref plant-input-output) for the schemas and format
boundary.

## Optional visualization

Install and load the Makie backend appropriate for the current environment,
then plot the topology with PlantGeom's `plantviz`.

```julia
using CairoMakie

figure, axis, plot = plantviz(topology)
```

AMAPSim re-exports `PlantGeom.plantviz`. Pass the result of
[`generate_plant`](@ref) directly to `plantviz(result)` to use the plant's
own parameters during reconstruction. See [Optional visualization](@ref
plot-amapsim) for mesh and colour options.

## Run the same workflow from the terminal

The optional application lives in its own environment and delegates to the
same public functions:

```sh
julia --project=app app/amapsim.jl my_species.fpa 20 \
  --seed 42 --format mtg --output plant.mtg --manifest run.toml
```

Use `--format opf` to reconstruct geometry and write standalone embedded OPF
instead. See [Command-line application](@ref command-line-application) for
deterministic naming, all options, and exit codes.

MTG and standalone OPF 2.0 are the advertised architectural file dialects;
OPS scene bundles remain deferred. Standalone executable packaging is also a
later application concern. See [Supported and deferred features](@ref
supported-and-deferred) before using the package for compatibility claims.
