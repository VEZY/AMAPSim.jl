# AMAPSim.jl

AMAPSim.jl is a Julia implementation of the AMAPSim plant architecture model,
built around PlantSimEngine, MultiScaleTreeGraph, and PlantGeom.

The package is under active implementation. The current API reads and validates
version-2 AMAPSim parameter files while preserving their legacy positional
indices and source values:

```julia
using AMAPSim

parameters = read_parameters("my_species.fpa")
parameters.initialization.maximum_age
parameters.axis.growth.local_growth_rhythm(physiological_age)
```

Parameter curves use explicit previous-step or linear interpolation with flat
endpoint behavior. The complete positional mapping is available through
`legacy_parameter_schema()`.

The initial multiscale topology and first unbranched PlantSimEngine growth path
are also available for integration work:

```julia
topology = build_initial_topology(parameters)
model = build_model(
    topology;
    development_increment=0.25,
    parameters=parameters,
    seed=42,
)
```

`development_increment` is deliberately required. Its physical time or unit
interpretation has not yet been selected. Multi-plant simulations can use
`coordinate_plants=true` to process private plant queues in one global
chronological order. The current apical slice grows pure-preformed cycles and
neoformed second zones, including unrealized and no-site entry outcomes.
Complete apical mortality and dormancy behavior, high-level plant generation,
output writing, and Makie visualization remain subsequent implementation
milestones.
