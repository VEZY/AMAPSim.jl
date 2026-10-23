# PERF-3: corrected 78-frame O2 pipeline, dedicated 1200-second budget

**The complete 78-frame O2 qualification passes for Rauh and Merisier.** The final report records status
`passed_complete_pipeline`, with **78 / 78**
frames accepted, **52 / 52** warm frames including
horizon zero, and **48 / 48** warm
positive-horizon frames. **The final child terminates successfully, with no signal or timeout; the independent artifact audit passes.**

This run follows the [previous incomplete 600-second attempt](../perf3-pipeline-2026-10-23-final/README.md).
It starts directly from the corrected history and structural observer and uses
a fresh cumulative **1200 s child-process budget**. Historical incomplete
reports remain unchanged.

## Scope and deterministic guards

The requested grid is Rauh then Merisier, horizons **0:0.25:3**, one initial
trajectory and two warm reset trajectories per profile: **2 × 13 × 3 = 78**
frames. Architecture seed is 1; reconstruction seed is 0. The child runs Julia
1.13.1 at **O2**, ordinary inlining, one Julia thread, one GC thread and one
BLAS thread. A Kaimon parent in session **`35d42da5`** controls the child and its
hard watchdog; the child explicitly uses the optional graphics environment.
The relevant corrected validator sources are committed at **`710762a`**.

Each accepted frame requires all of the following comparisons:

- Exact topology and every source attribute against the hash-pinned frozen
  checkpoint; unchanged parameter representation.
- Every runtime status property, complete serialized architecture RNG and
  PlantSimEngine step against an independent unobserved incremental controller.
  Canonical structural encoding preserves concrete field types and ordering
  policies, sorts unordered dictionary entries and represents Node references
  by ID. Historical raw runtime printing is not a portable equality gate.
- Exact ordered mesh vertices, triangle faces and face-to-node ownership
  against independent reconstruction of the frozen scene.
- Complete serialized reference-reconstruction RNG bytes/digests against the
  preceding successful reconstruction evidence.

The frozen input SHA256 is
`37a99ca55f44ce4f0918fa89785d81a6de4922ad8eeee7b05a8536d8f6db4667`,
its metadata SHA256 is
`b2b8ef941cf84ebd65d1be4aaf809ea8169867a7e490fe061cf52c121f7acfca`,
and the preceding 104-pair reconstruction receipt SHA256 is
`cfd54a2177ca1b65e2662f56e9f3ad40d3c3181e3e172515d3162f6983ab7fd7`.
These remain independent fixed inputs. The oracle caches 26 numeric mesh
records and 26 canonical runtime checkpoints, without retaining reconstructed
scenes as reference results. Frozen source scenes remain explicit fixtures.

**Geometry RNG limit:** the RNG used internally by actual display capture is
not exposed to the validator. The new run directly checks full architecture
RNG and exact display buffers; geometry RNG evidence consists of the new
independent reference RNG checks and the preceding 104 exact pairs for the
unchanged reconstruction source. No new direct capture-RNG observation is
claimed. Exact deterministic agreement also does not establish visual or
biological realism; the later visual review remains separate.

The initial comparison covers **287 protected files** across AMAPSim and the
local PlantGeom checkout against the preceding corrected snapshot. Before the
first run, only the validation budget ceiling differs. The later cache change
is confined to `pipeline-controls.jl` and `validate_pipeline.jl`; scientific
package source, parameters, FPA fixtures, dependency snapshots, geometry and
RNG implementation are unchanged. All **11 in-process source/input hashes**
are identical before/after, and the live audit verifies all **287 external
source guards** against the final launch snapshot.
[Source comparison](source-comparison.json) and each child's source-before
receipt preserve the chronology; [environment reuse](environment-reuse.json)
identifies byte-identical previous Project/Manifest snapshots.

## Figure ownership and bounded coordinate-cache qualification

The previous correction remains in place: native screen resources, callbacks,
controller histories and exact GL registry sets release on close; the closed
controller and scientific scene must collect. Makie's latest current Figure
may retain its destroyed Screen through backend callbacks. The validator
replaces only its own current Figure, under Makie's lock, with an unshown
Figure that creates no GL Screen. Unrelated current Figures are preserved.
The old Figure scene and Screen must collect after that replacement.
Final integrated Figure/Screen gates: **both profiles release their old Figure scene and Screen after owned-Figure replacement; native cleanup, controller and scientific-scene gates pass**.

The first run in the new budget accepts **52 frames**: all 39 Rauh frames and
the first 13 Merisier frames, with every observed scientific/RNG/geometry gate
passing. It then fails the original zero-survivor buffer assumption: one
Merisier coordinate vector at horizon 2.25 survives while its owner vector
collects. Horizons 2.25 through 3 have identical mesh coordinates. This failed
attempt is preserved with exit code 1, no signal and no timeout.

A separate synthetic probe exercises the real publisher and synchronized
readback with 13 triangle frames in three groups of equal coordinates. With
history capacity two, coordinate vector 9 remains identical to both current
plot positions and shader input positions and exactly equals the latest
published coordinates. Its owner vector collects; only history frames 11 and
12 retain owners. Resetting to different coordinates releases **all 26 vertex
and owner vectors** from the 13 synthetic frames. The probe passes with exit
code zero. [Pinned-source provenance](render-cache-source-provenance.md)
connects this observation to ComputePipeline 0.1.8 equality suppression,
Makie 0.24.16 mesh decomposition/identity transforms and GLMakie 0.13.16 vertex
inputs.

Commit `710762a` therefore permits **at most one retired coordinate vector**
only when it is identical to both active plot and shader positions and its
coordinates equal the currently published frame. Every retired owner vector
must still collect. Every buffer from preceding cycles, including their final
history frames, must collect after reset; every frame buffer and the last
plot/shader buffers must collect after Figure replacement. Final six-cycle
results: **Rauh active coordinate-cache counts 0, 0, 0; no retired owners; every preceding-cycle buffer collects; Merisier active coordinate-cache counts 1, 1, 1; no retired owners; every preceding-cycle buffer collects; every frame and plot/shader buffer collects after close/Figure replacement**.

This qualified coordinate cache is distinct from the previously corrected
history bug. That bug retained entire evicted frames, including owner vectors,
through vacated backing-memory slots after `push!`/`popfirst!`. The stable
history-window correction remains active. Retaining any evicted whole frame
still fails the zero-retired-owner gate; the scientific comparisons are
unchanged. The [independent review](render-cache-review.md) records the
non-inlined WeakRef observation boundaries and final release requirements.

## Compilation, per-stage measurements and memory

[Measurement tables](summary.md) record startup scopes,
per-stage wall time, allocations/counts, GC and compile/recompile counters,
complete frame times, and memory after full GC. Package loading, oracle
preparation, viewer creation and first trajectories are separate from warm
frames. Warm compilation outcome: **all 416 core/outer phase records across the 52 warm frames have zero compile and recompile counters**.

| Warm positive-horizon scope | Rauh, 24 samples | Merisier, 24 samples |
| --- | ---: | ---: |
| Complete frame median / descriptive p95, ms | 52.784 / 222.468 | 27.475 / 99.700 |
| Simulation median, ms | 9.796 | 0.125 |
| Geometry median, ms | 10.806 | 2.953 |
| Mesh median, ms | 0.359 | 0.103 |
| Publication median, ms | 3.288 | 2.108 |
| Synchronized render/readback median, ms | 13.176 | 19.485 |

Core phases are nested in the engine call; compilation counters can overlap
wall time and each other. They must not be added, nor subtracted from wall
time to manufacture a warm estimate. Oracles, full-GC diagnostics, report I/O
and screenshots are outside individual frame timers and inside the child
budget. Render timing includes synchronization and CPU framebuffer readback;
it is not pure GPU time, input-to-screen latency or a frame-rate guarantee.
Two warm repetitions per horizon give descriptive statistics only.

| Full-GC memory observation | Rauh, three cycles | Merisier, three cycles |
| --- | --- | --- |
| Current RSS, MiB | 2378.688 → 2168.812 → 2241.016 | 1922.438 → 1911.500 → 1983.422 |
| Julia live heap, MiB | 284.046 → 285.315 → 285.452 | 289.481 → 289.642 → 289.778 |
| Controller size, bytes | 13675232 → 13675232 → 13675232 | 3158126 → 3158126 → 3158126 |
| Retained frames / metric records | 2 / 13, 2 / 13, 2 / 13 | 2 / 13, 2 / 13, 2 / 13 |
| Previous-cycle and closed-buffer release | passes all three reset-cycle gates and final frame/plot-buffer release | passes all three reset-cycle gates and final frame/plot-buffer release |

Current macOS RSS, cumulative peak RSS and Julia GC live bytes are recorded
separately. Compiler state, backend caches, frozen fixtures and reference
records are included. Three trajectories do not establish long-duration
RAM stability; VRAM is not measured. Real Step/history/Play/Pause/Reset/profile
menu and coalesced request callbacks run separately from serial manual frame
measurements: **all 74 callback/lifecycle checks pass across both profiles**.

## Budget, process receipts and audit

| Child | Actual seconds | Result |
| --- | ---: | --- |
| First O2 attempt | 418.683894125 | 52 exact frames; strict old buffer assumption fails; exit 1 |
| Synthetic render-cache probe | 29.765727209 | Qualified active coordinate cache and reset release; exit 0 |
| Final O2 attempt (`full2`) | 462.774091083 | 78 exact frames, six cycle-memory gates and 74 control checks; exit 0, signal 0, no timeout |
| **Cumulative child time** | **911.223712417 / 1200** | **all three children terminated within the authorized cumulative budget** |

The first two children consume **448.449621334 s**. The final child has a
747-second cap, leaving cumulative deadline margin within the 1200-second
budget. External elapsed clocks include imports, scientific diagnostics,
rendering, screenshots/report I/O and observed termination. Kaimon controller
startup, human/tool orchestration idle time and offline artifact analysis are
outside those child timers. The watchdog uses SIGKILL at least two seconds
before each cap. A zero Process exit-code field alone never establishes
success: running state, termination signal, timeout state, completed grid and
report status must agree.

The [independent artifact audit](independent-audit.json) reports
**10,787 checks**, status **`passed_independent_audit`**, and
**0 failures**. It verifies the final grid and all RNG
bytes/digests, exact checkpoint/mesh consistency, warm compile counters,
qualified coordinate-cache rows, reset/close lifetimes, callback checks,
source guards, prior accepted checkpoint equivalence, process termination
receipts and cumulative budget. Artifact integrity checks are separate from
scientific visual interpretation. **The complete deterministic pipeline qualification passes within the documented timing, memory and RNG scope.**

The saved live audit additionally checked the then-current guarded source files. The retrospective command below omits `--verify-current`, so later checkout changes do not invalidate historical evidence; its check count may be lower. It writes a separate recheck receipt and preserves the original audit.

Raw run directories contain pipeline TOML, logs, launch/termination receipts,
source guards and diagnostic PNGs. Drivers are under `drivers`.
To repeat the offline audit from this evidence directory:

The original frozen inputs and metadata must remain available at their recorded
hash-pinned archive paths. The committed code and environment receipts describe
this local run; these artifacts do not bundle those binary fixtures.

```sh
python3 audit-pipeline.py \
  --pipeline full2/pipeline.toml \
  --baseline-pipeline ../perf3-pipeline-2026-10-23-final/full/pipeline.toml \
  --earlier-attempt full/pipeline.toml \
  --render-cache-probe render-cache-probe/render-cache-probe.toml \
  --budget-receipt full/close-result.json \
  --budget-receipt render-cache-probe/close-result.json \
  --budget-receipt full2/close-result.json \
  --budget-seconds 1200 --output independent-audit-recheck.json
```

To repeat the measurement, start/connect the same project through Kaimon,
inspect its active environment, then launch the isolated graphics child
through that controlled parent. The launcher, frozen paths and explicit
startup/threads/O2 flags are preserved in the receipts:

```text
1. Start/connect an authorized AMAPSim test-project Kaimon controller and run investigate_environment.
2. Use drivers/manage-run.py to regenerate session-bound ex request JSON, preserving the driver, explicit graphics project, --optimized flags, source guards and a separately authorized bounded cap.
3. Submit e/q from the newly generated launch-args.json to Kaimon ex with the active controller session; retain its SIGKILL watchdog and main-thread child flags. The saved full2/launch-args.json documents the original run.
4. Poll the corresponding status-args.json through Kaimon ex; collect close-args.json through Kaimon ex after termination and save the close-result.json receipt.
5. Require exit 0, signal 0, no timeout and passed_complete_pipeline before summarizing. The historical full2 receipt uses a 747-second cap within the cumulative 1200-second budget; these replay instructions do not launch or authorize another run.
```

The Python scripts only inspect saved evidence and orchestrate the controlled
launch; scientific and graphics execution occurs in Julia through Kaimon.
No further Julia run beyond the documented budget is implied by these commands.
