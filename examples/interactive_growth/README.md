# Interactive Rauh and Merisier growth

Explore the two protected FPA profiles with a forward-growing simulation and
a small history of detached 3D captures. The development coordinate is AMAPsim's
virtual developmental horizon, not days or calibrated biological time. Spatial
coordinates retain the historical FPA length units (legacy centimetres); the
viewer does not rescale the plant.

Start Julia 1.12 or later through Kaimon with this directory as the active
project. The viewer uses this checkout of AMAPSim. Julia installs GLMakie
and the coupled models from the General registry.
Run OpenGL calls on the main thread (`mt=true` in Kaimon).

```julia
import Pkg
Pkg.instantiate()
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

The editor looks up each organ's drawing symbol at the physiological age of
its growth unit. By default, the bundled Rauh and Merisier examples use the
original leaf, flower, fruit and bud drawings available in PlantGeom.
Stems use procedural tubes. When a matching `.headeropf` sits beside the FPA,
both panes use that library at **Open FPA**. The result label identifies
the drawing source.

![Rauh baseline and edited draft rendered with the historical symbol library](editor-symbols-preview.png)

The historical Rauh model at horizon 1 and seed 7 has 17 woody organs and 12
`feulit2` leaf symbols. A leaf with length and diameter parameters both equal
to 30 has a maximum transverse span of 9 in source length units. The earlier
[geometry-only comparison](editor-preview.png) drew that leaf as a tube.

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

Choose **Rauh** or **Merisier**, then **Run abundant + limited**. This comparison
uses the [native structure–function engine](../../dev/native/PHYSIOLOGY.md):
ArchimedLight on the opening realized geometry, ordinary Leaf FvCB/Medlyn models,
signed plant carbon supply, native architectural development, demand, allocation
and realized expansion. Leaf temperature, surface CO₂ and VPD are imposed from
the atmosphere; this example does not solve Monteith energy balance.

Both runs start from fresh, independent native seeds and use the same FPA,
architecture seed, weather, virtual horizon and construction law. Only their
initial carbon reserves differ. The named foliar production is explicitly
mapped to Leaf; FPA bytes and numeric coefficients remain unchanged.

The first simulation includes Julia compilation; repeating a comparison in the
same session is faster. The completion status reports elapsed time and Julia's
compilation counter. That counter is not a strict partition of elapsed wall time
and can slightly exceed it. The history slider selects saved endpoints without running
models. No models or graphics are run merely by editing a control.

The editable controls have explicit meanings:

- Initial reserves are **gC**, with `0 <= limited <= abundant`.
- Structural density is **g dry matter/cm³** and construction cost is
  **gC/g dry matter**. Demand is based on native solid-frustum dimensions.
- **Lamina width / diameter** is a **dimensionless** ratio. Changing it
  alters the width of the PlantGeom blade for both display and light
  interception. The model sums the areas of the blade's triangles for
  carbon exchange. Construction costs still use the native frustum.
- The integer seed selects architectural randomness. Runs have **1–8 hourly
  intervals** and a final **virtual stage in (0, 2]**. Stage is not calendar age.

The two panes show **closing realized geometry in metres**, with shared spatial
limits and camera angles. Light and assimilation for an interval use its opening
geometry; new organs first contribute in the following interval. Both panes show
potential organs, constructed/underfunded organs, visible leaves, living/removed
dry mass and separate cumulative carbon ledgers.

Resource limitation reduces realized dimensions and mass. Potential botanical
initiation remains controlled by AMAPSim, so matching developmental controls
preserve architecture and RNG in the two cases. A potential organ can exist with
zero realized size. Displaying a saved frame or fitting the camera does not
change the native state or RNG. If the reference itself has underfunded organs,
the viewer identifies it rather than claiming abundant construction.

Positive and negative **net** leaf exchanges are accounted for separately:
initial reserve + positive exchange = reserve + construction + paid negative
exchange. The example has no implicit carbon debt or tissue remobilization. An
unpayable net loss fails the requested pair and keeps the last complete display;
zero reserve can yield potential organs with no constructed leaf to assimilate.
These physiological and construction settings are illustrative, not calibrated
species forecasts.

Changing inputs marks the displayed comparison as older than the current draft.
Every **Run** creates a fresh pair. Invalid input, unsuccessful simulations and
**Cancel after interval** preserve the last complete pair; cancellation is
cooperative at complete-step boundaries. The latest request supersedes an older
pending request. The two plants share neither carbon nor a mutable native RNG.

Close with `carbon_viewer.close!()`; when a worker exists, wait for its task to
finish. The controller retains at most nine detached meshes and scalar ledgers
per case, releases them on close, and stores no live MTG/model objects in the
comparison result. Settings are local to this window and are not serialized.

The comparison presets use 0.0001 m per FPA length unit. A centimetre in
the historical plant is displayed as 0.1 mm, giving a 1:100 scale model.
The reserves and density belong to that illustrative carbon scenario.
Comparison with C++ therefore concerns counts and relative shape. The
[XPalm coupling example](../growth_demand/xpalm/) uses the FPA dimensions
in their original centimetres.

Both presets use four intervals to stage 2 and an abundant reserve of 1 gC;
the limited reserves are 0.08 gC for Rauh and 0.01 gC for Merisier. Constructed
organs have positive structural mass; partially constructed organs can also
count as underfunded. These counts are not disjoint categories.

The optional project uses PlantSimEngine 0.16. After updating this checkout, resolve
and instantiate that project in a fresh Kaimon-controlled process before loading
the viewer. A previously running viewer keeps its loaded code and dependencies.

Headless checks run in the same optional project:

```julia
include(joinpath(pkgdir(AMAPSim), "examples", "interactive_growth", "test_coupled.jl"))
AMAPSimCoupledGrowthTests.run_tests()
```

### Earlier measurements with diamond blades

These screenshots and pixel-size measurements document the earlier flat
diamond approximation. Rerun the comparison with the current PlantGeom
drawings before using the interception or carbon values.

![Merisier at virtual stage 2 with abundant and limited carbon](coupled-merisier-symbol-width-preview.png)

The abundant Merisier run at seed 1 had 25 visible leaves among 71 potential
organs, consistent with the C++ reference at stage 2. The former width setting
of 2.0 made the illustrative blades about 5.3 times as wide as the `feumeri`
symbol. The leaf count follows the architecture. The changing realized area
also affects the following light and gas-exchange calculation. At the final
interval the limited plant exposed one leaf of about 0.013 mm². The original
2 mm radiation pixels missed it entirely. At 0.0625 and 0.03125 mm per pixel
its absorbed PPFD was 1353 and 1356 µmol m⁻² s⁻¹, respectively. The viewer
uses the former resolution at its default spatial scale.

[Rauh with the source-based blade width](coupled-rauh-symbol-width-preview.png).
The previous
[MTG-based comparison qualification](../../dev/evidence/ui-coupled-growth-2026-10-25/README.md)
is historical. The current native viewer's
[validation and separated measurements](../../dev/evidence/native-coupled-viewer-2026-10-29/README.md)
cover the versioned optional environment and the real graphical controls.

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

See the [measured PERF-3 pilot](https://github.com/VEZY/AMAPSim.jl/blob/2e78149f6cd22788abcca06362828d3e2e8b4b37/dev/evidence/perf3-2026-10-22/README.md)
for the recorded environment, per-horizon timings, screenshots and limits.

The subsequent [geometry optimization](https://github.com/VEZY/AMAPSim.jl/blob/2e78149f6cd22788abcca06362828d3e2e8b4b37/dev/evidence/perf3-geometry-2026-10-22/README.md)
compares exact reconstruction before and after avoiding identity-rotation
exceptions. Its geometry timings are separate from the earlier GL frame results.

## Experimental complete-pipeline validator

`validate_pipeline.jl` prepares frozen-state/runtime/mesh/RNG checks, separated
frame timings and repeated-cycle memory/lifecycle observations. The complete
**78-frame O2 Rauh/Merisier protocol passes** in the
[dedicated 1200-second validation](https://github.com/VEZY/AMAPSim.jl/blob/2e78149f6cd22788abcca06362828d3e2e8b4b37/dev/evidence/perf3-pipeline-2026-10-23-1200s/README.md):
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

A subsequent [Rauh latency optimization](https://github.com/VEZY/AMAPSim.jl/blob/2e78149f6cd22788abcca06362828d3e2e8b4b37/dev/evidence/perf3-rauh-latency-2026-10-23/README.md)
reduces median simulation allocations for the 2 → 2.25 transition by 19.0%
(306.362 → 248.165 MiB). Five warm fresh-state measurements have no compilation;
complete runtime/RNG states match before and after every measured transition,
and 857 focused assertions pass. The median time falls from 171.988 to 145.133 ms,
with the documented differences in untimed diagnostic history. This is a targeted
headless comparison; the complete GL protocol above was validated on the preceding
revision and has not been rerun for these scalar type assertions.

The earlier attempts below preserve the failure and correction history.

The [bounded retry](https://github.com/VEZY/AMAPSim.jl/blob/2e78149f6cd22788abcca06362828d3e2e8b4b37/dev/evidence/perf3-pipeline-2026-10-23/README.md)
accepts 13 exact Rauh frames through horizon 3 in O2 before a buffer-collection
gate fails. Separate O0/noinline short trajectories accept 18 exact frames and
six strict memory observations across both profiles. After a worker correction
that releases frame locals before task suspension, all 74 real-control checks
pass. These O0 diagnostics do not provide new optimized performance estimates.
All validation children terminate within 571.378 cumulative seconds, below the
600-second child budget.

The [subsequent attempt](https://github.com/VEZY/AMAPSim.jl/blob/2e78149f6cd22788abcca06362828d3e2e8b4b37/dev/evidence/perf3-pipeline-2026-10-23-final/README.md)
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
