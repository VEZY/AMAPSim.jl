# Organ-creation follow-up — 2026-10-27

No production optimization is retained from this investigation. The tested
changes did not provide a convincing complete-growth improvement on Rauh and
Merisier. Their implementation and additional tests were removed; MTG/PSE
branches were not pushed and no new dependency PR was opened. This commit
records observations, not a speedup or a new production feature.

## Experiments and decision

The investigation tried typed registry/identity storage, ancestry and Status
layout caches, a scalar ObjectId hash, prepared typed MTG column insertion and
Status readers, and straight-line NamedTuple insertion. None established a
material repeatable gain on both complete simulations. The prepared-column
variant reduced allocations by about 5–6%, with essentially no Rauh CPU gain
and about 5% Merisier gain; its schema/cache/API complexity was rejected.

The final cache-free AMAPSim candidate stopped developmental-site and pruning
queries at nested Axis boundaries. It also skipped valid excluded subtrees
directly when counting development sites. It preserved the historical
selection fallback for unusual scopes. This was tested with larger plants
before deciding whether to retain it.

| Case | Live MTG nodes | Reference CPU before / after experiment (s) | Candidate CPU (s) | Candidate allocated MB |
| --- | ---: | ---: | ---: | ---: |
| Merisier 6 | 7,667 | 0.256 / 0.267 | 0.253 | 148.490 |
| Rauh 8 | 81,613 | 4.913 / 4.963 | 4.884 | 2,217.216 |
| Merisier 8 | 19,639 | 0.970 / 1.115 | 1.248 | 490.995 |
| Rauh 10 | 135,188 | 10.534 / 11.880 | 11.481 | 4,733.500 |

These are warm medians: three observations for stages 6/8 in the smaller
pair, two for stages 8/10 in the larger pair. All have zero recorded
compilation/recompilation. Allocation traffic falls only about 1–2%. The
larger Merisier is slower than both surrounding controls. The Rauh timing
variation prevents attributing a useful latency gain. There is no robust
15% improvement against both controls, so the final candidate is also rejected.
The acceptance threshold is a practical decision, not a confidence interval.

[The complete median table](warm-medians.md) includes wall times, bytes and
allocation counts. [comparison.json](comparison.json) also separates the
excluded first observations, compilation and GC. The raw TOML observations
are retained without removing outliers.

## Scope and provenance

Julia 1.13.1, O2, one compute and one interactive thread, one GC thread, seed 1,
unchanged authentic FPA inputs. The baseline is AMAPSim
`64d7742057922c444854b8cea87b6407dbc01322`, MTG
`c8004edbd1b4298cd7938c69bc4015d9545aea19` and PSE
`657a2a6ce5fcb482baf908f4174071bb845dfa85`. These are the existing dependency
branches, not a claim that their changes are released.

Each final arm ran in a fresh Kaimon-controlled process with a 900 s lifetime
guard and no Revise. Growth clocks ran serially, without tests or other owned
Julia benchmark workloads. The closing control used a full Git archive of
the baseline AMAPSim source. Source hashes were checked during measurements.
The user's existing viewer was preserved; ambient desktop load and CPU
frequency were not controlled. These observations have no confidence interval.

The growth clock includes the complete PSE continuation, architecture events,
native dimension/frame bookkeeping, MTG/PSE organ creation/removal, and final
runtime refresh. Parsing, initialization, explicit GC, counting and
fingerprinting are outside it. Automatic GC is included. Mesh generation,
light, physiology and rendering are outside scope. Allocated bytes are
cumulative traffic, not peak memory/RSS. No new C++ measurement was made.

The smaller cases run before the larger ones. The excluded first observations
measure first growth after package loading, not complete cold startup; larger
cases reuse methods compiled by the smaller ones. Raw first-use and compile
values must not be added to elapsed time or treated as an independent timing.

## Scientific checks and retained state

All **42 complete growth observations and 12 additional 0.25 continuations**
matched the exact control fingerprints for scientific topology/child order
and attributes, botanical state and ledgers, registry, semantic queue records
and counters, and the full serialized RNG. All 30 warm observations recorded
zero compilation/recompilation. This is the maintained fingerprint contract,
not equality of every private cache or heap layout.

The larger controls were generated from the untouched baseline before the
candidate ran. Their hashes and counts are in
[traversal-large-control-controls.toml](traversal-large-control-controls.toml).
The smaller controls reuse the immutable
[Status-assembly controls](../status-assembly-2026-10-27/control-fingerprints.toml).
The workload is the maintained
[architecture allocation driver](../../../benchmark/architecture_allocation_profile.jl).
No discarded prototype implementation or test is retained in the package.

Broad AMAPSim, MTG/PSE and coupled-light test suites were not run for these
rejected candidates. This report does not claim they passed. The production
source and tests were restored byte-for-byte to the baseline. The pre-existing
ROADMAP.md edit is preserved and excluded from this commit. All 12 owned
experimental/measurement children were stopped, with guards and logs closed;
the controller and user viewer were preserved.

The result narrows the next experiment: measure a construction batch that
shares validation and bookkeeping across several organ births, while charging
all MTG/PSE materialization and preserving callback, identity, history and RNG
contracts. No gain from that unimplemented approach is assumed here.
