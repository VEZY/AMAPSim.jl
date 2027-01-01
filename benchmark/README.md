# AMAPSim benchmarks

This workspace measures performance without adding BenchmarkTools to the
AMAPSim package. Resolve registered dependencies once from the package root,
then run it through a Kaimon session connected to `benchmark/`:

```sh
julia --project=benchmark -e 'using Pkg; Pkg.develop(PackageSpec(path=pwd())); Pkg.instantiate()'
```

The repository declares `benchmark/` as a Julia workspace project, so recent
Julia versions use the root workspace manifest. AMAPSim itself is the only
local source; PlantSimEngine 0.16 and PlantGeom 0.21.1 resolve from General.
Use `dev/setup.jl --core-only --benchmark` only when intentionally testing
reviewed sibling checkouts, and retain their resolved revisions in the report.

Source records identify local Git commits or registered Git tree hashes with
`revision_kind`. Registered sources count as clean only when hashing their
installed files reproduces the expected tree hash; modified installations are
recorded as dirty and fail comparisons requiring clean sources.

Run the standard smoke test from the benchmark environment. It covers the
event queue, minimal topology construction, a native two-plant scene and a
deterministic scene that emits two branches. The provenance check expects
the active environment's manifest to be available as `Manifest.toml`.

```julia
include("benchmarks.jl")
AMAPSimBenchmarks.main(String[])
```

Passing version-2 `.fpa` paths also benchmarks parameter parsing, model
construction, growth, geometry, output materialization and coordinated
plants. Use files whose events respect a shared, nondecreasing clock.
The historical files `mod_Rauh.fpa` and `merisier.fpa` under
`test/fixtures/native_originals` can schedule an immediate organ before
the event that emitted it. The [coordinator rejects this sequence](../docs/src/91-legacy-boundaries.md).
For these two files, measure one plant at a time in the same session.

```julia
using AMAPSim, BenchmarkTools
folder = joinpath(pkgdir(AMAPSim), "test", "fixtures", "native_originals")
for file in ("merisier.fpa", "mod_Rauh.fpa")
    parameters = read_parameters(joinpath(folder, file))
    trial = @benchmark AMAPSimBenchmarks._single_plant($parameters, 1) evals=1
    println(file, "  ", median(trial))
end
```

This benchmark helper creates a fresh plant for each sample and runs
one step at seed 1. It excludes file parsing and geometry reconstruction.

The Task 13 coffee-Leaf cases are deliberately opt-in so their horizon-3
fixtures do not expand the ordinary benchmark smoke. In the Kaimon-controlled
`benchmark/` session, enable them before reading the configuration:

```julia
ENV["AMAPSIM_BENCHMARK_COFFEE_LEAF"] = "true"
include("benchmarks.jl")
AMAPSimBenchmarks.main()
```

This adds four named workloads:

- `coffee_leaf/topology_growth` grows the deterministic horizon-3 topology while
  the declared foliar program emits native Leaves through ordinary development;
- `coffee_leaf/finalization` applies deterministic coffee traits, dimensions,
  lifecycle state, and secondary growth to those existing Leaves;
- `coffee_leaf/geometry_construction` reconstructs the complete coffee geometry
  with native Leaves as geometry owners; and
- `coffee_leaf/lifecycle_continuation` advances a fresh horizon-1 simulation to
  horizon 3 through the ordinary PlantSimEngine lifecycle.

The flag is `false` by default, including in the reusable CI smoke. The coffee
report records its horizon, seed, validated raw/effective organ-symbol mapping,
program-axis counts, native-Leaf/PSE identity, geometry-owner counts, lifecycle
deltas, and binding state so a faster but different workload cannot pass as a
performance improvement.

The following environment variables control the run:

| Variable | Default | Meaning |
| --- | ---: | --- |
| `AMAPSIM_BENCHMARK_STEPS` | `1` | PlantSimEngine execution steps per full case |
| `AMAPSIM_BENCHMARK_PLANTS` | `2` | Plants in the coordinated scene case |
| `AMAPSIM_BENCHMARK_QUEUE_EVENTS` | `1000` | Events scheduled and drained in the queue case |
| `AMAPSIM_BENCHMARK_SECONDS` | `1.0` | Maximum sampling time per benchmark |
| `AMAPSIM_BENCHMARK_SAMPLES` | `3` | Maximum samples per benchmark |
| `AMAPSIM_BENCHMARK_COFFEE_LEAF` | `false` | Enable the four deterministic Task 13 coffee-Leaf workloads |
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
machine, sampling configuration, dependency manifest, parameter hashes,
deterministic workloads, and benchmark names are comparable. Source signatures
must also be identical unless the schema-2 budget declares the exact baseline
and candidate revisions. It never supplies a default tolerance. A budget must
pin the exact baseline report hash, cite its review, state whether clean source
trees are required, declare every source transition, and name every enforced
limit:

```toml
schema_version = 2
baseline_report_sha256 = "0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef"
review_reference = "performance-budget-review-1"

[comparability]
require_clean_sources = true

[comparability.source_transitions.PlantSimEngine]
baseline_revision = "1111111111111111111111111111111111111111"
candidate_revision = "2222222222222222222222222222222222222222"

[benchmarks."single_plant/Merisier"]
max_time_ratio = 1.10
max_memory_ratio = 1.05
max_allocations_ratio = 1.05
```

The values above illustrate the schema only; they are not approved AMAPSim
thresholds. Use `source_transitions = {}` under `[comparability]` when all four
source signatures are identical. A transition may name `AMAPSim`,
`MultiScaleTreeGraph`, `PlantGeom`, or `PlantSimEngine`. It changes only the Git
revision: package version, source state, and manifest hash must remain equal,
and both declared revisions must come from clean trees. Absolute
`max_time_ns`, `max_memory_bytes`, and `max_allocations` limits are also
supported. Unknown keys, a changed baseline hash, an undeclared or incorrectly
pinned transition, dirty transition endpoints, or any provenance or workload
mismatch are hard errors rather than failed performance checks.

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

Only `main` and `compare_report_files` produce file-backed comparison evidence.
They read each input once, then hash and parse that same in-memory byte
snapshot. The lower-level `compare_reports` helper is internal: it trusts the
three supplied SHA-256 values and therefore must not be used to claim that a
dictionary came from particular file bytes.

The return code is `0` only when every declared limit passes and `1` when the
reports are comparable but at least one limit fails. The schema-2 comparison
records the exact budget SHA-256 and the normalized baseline and candidate
signatures for every declared transition. A normalized signature contains only
`version`, `revision`, and `state`; checkout-local paths remain in the input
reports and are deliberately excluded from transition evidence. Setting the
`require_clean_sources` option to `false` is available for explicitly reviewed
local diagnostics with otherwise identical source signatures. It does not
authorize clean-to-dirty changes or dirty transition endpoints, and such a
result is not release evidence.

Do not approve a threshold until repeated baselines justify it, and never
optimize by changing event ordering, random draws, topology, or retained
outputs.

## Accepted Task 13 v3 diagnostic boundary

The Task 13 review accepts candidate v3 based on the comparable local A/v3
measurements. Relative to candidate A, geometry construction used 653 more
allocations (`+0.034%`) and `3.67%` more allocated bytes, while finalization's
median runtime was `6.27%` higher. These bounded microbenchmark differences are
accepted compromises.

Across the complete pipeline, v3 was approximately `18.15%` faster, performed
1,029,759 fewer allocations (about 1.03 million), and allocated `0.12%` more
bytes than A. This complete-pipeline signal takes precedence over forcing
microbenchmark parity. No production change is required solely to remove the
accepted microbenchmark differences.

These figures are directional single-machine diagnostics, not replicated
statistical estimates or causal evidence. They are not general regression
thresholds. Reopen Task 13 performance only if evidence reveals a leak or a
material complete-pipeline regression.

## Bounded PERF-3 geometry comparison

`perf3_geometry.jl` compares reconstruction against the pinned `9c53fb1`
reference on Rauh and Merisier, with exact unrounded geometry and complete RNG
checks. Run it through Kaimon-controlled children with enforced process timers.
The dated [protocol and evidence](https://github.com/VEZY/AMAPSim.jl/blob/2e78149f6cd22788abcca06362828d3e2e8b4b37/dev/evidence/perf3-geometry-2026-10-22/README.md)
record the actual launch flags, caps and results.

First use `--compile=yes -O0 --inline=no` in the optional
`examples/interactive_growth` environment, with a 180-second process cap:

```julia
using AMAPSim
include(joinpath(pkgdir(AMAPSim), "benchmark", "perf3_geometry.jl"))
AMAPSimPerf3Geometry.prepare_inputs(; output="/absolute/path/frozen-inputs.bin")
```

Then use a fresh `--compile=yes -O2` child, with inlining and a 420-second cap:

```julia
using AMAPSim
include(joinpath(pkgdir(AMAPSim), "benchmark", "perf3_geometry.jl"))
AMAPSimPerf3Geometry.run_comparison(;
    baseline_source=joinpath(pkgdir(AMAPSim), "benchmark", "fixtures", "baseline-reconstruction.jl"),
    prepared_inputs="/absolute/path/frozen-inputs.bin",
    output="/absolute/path/comparison.toml",
    samples=3, soft_seconds=360.0, hard_seconds=420.0,
)
```

Use one Julia/GC/BLAS thread and unchanged source files until the children close.
Each call receives a fresh copy and `Xoshiro(0)`; the first pair at every horizon
primes the implementations and is excluded from warm summaries. Geometry
timers exclude copying, exact validation and mesh materialization. This driver
does not measure display or complete interactive frame latency.

To isolate a later optimization, pass the saved pre-change source together with
its exact commit and SHA256 using `baseline_revision` and
`baseline_source_sha256`. The supplied digest is checked before reference
functions are installed. Defaults keep the original `9c53fb1` baseline; the
same three renamed functions and unchanged shared-helper checks apply.
See the [axial selection experiment](https://github.com/VEZY/AMAPSim.jl/blob/2e78149f6cd22788abcca06362828d3e2e8b4b37/dev/evidence/perf3-axial-2026-10-22/README.md)
for a later pinned reference and the separate local-mesh reuse experiment.

## Two growth steps on 25 Rubi coffee trees

Use a Kaimon session in the ecophysiology environment. Run from the repository
root. The CPU comparison needs no GPU driver.

```julia
include("examples/ecophysiology/coffee_carbon.jl")
include("benchmark/rubi_scene.jl")
cpu = RubiScene.growing()
```

For Metal, use an environment with Metal installed alongside the same packages.

```julia
import Metal, ArchimedLight, PlantSimEngine
device = Metal.MetalBackend()
projection = ArchimedLight.RasterGPUBackend(; backend=device, tile_size=1,
    max_hits_per_pixel=128, tile_face_capacity=128)
leaves = PlantSimEngine.GPU(device; strict=true)
metal = RubiScene.growing(projection, leaves; synchronize=Metal.synchronize)
```

Both paths start from seeds, grow for two hours and check the same organs,
light and carbon budgets. Each pair compares `incremental=false` with
`incremental=true`, holding growth scheduling sequential in both runs.
The benchmark excludes the
isolated control and competition report. It warms up on one tree, alternates
the order and returns three paired trials. Compare the medians of
`r.rebuild.second_s` and `r.incremental.second_s` over the trials. The first
hour includes establishment. The second includes another growth step.
`establishment_s` measures tree construction within the first hour.
For incremental runs, the second hour's `exchange_s` includes the optical
scene update (`refresh_s`), the light and leaf calculations (`solve_s`) and
the extraction of leaf and bud records (`readout_s`). The last two counters
are `nothing` when the coupled model is rebuilt at each step.
A change in geometry triggers a fresh
light projection. With PlantGeom's `refresh_scene`, the simulator copies
unchanged mesh blocks and materializes only new or modified geometries.

To isolate the mesh assembly cost, keep the same evolving MTG and coupled
model in both runs. This comparison requires a PlantGeom checkout providing
`refresh_scene`. Earlier versions use full assembly for regular simulations.

```julia
cpu_mesh = RubiScene.growing(; mesh_only=true, repeats=5)
metal_mesh = RubiScene.growing(projection, leaves; mesh_only=true, repeats=5,
    synchronize=Metal.synchronize)
```

In this comparison `rebuild` calls `prepare_scene` on the updated MTG and
`incremental` calls `refresh_scene`. Compare the paired `second_s` times for
end-to-end changes and `refresh_s` for the shared scene update alone.

### Compare sequential and threaded growth

Run the following in a multi-threaded Kaimon session with the same setup as
above. The plantation uses CPU threads for establishment and growth by default. To reproduce
the sequential reference, call `CoffeeCarbon.run_plantation(threaded_growth=false)`.

```julia
using Statistics
cpu_growth = RubiScene.growth_scaling(; repeats=5)
metal_growth = RubiScene.growth_scaling(projection, leaves;
    repeats=5, synchronize=Metal.synchronize)

for trials in (cpu_growth, metal_growth)
    establishment = median(r.serial.establishment_s / r.threaded.establishment_s for r in trials)
    growth = median(r.serial.growth_total_s / r.threaded.growth_total_s for r in trials)
    elapsed = median(r.serial.total_s / r.threaded.total_s for r in trials)
    @show establishment growth elapsed
end
```

Both runs retain the optical scene between hours and use the same light and
leaf exchange backends. Each tree grows after the shared light calculation
finishes. Its position in the planting grid determines the order of its outputs.
The warm-up uses four trees so both scheduling paths run before timing.
`growth_total_s` sums both growth phases, while `growth_s` covers the second
one. `total_s` includes establishment and both complete hours. The ratios
above compare paired times, with values greater than one indicating a speedup.
