# PERF-3 retry: exact short cycles and real controls

For the later Figure-ownership clarification, bounded-history correction and
36-frame O2 attempt, see the [subsequent evidence](../perf3-pipeline-2026-10-23-final/README.md).
The 78-frame qualification remains incomplete; the results below retain their
original scope.

The retry qualifies **18 exact short frames and six manual memory cycles** on
Rauh and Merisier, plus **74 actual worker/control checks** after correcting
frame retention across worker suspension. It does **not** qualify the complete
78-frame optimized horizon-three protocol. PERF-3 remains open.

All six validation children were launched and controlled through Kaimon. Their
actual lifetimes total **571.378339083 s**, including child startup/imports and
teardown, below the 600 s cumulative child budget. The controller's startup,
approval waits, editing and analysis are outside these child timers. Every child
has a termination receipt; no validation child remains running.

## What passed

- The O2 pilot accepts all 13 Rauh horizons `0:0.25:3`, with exact frozen source
  attributes/parameters, full serialized architecture RNG, structural runtime
  against an independent controller, and display vertices/faces/ordered owner
  IDs. It stops at its first cycle's buffer-collection gate, before warm cycles
  or Merisier. Its screen-resource cleanup passes.
- After isolating WeakRef creation/inspection in returned function scopes, a
  separate O0/noinline diagnostic accepts both profiles at `0:0.25:0.5`, with
  one priming and two reset trajectories: 18 frames, 24 live-state checks and
  six independent runtime/geometry reference checkpoints. All six manual memory
  observations require evicted buffers and preceding live scenes to collect.
  Both closed controllers and initial scenes collect after leaving scope.
- All 96 phase records in the 12 warm short frames have zero compile/recompile
  counters. This is an **unoptimized short diagnostic**, not an O2 performance
  qualification or an equivalent replacement for the horizon-three protocol.
- The final worker test passes 37 checks per profile: Step, history selection,
  full architecture RNG equality before/after history, Play/Pause, Reset,
  profile-menu changes, ten coalesced reset requests, bounded histories,
  evicted-owner/source release, worker termination, callbacks and owned screen
  resource/registry cleanup. It records eight reset-memory observations.

The full architecture RNG is directly compared against frozen checkpoints in
the manual frame tests. The capture's geometry RNG remains internal: exact
display buffers and new reference-geometry RNG checks supplement the preceding
104-pair reconstruction qualification; they do not expose that internal RNG.

## Corrections and remaining retention questions

`3bce240` preserves priority-queue ordering policy and concrete struct types in
the canonical runtime comparator. Three smokes distinguish ordering policy
while accepting different dictionary/queue insertion order.

`985c52d` adds non-inlined lifetime-observation helpers and persists per-horizon
vertex/owner retention details before a strict memory gate can fail. The short
manual tests pass these gates. The original horizon-three memory failure has
**not** been rerun with these helpers; its exact retained buffers were not
recorded, so its cause is not conclusively identified.

The same commit moves one worker operation into `worker_iteration!`, which
returns before the outer task sleeps/yields. The earlier history-selection
test retained the initial owner vector even with improved WeakRef observers;
after this change, both real-control suites release it. This supports a
suspended-worker local-reference retention mechanism. Controller calls, RNG
calls, reset/history/step behavior and ordinary sleep delays are preserved.
The early reset-cancellation path now yields after returning from the helper.

Makie still retains its latest closed Figure. In both short manual profiles
and final control profiles, the destroyed **Screen object does not collect**
immediately, although its registry entries, render resources and callbacks are
released and its controller collects. This is recorded as an observation in
the control protocol. The complete validator still strictly requires immediate
Screen-object collection: that contract must be reconciled with this bounded
backend retention before claiming a complete pass. No global Figure state is
silently cleared, and no long-term RAM/VRAM stability is claimed.

No scientific package source, geometry implementation, parameter, seed or RNG
algorithm changed. The 287-file protection sets differ only in the two lifetime
diagnostic files, then `viewer.jl` for the worker correction. They are unchanged
within each measured run. The exact manual short frames precede the worker
refactor; the final asynchronous controls validate that refactor separately.

## Timing and allocation observations

O2 startup/priming observations remain separate from warm diagnostics:

| O2 Rauh observation | Wall s | Compile s | Recompile s |
| --- | ---: | ---: | ---: |
| Module loading | 3.331 | 0.178 | 0.093 |
| Oracle preparation, outside frame timers | 24.328 | 16.450 | 0 |
| Viewer creation, including its initial capture | 48.994 | 48.563 | 5.137 |
| First `0 → 0.25` engine call | 83.049 | 83.028 | 0 |

These scopes can nest or overlap; do not add compiler counters or subtract
them from wall time to manufacture warm performance. There is no O2 Merisier
or O2 warm-cycle estimate from this retry.

The following medians describe **O0/noinline**, positive short horizons only,
four warm samples per profile. They are not an optimization comparison.
Raw phase records also retain allocation counts, GC and compiler counters.

| Phase | Rauh ms | Merisier ms | Rauh allocated bytes | Merisier allocated bytes |
| --- | ---: | ---: | ---: | ---: |
| Simulation | 28.669 | 32.812 | 28,719,520 | 35,413,072 |
| Detached snapshot copy | 0.853 | 1.242 | 362,792 | 546,704 |
| Geometry | 12.704 | 18.151 | 4,736,504 | 8,705,008 |
| Mesh and owner map | 5.453 | 8.471 | 4,076,128 | 6,909,968 |
| CPU display buffers | 0.532 | 1.028 | 483,992 | 819,456 |
| Publication/callbacks | 68.863 | 48.205 | 77,286,832 | 60,464,872 |
| Synchronized render + readback | 46.277 | 58.754 | 12,969,848 | 8,148,408 |
| Complete measured frame | 178.253 | 167.597 | — | — |

The outer engine timer contains its core timers. Whole-frame time includes
additional orchestration; component medians do not add to its median. Render
plus readback includes synchronization and CPU pixel transfer, not pure GPU
time, input-to-screen latency or a guaranteed frame rate. Exact oracles,
full-GC memory observations and report writes are outside frame timers.

## Memory observations

Each short cycle retains two display frames and three controller metric
records. Its evicted vertex/owner pair and preceding live scene collect.
Post-GC values include Julia/compiler, GL and oracle fixtures/caches:

| Profile | Current RSS across three cycles, decimal MB | Julia GC live, decimal MB |
| --- | --- | --- |
| Rauh | 1885 → 1921 → 2067 | 253.510 → 253.298 → 253.335 |
| Merisier | 2014 → 1999 → 1911 | 255.847 → 255.902 → 255.937 |

Current RSS comes from macOS `ps` KiB × 1024; `Sys.maxrss` is recorded separately
as a cumulative peak. These few cycles establish the tested ownership/history
bounds, not stable RSS, absence of leaks over time, or VRAM use.

## Budget, failures and evidence

| Child | Actual s | Outcome |
| --- | ---: | --- |
| Forced-stop probe | 4.103 | SIGKILL confirmed under its 6 s cap |
| O0 scientific preflight | 108.098 | Its 110 s cap stops it after 22 accepted live checks; later work reserves budget for the pipeline |
| O2 horizon-three pilot | 254.946 | 13 exact Rauh frames; strict buffer gate fails |
| O0 lifecycle/synthetic diagnosis | 38.042 | Worker owner-release gate fails; six synthetic mesh publications release all retired buffers |
| O0 exact short cycles | 115.841 | 18 exact frames and six manual memory cycles; old worker owner-release gate still fails |
| O0 controls after worker correction | 50.349 | All 74 controls pass, clean exit |
| **Total** | **571.378** | **All children terminated, below 600 s** |

The watchdog sends SIGKILL two seconds before each child cap; both stopped
children have actual termination times below their caps. Unlike the preceding
SIGTERM attempt, this retry verifies process termination. Individual run status
is preserved: successful artifact audits do not turn a failed experiment into
a complete pipeline pass.

- [Budget and termination ledger](budget.json).
- [Partial O2/preflight/lifecycle audit](partial-audit.json): 2,410 checks.
- [Short scientific/memory audit](short-audit.json): 2,128 checks; the failed
  worker status is retained.
- [Final controls audit](final-audit.json): 377 checks, including the final
  protected-source hashes and the complete cumulative budget.
- `runs/` contains raw reports, logs, launch/close receipts and protection sets;
  `drivers/` contains the executed drivers and independent artifact audits;
  `snapshots/` preserves the source before/after the two corrections.
- `environment/` contains exact Project/Manifest snapshots. Frozen inputs and
  prior geometry receipts retain their original hash-pinned archive locations;
  the binary fixtures are not duplicated here.

From this directory, the copied read-only artifact audits can be repeated without
starting Julia (the original frozen metadata archive must still be available):

```sh
python3 drivers/audit-short.py --archive runs --output /tmp/perf3-short-audit.json
python3 drivers/audit-controls.py --archive runs --output /tmp/perf3-controls-audit.json --verify-current
```

The earlier 2,410-check audit includes current-file checks performed before the
intentional source corrections. Repeating its historical receipt checks without
`--verify-current` gives 1,546 checks; it must not compare the old source snapshot
to the corrected current checkout. These Python scripts inspect saved artifacts;
the scientific and interactive tests themselves execute in Julia through Kaimon.

Next: settle the latest-Figure/Screen ownership contract, then rerun the
optimized 78-frame protocol within a fresh bounded budget, using a much smaller
preflight. Until then, retain the previous optimization measurements and do not
infer new production performance from these O0 diagnostics.
