# Ordered organ-creation prototype — 2026-10-28

The prototype works and preserves the tested states and RNG. It demonstrates
**no whole-growth speedup**. On 2026-10-28, the user requested closure of
[PlantSimEngine PR #238](https://github.com/VirtualPlantLab/PlantSimEngine.jl/pull/238).
The PR is closed without merging; AMAPSim's default runtime remains unchanged.

PSE adds `add_organs!(runtime, specifications::Tuple)`. Ordered specifications
use an existing parent or `OrganParent(i)` for an earlier newborn. Results
retain `(; node, status)`: the physical node stays usable when a later callback
replaces the earlier status. Each birth completes callbacks, registration and
lifecycle recording before the next. An error retains the completed prefix.

[amapsim-integration.patch](amapsim-integration.patch) is the isolated AMAPSim
integration, against `eb201d8`. It groups `GrowthCycle → Zone` and the
`Axis → AnnualShoot` pairs in both branch materializers. The bearer write and
Bud creation keep their original positions. No RNG operation is added.

## Measurements

| Case | Original CPU s | Refactored PSE, scalar AMAPSim s | Grouped CPU s | Original → grouped allocated MB |
| --- | ---: | ---: | ---: | ---: |
| Merisier 6 | 0.257259 | 0.255989 | 0.266643 | 150.385 → 151.975 |
| Rauh 8 | 4.856301 | 5.331712 | 4.992997 | 2254.638 → 2286.556 |

Each arm uses one excluded first observation and three warm observations per
case, in fresh Kaimon-controlled processes. All 18 warm observations have zero
compilation/recompilation. The third arm distinguishes grouping from scalar
kernel refactoring. See [the full median table](primary-three-arm-table.md),
[comparison including first use](primary-three-arm-summary.json), and the three
raw `*-measurements.toml` files.

An unrelated Julia process used about one CPU core during the candidate arms.
It was preserved. These timings are diagnostic: they establish no causal
speedup or regression. Allocated bytes increase about 1–1.4%; they measure
cumulative allocation traffic, not peak memory. No new C++ timing was run.

The clock includes complete architecture growth, native dimension/frame
bookkeeping, organ creation/removal and final PSE runtime refresh. Parsing,
initialization, explicit GC, fingerprints and counts are outside it. Automatic
GC is included. Mesh, light, physiology and rendering are outside scope.
First growth follows package loading; it is not full cold startup. Merisier
runs before Rauh and can compile shared methods. Compilation accounting is
contained in elapsed time and is reported separately, not added to it.

The grouped path was exercised in a separate diagnostic after timing:

| Case | Live nodes | Two-entry groups | Grouped births |
| --- | ---: | ---: | ---: |
| Merisier 6 | 7,667 | 2,102 | 4,204 |
| Rauh 8 | 81,613 | 35,214 | 70,428 |

Grouping shares runtime setup and retains source nodes. MTG insertion, Status
construction, registry updates and lifecycle publication still occur per
organ. This prototype therefore does not remove most creation work. These
measurements do not justify enabling it as a performance optimization.

## Validation and budget

- **26 complete growth runs and six additional 0.25 continuations** match the
  exact scientific topology/child order/attributes, botanical state and
  ledgers, registry, semantic event queue and full serialized RNG controls.
  Two growth runs are usage diagnostics, excluded from timing medians. The
  fingerprint contract excludes private caches and heap layout.
- **1,385 disjoint focused PSE assertions pass.** The corrected grouped and
  stabilization prefix was rerun: 866 pass, including 106 grouped-creation
  assertions. The other four unchanged scalar regression files contributed
  519 passes on the same production source.
- The initial focused gate recorded one 128-byte selector allocation failure.
  Its warmup used `Symbol`, while its measurement used `ObjectId`. Isolated
  84-case baseline and refactored probes both returned zero, so the original
  context-dependent failure was not reproduced there. Warming the measured
  `ObjectId` signature keeps the strict zero-byte threshold and passes the
  original grouped/stabilization prefix. The initial result is retained in
  [pse-final-focused-summary.json](pse-final-focused-summary.json).
- The exact new offline documentation example passes, including physical
  parent and model-status identity assertions.
- Complete PSE/AMAPSim suites, complete coupled histories/FPA physiology,
  larger cases and a complete documentation-site build were not run locally.

The fixed heavy-runtime cap was 1,800 s. The conservative child-lifetime bound
is **1,770.8 s**, with no guard renewal. All eight owned children are stopped,
with logs and guards closed. The controller, user viewer, pre-existing roadmap
edit and unrelated concurrent benchmark work are preserved. See
[verification-summary.json](verification-summary.json) and
[budget-ledger.json](budget-ledger.json).

## Reproduce through Kaimon

Source and environment hashes are in [source-provenance.json](source-provenance.json).
Baseline AMAPSim is `eb201d8`, PSE `657a2a6`, MTG `c8004ed`; Julia 1.13.1/O2,
one compute and one interactive thread, one GC thread, no Revise. The recorded
environment files describe resolved dependencies; adapt their local paths in
a disposable project. Main AMAPSim source is left untouched.

PSE #231 and MTG #112 merged during this work. Their resulting main/master
trees, `88c0bbf` and `69a5103`, exactly match the measured prerequisite trees.
The prototype is published at PSE `e1a2493`; its merge of main changes ancestry
only and leaves the tested prototype tree unchanged.

1. Prepare a disposable baseline AMAPSim checkout and Kaimon project using the
   recorded sources/dependencies. Verify loaded paths before execution.
2. For the scalar-refactor arm, keep baseline AMAPSim and use PSE PR #238.
3. For the grouped arm, use PR #238 and apply `amapsim-integration.patch` to a
   second disposable AMAPSim copy. Keep the same FPA files and seed 1.
4. In each fresh Kaimon session, set an external deadline and run:

```julia
ENV["AMAPSIM_GROUPED_BENCHMARK_OUTPUT"] = "/tmp/my-grouped-comparison"
include("/path/to/this/folder/measure.jl")
OrganRegistryBenchmark.run("my-arm"; repetitions=3)
```

The published driver preserves the executed measurement/check functions.
Only output/control-path selection and a macOS CPU-clock guard are adapted.
Controls come from the existing immutable Status-assembly evidence. Use a
different label for each arm; exclude iteration zero when comparing medians.
Keep tests and the usage counter outside all timing samples.
