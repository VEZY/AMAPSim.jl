```@meta
CurrentModule = AMAPSim
```

# AMAPSim

AMAPSim.jl models plant architectural development from the state and events of
individual growing buds. It is being implemented on PlantSimEngine,
MultiScaleTreeGraph, and PlantGeom while retaining a tested compatibility
boundary with the historical AMAPSim simulator.

The current implementation provides the parameter layer: explicit legacy
interpolation semantics, a complete version-2 `.fpa` parser, named parameter
groups, source-aware validation errors, and a lossless legacy-index view.

```@example overview
using AMAPSim

curve = ParameterCurve(
    [0, 5, 10],
    [0.2, 0.6, 0.9];
    interpolation=LinearInterpolation,
)

valueat(curve, 7)
```

See [Parameters and legacy files](@ref parameters) for the file API and the exact
normalization rules.
