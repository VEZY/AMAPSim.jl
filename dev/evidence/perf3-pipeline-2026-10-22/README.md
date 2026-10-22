# PERF-3: complete interactive pipeline — incomplete validation

**This lot does not validate the complete Rauh/Merisier pipeline.** No warm
trajectory or multi-cycle memory result was obtained. PERF-3 remains open.
The current structural validator is experimental, with only its initial Rauh
checkpoint exercised. Do not interpret the retained partial reports as a
successful benchmark, a memory-stability result or a frame-rate qualification.

Two concrete changes are published separately:

- `49d4ede`: destroy the GL screen owned by the growth viewer on shutdown.
- `15ccb8a`: prepare a repeatable complete-pipeline validator, including strict
  frozen scientific/RNG/mesh checks, structural runtime comparison, per-phase
  timers, bounded histories and real-control/lifecycle probes.

No scientific package source, architecture algorithm, parameter, seed or
production RNG path changes in this lot. The previous 104-pair reconstruction
qualification remains a separate result; it is not a new full-pipeline pass.

## Observed screen retention and correction

With installed GLMakie 0.13.16, `close(screen; reuse=false)` closes/empties a
screen while retaining it in `GLMakie.ALL_SCREENS`. A Kaimon-controlled baseline
probe records **0 → 1 → 1** screens before creation, after creation and after
existing viewer closure. Explicit `destroy!` returns the count to **0**.

The viewer now destroys only its owned screen, guarded against repeated or
recursive close calls. Both explicitly requested closure and worker-finally
cleanup use the same helper; unrelated screens are not globally closed.
During the two failed isolated pilots, the manual `worker=false` cleanup gates
pass: controller histories empty, callbacks disconnected, owned screen destroyed
and registry count back to zero. The new real-worker control probe was **not
reached**. Full asynchronous/window lifecycle qualification is still required.

## Protocol prepared, not completed

The intended pilot is seed 1, Rauh then Merisier, horizons `0:0.25:3`, a first
priming trajectory and two warm reset trajectories per profile: 78 frames total.
It retains at most two display frames and 16 controller metric records.

Timers separate advancement, detached MTG copy, geometry, merged mesh/owner map,
CPU display buffers, publication, and synchronized GL render plus pixel readback.
The outer engine timer contains its core timers; those quantities must not be
added. Readback includes a render and synchronization, not pure GPU time or
input-to-screen latency. Oracle calls, forced-GC memory observations, report I/O
and diagnostic exports are outside frame timers. Every timer retains compilation,
recompilation, allocated-byte/count and GC counters; compiler time is not
subtracted from wall time to manufacture a warm estimate.

The memory design records current macOS `ps` RSS, Julia GC live bytes, controller
summary size, bounded history sizes, evicted-buffer/source WeakRefs, and screen,
callback and worker cleanup. `Sys.maxrss` is labeled cumulative peak. Compiler
state, oracle fixtures/caches and Makie's one latest Figure are distinguished
from accumulating live scientific/render objects. No RAM/VRAM stability conclusion
is possible from the partial run.

## Why the attempts stopped

1. The first isolated pilot stops before frame measurement at Rauh 0: a historical
   full-runtime SHA depends on human-readable type names. Importing AMAPSim in
   `Main` changes `AMAPSim.AMAPSimParameters` to `AMAPSimParameters` without
   changing the model object. A small same-object diagnostic reproduces the
   exact historical SHA after matching that import context. Source attributes,
   full architecture RNG bytes and PSE step remain equal; the parameter **repr
   string** changes, so it is explicitly not reported as unchanged text.
2. A corrected-launch isolated pilot accepts Rauh 0 and 0.25, then stops at 0.5
   on the historical raw-runtime SHA. Source attributes, parameter representation
   and full architecture RNG guards pass before that SHA check. The historical
   repr includes unordered runtime dictionaries and is unsuitable as an oracle
   between processes. There is no claim that a complete historical textual
   status was recovered at 0.5; that receipt stores only its SHA.
3. The structural replacement independently advances unobserved reference
   controllers. It compares every status property recursively, sorts dictionary
   entries, preserves struct fields/interpolation policies, represents Node
   references by stable IDs, and includes full RNG state and the PSE step.
   Topology/all source attributes, parameters and architecture RNG also retain
   exact checks against the 26 frozen fixtures. Expected display vertices,
   faces and ordered owner IDs come from independent fixed-seed reconstructions.
   The actual capture's geometry RNG is internal; new reference RNG checks are
   labeled as such, with the previous 104-pair geometry qualification cited.
4. To avoid another cold biological startup, the last attempt reuses this task's
   existing Kaimon session. It executes serially on thread 1 with 14 available
   Julia threads, ordinary O2/inlining and one BLAS thread. The scoped example
   LOAD_PATH does not activate another project. It accepts **Rauh 0 only** before
   the watchdog fires. The session was initially warm for AMAPSim but GL loading
   still takes 126.756 s; oracle preparation takes 25.339 s and viewer creation
   49.239 s. These overlapping/nested startup observations do not form a full
   cold-start benchmark. No final LOAD_PATH-restoration or cleanup receipt exists
   because the process was forcibly stopped.

The two accepted isolated frames have exact mesh/owner/RNG guards. The last
accepted initial frame has strict structural runtime/reference equality as well.
Those are partial observations, not 78 qualified frames, a Merisier result or
completed repeated cycles. The core geometry and model sources are unchanged.

## Deadline and termination limitation

| Controlled attempt | Observed seconds | Outcome |
| --- | ---: | --- |
| Baseline screen-close probe | 42.172 | Retention confirmed; explicit destruction succeeds |
| First isolated pipeline | 115.253 | Stops before frames on raw repr SHA |
| Import-context diagnostic | 17.683 | Exact historical SHA restored on the same model |
| Second isolated pipeline | 174.055 | Two frames accepted, stops at Rauh 0.5 |
| Reused-session watchdog | 249.016 | Timeout trigger; one initial frame accepted |

The cumulative recorded clock at the watchdog trigger is **598.178 s**. This
is **not a certified time to final process termination**. The original watchdog
sent SIGTERM, but the interactive Julia REPL survived it. A later explicit
SIGKILL leaves PID 79815 defunct, with no further Julia run started. Consequently,
the strict end-to-end 600-second stop requirement is **not qualified** either.
The original/current watchdog sources and forced-stop audit are retained.
The current watchdog uses SIGKILL; that change has not been rerun or validated.

The four isolated child source guards were checked when each child closed,
before subsequent intentional instrumentation changes. After the last timeout,
750 watched source/environment files and the driver still match their launch
hashes on disk. This external filesystem check does not replace the missing
in-process final guard, lifecycle cleanup or successful completion marker.

## Reproduction and remaining work

The prepared example entry point is `validate_pipeline.jl`; include it in a
suitable Kaimon graphics session and call `run_validation` with the retained
frozen-input and preceding comparison paths. Paths in raw receipts are historical
local paths and must be adapted when replaying elsewhere. Archived session keys
and PIDs are historical evidence, not current execution targets. Run receipts
identify executed drivers; additional preparation-only sources are preserved. The fixture binary is
not duplicated; its SHA/receipt and the already-tracked preceding comparison are
referenced. Captured environments distinguish the interactive example from the
reused test-session project/load path.

Before another full pilot, first exercise the structural oracle and real-worker
shutdown with short deterministic cases, then use a reliably terminating isolated
process for the full graphics run. The complete warm timing, repeated-cycle
memory, all 26 state checks and both-profile controls remain unvalidated. No
comparison with old single-thread pilot timings, no uniform speedup and no new
real-time/FPS claim is made.

The [partial evidence audit](audits/partial-audit.json) passes **937 artifact and
partial-observation checks**; its qualification is explicitly incomplete. See the
[collection receipt](audits/collection-receipt.json),
[artifact inventory](selected-artifacts.json) and
[forced-stop audit](audits/forced-stop-audit.json). An audit pass here verifies
evidence integrity and scope; it is not a pipeline-validation pass.
