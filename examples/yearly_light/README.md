# AMAPSim × ArchimedLight over one year

This example advances one deterministic AMAPSim architecture over the 365 days
of 2023 and evaluates its intercepted PAR once per day with ArchimedLight. It
generates the video, poster, daily summary, and run record embedded in the
AMAPSim manual.

The parameter file is a tutorial-owned derivative of an authored synthetic
regression fixture; its exact edits are recorded in `input/README.md`. The
mapping from calendar day to AMAPSim's virtual developmental coordinate is
deliberately pedagogical. Neither the architecture nor the weather forcing is
a calibrated species or site simulation.

The example uses the local AMAPSim checkout with ArchimedLight 0.5.x or
0.4.x starting at 0.4.1 on Julia 1.12 or later. The committed outputs
were generated with ArchimedLight 0.4.0 and PlantGeom 0.21.1. ArchimedLight
0.5 changes the rasterization and defaults to `area_ratio=false`, so new
PAR values may differ.
Start a Kaimon-controlled Julia session with this directory as its project.
Choose an output directory to keep the archived figures intact.

```julia
using Pkg
Pkg.instantiate()
include("run.jl")
main(output_dir=mktempdir())
```

For a quick API and geometry check without rendering a video:

```julia
include("run.jl")
main(smoke=true, render_video=false, output_dir=mktempdir())
```

The full run writes into `docs/src/assets` by default. Pass a different
`output_dir` when experimenting so the reviewed documentation artifacts are
not overwritten accidentally.
