# Coupled FPA comparison visualizer

## Delivered interface

`AMAPSimGrowthViewer.create_coupled_viewer()` lazily opens the full FPA
light–energy–carbon–growth comparison in the existing optional GLMakie program.
`run.jl --coupled` selects the same entry point. The ordinary growth window
and FPA parameter editor keep their existing factories; no core GUI dependency
or second biology implementation is introduced.

Controls select Rauh/Merisier, seed, hourly intervals, virtual endpoint, two
initial carbon reserves, internode/leaf dry masses and a common gC/gDM cost.
Profile defaults reproduce the [qualified short FPA cases](../coup3-fpa-coupling-2026-10-25/README.md).
Two fresh independent simulations differ only in initial reserve. Changing
inputs preserves and identifies the last complete displayed pair; invalid,
failed, cancelled or stale work cannot replace it.

The panes share camera and spatial limits, with a common saved-endpoint slider.
Each capture has detached mesh buffers, scalar carbon ledger and counts; it
contains no live MTG/model. Selection performs no scientific run or RNG draw.
There are at most nine captures per case (initial seed plus 1–8 intervals),
with horizon <=2. Carbon and physical/developmental units are labelled explicitly.
FPA bytes/numerical coefficients remain unchanged; leaf roles are authored and
physiology/costs remain illustrative rather than species calibration.

## Kaimon validation

Julia 1.13.1 / GLMakie 0.13.16, real OpenGL work on thread 1. PlantSimEngine is
pinned to merged #225, `aa93452a1cbaac4a895ef2d08ab833492b0f4859`. The versioned
viewer Project/Manifest now resolves the same package revisions as the tested
environment, with only the normal relative AMAPSim source `../..`.

- **606 distinct assertions pass:** 438 controller and 168 graphical checks.
  Both preset pairs run through the real coupled application graph, preserve
  independent carbon balances, and match raw-FPA architecture RNG in abundance.
- Invalid settings, failed/cancelled/stale computations, atomic publication,
  detached-buffer isolation, same-endpoint history, actual widget callbacks,
  shared camera, preset/profile changes and latest-request behavior are checked.
- Owned screens leave GLMakie's registry and reuse pool; listeners disconnect,
  mesh observables clear and the real worker task terminates. This is resource
  lifecycle coverage, not a strict Figure-GC or long-term RSS/VRAM qualification.
- The first process finishes normally in **309.26 s**, loading/initial window
  creation included. Its timed test block is 100.19 s, including 64.77 s Julia
  compilation. Initial loading/setup is not separately attributed to compilation.
- Julia reported one world-age warning on first lazy module lookup. The factory
  now resolves the binding inside `invokelatest`. A fresh process treats warnings
  as errors and rechecks **all 168 graphical assertions**, rendering the already
  validated detached comparisons without repeating biological runs. It passes
  in **48.83 s** (28.70 s test block, 1.78 s compilation), with no warnings/errors.
- Functional/graphical processes total **358.09 s**, below the **600 s** ceiling.
  Environment preparation and final Manifest synchronization total 111.72 s,
  below their separate 180 s preparation budget. All owned children are closed.
- Sources and runtime environment stayed unchanged during each guarded run.
  The final versioned Manifest was then matched against every tested package
  UUID, version, tree and repository revision before commit.

Rendered captures were visually inspected for readable controls/ledgers and
non-overlapping layout:

- [Rauh](../../../examples/interactive_growth/coupled-preview.png)
- [Merisier](../../../examples/interactive_growth/coupled-merisier-preview.png)

This is functional graphical validation on the current host, not historical
C++ visual parity or a new frame-rate benchmark. A separate GitHub workflow
runs the headless comparison controller; graphics require a Kaimon/GL context.

## Interactive latency diagnosis

A subsequent user trial exposed the first-use compilation delay. In the live
Kaimon project, Merisier's first comparison took **190.87 s**, with **190.14 s**
reported by Julia's compilation counter. Its identical repeat took **0.61 s**
with no compilation. Rauh had already been compiled by the user trial; its
repeat took **0.60 s**. These are comparison computation times, including both
carbon cases and all detached captures, not click-to-screen measurements.

The final code keeps the existing simulation implementation. Repeat measurements
are **0.535 s / 204.47 MiB** for Rauh and **0.514 s / 123.59 MiB** for Merisier,
with zero compilation counters. Phase totals for both cases are:

| Profile | Scenario setup | Initialization | Simulation | Display capture |
|:--|--:|--:|--:|--:|
| Rauh | 0.0093 s | 0.0048 s | 0.3596 s | 0.2262 s |
| Merisier | 0.0106 s | 0.0045 s | 0.2913 s | 0.2211 s |

The window now reports comparison elapsed time and the included compilation
counter. This brackets `compare!`, including setup, biology, detached captures
and cooperative yields; it excludes parsing, publication, fitting and rendering.
Compilation accounting may overlap work, so subtracting this counter is not a
rigorous isolated simulation measurement. The interactive Rauh callback took
**0.697 s**, including **0.046 s** compilation, after the model was warmed.

**702 targeted assertions pass:** 211 controller fixtures, 323 exact-result and
real cancellation checks, and 168 graphical checks. Both carbon cases retain
exact mesh coordinates/faces/owner maps, node/leaf counts, ledgers, endpoints,
source digests and serialized architecture RNG against the saved original runs.
The graphics tool call timed out after 10 s while its code continued; its
completed 168 assertions were subsequently confirmed by querying the testset
and the live open screen. The window is open with its worker active.

First-use compilation remains a performance issue. An additional controller
boundary experiment did not justify retention; its code was removed. No cold
startup speedup or simulation algorithm optimization is claimed here. The
[latency measurements](latency.json) record the accepted observations; the
earlier 600-second functional-validation result above is a separate run.

## Reproduce

Activate `examples/interactive_growth` when starting Kaimon; instantiate/resolve
its optional environment and call the public factory on the main thread. The
[visualizer README](../../../examples/interactive_growth/README.md#compare-lightcarbongrowth-scenarios)
describes the controls and presets. Headless tests are in `test_coupled.jl`;
its graphical helper can reuse controller-validated detached comparisons.
