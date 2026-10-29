# Native coupled visualizer — 29 October 2026

The existing `create_coupled_viewer` / `run.jl --coupled` entry now runs the
native architecture–physiology boundary. Commit `2ec16dd` contains the
implementation, resolved optional environment and maintained checks. The
ordinary progressive viewer and parameter editor keep their existing engines.
No PlantSimEngine or MTG source package was modified for this milestone.

Use the [visualizer guide](../../../examples/interactive_growth/README.md#compare-lightcarbongrowth-scenarios).
Start a new Kaimon session with `examples/interactive_growth` active when moving
from an older already loaded viewer. The user's existing window/process was
preserved during this qualification and does not automatically acquire new code.

## Result and scope

Rauh and Merisier have four hourly exchanges to virtual stage 2. The initial
abundant reserve is 1 gC; limited presets use 0.08 gC and 0.01 gC respectively.
Density, construction cost and lamina width/diameter can be changed in the UI.
The native-to-metre conversion is explicit and displayed with accepted settings.
These parameters are demonstration hypotheses, not species calibration.

AMAPSim controls potential architectural initiation. PSE models determine demand,
allocation and realized dimensions. Both reserves preserve the same potential
architecture and native RNG at equal developmental controls. Realized geometry,
mass and photosynthesis legitimately differ. FvCB/Medlyn uses imposed leaf
temperature/surface conditions, not Monteith energy balance.

Light sees opening realized geometry. A separate pure `realized_scene` observer
builds closing geometry for display without changing native organs, growth state,
RNG or the light scene/cache. Native plant/organ identities own every face;
positive active surfaces have exact coverage. Only PSE-selected scales become
PSE Objects, while non-physiological stems still shade the scene.

The viewer retains at most nine detached endpoint captures per case, with no
live native arena, MTG, PSE model or light solver in `Comparison`. History,
camera and frame publication do not run growth. Invalid input, a failed pair,
cooperative cancellation and superseded drafts preserve the accepted comparison.

## Accepted Kaimon checks

**4,545 selected assertions pass**, with no remaining failures or errors.

| Accepted group | Assertions |
| --- | ---: |
| Complete canonical RNG/state encoding diagnostic | 15 |
| Public coupled-viewer entry | 6 |
| Native scientific/controller/capture checks | 4,170 |
| Actual default runner, positive then zero reserve | 19 |
| Existing progressive-viewer short smoke | 6 |
| Existing editor configuration/persistence | 105 |
| Actual positive preset controls and previews | 44 |
| Final three-tick UI controls and cleanup | 178 |
| All owned graphical resources closed | 2 |

The scientific gate compares all changing botanical fields, future event queue
and complete native RNG with direct reference advancement. It checks both banks,
zero reserve, signed carbon conservation, realized mesh ownership/areas, exact
positive-surface coverage and capture purity. Graphical checks cover real widgets,
linked cameras, history, invalid input, cancellation, stale requests, worker
shutdown and Screen/listener cleanup. Both positive presets also ran through the
actual widget-to-default-runner path; the final previews use those runs.

The count excludes exploratory failures, superseded repeats and benchmark
`@assert`s. In particular, the older 178 graphical checks in
`graphics-final-marker.toml` are replaced by the final 178 in
`performance-graphics-marker.toml`; the older 4,150 headless assertions are
replaced by the 4,170 scientific assertions. See
[accepted-validation-summary.json](accepted-validation-summary.json).
This is not a full package suite, hosted CI run, long-term RSS/VRAM test or
biological validation. The older 78-frame standalone protocol was not rerun.

## RNG comparison correction

The first gate found unstable binary fingerprints despite identical logical
RNG and botanical fields. Raw serialization included bytes that are not logical
state: packed-flag storage and alignment padding in isbits structural arrays.
The independent diagnostic observed a one-byte difference at offset 249,985 in
two 249,996-byte raw generator encodings after equivalent runs.

The observation now serializes dense primitive arrays and boxed structural
elements field by field. It retains all seven RNG fields, all 624 × 50 words,
50 saved counters and 50 logical flags. An independent explicit encoding agrees
exactly; repeated fingerprints are stable and changed meaningful fields are
detected. No generator, botanical mechanism or draw consumption was changed.
The binary schema is qualified within this Julia environment, not as a portable
cross-version checkpoint format.

## Timing: both carbon runs and all display captures

The maintained [benchmark](../../../benchmark/native_coupled_viewer_benchmark.jl)
measures one first observation and three fresh warm comparisons per profile.
Each comparison simulates both reserves and prepares ten detached closing
captures. This includes scenario setup, PSE preparation, stepping, observation
and display buffers. Source/package loading and OpenGL work are excluded.
No other task-owned Julia child ran during CPU measurement.

| Profile | CPU, both runs + captures | Wall, both runs + captures | Cumulative allocations | Publication, wall | Render + synchronized pixel readback, wall |
| --- | ---: | ---: | ---: | ---: | ---: |
| Merisier | 88.645 ms | 90.002 ms | 96.990 MB | 4.550 ms | 12.039 ms |
| Rauh | 151.473 ms | 151.717 ms | 143.418 MB | 4.657 ms | 13.553 ms |

All warm comparison, publication and readback samples have zero compilation and
recompilation. Allocations are cumulative, not peak/retained memory. Graphics
use a 2760 × 2080 pixel framebuffer. Publication and `colorbuffer` were measured
separately; the latter includes rendering, synchronization and CPU readback,
not pure GPU time or input-to-screen latency. Three repetitions support bounded
small-case measurements, not a guaranteed frame rate or large-tree claim.

The first Merisier comparison takes 64.168 s, with compiler counters of 64.433 s
and 0.449 s recompilation. The later first Rauh takes 1.831 s and shares its
compiler caches; these are not independent cold starts. Julia's compilation
counters can slightly exceed elapsed wall time and are not additive partitions.
Complete process/package-loading latency is outside these measurements.

The real UI previews introduce another module context after the CPU benchmark
and still compile on their first run. Their footer reports the actual inner
comparison timing. The `actual_ui_runs` rows in
[performance-summary.json](performance-summary.json) measure the broader
iteration, including publication; the two times need not agree. Initial JIT
remains a separate optimization target. No C++ ratio or speedup over the older
Monteith viewer is claimed: those paths perform different work.

## Environment, previews and cleanup

The actual versioned `examples/interactive_growth/Project.toml` and Manifest
were resolved and instantiated through Kaimon, then used by all accepted runs.
AMAPSim is the local checkout; PSE 0.15.1 is pinned by public URL to `592307c`
(tree `3056bde31f6f736700746ecd91764bce81411cc8`). PG 0.20.0, MTG 0.16.0,
ArchimedLight 0.2.0, PlantBiophysics 0.18.1, GeometryBasics 0.5.13 and GLMakie
0.13.16 load from the resolved package depot. No dependency paths point to sibling
checkouts. Julia 1.13.1 / O2 used one compute, one interactive and one GC thread;
all OpenGL calls ran on thread 1 through Kaimon.

[qualified-source-pins.json](qualified-source-pins.json) records verified loaded
paths, versions, registry/Git tree provenance and independent hashes.
[final-source-sha256.json](final-source-sha256.json) pins 43 executable/project/input
files. The final tick-density edit affects only the UI; the final graphical gate
qualifies that version. [source-verification.json](source-verification.json)
explains the phase boundaries and source changes.

The shipped [Rauh preview](../../../examples/interactive_growth/coupled-preview.png)
and [Merisier preview](../../../examples/interactive_growth/coupled-merisier-preview.png)
were rendered from real positive default-runner simulations, not injected UI
fixtures. Both were visually inspected; [preview-sha256.json](preview-sha256.json)
pins the exact PNGs. The initial crowded x/y ticks were reduced to three major
ticks while preserving physical aspect and linked cameras.

All nine task children are stopped, their timers/logs closed, and the existing
controller and user's viewer preserved. Each child had a 600 s guard; the
largest observed launch-to-confirmed-cleanup interval is about 222 s. The sum
over all attempts is 767.64 s, including rejected harness versions. It is not an
aggregate 600 s claim or CPU runtime. [cleanup.json](cleanup.json) contains the
individual stop proofs and final controller audit.
