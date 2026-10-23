# PERF-3: Figure ownership and bounded history — incomplete 78-frame validation

**The requested 78-frame O2 qualification is not complete.** The final attempt
accepts **36 Rauh frames**, including 23 warm frames and 21 positive-horizon warm
frames. All observed scientific/runtime/architecture-RNG and display-buffer
comparisons pass. Merisier and the repeated real-control suite are not reached.
The final third Rauh trajectory stops at horizon 2.25 on the soft deadline.

Five Kaimon-controlled children terminate after **595.265820041 s cumulatively**,
below the authorized 600 s child budget. This includes child startup/imports
and teardown; controller startup, editing and analysis are outside those timers.
No further Julia validation was launched after the final termination.

## Figure/Screen retention is clarified

The separate two-profile O0 probe shows that the current closed Figure retains
its destroyed Screen, while its controller and scientific scene already
collect. Replacing it with the next viewer/Figure makes both old Figure and
Screen collect. All resource, callback and registry cleanup checks pass.

Installed-source inspection identifies the ownership chain:
`CURRENT_FIGURE → Figure.scene → scene callbacks → destroyed Screen`.
The [source review](figure-retention-source-review.md) records versions and
source hashes, distinguishing that inference from the executable probe.

Commit `89b5d44` clarifies the full validator's contract. Native resources,
callbacks, exact registry sets, controller and scientific scene must release
immediately. A non-inlined helper replaces the current Figure only when its
scene is exactly the owned weak target, under Makie's reentrant lock. It creates
an unshown Figure without a GL Screen; unrelated current Figures are preserved.
After replacement, collection of the old Figure scene and Screen is strict.
These integrated end-of-profile gates are implemented but **not reached** by
the incomplete O2 run. Their runtime evidence here comes from the separate probe.

## A distinct history-retention bug is reproduced and corrected

The first O2 attempt accepts all 13 Rauh states through horizon 3, then records
two evicted frames still retained: horizons **1.75 and 2.0**. Both coordinates
and owner vectors survive, indicating whole-frame retention rather than a
GL-only cache. A pure `GrowthFrame` history probe, without GL or biology,
reproduces the exact retained indices `[7, 8, 11, 12]` after 13 insertions into
a capacity-two history; only `[11, 12]` should survive.

The installed Julia 1.13.1 Vector implementation recenters its logical contents
within backing Memory during repeated `push!`/`popfirst!` operations without
clearing the vacated duplicate slots. The [source analysis](queue-retention-source-review.md)
predicts the exact observed pair of stale frames.

Commit `39f4338` keeps a stable history window once full, shifting the remaining
entries and overwriting the final entry. Ordering, capacity-one behavior,
returned identity and biological computations are preserved. Four synthetic
capacity cases (1, 2, 4, 16) verify ordering/identity and exact surviving indices.
More decisively, the corrected O2 run completes two full Rauh memory cycles:
**all 11 evicted coordinate/owner pairs and the preceding scientific scene
collect in each cycle**, including the previously retained horizons.

## Exact observer simplification

Commit `ea18286` removes redundant raw status printing from the validator.
That representation expands Node references and its historical digest was
informational, sensitive to printing context and dictionary order. Every status
property still participates in the unchanged canonical structural comparison
against an independent unobserved controller. Exact topology/attributes,
parameter representation, full architecture RNG and PSE step checks remain.

The new fingerprint is named `source_parameters_rng_step_sha256`; historical
raw printing is explicitly marked unobserved. No raw-text match is fabricated.
The correction smoke completes four history cases and one Rauh-zero observer
projection/effect check before its cap interrupts the next expensive legacy
observation. Its report remains `running`, not a completed smoke pass.

An independent artifact audit compares all 13 final priming checkpoints with
the first O2 attempt: canonical runtime, source attributes, full architecture
RNG, simulation step, mesh and reference-geometry RNG agree exactly. The final
36 accepted frames also retain the frozen and independent-reference checks.
Actual capture geometry RNG is internal; exact display buffers and reference
RNG checks supplement the preceding 104-pair reconstruction qualification.

No package `src/`, scientific parameter, dependency, RNG implementation,
geometry implementation or FPA fixture changed. The frame-history helper and
validation instrumentation are the only changes after the Figure contract.

## Measurements available, with limits

Compilation remains separate from measured warm execution. The final first
positive Rauh engine call takes **84.194 s**, with **84.162 s** compilation.
Viewer creation takes 50.003 s, with 49.614 s compile and 5.181 s recompile
counters. These scopes/counters can overlap and must not be added or subtracted
from wall time to manufacture a warm estimate.

All **184 phase records in the 23 observed warm frames** have zero compile and
recompile counters. The incomplete positive-horizon Rauh subset has a complete
frame median of **48.915 ms**, p95 **267.152 ms**, over 21 samples. This includes
publication and synchronized rendering/readback; it is not pure GPU timing,
input-to-screen latency, a frame-rate promise or the requested two-profile
performance qualification. The incomplete grid omits late large states from
the second warm trajectory.

The [measurement tables](partial-summary.md) retain per-stage time, allocated
bytes/counts, compiler/GC counters, full-GC memory and startup scopes. Two
completed cycles retain two frames and 13 metric records; controller size is
unchanged, current RSS is 1993.031→1991.516 MiB and Julia GC live bytes are
293.677→294.942 MiB. Current RSS, cumulative peak RSS and Julia live heap remain
separate. Compiler/backend/oracle state is included; these two cycles do not
establish long-term RAM/VRAM stability.

## Budget and evidence

| Child | Actual seconds | Outcome |
| --- | ---: | --- |
| Figure replacement probe | 31.049255250 | Both profiles release old Figure/Screen after replacement |
| First full O2 attempt | 261.352929375 | 13 exact Rauh frames; old history-retention gate fails |
| Pure history probe | 4.661786916 | Exact stale-frame pattern reproduced |
| Correction smoke | 23.084242375 | Four history cases and one observer row accepted; SIGKILL cap |
| Final O2 attempt | 275.117606125 | 36 exact frames, two completed memory cycles; soft deadline, then SIGKILL cap |
| **Total** | **595.265820041** | **All children terminated, below 600 s** |

The watchdog uses SIGKILL before each cap. Signal-terminated runs are not
reported as successful exits merely because the Process exit-code field is zero.
The failed experiment status and incomplete grids are preserved.

The [independent partial-evidence audit](audit-partial-final.json) passes
**4,195 checks**, with `full_qualified=false`. It verifies the accepted rows,
baseline equivalence, full RNG bytes, memory gates, source-change chronology,
five termination receipts and cumulative budget. This does not promote the
partial run into a successful 78-frame validation. The strict complete-protocol
auditor is retained separately.

Raw run folders contain reports, process logs, launch/termination receipts and
source guards. Drivers are under `drivers/`. Environment snapshots are
byte-identical to the [preceding evidence](../perf3-pipeline-2026-10-23/environment/);
[environment-reuse.json](environment-reuse.json) records their hashes rather
than duplicating the manifests. Existing frozen inputs retain their original
hash-pinned archive paths. Scientific/current guards are unchanged within the
final run; historical snapshots differ only by the intentional controller and
observer corrections.

To repeat the artifact audit without Julia, from this directory:

```sh
python3 audit-partial-final.py
```

It requires the original frozen metadata/source paths. These Python scripts
only inspect saved evidence; the scientific and graphics work executes in
Julia through Kaimon.

Next validation must run the complete 78-frame O2 protocol directly with the
corrected history and observer, reserving a fresh bounded budget for that run.
The current budget is closed; no new Merisier or control pass is claimed here.
