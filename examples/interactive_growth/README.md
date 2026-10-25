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

## Small FPA parameter editor

The same optional GLMakie environment provides a separate comparison window.
Start it through Kaimon on the main thread (`mt=true`):

```julia
using AMAPSim
include(joinpath(pkgdir(AMAPSim), "examples", "interactive_growth", "viewer.jl"))
editor = AMAPSimGrowthViewer.create_editor_viewer()
```

Enter an FPA path and choose **Open FPA**, then set the initial-organ length and
diameter multipliers. Both multipliers are dimensionless, finite and strictly
positive. They scale every value of the two existing physiological-age curves;
positions, interpolation and original FPA records are retained. Lengths use
historical centimetres. This small editor does not edit individual curve points.

**Run baseline + draft** builds fresh independent simulations with the same seed
and developmental horizon (`0 < horizon <= 3`). The two 3D panes share spatial
limits and camera angles. Editing inputs leaves the last complete comparison
visible. A rejected value or failed simulation preserves the accepted result.

Choose **Accept candidate** after inspecting the result, then **Save accepted
patch** to write a versioned TOML patch. Saving records the accepted run, even
when the visible draft has since changed; the accepted multipliers, seed and
horizon remain displayed separately. The patch identifies the source FPA by
path and SHA256 and never rewrites it. **Load patch** checks the source bytes and
stages the saved edits, seed and horizon; choose **Run** to reproduce the result.
Changes to the base FPA require reopening it. Patch paths currently refer to the
original local FPA location.

One worker serializes editor actions. Close with `editor.close!()`; an executing
run finishes before its owned resources are released. The progressive-growth
window above remains available through `create_viewer`. This is a small UI-2/UI-3
slice; general parameter editing, undo/redo, calibration and full visual parity
with historical AMAPsim are separate work.

Headless workflow checks use the same optional environment without OpenGL:

```julia
include(joinpath(pkgdir(AMAPSim), "examples", "interactive_growth", "test_editor.jl"))
AMAPSimParameterEditorTests.run_tests()
```

![FPA baseline and edited candidate with shared camera](editor-preview.png)

The [editor milestone validation receipt](validation.toml) records the focused checks,
environment, source hashes and cumulative Kaimon child budget. The final checks
cover 149 controller, 137 editor, 23 graphical and 51 geometry-comparator
assertions. This is not a fresh full-package or performance qualification.
The subsequent [near-vertical geometry correction](../../dev/parity/README.md)
reruns the controller/editor and graphical checks with the corrected core.

## Compare light–carbon–growth scenarios

The same visualizer has an optional coupled comparison window. Use this directory's
project (Julia 1.12 or later) in Kaimon, and run the graphics on thread 1 (`mt=true`):

```julia
using AMAPSim
include(joinpath(pkgdir(AMAPSim), "examples", "interactive_growth", "viewer.jl"))
carbon_viewer = AMAPSimGrowthViewer.create_coupled_viewer(profile=:rauh)
```

`run.jl` also selects this window when its arguments include `--coupled`. The
ordinary progressive viewer and FPA parameter editor remain available. Coupled
models load only when this entry point is first called; no GUI or physiology
dependency is added to the core package.

Choose **Rauh** or **Merisier**, then **Run abundant + limited**. The profile
selector and **Restore profile defaults** provide the short cases validated in
[the FPA coupling example](../ecophysiology/fpa_growth.jl). Both runs start from
fresh, independent native seeds and use the same FPA, architecture seed, weather,
virtual horizon and organ costs. Only their initial carbon reserves differ.
The named foliar production is explicitly annotated as Leaf; FPA bytes and
numeric coefficients remain unchanged.

The first simulation includes Julia compilation; repeating a comparison in the
same session is faster. The completion status reports the comparison's elapsed
seconds and the compilation portion included in that total. The history slider
only selects saved endpoints and does not rerun either model.

The editable controls have explicit meanings:

- Initial reserves are **gC**, with `0 <= limited <= abundant`.
- Internode and leaf masses are **g dry matter**; the common construction
  coefficient is **gC/g dry matter**. Positive masses and costs are required.
- The integer seed selects architecture randomness. The run has **1–8 hourly
  intervals** and a final **virtual stage in (0, 2]**. Stage is not calendar age.

The two panes share their spatial limits and camera angles, in historical
centimetres. Each has its own cumulative positive/negative net exchange,
construction payments, remaining reserve and carbon-balance residual. The
labels also show funded organs, deferred attempts and current live leaves.
If the configured reference budget also causes deferrals, a message identifies
it as a limited reference instead of claiming fully abundant growth.

After a run, the **Shared interval** slider selects both saved endpoints at
once, including the initial seed. It never advances or rewinds a simulation,
reconstructs geometry or consumes RNG. Merisier's final shapes can converge
despite early resource limitation; inspect the first interval to see that delay.
Rauh's limited preset pays negative net leaf exchange from reserve and its leaf
is pruned at the end of the short run. The displayed carbon ledger is cumulative
paid construction, not a tissue-carbon stock or a litter-remobilization model.

Changing inputs leaves the last complete comparison visible and marks it as
older than the current draft. Every **Run** creates a fresh pair. Invalid input,
an unsuccessful run or **Cancel after interval** preserves the last complete
pair; cancellation is cooperative at complete-step boundaries. The latest
request supersedes an earlier pending request. The two models are not sharing
carbon or a mutable architecture RNG.

Close with `carbon_viewer.close!()`; when a worker exists, wait for its task to
finish. The controller retains at most nine detached meshes and scalar ledgers
per case, releases them on close, and never stores live MTG/model objects in the
comparison result. Settings are local to this window; this slice does not yet
serialize carbon scenarios or provide physiological calibration.

Headless checks use the ecophysiology or this optional project:

```julia
include(joinpath(pkgdir(AMAPSim), "examples", "interactive_growth", "test_coupled.jl"))
AMAPSimCoupledGrowthTests.run_tests()
```

![Rauh abundant and limited carbon comparison](coupled-preview.png)

[Merisier comparison](coupled-merisier-preview.png) and
[bounded Kaimon validation](../../dev/evidence/ui-coupled-growth-2026-10-25/README.md).

These presets and controls illustrate coupling mechanics, with uncalibrated
physiology and construction costs. They are not species-specific carbon forecasts.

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
