# PERF-3: interactive Rauh/Merisier growth pilot

The optional [growth example](../../../examples/interactive_growth/README.md)
now provides profile selection, Play/Pause, Step, Reset and recent-frame
selection over one persistent GLMakie mesh plot. Geometry reconstruction is
the main measured warm update cost in this pilot. The complete final driver
and UI checks closed cleanly in **320.119 s**, under a **600 s** hard cap.
This advances PERF-3/UI-1; their broader acceptance criteria remain open.

## Protocol and timing boundaries

One Kaimon-controlled process used Julia 1.13.1, ordinary `--compile=yes -O2`
with inlining, one thread and GL calls on thread 1. Backend: GLMakie 0.13.16,
Makie 0.24.16, PlantGeom 0.20.0, PlantSimEngine 0.15.1; Apple M3 Max,
OpenGL 4.1 Metal 91.7. The actual framebuffer was **1100 × 820 pixels**.
The optional example environment adds graphics dependencies without changing
AMAPSim's production source or core dependencies.

The [driver](../../../examples/interactive_growth/measure.jl) runs Rauh then
Merisier at seed 1, with targets `0:0.25:3`, one first trajectory and three
warm fresh trajectories per profile: **104 recorded frames, 78 warm**.
Each warm horizon has three observations. Initial zero frames are excluded
from the update summaries below. Merisier follows Rauh in the same process;
these are descriptive serial measurements, not independent cold starts or
replicated confidence intervals. All **702 retained warm timing records**
have zero Julia compilation/recompilation counters.

The live MTG is copied before geometry reconstruction. A fresh `Xoshiro(0)`
on each copy makes observation independent of the architecture RNG and prior
display history. Timers separate simulation, MTG copy, reconstruction,
PlantGeom mesh/ownership assembly and detached CPU buffers. Publication includes
history/label callbacks and automatic camera fitting. The benchmark disables
the background worker and renderloop; it introduces no playback pacing.

`GLMakie.colorbuffer(screen)` then polls updates, renders, synchronizes and
reads pixels back to CPU. Its timing is **render plus readback**, not pure GPU
time, readback-only or operating-system input-to-screen latency. Engine-call
timers contain their nested phase timers; they must not be added again.
Frame-pipeline elapsed time is retained directly. PNG exports, checkpoints
and retained-size traversals are outside the individual frame timers.

## Warm results

Median [minimum, maximum] in **milliseconds**, over the 36 nonzero warm
updates per profile. These distributions mix horizons and plant sizes;
they describe this playback workload rather than repetitions of one fixed plant.

| Phase | Rauh | Merisier |
| --- | --- | --- |
| Simulation increment | 11.244 [0.075, 197.185] | 0.127 [0.067, 46.165] |
| Observation MTG copy | 5.099 [1.736, 16.091] | 2.224 [2.014, 4.409] |
| Geometry reconstruction | 132.301 [5.737, 565.044] | 27.398 [16.102, 139.590] |
| Mesh assembly | 0.462 [0.060, 30.619] | 0.120 [0.082, 1.325] |
| Detached CPU buffers | 0.017 [0.002, 0.174] | 0.008 [0.004, 0.062] |
| Display publication | 3.870 [2.134, 5.971] | 2.279 [1.886, 35.419] |
| Synchronized render + readback | 9.277 [6.782, 20.090] | 7.541 [5.988, 31.724] |
| Complete frame pipeline | 164.141 [25.384, 683.118] | 40.445 [27.013, 216.581] |

For a complete **0 → 3 trajectory**, the following are medians [minimum,
maximum] in **seconds** across three fresh warm trajectories. Each sums its
12 nonzero steps, excluding initial capture, reset, checkpoints, PNG export
and intentional pacing. Columns overlap and must not be summed together.

| Warm trajectory | Simulation | Geometry | Complete frame pipelines |
| --- | --- | --- | --- |
| Rauh | 0.405806 [0.396301, 0.406791] | 2.587678 [2.573214, 2.637776] | 3.237202 [3.237182, 3.328485] |
| Merisier | 0.061510 [0.060404, 0.066626] | 0.632205 [0.627557, 0.692221] | 0.857717 [0.852328, 0.997529] |

The horizon-3 simulation sample advances **2.75 → 3**, rather than rerunning
0 → 3. At that final horizon, median geometry/frame-pipeline costs are
**532.979/567.421 ms for Rauh** and **114.867/129.334 ms for Merisier**.
Raw [per-horizon results](runs/measurements-final/measurements.toml) retain all
samples, allocation/GC counters and first-call compiler costs.

Package loading took 4.284 s and viewer inclusion 2.007 s in this process with
installed caches. First viewer creation took 50.580 s for Rauh and 22.037 s
for already-primed Merisier, with 50.013/21.818 s reported compilation.
These overlap internal work and are separate from warm timings. An earlier
`-O0` functional graphics smoke took about 216 s including imports, setup and rendering; it is
retained as a functional smoke, not an optimized startup benchmark.

## Correctness, lifecycle and observed memory

- **149 controller assertions passed** through Kaimon: direct/incremental
  botanical and complete RNG equality, observation/source nonmutation,
  detached history, direct final geometry and the inexact endpoint case
  `max_horizon=0.9, step=0.3`.
- **27 UI checks passed**, exercising registered button/menu callbacks,
  unchanged live horizon/RNG during history selection, one persistent plot,
  latest queued reset, stale-generation rejection, cooperative pause, and
  clean worker/listener/screen shutdown. This is a short automated lifecycle
  check, not a manual usability study.
- Cache maxima were **four frames and 13 metric records**, under configured
  limits of 4/64. Horizon-3 controller `summarysize`, including its owned
  runtime, was 14,571,920 bytes for Rauh and 3,386,142 for Merisier.
  Five alternating-profile resets retained 591,660 / 392,276 / 591,652 /
  392,276 / 591,652 bytes. Cumulative process peak RSS rose from approximately
  1.08 to 1.97 GB, including JIT/runtime/graphics work; this is not live memory,
  GPU memory or evidence of long-term leak freedom.
- The [independent audit](audits/perf3-independent.json) passes **3,711 checks**
  over retained measurements, receipts, source guards and baseline files.
  All pinned measured sources remained unchanged. A new full package-suite
  run was not performed for this optional example.

Earlier attempts remain visible: a controller run had 140 passing assertions
and two test errors from `missing`-valued equality checks, corrected using
`isequal`; a later 146-pass run preceded the final endpoint regression checks.
The earlier 338.45 s pre-endpoint-fix pilot is retained separately and excluded
from all statistics above. Final assertions and measurements use the corrected
endpoint grid.

## Visual observations and remaining scope

The exported [Rauh3](runs/measurements-final/rauh-stage3.png) and
[Merisier3](runs/measurements-final/merisier-stage3.png) figures were inspected
after all timed warm frames. They show the current coarse FPA-derived geometry
and correctly labeled final horizon; parameters were preserved. This does not
establish C++ visual parity; that belongs to later PAR-4 work.

Reconstructing only changed geometry is the next measured performance target.
Sustained RAM/VRAM stability, interaction latency budgets, larger plants and
WGLMakie comparison remain open. No portable frame-rate or complete-editor
claim follows from this pilot. Playback cancellation is cooperative between
complete operations and cannot preempt an architecture event or reconstruction.

The bundle retains [controller logs](runs/controller-tests-final/process.log),
[UI checks](runs/measurements-final/ui-validation.toml), final and earlier runs
under `runs/`, orchestration under `drivers/`, and the audit above. Copied
artifact provenance is in [selected-artifacts.json](selected-artifacts.json);
[artifact-inventory.json](artifact-inventory.json) pins delivered files. The
[final preservation check](audits/final-preservation.json) verifies the bundle,
measured sources and preservation of existing files after documentation updates.
