# AMAPSim C++ / Julia architecture timings

This small comparison measures ordinary architecture generation on the same
Apple M3 / macOS ARM64 host. On the large completed Rauh case, the current Julia
implementation takes **122.60 s**, versus **6.291 s** for the historical C++
engine: approximately **19.5 times longer**, with closely matched output sizes.
This cost exists without ArchimedLight or PlantBiophysics.

## Results

Growth times exclude Julia compilation. C++ values are medians of three fresh
processes; each completed Julia case has one fresh-state warm repetition after
priming. All accepted warm Julia phase counters are zero for compilation and
recompilation. This is an order-of-magnitude diagnostic, not a statistical
performance qualification.

| Profile / virtual stage | C++ products | Julia internodes | C++ growth | Julia warm growth | Julia / C++ |
|:--|--:|--:|--:|--:|--:|
| Rauh 3 | 774 | 772 | 3.456 ms | 325.05 ms | 94.1 |
| Merisier 3 | 296 | 161 | 0.761 ms | 52.71 ms | 69.3 |
| Rauh 14 | 50,464 | 50,501 | 6.291 s | 122.60 s | 19.5 |
| Merisier 20 | 75,420 | incomplete | 2.565 s | not available | not available |

Rauh 14 has **28,333 axes in both implementations**, including 4,104 nature-2
axes. Its product counts differ by only 0.0733%, making it the strongest workload
comparison here. Merisier 3 differs materially in output size, so its raw timing
ratio does not represent equal output. The same native seed is used within each
implementation, but their random generators differ; these are not shared-tape
parity runs.

The first small Julia growth calls took 121.49 s for Rauh and 79.50 s for Merisier,
with compilation counters of 120.90 s and 79.42 s. These calls are excluded from
the warm comparison. Loading the Julia probe/packages took 2.92 s separately.
The C++ executable was compiled once before measurements in 42.06 s.

For large Rauh, the warm Julia growth allocates **111.02 GB cumulatively
(103.40 GiB)** and spends approximately 36 s in garbage collection. Allocated
volume is not peak resident memory. This identifies an allocation/GC problem
worth profiling; it does not attribute the whole gap to a particular function.

## Scope and fairness

- C++: native Homebrew GCC 15.2, `-O2 -DNDEBUG`, no Docker or emulation in the
  measured runs, seed 1, `-S0 -s0` to disable both legacy simplifications.
- Julia: 1.13.1, `-O2 --compile=yes`, one default worker and one GC thread;
  Kaimon's control thread is separate. PlantSimEngine 0.15.1 resolves to the
  merged native-history correction used by the viewer.
- The unchanged authentic FPA hashes match in both engines. C++ is timed around
  `Scheduler::run_simulation()`. Julia is timed around
  `advance_to!(fresh_model, stage; outputs=:none)`.
- Parsing, topology initialization and Julia model construction have separate
  timers. C++ also records parsing/initialization plus growth. Counting, copied
  RNG previews, report I/O and GC before repetitions are outside growth clocks.
- Neither run performs explicit 3D reconstruction, mesh generation, light,
  physiology or file exports. C++ growth, initialization, deletion and pruning
  remain active with output observers disabled.
- Julia's ordinary path still retains its native multiscale MTG, event trace,
  developmental-site ledger and incremental dimensional bookkeeping. C++ defers
  full geometry to output/plugins. The result compares practical architecture
  implementations, not identical minimal topology kernels.
- C++ counts native realized `INTERNODE` elements, including simple products.
  Julia counts native `Internode` nodes, excluding its one initialization
  scaffold. Neither count uses the filtered legacy-visible MTG export.

The native build copies the historical sources into an external build folder.
It applies the two previously reviewed variadic numeric ABI fixes and a
Darwin-only `finite(double)` compatibility shim, plus timers and counters in
`gaspp.cpp`. No developmental rule, scheduler rule or RNG draw is changed.
All original C++ source hashes and Julia `src/` hashes remain unchanged.

## Bound and validation

The Kaimon child was controlled by a separate Kaimon parent with a **900 s total
process-lifetime ceiling**, preparation included, and a 180 s ceiling per
sample. The global guard terminated it during Merisier 20's first growth call.
There is no completed Julia growth timing, compilation counter or final count
for that case; no ratio is inferred from the interruption. The child is stopped,
its timers/log handles are closed, and the user's visualizer was untouched.

All C++ repetitions have identical structural counts. Every completed Julia
case repeats the same counts and a signature of counts, final horizon and a
copied RNG preview. The benchmark makes no stronger cross-language parity claim.

[results.json](results.json) contains all accepted samples, phase timings,
counts, provenance and the timeout receipt. [julia-raw.toml](julia-raw.toml)
preserves the original partial checkpoint verbatim. Its final `running` record
is the last checkpoint before termination, not an active process. Its two unused
Internode-Nature breakdown counters are invalid because the Nature attribute is
on the enclosing axis; they are excluded from the derived report and removed
from the shipped probe. Total internodes, axes, clocks and signatures used for
this comparison remain valid. No large rerun was made for an unused breakdown.

## Reproduce

Use [time_legacy_architecture.py](../../../benchmark/time_legacy_architecture.py)
with a local GCC-compatible native compiler and an external historical source:

```sh
python benchmark/time_legacy_architecture.py \
  --source-root /external/thevitisnew \
  --build-dir /tmp/amapsim-native-timing \
  --cxx /opt/homebrew/bin/g++-15 --profile rauh --stage 14
```

The builder reuses the reviewed source list/ABI repairs from the legacy tools,
verifies source and binary identity, refuses to overwrite existing case results,
and enforces process deadlines. Historical `gaspp` success returns 1; the runner
accepts it only with a valid completion record and the requested horizon.

Start/connect a Kaimon process using the resolved `examples/interactive_growth`
project, without opening its visualizer, and include
[architecture_comparison.jl](../../../benchmark/architecture_comparison.jl):

```julia
using AMAPSim
include(joinpath(pkgdir(AMAPSim), "benchmark", "architecture_comparison.jl"))
ArchitectureOrderOfMagnitude.run_case(:rauh, 14;
    output="/tmp/amapsim-julia-timing.toml",
    deadline_file="/tmp/amapsim-sample-deadline.txt")
```

Use a fresh output location and have the Kaimon parent enforce the written
sample deadline and a total deadline. Run C++ and Julia sequentially. Prime a
small case before the large one and retain compile counters; a package import
alone does not warm the architectural execution path. Julia timing fields
require Julia 1.11 or newer.
