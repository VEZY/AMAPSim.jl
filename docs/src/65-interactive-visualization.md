# [Interactive visualization](@id interactive-visualization)

AMAPSim delegates plant rendering to PlantGeom through its optional Makie
extension. The documentation environment uses WGLMakie so the scene below can
be rotated, panned, and zoomed directly in the browser. WGLMakie is installed in
the documentation environment; Bonito also activates the optional
[Native scene editor](@ref native-scene-editor). Neither is loaded by the
AMAPSim core package.

Bonito requires one page context before a documentation page displays an
interactive application:

```@example interactive-visualization
using AMAPSim
using Bonito
using WGLMakie

WGLMakie.activate!()
Page()
```

This first example deliberately uses three tiny deterministic initial
topologies. It validates the multi-plant visualization path without implying
that these dimensions form a calibrated species or that their heights encode
a public botanical stage.

```@example interactive-visualization
topology = build_initial_topology(
    position=(-1.2, 0.0, 0.0),
    internode_length=3.0,
    internode_width=0.35,
)
add_initial_plant!(
    topology.scene;
    plant_index=2,
    position=(0.0, 0.0, 0.0),
    internode_length=2.2,
    internode_width=0.28,
)
add_initial_plant!(
    topology.scene;
    plant_index=3,
    position=(1.2, 0.0, 0.0),
    internode_length=2.7,
    internode_width=0.32,
)

build_geometry!(topology.scene; internode_sides=8)
figure, axis, plot = visualize(
    topology.scene;
    reconstruct_geometry=false,
    color=:forestgreen,
)
figure
```

The same deterministic result remains inspectable when WebGL is unavailable.
This numerical fallback is produced from the public [`geometry_table`](@ref)
API and is built from the same reconstructed scene as the interactive view:

```@example interactive-visualization
coordinates = geometry_table(topology.scene)
(
    internodes=length(coordinates),
    bases=[(row.base_x, row.base_y, row.base_z) for row in coordinates],
    tips=[(row.tip_x, row.tip_y, row.tip_z) for row in coordinates],
    geometric_lengths=[row.geometric_length for row in coordinates],
)
```

For a simulated architecture, replace the synthetic topologies with the MTG
owned by the corresponding PlantSimEngine simulation, call
[`build_geometry!`](@ref) after the requested execution horizon, and pass the
scene or plant node to [`visualize`](@ref). See [Getting started](@ref
getting-started) for the current simulation boundary and [Geometry
kernels](@ref geometry-kernels) for the reconstruction options.

## Progressive growth example

The optional GLMakie example in `examples/interactive_growth` advances the
protected Rauh and Merisier FPA profiles on a short developmental grid. It
provides Play/Pause, Step, Reset, profile selection, camera controls and a
bounded history of detached frames. Selecting history does not rewind the
live simulation.

Use that directory's project in a Kaimon session. On the main thread
(`mt=true`), load the viewer:

```julia
using AMAPSim
include(joinpath(pkgdir(AMAPSim), "examples", "interactive_growth", "viewer.jl"))
viewer = AMAPSimGrowthViewer.create_viewer()
```

The first call compiles simulation and geometry code. Warm timings are
recorded separately for growth, the detached scene copy, geometry, mesh
assembly, display buffers and publication. The graphics pilot additionally
measures synchronized OpenGL rendering with CPU framebuffer readback; this
is not a pure GPU or input-to-screen latency measurement.

Geometry reconstruction writes attributes, so the viewer rebuilds a copy of
the MTG with its own fixed geometry seed. The architecture RNG and live tree
remain owned by the simulation. The example README describes the controls,
validation script and bounded measurement driver. Its development coordinate
is virtual model time, not calendar time. This first prototype does not settle
the planned WGLMakie comparison or the editor's broader lifecycle requirements.
