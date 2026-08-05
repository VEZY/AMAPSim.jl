# AMAPSim benchmarks

This workspace measures performance without adding BenchmarkTools to the
AMAPSim package. Run it through a Kaimon session connected to `benchmark/`.
The suite always covers the event queue and minimal topology construction.
Pass one or more version-2 `.fpa` paths to add parameter parsing, model
construction, architecture execution, geometry reconstruction, and output
materialization for realistic cases:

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

The TOML report records Julia, platform, thread, package, parameter-path, and
parameter-hash metadata alongside median runtime, memory, and allocation
counts. It is a machine-specific baseline, not a scientific regression
fixture. Compare runs only when their metadata and requested workload match.
Do not add a performance threshold until repeated baselines justify one, and
never optimize by changing event ordering, random draws, topology, or retained
outputs.
