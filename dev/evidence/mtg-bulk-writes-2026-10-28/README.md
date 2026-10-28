# Shared MTG attribute writes — 2026-10-28

The optimization is published for review in
[MTG #113](https://github.com/VEZY/MultiScaleTreeGraph.jl/pull/113) and
[PlantGeom #181](https://github.com/VEZY/PlantGeom.jl/pull/181).
It reduces allocation traffic and the isolated write cost with a small, scoped
change. Whole-growth gains are modest. **This does not establish C++ performance
parity or a 100-fold speedup.** The measurements use both candidate branches;
AMAPSim's default dependency resolution has not adopted them yet.

## Change

MTG adds `merge!(attrs::ColumnarAttrs, updates::NamedTuple)` and specializes node
`append!` for the same payload. Each call resolves the current store, bucket and
row once, then reuses the existing ordered per-field setter. Type widening,
presence masks, mutable aliases and staged attributes retain their scalar
semantics. The row is resolved afresh on the next call after deletion, row swaps,
encoding changes or rebuilding. The two methods add 18 source lines.

PlantGeom adds a nine-line specialization that routes columnar NamedTuple growth
updates through public MTG `append!`. The setter's return identity and scene
version policy remain intact. Existing MTG 0.16 already accepts that public call;
its new implementation supplies the performance benefit. Other storage backends,
dictionary updates and keyword calls keep their existing implementations.

## Measurements

All arms use Julia 1.13.1/O2, one compute thread, one interactive thread and one
GC thread, without Revise. Compilation is retained separately; every reported
warm observation has zero compilation/recompilation. The unchanged AMAPSim and
PSE sources, FPA inputs and seed 1 are shared between arms.

The isolated replay performs 10,000 five-field updates per observation. It tests
one node and 1,000 nodes with exact, nullable and heterogeneous numeric columns.
Schema preparation/widening, fixture creation, explicit GC and equality checks
are outside its clocks. Each case/variant has an excluded first observation and
five warm observations, alternating scalar/bulk measurement order.

| Micro case | Original `append!` CPU ms | Candidate CPU ms | Original → candidate allocated bytes |
| --- | ---: | ---: | ---: |
| One node, exact columns | 2.622 | 0.343 | 2,402,368 → 2,368 |
| One node, nullable | 4.201 | 1.118 | 1,922,352 → 96 |
| One node, mixed numeric types | 9.001 | 4.540 | 2,563,776 → 482,352 |
| 1,000 nodes, exact columns | 2.547 | 0.417 | 2,402,352 → 2,352 |
| 1,000 nodes, nullable | 3.930 | 1.241 | 2,038,512 → 119,696 |
| 1,000 nodes, mixed numeric types | 8.374 | 4.517 | 2,955,792 → 872,448 |

CPU reductions are 46–87% for this operation. The separate explicitly unrolled
five-assignment variant is also recorded as a diagnostic reference; the table
compares the same public `append!` call across revisions. These are **not
whole-engine speedups**. Raw observations and parity checks are in
[baseline-microreplay.toml](baseline-microreplay.toml) and
[candidate-microreplay.toml](candidate-microreplay.toml).

Complete architecture growth uses fresh states and three warm observations per
case/arm. A closing baseline checks drift under concurrent load:

| Case | Opening baseline CPU s | Candidate CPU s | Closing baseline CPU s | Opening → candidate allocated MB |
| --- | ---: | ---: | ---: | ---: |
| Merisier 6, 7,667 nodes | 0.276562 | 0.255320 | 0.266490 | 150.200 → 142.398 |
| Rauh 8, 81,613 nodes | 4.790631 | 4.677621 | 4.984076 | 2,257.468 → 2,196.933 |

Allocated bytes decrease **5.19% / 2.68%**, and allocation counts decrease
**7.01% / 3.51%**, respectively. These are cumulative allocation traffic, not
peak memory. Candidate CPU medians are 4.2–7.7% below the two Merisier baseline
medians and 2.4–6.1% below the Rauh medians. Rauh sample intervals overlap.
Unrelated Julia CI jobs and the Kaimon server were active and preserved; these
small timing differences do not establish precise causal speedups or confidence
intervals. No new C++ run was performed.

Primary clocks include complete ordinary growth, native dimension/frame
bookkeeping, lifecycle mutations and final PSE runtime refresh. Parsing, model
setup, explicit GC, fingerprints and reporting are outside them; automatic GC
is included. Light, physiology, mesh export and display are outside scope.
First growth observations follow loading and are not full cold startup.

Individual first/warm observations, compilation, fingerprints and continuations:
[opening baseline](baseline-primary-measurements.toml),
[candidate](candidate-primary-measurements.toml),
[closing baseline](closing-baseline-measurements.toml),
[compact table](summary.json).

## Validation and budget

- **6,157 focused MTG assertions pass** across columnar storage, iteration,
  reads, new updates and deletion/pruning. Tests compare with scalar writes,
  including absence versus `nothing`/`missing`, concrete value types, widening,
  siblings, mutable aliases, moved/rebuilt rows and detached attributes.
- **58 PlantGeom growth assertions pass**, including NamedTuple scalar-reference
  equality, Float32, aliases, empty updates, return identity and scene versions.
- **24 complete natural growth runs and six additional 0.25 continuations**
  match exact scientific topology/child order/attributes, botanical state,
  registry, semantic event queue and serialized full RNG controls. Continuation
  node counts are 13,014/102,001. Private execution/render caches and heap layout
  are excluded from the scientific/runtime fingerprints.
- All six micro cases pass full scalar/bulk value, type and presence parity.
  Each of the **144 timed observations** checks presence counts and aliases
  afterward; the 120 warm observations have zero compilation/recompilation.
- Two initial gates found a captured variable in the new test helper and a
  missing explicit type bound causing PlantGeom method ambiguity. Both were
  corrected. MTG's final 6,157 passes remain valid on identical MTG source;
  PlantGeom's corrected source was rerun. Earlier partial counts are not added.
- Full package suites, a documentation-site build, physiological/light coupling
  and visual validation were not run locally. Hosted CI remains separate.

The conservative sum of owned child lifetimes through confirmed cleanup is
**1,103.30 / 1,200 s**, without deadline renewal. All five owned children are
stopped, with their guards and logs closed. The controller and user viewer are
preserved. See [verification](verification-summary.json),
[budget ledger](budget-ledger.json) and [stop proof](owned-stop-proof.json).

## Reproduce through Kaimon

[Provenance](provenance.json) records upstream commits, final source hashes and
environment hashes. Baseline pins are AMAPSim `b09fff4`, MTG `69a5103`, PSE
`88c0bbf`, PlantGeom `e0c8d78`; candidates are MTG `fd3c17d` and PlantGeom
`c0018cb`. Prepare disposable environments with the same AMAPSim/PSE source and
the appropriate pair of MTG/PlantGeom revisions. Verify loaded paths before
running separate bounded Kaimon sessions.

```julia
ENV["AMAPSIM_MTG_WRITE_OUTPUT"] = "/tmp/my-mtg-write-measurements"
mkpath(ENV["AMAPSIM_MTG_WRITE_OUTPUT"])
include("/path/to/this/folder/microreplay.jl")
MTGBulkWriteMicroReplay.run!("my-arm")
include("/path/to/this/folder/measure.jl")
OrganRegistryBenchmark.run("my-arm"; repetitions=3)
```

The drivers preserve the executed functions; only output/control-path selection
and a macOS CPU-clock guard are adapted. Pinned controls use Julia 1.13.1; changing
Julia versions requires regenerating baseline controls before comparing arms.
