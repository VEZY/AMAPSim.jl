# AMAPSim benchmarks

This workspace measures performance without adding BenchmarkTools to the
AMAPSim package. Provision its exact local dependency graph once from the
package root, then run it through a Kaimon session connected to `benchmark/`:

```sh
julia --project=. dev/setup.jl --core-only --benchmark
```

The repository declares `benchmark/` as a Julia workspace project, so it uses
the root workspace manifest. Its `[sources]` paths are therefore relative to
the package root rather than to `benchmark/Project.toml`. Re-run the setup
command after changing sibling checkouts; starting the benchmark project
without provisioning can otherwise reuse a stale ancestor manifest.

The suite always covers the event queue, minimal topology construction, native
two-plant scene compilation/execution, and compilation/execution of a
deterministic synthetic scene that emits two branches. Pass one or more
version-2 `.fpa` paths to add parameter parsing, model construction,
architecture execution, geometry reconstruction, and output materialization
for realistic cases:

```julia
include("benchmarks.jl")
AMAPSimBenchmarks.main([
    "/path/to/mod_Rauh.fpa",
    "/path/to/merisier.fpa",
])
```

The following environment variables control the run:

| Variable | Default | Meaning |
| --- | ---: | --- |
| `AMAPSIM_BENCHMARK_STEPS` | `1` | PlantSimEngine execution steps per full case |
| `AMAPSIM_BENCHMARK_PLANTS` | `2` | Plants in the coordinated scene case |
| `AMAPSIM_BENCHMARK_QUEUE_EVENTS` | `1000` | Events scheduled and drained in the queue case |
| `AMAPSIM_BENCHMARK_SECONDS` | `1.0` | Maximum sampling time per benchmark |
| `AMAPSIM_BENCHMARK_SAMPLES` | `3` | Maximum samples per benchmark |
| `AMAPSIM_BENCHMARK_OUTPUT` | unset | Optional TOML destination; otherwise print to standard output |

The schema-1 TOML report records Julia, platform, thread, package,
source-revision, source-state, active-manifest, parameter-path, and
parameter-hash metadata alongside median runtime, allocated bytes, allocation
counts, and deterministic node and processed-event counts for each applicable
workload. It is a machine-specific baseline, not a scientific regression
fixture.

The `native_scene/compile_*` cases isolate native definition lowering to
PlantSimEngine. Their `native_scene/run_*` counterparts construct a fresh
compiled model during benchmark setup, then measure only execution. The
branching case uses the repository's hashed immediate-branching fixture and
records the resulting axes, objects, and processed events so a faster but
botanically different workload cannot be mistaken for a performance gain.

## Continuous-integration smoke evidence

`ReusableBenchmarkTest.yml` provisions the benchmark graph, records the full
resolved environment, runs the deterministic event-queue, minimal-topology,
and native-scene cases, validates the report schema and provenance, and
archives both files. This proves that the benchmark harness is runnable from a
clean checkout. The smoke report is neither an approved baseline nor a
performance gate: CI applies no timing, allocation, or memory threshold.

## Compare a candidate with a reviewed budget

`compare_reports.jl` compares two schema-1 reports only after proving that the
machine, sampling configuration, dependency manifest and source revisions,
parameter hashes, deterministic workloads, and benchmark names are
comparable. It never supplies a default tolerance. A budget must pin the exact
baseline report hash, cite its review, state whether clean source trees are
required, and name every enforced limit:

```toml
schema_version = 1
baseline_report_sha256 = "0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef"
review_reference = "performance-budget-review-1"

[comparability]
require_clean_sources = true

[benchmarks."single_plant/Merisier"]
max_time_ratio = 1.10
max_memory_ratio = 1.05
max_allocations_ratio = 1.05
```

The values above illustrate the schema only; they are not approved AMAPSim
thresholds. Absolute `max_time_ns`, `max_memory_bytes`, and `max_allocations`
limits are also supported. Unknown keys, a changed baseline hash, dirty source
trees when cleanliness is required, or any provenance or workload mismatch
are hard errors rather than failed performance checks.

Run the comparison in the Kaimon-controlled benchmark session:

```julia
include("compare_reports.jl")
AMAPSimBenchmarkComparison.main([
    "/path/to/baseline.toml",
    "/path/to/candidate.toml",
    "/path/to/reviewed-budget.toml",
    "/path/to/comparison.toml",
])
```

The return code is `0` only when every declared limit passes and `1` when the
reports are comparable but at least one limit fails. Setting
`require_clean_sources = false` is available for explicitly reviewed local
diagnostics, but such a result is not release evidence.

Do not approve a threshold until repeated baselines justify it, and never
optimize by changing event ordering, random draws, topology, or retained
outputs.
