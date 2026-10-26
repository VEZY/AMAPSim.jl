# Large-tree architectural allocation investigation

The architectural engine itself has substantial allocation overhead, independently
of light and physiology. A small parameter-projection change reduces cumulative
allocated volume by **13.68% at Rauh stage 8** and **13.50% at stage 14**.
It does not resolve the wider C++/Julia gap.

## What was measured

Fresh-state growth from stage 0 with the authentic Rauh FPA, native seed 1,
`advance_to!(model, stage; outputs=:none)`, Julia 1.13.1, `-O2 --compile=yes`,
one default worker and one GC thread, on the same Apple M3/macOS host as the
[earlier C++ comparison](../cpp-julia-architecture-2026-10-25/README.md).
The Kaimon control thread is separate. The active project was
`examples/interactive_growth`; AMAPSim resolved to this checkout and
PlantSimEngine 0.15.1 to `TxZan`.

Parsing, topology/model construction, pre-sample full GC, fingerprints, profiler
formatting and report writes are outside the growth clocks. Native MTG updates,
event/site histories and dimension bookkeeping remain active. There is no
explicit mesh reconstruction, light, physiology or export in these calls.
Allocated bytes are cumulative volume, **not peak resident memory**.

| Case | Before elapsed | After elapsed | Before allocated | After allocated | Reduction |
|:--|--:|--:|--:|--:|--:|
| Rauh 8 | 18.169 s | 16.656 s | 19.746 GB | 17.045 GB | 13.68% |
| Rauh 14 | 135.002 s | 121.365 s | 111.019 GB | 96.033 GB | 13.50% |

These are single uninstrumented samples in separate processes. Compile counters
are retained: 0.1646/0 s before/after at stage 8, and 0.0190/0.0171 s at stage 14;
recompilation counters are zero. Elapsed observations suggest 8–10% less time,
but the sample count and host/GC variation do not establish a stable speedup.
Small focused helper tests also ran in the Kaimon parent before the final warm
repeat. That repeat was run after those tests completed, with no other
task-owned CPU workload.
The earlier 122.60 s Julia/C++ report is a separate cohort and is left unchanged.

The clean additional Rauh-14 repetition took **123.028 s**, with zero compile
and recompile counters, 96.042 GB allocated, and 33.553 s in GC. It is still
approximately 19.6 times the earlier 6.291 s C++ measurement. In particular,
this investigation does **not** demonstrate a large or statistically established
runtime improvement; the earlier warm Julia result was already 122.60 s.

The cold Rauh-3 growth calls were 124.65 s before and 124.96 s after, with
124.06/124.56 s of compilation accounting. This change targets allocation,
not startup compilation. Import and model setup are outside those clocks.

Allocation count barely changes: **619.18 million before versus 617.24 million
after** at stage 14 (about 0.31% fewer). Removing large boxes therefore leaves
almost all small-allocation traffic intact. Further profiling should rank both
allocation count and bytes, alongside CPU cost, rather than use byte reduction
alone as a promise of lower latency.

## Diagnosis and change

The CPU sampler and a separate allocation sampler ran on Rauh 8 after priming.
Both instrumented executions matched the baseline selected-state and full-RNG
signatures. The allocation sampler used rate `1e-5`: 1,194 recorded allocations.
The largest sampled type was a tuple of two lateral-production zones, accounting
for 116,352 sampled bytes across 11 records (about 49% of sampled bytes).
This sparse sample identifies a concrete copy mechanism; that percentage is
not an exact estimate of all allocated volume.

The production vector is heterogeneous. Reading `lateral.zones[i]` through it
boxes the whole large immutable tuple before selecting the zone. Two small
non-inlined helpers project the zone or its branching field while the concrete
lateral type is known. Six accesses in immediate, physical-predecessor,
delayed, cycle-delayed and traumatic branching use these helpers.
No parameter representation, ownership, developmental rule or RNG call changes.
In a warmed microtest on both Rauh and Merisier, 1,000 accesses allocated
16,138,544 bytes before versus 5,386,544 after; values and retained parameter
references matched. Microtest elapsed times are not used as a speed claim.

The CPU profile also contains repeated axis/dimension/branching walks and
PlantSimEngine organ insertion/status construction. Inclusive frames overlap;
they cannot be added into exclusive cost percentages. Dynamic parameter/group
access remains a plausible source of further boxing, to check with another
short allocation profile of the corrected code. No upstream PlantSimEngine or
storage redesign was made in this lot.

## Validation and limits

Selected-state hashes match exactly before/after for Rauh stages 8 and 14:
topology and 21 selected attributes, full event trace, development/branching
ledgers, pending queue, development time and processed-event count. Complete
serialized RNG-state hashes also match, beyond the fingerprint's copied draw
preview. This is strong regression evidence for these runs, not a hash of every
possible attribute or a new cross-language parity claim.

Rauh 14 retains 240,900 MTG nodes, 28,333 axes and 50,501 realized internodes
(excluding the initialization scaffold). The much lower C++ timing remains a
reason to improve the ordinary Julia architecture path; the present change
only removes one measured source of waste.

Kaimon ran **4,343 assertions**, all passing, across the architecture-model,
C++ mechanism-regression and new parameter-access test files. This includes
immediate, delayed, cycle-delayed and traumatic branching. The focused test
runner took 603.4 s (605 s at the Kaimon job level), just over the approximate
ten-minute target; this is separate from growth clocks. The initial helper-only
run passed 2,317 assertions and is not added again to the combined count.

The existing test controller resolves PlantSimEngine 0.15.1 at `4MrLz`; the
benchmark project resolves the same version at `TxZan` (revision `aa93452`).
Those are distinct source trees, recorded explicitly in validation.json. The
large-tree before/after state/RNG checks use `TxZan` on both sides; the focused
test suite supplies additional coverage under the test controller environment.

Kaimon owned both diagnostic children; the user's existing visualizer was not
restarted. Both children used fixed process-lifetime ceilings of 1,200 s,
including loading and expensive out-of-clock signature/profile formatting.
The baseline report completed on disk before its guard stopped the idle child;
the baseline MCP evaluation subsequently reported a timeout. Its completed
checkpoint, not that timeout receipt, supplies the values here. The candidate
ceiling was increased from 900 to 1,200 s to finish the detailed state guard
and clean warm repeat. Both diagnostic children are stopped and their timers/log handles are closed.
The controller remains available; the visualizer session is untouched. The
preexisting ROADMAP.md changes were preserved byte-for-byte.

## Evidence and reproduction

- [before.toml](before.toml): all baseline timings, signatures, provenance,
  sampled allocation types and source frames; baseline source is commit
  `36779791ed5c5682c2a7daa296dc0da757a5e629`.
- [after.toml](after.toml): candidate timings, compile counters, equality guards
  and source SHA-256.
- [cpu-selected.txt](cpu-selected.txt): baseline flat CPU rows with inclusive
  count at least 40, limited to the relevant packages/accessor frames.
- [validation.json](validation.json): focused test results and cleanup receipts.

For timing reproduction, use the existing Kaimon-controlled
[architecture comparison helper](../../../benchmark/architecture_comparison.jl)
on each revision, with a fresh model/seed 1 and a hard parent deadline. Warm
stages 3 and 8 before measuring stage 14; retain compilation counters and run
versions sequentially. For profiling, prepare a fresh Rauh-8 model after
priming, then apply `Profile.@profile` with `delay=0.005` or
`Profile.Allocs.@profile sample_rate=1e-5` around the same `advance_to!` call.
Run the two samplers separately, validate the resulting state outside the
clock, and prefer compact allocation summaries to expensive full tree printing.
