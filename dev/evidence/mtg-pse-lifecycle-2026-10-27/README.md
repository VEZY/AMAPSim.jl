# Shared MTG/PSE lifecycle optimizations

The combined candidate reduces complete warm architectural growth from **15.272
to 13.293 s on Rauh stage 8** (13.0%) and **41.562 to 35.239 ms on Merisier stage
3** (15.2%) in this bounded comparison. Architecture and complete serialized RNG
fingerprints agree before/after. These are workload observations on one machine,
not exclusive CPU shares or a statistical performance guarantee.

The baseline starts from PlantSimEngine **`91317b62`**, the latest `main` fetched
for this lot, including merged PR #229. MTG baseline source is `9111526`; its
`Attributes.jl` matches the installed MTG 0.16.0 source byte-for-byte. The candidate
adds two PSE guards for empty work and two typed MTG column helpers:

- PSE application-template keys omit ancestor filtering when no scope roots
  exist. Scoped selectors retain their original path.
- PSE environment refresh skips per-object set construction only when both
  current applications and previous environment targets are absent. Spatial
  index updates still run; removed targets still lose their old bindings.
- MTG iteration dispatches once into a typed column helper and returns
  `Pair{Symbol,Any}` entries, preserving sparse presence, order and value aliases.
- MTG row removal dispatches once for the complete typed swap/pop operation,
  preserving row maps and presence counts.

There is no AMAPSim production API change or replacement architecture engine.
This comparison retains the existing MTG/PSE lifecycle and status ownership.

## Complete growth

Only samples with **zero compilation and recompilation counters** are accepted.
Values below are medians; brackets show observed minimum–maximum. Baseline has
two accepted full-growth samples per case, candidate three.

| Case | Baseline time | Candidate time | Allocated GB, before → after | Allocation count, before → after |
|:--|--:|--:|--:|--:|
| Rauh 8 | 15.272 s [15.158–15.386] | 13.293 s [13.288–13.465] | 16.453 → 15.971 | 89.232 M → 73.273 M |
| Merisier 3 | 41.562 ms [41.138–41.986] | 35.239 ms [33.792–35.283] | 0.065041 → 0.063197 | 307,620 → 270,394 |

Allocation volume is cumulative, in decimal GB; it is neither retained memory
nor peak RSS. Rauh median GC time is 3.358 → 3.295 s. Most of its runtime gain
therefore comes from execution rather than a large reduction in GC duration.

## Same ordered mutations

The baseline has **one accepted replay observation per case**, so its values
have no estimated spread. Candidate medians/ranges use two accepted Rauh and
three accepted Merisier replays. Operation and refresh compilation counters must
both be zero; compilation-bearing observations are excluded.

| Case and phase | Baseline time | Candidate time | Allocated MB, before → after | Allocation count, before → after |
|:--|--:|--:|--:|--:|
| Rauh operations | 5.566 s | 3.741 s [3.527–3.956] | 2,359.722 → 2,096.389 | 47.683 M → 34.643 M |
| Rauh final refresh | 385.912 ms | 304.995 ms [300.743–309.248] | 313.142 → 96.260 | 5.469 M → 2.572 M |
| Rauh total | 5.951 s | 4.046 s [3.827–4.265] | 2,672.864 → 2,192.649 | 53.152 M → 37.214 M |
| Merisier operations | 21.441 ms | 13.972 ms [13.908–14.100] | 10.937 → 10.325 | 171,226 → 150,662 |
| Merisier final refresh | 1.929 ms | 1.624 ms [1.589–1.674] | 1.995 → 0.762 | 35,983 → 19,337 |
| Merisier total | 23.370 ms | 15.597 ms [15.581–15.689] | 12.932 → 11.087 | 207,209 → 169,999 |

Replay owns a detached input tape. Its private copy is timed separately and is
not needed by ordinary generation. Including that copy, Rauh totals are 6.876 s
baseline and 4.905 s candidate [4.655–5.154], allocating 3.694 → 3.365 GB.
Merisier totals are 28.282 → 20.480 ms [20.360–20.546], allocating 19.428 →
18.596 MB. The candidate copy itself allocates more (Rauh 1.021 → 1.172 GB),
which is included in those totals rather than hidden. The baseline replay uses
the in-memory captured tape; the candidate loads its serialized equivalent in a
fresh child. Commands, container kinds and values are retained, but serialization
can change internal container capacities and sharing. The tape-copy figures are
therefore harness observations, not a measured production MTG regression.

Rauh records 2,349,666 mutations: 171,688 additions, 2,107,346 writes, 31,534
paired PSE/MTG reparentings and 3,782 paired registry removals/subtree prunes;
81,613 nodes survive. Merisier records 15,836 mutations and finishes with 745
nodes. These identical ordered workloads isolate mutation handling from the
architectural decisions that created them. They do not isolate package-exclusive
CPU time: AMAPSim reads/planning, parameter access, RNG, histories, allocation
lifetimes and GC differ between full growth and replay. The combined candidate
also does not establish how much each individual patch contributes.

## Sampled cause

The baseline CPU profile attributes about 799 of 3,604 active replay samples to
columnar attribute iteration (inclusive, nested inside PSE status creation).
Subtree pruning accounts for about 465 samples. These paths overlap caller
frames and must not be added to PSE totals. The helpers reduce dynamic accesses
to columns stored in `Vector{Any}`; no event law or data structure is replaced.
The retained [replay profile](replay-cpu-flat.txt) and
[refresh profile](refresh-cpu-flat.txt) provide the sampled call paths.

## Timing boundaries and correctness

Both full growth and PSE replay prepare their fresh model with
`run!(model; steps=0, outputs=:none)` outside timing. Full growth sets the
development increment and executes `continue!(simulation; steps=1)`. Replay
applies the recorded mutations, then times one `continue!(simulation; steps=0)`
refresh separately. Tape capture, fingerprints and report serialization are
outside accepted clocks. This is the same boundary as the
[mutation-layer investigation](../mutation-layers-2026-10-26/README.md), not a new
comparison with C++.

Before/after full runs match scientific graph, developmental runtime and RNG
fingerprints. Replays match the reference scientific graph and PSE registry;
replay RNG remains unchanged because it executes no growth decisions. Scientific
graph checks exclude only `plantsimengine_status`, `node`, `_scene_version` and
`_scene_cache`, as in the existing replay driver.

Kaimon dependency checks pass:

- MTG full suite: **893 assertions**, including the 67 new regression assertions.
  The focused 67-assertion file also passed independently; do not count it twice.
- PSE: **1,678 assertions** across organ identity/status (751), scoped lifecycle
  (760), environment lifecycle (22), newborn manual-call histories (124) and the
  new empty-target cases (21).

The additional full FPA light/carbon/growth and two-plant native-history run
**did not complete**: Kaimon reported a no-activity timeout after 600 s. No
successful result was saved for either suite or the subsequent replay-protocol
check, so none is counted above. This timeout does not identify compilation,
simulation or a deadlock as its cause; the final suite did not return timing
counters. The dedicated child was stopped, and both PRs remain drafts pending
this downstream check. The architecture/RNG comparison and dependency suites
above completed before this additional run.

The candidate child had an initial external 1,800 s lifetime, extended once by
300 s while this final run was pending. It was stopped explicitly after Kaimon's
600 s evaluation timeout; the user visualizer and controller were preserved.

## Compilation and reproduction

Julia 1.13.1, O2, one default compute thread, separate controlled Kaimon children.
The first Rauh growth observation is 131.138 s baseline, including 115.155 s
compilation, versus 129.030 s candidate, including 115.162 s compilation.
Merisier is 79.222 s including 79.163 s compilation versus 78.686 s including
78.640 s compilation. Additional instrumentation-restoration recompilation
observations are excluded from warm statistics. These are first-growth call
measurements; imports, package load time and total startup were not benchmarked.
There is no demonstrated compilation improvement from this lot.

[measurements.toml](measurements.toml) contains the retained before/after workload
observations and fingerprints. Use the existing
[driver](../../../benchmark/mutation_layer_benchmark.jl),
[recorder](../../../benchmark/mutation_replay_recorder.jl),
[backends](../../../benchmark/mutation_replay_backends.jl) and
[focused replay checks](../../../benchmark/test_mutation_replay.jl).

For each source configuration, start an exclusive Kaimon child with a bounded
external lifetime, verify loaded package paths, then include the driver and run
`AMAPSimMutationLayers.run_case(:rauh, 8; output=..., repetitions=2,
max_mutations=3_000_000)` and the corresponding `:merisier, 3` case with
`max_mutations=300_000`. Preserve all compile counters and accept only zero-counter
samples. The recorder temporarily replaces methods and restores them in
`finally`; do not run it in a user visualizer or alongside parallel package
tests. Use fresh output paths and stop the disposable children after validation.
