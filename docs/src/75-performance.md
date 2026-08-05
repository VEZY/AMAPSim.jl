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

## Reports and comparisons

The suite emits TOML containing median runtime, retained memory, and allocation
counts for each named case. Its metadata records Julia, platform, CPU, thread,
AMAPSim version, workload sizes, and the path and SHA-256 digest of every
parameter file. Treat each report as a machine-specific baseline rather than a
portable expected result.

Compare two reports only when their metadata and workload agree. Establish
repeated baselines before approving a regression threshold. Longer realistic
cases belong after correctness tests and outside ordinary package tests; small
allocation-stable kernels may later receive focused development gates once
their natural variability is measured.

Performance work must not change event priority, equal-time ordering, random
number consumption, retained topology, requested geometry, or output content.
Optional legacy topology simplification should be benchmarked and validated as
an explicit representation mode, not enabled silently as an optimization.
