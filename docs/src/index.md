```@meta
CurrentModule = AMAPSim
```

# AMAPSim

AMAPSim.jl models plant architectural development from the state and events of
individual growing buds. It is being implemented on PlantSimEngine,
MultiScaleTreeGraph, and PlantGeom while retaining a tested compatibility
boundary with the historical AMAPSim simulator.

The current implementation provides the parameter layer, explicit legacy
interpolation semantics, a complete version-2 `.fpa` parser, standard
stochastic laws with explicit random streams, a stable bud-event queue, the
multiscale topology and PlantSimEngine lifecycle contract, and the first pure
apical-development kernels.

```@example overview
using AMAPSim

curve = ParameterCurve(
    [0, 5, 10],
    [0.2, 0.6, 0.9];
    interpolation=LinearInterpolation,
)

valueat(curve, 7)
```

See [Parameters and legacy files](@ref parameters) for the file API and exact
normalization rules, [Sampling and bud events](@ref stochastic-events) for the
stochastic and scheduling contracts,
[Apical development kernels](@ref development-kernels) for the first botanical
equations, [Geometry kernels](@ref geometry-kernels) for organ dimensions, and
[Architecture topology](@ref topology) for the initial MTG schema. The
[PlantSimEngine architecture model](@ref architecture-model) describes
per-plant state and composition.
