# Architecture and ordered mutation replay

The differential benchmark separates ordinary architectural growth from the
replay of its exact ordered graph mutations. It compares direct columnar MTG,
direct dictionary-backed MTG and supported PSE/columnar-MTG lifecycle operations.
These replay arms are diagnostics, not replacement growth engines.

## Warm observations

One accepted fresh-state warm observation per case and arm, after a separate
compilation-bearing observation. All accepted growth/mutation/refresh compile
and recompile counters are zero. These establish a cost scale, not statistical
performance guarantees.

| Workload | Rauh stage 8 | Merisier stage 3 |
|:--|--:|--:|
| Full architectural step | 17.247 s | 54.737 ms |
| Same mutations, MTG columnar | 1.929 s | 7.598 ms |
| Same mutations, MTG dictionaries | 0.661 s | 3.621 ms |
| Same mutations, PSE + columnar MTG | 7.185 s | 30.620 ms |

The PSE Rauh replay consists of 5.761 s applying mutations and 1.424 s refreshing
its normal runtime. Cumulative allocations are 17.051 GB for full growth,
0.903 GB for columnar mutation replay, 0.580 GB for dictionary replay and
3.267 GB for PSE replay including refresh. These are allocated volumes, not peak
or retained RAM.

The tape owns detached attribute values. Making a private copy is a separate,
explicitly timed input-preparation phase: approximately 0.87–0.97 s and 1.021 GB
for Rauh. With this replay ownership cost included, totals are 2.895 s for
columnar MTG, 1.605 s for dictionary MTG and 8.052 s for PSE. The input copy is
not needed by ordinary generation and is not silently charged to production
MTG/PSE mutation routines. Reading the 2.35-million-command tape without any
mutations takes 1.36 ms; this is only a lower-bound control, not an exact
interpreter-overhead subtraction.

Rauh's final graph has 81,613 nodes and 16,363 realized internodes plus one
scaffold. Its trajectory creates **171,688 nodes** and performs **2,107,346
attribute writes**, 31,534 paired reparentings and 3,782 paired registry removals/
MTG subtree prunes. Final tree size alone therefore understates work done during
growth. Merisier finishes with 745 nodes and records 15,836 mutations.

## What this identifies

1. **PSE lifecycle handling adds material cost.** Adding objects/statuses,
   maintaining identity/topology indexes and refreshing connections contributes
   substantially beyond direct graph mutation for this workload.
2. **Columnar MTG mutations have an optimization opportunity.** The dictionary
   arm is roughly 2.9 times faster for Rauh mutations. This comparison includes
   storage and public attachment/constructor paths; it is not a benchmark of
   generic MTG reads, bulk column operations, or the full AMAPSim engine.
3. **Mutation handling does not account for the whole engine cost.** Full Rauh
   takes about 10 s beyond PSE mutation replay, and allocates about 13.8 GB more.
   That difference includes architectural decisions, parameter access, repeated
   MTG reads/walks, RNG/queue/history work and one-step execution overhead.
   Replay also retains its detached input tape. Different allocation lifetimes
   and GC behavior prevent interpreting the
   differences as exclusive package CPU percentages.

In particular, this does not exonerate MTG read/query paths, and it does not
measure a hypothetical compact architecture engine. Removing the MTG writes
alone would not remove the repeated work that produced those writes.

## Architectural direction

A compact internal architectural state is worth a bounded prototype. Keep the
FPA parser, developmental laws, event queue and random-stream contract. Add
typed axis/scope/phytomer records with direct ownership, neighbor and rank
indexes, rather than repeatedly reconstructing that context from generic MTG
attributes.

The next comparison should include **queries as well as mutations**: replay the
same structural/query stream into a shadow typed store, verify identical IDs,
ordering, counters and pruning results, then measure internal work plus the
cost of producing/synchronizing MTG. Parameter representation also needs
attention: moving topology alone does not eliminate large parameter boxes.

MTG can remain the import/export and user-facing representation. In coupled
simulations it must be synchronized before model observation boundaries, not
only at final output. Light ownership, carbon intentions and deferred organs
need stable owner/organ IDs; existing MTG Node and PSE Status references must
survive updates. Unknown user attributes need an extension payload, and external
MTG edits require an explicit reverse-synchronization contract. Whole-graph
reconstruction would break these identity/history assumptions.

A full migration is therefore not selected by this benchmark. The decision
criterion is a substantial improvement in the **complete** path, including MTG
materialization or incremental synchronization and the existing coupling tests.
Improving the generic MTG columnar mutation path remains independently useful.
No production state representation or package dependency was changed here.

## Protocol and correctness

- Both arms start from the same parameter-derived seed and model initialization.
  Initial columnar, dictionary and PSE graph fingerprints agree (nine nodes).
- PSE prepares a runtime with `run!(model; steps=0)` outside timing. Full growth
  executes `continue!(simulation; steps=1)` after setting the development
  increment; replay applies mutations and finishes with `continue!(steps=0)`.
  This keeps the single final refresh boundary and does not execute growth
  decisions during replay. It differs from the earlier `advance_to!` clock by
  moving runtime preparation outside timing.
- Capture preserves original NamedTuple versus Dict creation containers and
  their key iteration order. Post-creation bound attribute writes/deletions,
  registry reparent/removal and MTG reparent/pruning are recorded in order.
- PSE replay uses automatic node IDs and asserts their equality with recorded
  IDs. Direct MTG uses explicit recorded IDs because pruning can reduce the
  store's maximum and otherwise cause ID reuse.
- Every replay matches exact topology, child order and sorted scientific
  attributes. Only `plantsimengine_status`, `node`, `_scene_version` and
  `_scene_cache` are excluded. PSE registry topology/labels also match the full
  run; its RNG remains at its initial value because replay makes no decisions.
- Instrumented growth matches uninstrumented growth for graph state, bud
  states, full event/development/branching ledgers, pending queue, time and the
  complete serialized RNG state. Runtime fingerprints remap node IDs.
- **22 focused assertions pass**: all seven mutation kinds, deletion, reparenting,
  pruning the highest ID then adding again, node-map cleanup, creation-container
  preservation, detached vector payloads, and restoration after a sentinel
  error. These checks are kept outside the usual parallel package test runner
  because interception belongs in an exclusive disposable process.

The recorder temporarily replaces seven exact method bodies in the disposable
child and restores their original source ASTs in `finally`. Original-world
calls keep atomic add/prune internals from being recorded twice. Source files
in dependencies are never modified. Arbitrary custom adapter side effects and
in-place mutations of attribute arrays are outside this recorder's coverage;
they are not used by these FPA runs. Final graph checks remain mandatory.

## Bound and provenance

Julia 1.13.1, O2, one default worker plus Kaimon control thread, one GC thread;
AMAPSim baseline `7cafa06`, pinned PSE 0.15.1 `TxZan` and MTG 0.16.0 `kbBTp` from the
viewer environment. This does not include the selector optimization
proposed in PSE #229. Input hashes and complete paths are recorded in summary.json.

Compilation and capture are separate diagnostic phases, not accepted growth
or replay clocks. For example, Rauh's first complete-step sample includes about
60 s of recompilation after restoring interception; its accepted sample does
not. Full scientific/RNG fingerprints and report writes are also outside clocks.

The process lifetime cap was increased once from 1,200 to 1,800 s to finish the
instrumented comparison and its detailed guards. All accepted cases and the
focused checks completed successfully before the guard later stopped the idle
process at 1,800.18 s. Timers/logs are closed, the controller remains available,
and the user's visualizer/other sessions were preserved. Preexisting ROADMAP.md
changes remain byte-identical. An incomplete small pilot is excluded from the
published samples; no partial observation is used in this report.

[summary.json](summary.json) contains accepted warm observations and receipts;
[raw-samples.json](raw-samples.json) contains all complete-case cold/warm phases.
The measured helpers are [mutation_layer_benchmark.jl](../../../benchmark/mutation_layer_benchmark.jl),
[recorder](../../../benchmark/mutation_replay_recorder.jl),
[backends](../../../benchmark/mutation_replay_backends.jl) and
[focused checks](../../../benchmark/test_mutation_replay.jl).

## Reproduce

Start an exclusive Kaimon child on the pinned viewer project with an external
lifetime deadline. Do not run this interception in a user visualizer or a
parallel test process. Include `benchmark/mutation_layer_benchmark.jl`, then:

```julia
AMAPSimMutationLayers.run_case(:rauh, 8;
    output="/tmp/amapsim-layers.toml", repetitions=1, max_mutations=3_000_000)
AMAPSimMutationLayers.run_case(:merisier, 3;
    output="/tmp/amapsim-layers.toml", repetitions=1, max_mutations=300_000)
```

Use a fresh output path, warm the architectural path first, retain compile
counters, and accept only zero-compile/recompile samples. Recording occurs
outside timing. `repetitions` controls additional fresh-state observations;
first observations remain visible so startup compilation is not hidden.
Run the standalone `benchmark/test_mutation_replay.jl` checks in that same
exclusive child after measurements, then stop it and close controller resources.
