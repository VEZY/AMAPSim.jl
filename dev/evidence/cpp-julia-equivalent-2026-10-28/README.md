# Equivalent C++ / Julia simulation comparison — 28 October 2026

Both implementations produced the same deterministic developed plant and final analytic organ geometry in four qualified workloads. Including parsing, initialization/model construction, growth and final geometry, Julia took **10.3–14.0 times as long** as native C++. This removes the earlier comparison's deferred C++ geometry and unequal random trajectories. It remains a comparison of these implementations and their retained data structures.

The figures are medians of **seven fresh-state warm Julia observations and seven fresh native processes** per case, on the same Apple M3 / macOS ARM64 host. Every accepted Julia phase reports zero compilation and recompilation. The first observation per case is retained separately and excluded. Native executable compilation, Julia package loading/JIT, process startup/shutdown, explicit pre-sample GC, validation and report I/O are outside the clocks.

| Matched workload | C++ pipeline (ms) | Julia pipeline (ms) | Julia / C++ |
| --- | ---: | ---: | ---: |
| One axis, 32 internodes | 0.610 | 6.343 | 10.40x |
| One axis, 64 internodes | 0.922 | 11.784 | 12.78x |
| One axis, 256 internodes | 6.061 | 84.653 | 13.97x |
| Three axes, 34 internodes | 0.555 | 5.725 | 10.31x |

“Pipeline” is the sum of measured phases: FPA parsing, initialization, Julia model construction where applicable, architecture growth, and final geometry reconstruction. It is a warm computational pipeline measurement, not cold command-line latency. Native initialization includes argument handling and seeding; Julia initialization/model construction performs its corresponding topology and PSE setup. Stage 16/32/128 yields 32/64/256 internodes; the three-axis workload is measured at stage 0.75, before its known terminal growth-unit difference.

The growth/geometry breakdown shows why including C++ geometry matters. Each cell below is **C++ / Julia**, in milliseconds. The combined values are medians of within-sample phase sums, so they need not equal the sum of the two separate medians.

| Matched workload | Growth | Final geometry | Growth + geometry | Julia / C++ combined |
| --- | ---: | ---: | ---: | ---: |
| One axis, 32 internodes | 0.039 / 3.413 | 0.111 / 1.872 | 0.150 / 5.321 | 35.47x |
| One axis, 64 internodes | 0.091 / 7.892 | 0.354 / 2.905 | 0.447 / 10.850 | 24.27x |
| One axis, 256 internodes | 0.703 / 74.694 | 4.901 / 8.830 | 5.604 / 83.731 | 14.94x |
| Three axes, 34 internodes | 0.034 / 2.835 | 0.059 / 2.000 | 0.092 / 4.835 | 52.56x |

For the 256-internode case, the geometry phase is about 1.8x slower in Julia, whereas its architecture growth phase is about 106x slower. Therefore the measured gap cannot be explained solely by adding final geometry. These timings do not identify a language ceiling or isolate one causal bottleneck. Julia retains ordinary MTG/PSE ownership, registry/status objects, site ledgers, event history and incremental dimension bookkeeping. C++ retains its native structures and computes dimensions/placement during final geometry. Those are implementation costs of producing the requested outputs; no production shortcut or retention mode was introduced.

The requested deliverable is organ centerlines and dimensions with the normal geometry representations. C++ constructs analytic cone objects. Julia constructs its ordinary PlantGeom geometry instances using eight-sided, uncapped reference prototypes. Neither materializes transformed triangle meshes, renders, exports, or runs light or physiology. Equal endpoints/dimensions do not establish equal tessellation, leaf assets, or visualization work.

The comparator requires identical FPA content hashes, requested stage and seed, actual completed horizons, complete repeated-run equality, and seven accepted observations per implementation. Cross-language equality covers the rooted parent graph, bearer test rank, lateral-production index, persisted whorl slot, axis nature, initial physiological age, growth-unit/product/test counts and birth time. Raw traversal IDs are local: native traversal reverses siblings, so matching uses the persisted botanical whorl slot. There is no coordinate alignment, rescaling, fitting or geometry-based correspondence.

Every organ must be present on both sides, with its base, tip, length and two diameters satisfying the predeclared diagnostic bound `abs(Julia - C++) <= 1e-6 + 1e-6 * abs(C++)` in unchanged native model length units. All four final comparisons pass. Largest endpoint component residuals are approximately 1.76e-5 for the 256-internode axis and 2.48e-7 for the branched case; the relative bound accounts for the longer coordinate magnitude. Length and diameter maximum differences are approximately 1.49e-9 and 2.24e-10. This is output equivalence within a declared numerical tolerance, not bitwise equality or biological calibration.

Fresh Julia repetitions additionally match exact fingerprints of topology/child order and scientific attributes, bud/site/branch state, event trace, complete queue struct, registry, serialized RNG and analytic geometry rows. Geometry leaves the architecture RNG unchanged. Cross-language event traces and RNG bytes are not claimed identical. Source/native simplification rules are unchanged; C++ uses `-S0 -s0` and no per-event output observer. All C++ topology and geometry observations occur after the geometry clock, avoiding an extra tree traversal between growth and geometry. Julia's copied-RNG validation remains outside those phase clocks.

The authored inputs and exact field-by-field derivations are in [benchmark/fixtures/equivalent](../../../benchmark/fixtures/equivalent/derivation.json). Progression, dormancy and physiological increments are deterministic. The oblique branch plane avoids the known near-vertical numerical boundary. The global primary-angle header is 45 degrees in tilted inputs, but the effective initial-organ insertion profile is 30 degrees; this profile controls the observed placement. These small workloads are not Rauh/Merisier biological parameterizations, and their ratios must not be extrapolated to the earlier large Rauh comparison.

Earlier diagnostics remain explicit in [results.json](results.json) and the retained smoke comparisons. The long vertical axis failed the original strict endpoint bound; its timing ratio was not accepted. The capped branched case produced 46 C++ products versus 48 Julia products: historical C++ clamps an immediate child's first growth unit to the bearer's end, while this Julia case retains 16 rather than 15 products on each child. Changing stage 2 to 2.25 did not remove that difference. The accepted branched case stops at 0.75 before that terminal boundary. No tolerance was widened and no production behavior was changed to admit those failed cases. Early branch geometry diagnostics also used reversed sibling traversal, subsequently corrected by observing native persisted whorl slots.

The measured Julia source is AMAPSim `eb201d83e7f5f5b9eca305787792150e44b6c750`, PlantSimEngine `91317b622ff051de39791598640c288671a95151`, MultiScaleTreeGraph `8e2295112a1e00e37a23d85c59be1fd76d8881aa`, and registered PlantGeom 0.20.0 from the retained environment. Julia 1.13.1 uses `--threads=1,1 --gcthreads=1 --compile=yes -O2`, with one compute thread and a separate Kaimon control thread. The native build uses GCC 15.2, `-O2 -DNDEBUG`, reviewed historical numeric ABI repairs and the Darwin finite shim. Native compilation took 43.10 seconds, separately from simulation clocks. Both process-CPU and elapsed times are retained; combined CPU ratios agree closely with elapsed ratios.

A concurrent task edited live `src/models/architecture_development.jl` after the measured module was loaded. Revise was disabled. The initial hash inventory matches the recorded commits for every source file in all three local packages; the measured original file is retained under [initial-source](initial-source/AMAPSim/src/models/architecture_development.jl). This comparison did not alter that live edit. The final inventory returned to the original source hashes; [provenance-final.json](provenance-final.json) records this separately. These timings pin the loaded source above and do not measure any concurrent experimental version. The preexisting ROADMAP edit was also preserved. No production or dependency code was changed by this comparison.

[results.json](results.json) contains the phase medians, ranges, allocation traffic, numerical residuals and rejected diagnostics. [raw/](raw/) retains accepted source reports and comparator receipts. [cpp-build.json](cpp-build.json), [provenance-initial.json](provenance-initial.json), [source-drift.json](source-drift.json), [provenance-final.json](provenance-final.json), [plantgeom-source.json](plantgeom-source.json), [julia-environment.toml](julia-environment.toml) and [environment/](environment/) pin source/build/runtime context. Source report paths retain the original external execution locations; copied reports preserve their original bytes and hashes. The native source and executable remain external. Both benchmark-owned Kaimon sessions were shut down, with the lifetime guard and log handle closed; existing user sessions were untouched.

Reproduce with these source revisions in an isolated environment. Start/connect Julia through Kaimon; use one compute/GC thread and the flags above. The new reusable drivers are [equivalent_simulation.jl](../../../benchmark/equivalent_simulation.jl), [time_legacy_equivalent.py](../../../benchmark/time_legacy_equivalent.py), and [compare_equivalent.py](../../../benchmark/compare_equivalent.py). Use new result paths; existing results are never overwritten. The saved environment references local checkouts, so resolve those paths to the pinned revisions before rerunning.

```julia
include("/path/to/AMAPSim.jl/benchmark/equivalent_simulation.jl")
AMAPSimEquivalentSimulation.run_case(
    "/path/to/AMAPSim.jl/benchmark/fixtures/equivalent/unbranched-tilted.fpa", 128;
    output="/tmp/new-julia-128.toml", seed=7, samples=7,
)
```

```sh
python benchmark/time_legacy_equivalent.py \
  --source-root /external/amapsim/thevitisnew --build-dir /tmp/new-native-build \
  --cxx /opt/homebrew/bin/g++-15 \
  --input benchmark/fixtures/equivalent/unbranched-tilted.fpa \
  --stage 128 --seed 7 --repetitions 7 --output-dir /tmp/new-cpp-128
python benchmark/compare_equivalent.py \
  --cpp /tmp/new-cpp-128/result.json --julia /tmp/new-julia-128.toml \
  --minimum-native-samples 7 --minimum-warm-samples 7 \
  --output /tmp/new-comparison-128.json
```

Run C++ and Julia sequentially. The native runner enforces per-process deadlines. The recorded Julia process had a fixed 1,800-second Kaimon-parent lifetime guard; the harness checks its soft case deadline between samples. Comparator rejection checks cover malformed metrics, wrong horizons, changed/missing organs, and changed/missing/duplicate whorl slots. This is a bounded benchmark qualification, not a full AMAPSim regression or release qualification.
