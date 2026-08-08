```@meta
CurrentModule = AMAPSim
```

# From parameter file to plant architecture

AMAPSim.jl is a composable Julia implementation of the AMAPSim plant
architecture model. It turns the state and events of individual growing buds
into an explicit multiscale plant topology, then delegates execution,
geometry, and rendering to maintained packages in the Julia plant-modeling
ecosystem.

The smallest executable example creates a deterministic seed topology,
reconstructs its geometry, and exposes the result as ordinary table rows. The
dimensions below are pedagogical and do not represent a calibrated species.

```@example home-overview
using AMAPSim

topology = build_initial_topology(
    internode_length=3.0,
    internode_width=0.35,
)
build_geometry!(topology; internode_sides=8)

coordinates = geometry_table(topology)
(
    plants=length(summary_table(topology)),
    internodes=length(coordinates),
    height=only(coordinates).tip_z,
)
```

Continue with [Getting started](@ref getting-started) to read a version-2
parameter file, generate a plant at a requested legacy developmental horizon,
inspect its events, and write MTG or embedded OPF output. To manipulate a plant
directly in the browser, open [Interactive visualization](@ref
interactive-visualization).

## Choose your path

| I want to... | Start here |
| --- | --- |
| understand the botanical vocabulary | [Botanical concepts](@ref botanical-concepts) |
| read or review a legacy parameter file | [Parameters and legacy files](@ref parameters) |
| run one or several plants | [PlantSimEngine architecture model](@ref architecture-model) |
| reconstruct and inspect geometry | [Geometry kernels](@ref geometry-kernels) |
| export MTG or OPF | [Plant input and output](@ref plant-input-output) |
| generate a plant from the terminal | [Command-line application](@ref command-line-application) |
| understand the evidence behind a compatibility claim | [Validation and reference evidence](@ref validation) |
| migrate an old `gaspp` option or plugin | [Legacy command-line and plugin boundaries](@ref legacy-boundaries) |
| prepare or audit a release candidate | [Release-readiness checklist](@ref release-checklist) |

## Current scope

The current implementation includes the complete version-2 `.fpa` parameter
layer, stable plant-local event queues, live apical development and branching,
PlantGeom reconstruction, deterministic tables and manifests, MTG round trips,
standalone embedded OPF 2.0, the stage-driven generation workflow, and optional
Makie visualization.

!!! note "Active implementation"
    `stage` is the legacy virtual developmental horizon, not a calendar,
    thermal, physiological-age, or calibrated phenological unit. A physical
    time mapping remains future work; the repository already includes a thin
    command-line application around the same public generation workflow.
    [Supported and deferred features](@ref supported-and-deferred) is the
    authoritative boundary for the current development version. The separate
    [legacy boundary](@ref legacy-boundaries) records unsupported `gaspp`
    options, compiled plugins, and output modules explicitly.
