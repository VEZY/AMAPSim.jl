# AMAPSim.jl

AMAPSim.jl is a Julia implementation of the AMAPSim plant architecture model,
built around PlantSimEngine, MultiScaleTreeGraph, and PlantGeom.

The package is under active implementation. Its first available public API
reads and validates version-2 AMAPSim parameter files while preserving their
legacy positional indices and source values:

```julia
using AMAPSim

parameters = read_parameters("my_species.fpa")
parameters.initialization.maximum_age
parameters.axis.growth.local_growth_rhythm(physiological_age)
```

Parameter curves use explicit previous-step or linear interpolation with flat
endpoint behavior. The complete positional mapping is available through
`legacy_parameter_schema()`.
