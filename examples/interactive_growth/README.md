# Interactive Rauh and Merisier growth

Explore the two protected FPA profiles with a forward-growing simulation and
a small history of detached 3D captures. The development coordinate is AMAPsim's
virtual developmental horizon, not days or calibrated biological time. Spatial
coordinates retain the historical FPA length units (legacy centimetres); the
viewer does not rescale the plant.

Use the optional environment in this directory; GLMakie is not a core AMAPSim
dependency. Start Julia through Kaimon with this project active and instantiate
its dependencies. Run OpenGL calls on the main thread (`mt=true` in Kaimon):

```julia
using AMAPSim
include(joinpath(pkgdir(AMAPSim), "examples", "interactive_growth", "viewer.jl"))
using .AMAPSimGrowthViewer
viewer = create_viewer()
```

The controls select Rauh or Merisier, start/pause growth, advance one step,
restart from the same seed, and select one of the retained captures. A past
capture changes the display only: the live simulation never rewinds. Reset and
profile changes build a fresh simulation. Pause is cooperative between complete
steps; it cannot interrupt an architecture event or geometry reconstruction.

The default run uses seed 1, horizons `0:0.25:3`, eight internode sides, four
retained frames and at most 64 controller metric records. The first horizon can
be empty. The camera can rotate, pan and zoom; use Fit to frame a new plant.

## What is measured

Each complete capture records separate elapsed time, Julia compilation
counters and allocated bytes for:

- Simulation advancement.
- Copying the live scene for observation.
- Geometry reconstruction on that copy, with a fresh `Xoshiro(0)` per capture.
- Materializing and merging the PlantGeom mesh and face–organ map.
- Copying display buffers into a detached mesh.

The viewer updates one persistent mesh plot. Publication timing includes
synchronous host callbacks; it does not prove that a frame has reached the
screen. The benchmark also measures `GLMakie.colorbuffer(screen)`, which renders,
synchronizes and reads the framebuffer back to CPU memory. This is an explicit
render-plus-readback cost, not pure GPU time or interactive input-to-screen
latency. The readback includes another render and must not be added to a
separately measured render as if they were disjoint operations.

Reconstruction can write geometry attributes and draw records, so it runs on
a copy of the live MTG. Displaying a frame never gives Makie the simulation's
source tree or architecture RNG. Each frame's independent geometry seed makes
the final mesh independent of how many intermediate frames were displayed.

## Validation and measurements

The standalone controller checks run through Kaimon in this environment:

```julia
using AMAPSim
include(joinpath(pkgdir(AMAPSim), "examples", "interactive_growth", "test_controller.jl"))
```

For the bounded graphics measurement, include the measurement module on the
main thread and call its runner:

```julia
include(joinpath(pkgdir(AMAPSim), "examples", "interactive_growth", "measure.jl"))
AMAPSimGrowthMeasurements.run_measurements(; output="/absolute/path/measurements.toml")
```

Use a new
controlled process for process-first measurements. Imports, first calls and
warm trajectories are kept distinct; a single process does not characterize
cold-start variability.

The dated evidence report records the actual driver, backend, renderer,
screen size, per-horizon measurements, correctness checks and limits. This
example is an initial PERF-3 prototype, not a completed editor or a guaranteed
frame-rate budget. WGLMakie comparison and longer stress tests remain separate
roadmap work.

See the [measured PERF-3 pilot](../../dev/evidence/perf3-2026-10-22/README.md)
for the recorded environment, per-horizon timings, screenshots and limits.

The subsequent [geometry optimization](../../dev/evidence/perf3-geometry-2026-10-22/README.md)
compares exact reconstruction before and after avoiding identity-rotation
exceptions. Its geometry timings are separate from the earlier GL frame results.

## Experimental organ mesh reuse

The `codex/amapsim-incremental-geometry` PlantGeom branch provides an opt-in
per-organ mesh cache. With that checkout loaded in your Kaimon environment,
the headless controller can enable it explicitly:

```julia
using AMAPSim
include(joinpath(pkgdir(AMAPSim), "examples", "interactive_growth", "engine.jl"))
controller = AMAPSimInteractiveGrowth.GrowthSession(:rauh; reuse_meshes=true)
frame = AMAPSimInteractiveGrowth.step!(controller)
AMAPSimInteractiveGrowth.close!(controller)
```

The ordinary controller and viewer keep uncached materialization by default.
Every capture still reconstructs the complete detached geometry with its usual
random draws. Only meshes with exactly unchanged final tube inputs and affine
transformations are reused; final merging and display-buffer copies still run.
The controller clears its owned cache on reset, empty captures and close. An
installed PlantGeom without this experimental API rejects the opt-in before
initializing the simulation.

Focused lifecycle and exact mesh checks can run independently of OpenGL:

```julia
include(joinpath(pkgdir(AMAPSim), "examples", "interactive_growth", "test_mesh_reuse.jl"))
AMAPSimInteractiveMeshReuseTests.run_tests()
```

See the [bounded comparison](../../dev/evidence/perf3-incremental-2026-10-23/README.md)
for before/after measurements, complete geometry RNG checks and cache retention.
The prototype passes exact checks but increases geometry-plus-mesh time on these
small Rauh/Merisier tubes. It remains an experimental option. The following
prototype investigates reuse of frame arithmetic while preserving callbacks.

## Experimental partial frame reconstruction

The same PlantGeom prototype branch also provides `ReconstructionFrameCache`.
From a fresh Kaimon session with that checkout loaded:

```julia
using AMAPSim, PlantGeom, Random
include(joinpath(pkgdir(AMAPSim), "examples", "interactive_growth", "engine.jl"))
Growth = AMAPSimInteractiveGrowth
controller = Growth.GrowthSession(:rauh; max_horizon=1.0, step=1.0)
Growth.step!(controller)
cache = PlantGeom.ReconstructionFrameCache()

for observation in 1:2
    detached = deepcopy(controller.topology.scene)
    AMAPSim.build_geometry!(detached; parameters=controller.parameters,
        rng=Xoshiro(0), reconstruction_cache=cache)
end
PlantGeom.reconstruction_frame_cache_stats(cache)
empty!(cache)
Growth.close!(controller)
```

Keep this cache per plant and clear it when resetting or changing plant identity.
Stable source IDs connect organs across fresh disposable views. Exact local inputs
and incoming parent frames control reuse; a changed parent pose invalidates its
dependent descendants. After the hooks run, their actual results and the remaining
orientation inputs control reuse of the final frame.

All nodes are visited, hooks and prototype constructors retain their normal call
order, and geometry sampling is unchanged. This prototype reuses frame arithmetic;
it does not skip complete callback subtrees, view construction or mesh merging.
Unsupported reconstruction cases follow the complete path. `GrowthSession` keeps
the ordinary reconstruction path; the example above opts in through
`AMAPSim.build_geometry!` explicitly.

The [bounded partial reconstruction comparison](../../dev/evidence/perf3-partial-2026-10-23/README.md)
records exact results/RNG, per-stage performance, allocations and retained memory.
The 78 O2 pairs pass exact checks, but geometry-plus-mesh time increases by
63.42% on Rauh and 53.45% on Merisier (median paired changes). This option stays
experimental and disabled by default.

## Experimental complete-pipeline validator

`validate_pipeline.jl` prepares frozen-state/runtime/mesh/RNG checks, separated
frame timings and repeated-cycle memory/lifecycle observations. The complete
**78-frame O2 Rauh/Merisier protocol passes** in the
[dedicated 1200-second validation](../../dev/evidence/perf3-pipeline-2026-10-23-1200s/README.md):
84 live-state checks, exact architecture RNG and display buffers, six memory
cycles and all 74 real-control checks. Across the 52 warm frames, all 416
core/outer phase records have zero compile and recompile counters. The final
child terminates normally in 462.774 s; the first failed attempt, cache probe
and completed run total 911.224 s within the authorized 1200 s budget.

Memory checks distinguish the two-frame history from one active equal-coordinate
render-cache vector, qualified by identity with both plot and shader positions.
Every retired owner vector and every preceding-cycle buffer collects after
reset; all frame buffers and the owned Figure/Screen collect after close and
guarded Figure replacement. Per-stage timing, allocations, first-use compilation
and full-GC memory observations are in the linked report. Actual capture geometry
RNG remains internal; exact display buffers and reference RNG checks supplement
the preceding reconstruction qualification. Long-term RSS/VRAM stability and
scientific visual review remain separate work.

A subsequent [Rauh latency optimization](../../dev/evidence/perf3-rauh-latency-2026-10-23/README.md)
reduces median simulation allocations for the 2 → 2.25 transition by 19.0%
(306.362 → 248.165 MiB). Five warm fresh-state measurements have no compilation;
complete runtime/RNG states match before and after every measured transition,
and 857 focused assertions pass. The median time falls from 171.988 to 145.133 ms,
with the documented differences in untimed diagnostic history. This is a targeted
headless comparison; the complete GL protocol above was validated on the preceding
revision and has not been rerun for these scalar type assertions.

The earlier attempts below preserve the failure and correction history.

The [bounded retry](../../dev/evidence/perf3-pipeline-2026-10-23/README.md)
accepts 13 exact Rauh frames through horizon 3 in O2 before a buffer-collection
gate fails. Separate O0/noinline short trajectories accept 18 exact frames and
six strict memory observations across both profiles. After a worker correction
that releases frame locals before task suspension, all 74 real-control checks
pass. These O0 diagnostics do not provide new optimized performance estimates.
All validation children terminate within 571.378 cumulative seconds, below the
600-second child budget.

The [subsequent attempt](../../dev/evidence/perf3-pipeline-2026-10-23-final/README.md)
confirms that replacing the latest closed Figure releases its old Figure/Screen.
The validator now distinguishes immediate resource/controller cleanup from strict
Figure/Screen collection after guarded replacement of its owned Figure.

It also reproduces and fixes a separate bounded-history retention problem in
Julia 1.13.1 Vector backing storage. The final O2 attempt accepts 36 exact Rauh
frames and two complete memory cycles before its deadline. Across 23 warm
frames, all 184 phase records have zero compilation counters. Merisier and the
repeated controls are not reached in that attempt, so its qualification is
incomplete. All five children terminate within 595.266 cumulative seconds,
below its 600-second budget. The later dedicated run above completes the
two-profile measurements. The regular viewer/controller remain the example's
entry point.
