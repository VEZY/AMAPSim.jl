# [Performance validation](@id performance-validation)

AMAPSim keeps performance measurement separate from correctness tests. The
package tests define botanical behavior, event ordering, random-draw use,
topology, and output schemas. A faster implementation is acceptable only when
those contracts remain unchanged.

## Benchmark workspace

`benchmark/Project.toml` is a workspace project, so BenchmarkTools does not
become a dependency of AMAPSim itself. The benchmark suite always measures:

- scheduling and draining a deterministic event queue;
- construction of the minimal AMAPSim topology.

Resolve the benchmark environment from the package root before opening its
Kaimon session:

```sh
julia --project=benchmark -e 'using Pkg; Pkg.develop(PackageSpec(path=pwd())); Pkg.instantiate()'
```

Recent Julia versions share the root workspace manifest. AMAPSim itself is
the only local source; the normal benchmark uses registered dependencies.
The optional `dev/setup.jl --core-only --benchmark` workflow is reserved for
comparisons involving reviewed sibling checkouts.

## Native coffee-Leaf development

The horizon-3 coffee workloads are opt-in so the default benchmark and reusable
CI smoke remain bounded. Start or connect the Julia process through Kaimon with
the `benchmark/` project active, then enable the cases before constructing the
benchmark configuration:

```julia
using AMAPSim
ENV["AMAPSIM_BENCHMARK_COFFEE_LEAF"] = "true"
include(joinpath(pkgdir(AMAPSim), "benchmark", "benchmarks.jl"))
AMAPSimBenchmarks.main()
```

`AMAPSIM_BENCHMARK_COFFEE_LEAF` defaults to `false`. When enabled, it adds four
separate measurements:

- `coffee_leaf/topology_growth` for deterministic topology generation;
- `coffee_leaf/finalization` for deterministic traits, dimensions, lifecycle
  state, and secondary growth on the Leaves already emitted by development;
- `coffee_leaf/geometry_construction` for the complete coffee reconstruction
  with Leaf-owned geometry; and
- `coffee_leaf/lifecycle_continuation` for advancing a fresh horizon-1
  simulation to horizon 3 through the ordinary PlantSimEngine lifecycle.

Their deterministic metadata records the coffee horizon, seed, validated
raw-to-effective organ-symbol mapping, developmental-program axis counts,
native-Leaf/PlantSimEngine identity, geometry-owner counts, lifecycle deltas,
and binding state. The topology case measures the ordinary event in which the
validated foliar program emits a `Leaf`; subsequent cases consume that already
registered canonical node.

Compare timings and allocations only on the same machine, Julia version,
thread count, dependency graph, and normalized botanical workload.

!!! note "Accepted Task 13 v3 boundary"
    The reviewed local A/v3 comparison accepts candidate v3. Relative to A,
    geometry construction used 653 more allocations (`+0.034%`) and `3.67%`
    more allocated bytes, while finalization's median runtime was `6.27%`
    higher. These bounded microbenchmark differences are accepted compromises.

    Across the complete pipeline, v3 was approximately `18.15%` faster,
    performed 1,029,759 fewer allocations (about 1.03 million), and allocated
    `0.12%` more bytes than A. The complete-pipeline signal takes precedence;
    no production change is required solely to force microbenchmark parity.

    These single-machine results are directional diagnostics, not replicated
    statistical estimates or causal evidence. They do not by themselves
    establish release readiness or a general regression threshold. Reopen
    Task 13 performance only if evidence reveals a leak or a material
    complete-pipeline regression.

Supplying one or more version-2 `.fpa` files adds separate measurements for
parameter parsing, parameter-aware model construction, a single-plant run, a
coordinated multi-plant run, geometry reconstruction, and snapshot and summary
materialization. Authentic parameter files may remain outside the repository:

```julia
include(joinpath(pkgdir(AMAPSim), "benchmark", "benchmarks.jl"))
AMAPSimBenchmarks.main([
    "/path/to/mod_Rauh.fpa",
    "/path/to/merisier.fpa",
])
```

Start or connect the Julia process through Kaimon with the `benchmark/`
project active. See `benchmark/README.md` for the environment variables that
set step, plant, event, sampling, and output limits.

## Continuous-integration smoke

The reusable benchmark workflow runs the deterministic queue and minimal-
topology cases with small sampling limits, validates the schema-1 report, and
archives it with the complete resolved benchmark environment. This is a clean-
checkout harness check, not a performance acceptance test. It contains no
runtime, allocation, or memory budget, and its report must not be promoted to a
release baseline merely because the workflow is green.

## Reports and comparisons

The suite emits schema-1 TOML containing median runtime, allocated bytes, and
allocation counts for each named case. Deterministic workload metadata adds
node, plant, axis, internode, and processed-event counts where they apply. The
report also records Julia, platform, CPU, thread, package versions, Git
revisions and source state, the active manifest hash, workload sizes, and the
path and SHA-256 digest of every parameter file. Treat each report as a
machine-specific baseline rather than a portable expected result.

`benchmark/compare_reports.jl` applies an explicit schema-2 reviewed-budget
TOML to a baseline and candidate report. The budget pins the baseline SHA-256,
records a review reference, declares only named relative or absolute limits,
and lists every accepted source transition as an exact baseline/candidate Git
revision pair. Undeclared revisions must remain identical for AMAPSim,
MultiScaleTreeGraph, PlantGeom, and PlantSimEngine. A declared transition may
change only the revision: its endpoints must be clean and its package version
and dependency manifest must remain unchanged.

The comparator continues to reject changed machine or sampling metadata,
parameter hashes, workload counts, and benchmark sets. It also rejects dirty
sources when the budget requires clean checkouts. The schema-2 result records
the budget SHA-256 and normalized source-transition signatures, so the reviewed
policy remains tied to the comparison artifact. Those normalized signatures
contain `version`, `revision`, and `state`, but omit checkout-local paths.

Only the file entry points `compare_report_files` and `main` are evidence
boundaries: each input is read once, then hashed and parsed from the same byte
snapshot. The lower-level `compare_reports` helper is internal and trusts its
supplied hashes. A provenance mismatch is therefore an invalid comparison, not
a performance failure. See `benchmark/README.md` for the complete TOML schema
and the explicitly non-release boundary of same-signature dirty diagnostics.

No threshold is built into the repository. Establish repeated baselines before
approving a regression budget, then keep that budget fixed while evaluating the
candidate. Longer realistic cases belong after correctness tests and outside
ordinary package tests; small allocation-stable kernels may later receive
focused development gates once their natural variability is measured. The
complete schema and Kaimon invocation are documented in `benchmark/README.md`.

## Current local baseline

The 2026-08-06 development baseline uses one architecture step, two coordinated
plants, 1,000 queue events, three samples per complete-suite run, and the
authentic Rauh and Merisier parameter files recorded by path and SHA-256 in the
report. Two warmed complete-suite runs identified repeated geometry-position
scope counting as the dominant Merisier architecture allocation source.

Caching each invariant count for the duration of one axis-dimension refresh
preserves the topology, event order, and random stream while reducing the
measured medians as follows:

| Case | Before | After | Allocations before | Allocations after |
| --- | ---: | ---: | ---: | ---: |
| Merisier, one plant | 3.38-3.43 s | 2.17-2.61 s | 29.30 million | 12.58 million |
| Merisier, two coordinated plants | 7.68-7.70 s | 5.10-5.96 s | 60.98 million | 26.08 million |

These are local diagnostic baselines, not accepted regression thresholds. The
allocation reduction is repeatable; timing remains sensitive to machine load,
compilation state, and garbage collection and must be remeasured on a proposed
release runner before setting a budget.

Performance work must not change event priority, equal-time ordering, random
number consumption, retained topology, requested geometry, or output content.
Optional legacy topology simplification should be benchmarked and validated as
an explicit representation mode, not enabled silently as an optimization.
