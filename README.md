# AMAPSim.jl

AMAPSim.jl is a Julia implementation of the AMAPSim plant architecture model,
built around PlantSimEngine, MultiScaleTreeGraph, and PlantGeom.

The package is under active implementation. Its current API reads and validates
version-2 AMAPSim parameter files while preserving their legacy positional
indices, source values, and file hash:

```julia
using AMAPSim

parameters = read_parameters("my_species.fpa")
parameters.initialization.maximum_age
parameters.axis.growth.local_growth_rhythm(physiological_age)
```

Parameter curves use explicit previous-step or linear interpolation with flat
endpoint behavior. The complete positional mapping is available through
`legacy_parameter_schema()`.

The implemented simulation path covers initial proleptic dormancy, preformed
and neoformed apical growth, apical mortality and axis limits, and immediate,
delayed, cycle-delayed, traumatic, and reiterative branching for the
corresponding legacy modes. A simulation is composed and run through
PlantSimEngine:

```julia
using PlantSimEngine: run!

topology = build_initial_topology(parameters)
model = build_model(
    topology;
    development_increment=0.25,
    parameters=parameters,
    seed=42,
)
run!(model; steps=10, outputs=:none)
```

`development_increment` is deliberately required. Its physical time or unit
interpretation has not yet been selected. Multi-plant simulations can use
`coordinate_plants=true` to process private plant queues in one global
chronological order. A PlantGeom reconstruction bridge builds tapered internode
geometry. MTG preserves the complete structural, state, provenance, and
reconstruction attributes, while standalone OPF 2.0 embeds the reconstructed
mesh for exchange and visualization. A single native OPF `Scene` can contain
several plants; this does not require an OPS bundle:

```julia
build_geometry!(topology; parameters)
coordinates = geometry_table(topology)
plant_path = write_plant("plant.mtg", topology)
opf_path = write_plant("plant.opf", topology)
write_run_manifest(
    "run.toml",
    model;
    outputs=(plant_path, opf_path),
    include_geometry=true,
)
```

This parameter-aware reconstruction applies the supported insertion and
mechanical-bending laws and persists their realized attributes for a later
`build_geometry!(topology)` call. Source insertion mode 8 additionally requires
an explicit plant-level light vector, for example
`light_direction=(0.0, 0.0, 100.0)` to select the untouched legacy default.
PlantMeteo can later supply that input without becoming a core dependency.

Load a Makie backend such as CairoMakie to activate the optional
`visualize(topology)` extension. Makie is not a core dependency.

The high-level `generate_plant(...; stage=...)` workflow and CLI are deferred
until the public meaning of time and stage is selected. Live insertion modes 2
and 5, per-internode legacy-coordinate and mesh comparison, and OPS scene
bundles remain under implementation. A tolerance-based legacy geometry-envelope
comparator is available through the opt-in reference harness. See the
documentation for the current workflow and the exact unsupported-feature
boundary.
