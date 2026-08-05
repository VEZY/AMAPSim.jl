```@meta
CurrentModule = AMAPSim
```

# AMAPSim

AMAPSim.jl models plant architectural development from the state and events of
individual growing buds. It is being implemented on PlantSimEngine,
MultiScaleTreeGraph, and PlantGeom while retaining a tested compatibility
boundary with the historical AMAPSim simulator.

The current implementation provides the complete version-2 `.fpa` parameter
layer, explicit legacy interpolation and stochastic laws, stable per-plant
event queues, a multiscale topology and PlantSimEngine lifecycle contract,
live apical growth and source-activated branching modes, PlantGeom geometry
reconstruction, deterministic table and manifest outputs, MTG round trips, and
optional Makie visualization.

```@example overview
using AMAPSim

curve = ParameterCurve(
    [0, 5, 10],
    [0.2, 0.6, 0.9];
    interpolation=LinearInterpolation,
)

valueat(curve, 7)
```

Start with [Getting started](@ref getting-started) for the shortest current
library workflow and [Botanical concepts](@ref botanical-concepts) for the
model vocabulary. See [Parameters and legacy files](@ref parameters) for the
file API and exact normalization rules, [Parameterization workflow for
modelers](@ref parameterization-workflow) for the scientific review process,
[Sampling and bud events](@ref
stochastic-events) for the stochastic and scheduling contracts,
[Apical development kernels](@ref development-kernels) for the first botanical
equations, [Geometry kernels](@ref geometry-kernels) for organ dimensions, and
[Architecture topology](@ref topology) for the initial MTG schema. The
[PlantSimEngine architecture model](@ref architecture-model) describes
per-plant state and composition. [Plant input and output](@ref
plant-input-output) documents supported exports, while [Validation and
reference evidence](@ref validation) explains the exact test and fixture
boundaries. [Supported and deferred features](@ref supported-and-deferred)
defines the current compatibility boundary. [Developer architecture](@ref
developer-architecture), [Performance validation](@ref performance-validation),
and [Contributing](@ref contributing) document the implementation, measurement,
and development workflows.
