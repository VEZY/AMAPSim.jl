# Runtime architecture investigation — 2026-10-27

The retained change stores five parameter records by reference with all 22 field bindings declared `const`. Constructors, numerical kernels, parameter values and native geometric bookkeeping are unchanged. Array payloads retain their previous shallow aliases and mutability. Record identity is now reference identity; field rebinding remains rejected.

## Paired ordinary-dependency confirmation

Both arms use the same Julia driver, physical FPA inputs, seed 1, Julia 1.13.1/O2, one default thread and one GC thread. PSE is unmodified main `91317b622ff051de39791598640c288671a95151`; MTG is unmodified master `91115265ed80083b8e223341da9c7708caa20e63`. The baseline source differs only in `src/parameters/types.jl`, restored byte-for-byte from `d8375cf`. No prototype dependency API is required for the retained gain.

Times include parsing, initialization and complete growth. Warm figures are medians of two observations after first use, with zero compilation/recompilation counters. Allocations are cumulative traffic in decimal GB, **not peak memory/RSS**. Explicit GC and fingerprints are outside clocks. This measures architecture and existing native dimension/frame bookkeeping; mesh reconstruction, rendering, light and physiology are outside scope.

| Case | Before (s) | After (s) | Before allocations (GB) | After allocations (GB) | Speedup |
| --- | ---: | ---: | ---: | ---: | ---: |
| Rauh 8 (81,613 nodes) | 15.671 | 10.544 | 16.452 | 4.073 | 1.49x |
| Merisier 6 (7,667 nodes) | 0.887 | 0.495 | 0.906 | 0.255 | 1.79x |

The gain is useful but does not achieve the requested two orders of magnitude. `ordinary-baseline-*.toml` and `confirmation.toml` retain all phase/compilation/GC/allocation observations, including first use. Those first observations are not a controlled package cold-start comparison: helper warming and package caches differ. No direct C++ timing was repeated in this investigation.

## What was tested and retained

The broader experiment tested cached axis neighborhoods/scopes, full source-backed status sharing, an indexed topology exposed through MTG views with ordinary MTG projection charged, selective runtime status variables, parameter wrappers, and reference aggregates. The cache gave no consistent gain; the compact topology and full sharing were not consistently faster. Parameter representation gave the largest allocation reduction. Five reference records with constant fields replace the wrapper machinery with a smaller production change.

The cached-axis code, arena, wrapper types and their production hooks were removed from the current tree. The complete experimental implementation is reproducible at AMAPSim commit `48d087c` with PSE `56d0913` and MTG `a2c7b58`. Raw exploratory results are in `exploration.toml`, `mutable-aggregate-experiment.toml` and `constant-record-experiment.toml`; they are separate from the paired ordinary-dependency confirmation.

The ordinary AMAPSim architecture source is byte-identical to `d8375cf`. MTG and PSE remain the production interfaces. Their optional experimental capabilities are isolated in draft [MTG #111](https://github.com/VEZY/MultiScaleTreeGraph.jl/pull/111) and [PSE #232](https://github.com/VirtualPlantLab/PlantSimEngine.jl/pull/232). PSE's draft depends on the unregistered MTG API and pins it for CI. Base-workflow benchmark jobs cannot use this branch's pin and currently fail loading `AbstractMTGNode`; these are deferred dependency checks, not successful performance comparisons. A downstream Aqua compatibility issue from the temporary pin was corrected on the PSE branch.

## Validation and limits

- The complete maintained AMAPSim suite printed **25,611 passing assertions and 44 Broken/skip cases**, without failed/error columns. After that successful summary, the temporary harness failed restoring KaimonGate's custom stdout. `amap-tests-summary.txt` and `amap-validation.json` record this distinction.
- The 883 new parameter assertions were rerun successfully without redirection. They cover all field-binding rejections, Float32/BigFloat payloads, shallow aliases, legacy-index identity and canonical FPA serialization.
- In a fresh Kaimon process, the complete MTG suite passed 894 assertions; PSE's new source-backed/history/removal tests plus six existing regression files passed 739. See `upstream-validation.toml`.
- Every completed performance sample checks exact scientific attributes and topology/child order, bud states, developmental-site and branching records, event traces and pending event records, development time/count, PSE registry and the complete serialized plant RNG against the immutable control.
- The fingerprint does **not** cover all scheduler control counters/process mappings, queue internals, `last_event_id` or every private/cache field. Historical raw files name the enumerated predicate `complete_state_rng_equal`; this is not full private-state equality. The retained driver uses `measured_state_rng_equal`.
- Timed processes were separate, bounded Kaimon children; the user's viewer was left running. The first ordinary control process reached its lifetime guard after completing Rauh, so Merisier was measured separately. Only complete samples are retained.

## Reproduce through Kaimon

Start a fresh controlled session in the benchmark environment, develop the desired source checkout and the dependency versions above, and set an external deadline. Keep the control inputs/reference file fixed:

```julia
include(joinpath(pkgdir(AMAPSim), "benchmark", "parameter_layout_benchmark.jl"))
ParameterLayoutBenchmark.run(
    output="/tmp/parameter-layout-check.toml",
    reference=joinpath(pkgdir(AMAPSim), "dev", "evidence",
        "runtime-architecture-2026-10-27", "exploration.toml"),
    repetitions=2,
)
```

Source/input hashes and precise comparison scope are in `provenance.json`. Loading the changed record layouts requires a fresh Julia process.
