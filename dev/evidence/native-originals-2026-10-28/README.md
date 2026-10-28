# Original FPA native-core qualification — 28 October 2026

The experimental native Julia engine meets the requested **at most 1.5x C++**
ceiling on all four qualified original-species workloads. The slowest relative
case is Merisier 6 at 1.159x. This changes the architecture of the computation,
rather than tuning individual generic graph/registry operations.

| Original case / requested horizon | Axes | Organs | Julia CPU ms | C++ CPU ms | Julia / C++ |
| --- | ---: | ---: | ---: | ---: | ---: |
| rauh8 | 10,186 | 16,387 | 204.452 | 364.726 | 0.560563 |
| rauh14 | 28,333 | 50,464 | 1462.086 | 6522.381 | 0.224164 |
| merisier6 | 637 | 2,334 | 17.547 | 15.134 | 1.159442 |
| merisier20 | 10,059 | 56,951 | 812.517 | 1798.451 | 0.451787 |

Seven fresh Julia simulations in a warmed Kaimon-controlled process and seven
fresh C++ executable processes are retained per case. Both CPU and wall ratios
pass. Every warm Julia sample has zero compilation and recompilation; no JIT
time was subtracted from measured runtime. First observations and their cold
compilation are retained separately in the raw reports. Package loading and
process startup are outside these warm figures.

Each timed target includes fresh growth-table compilation, source-precision
geometry-table compilation, RNG allocation/seeding, arena/queue initialization,
complete scheduled growth and retained analytic geometry. Preparation of the
geometry draws is inside the geometry clock. C++ subtracts only its measured
`AxisReference::readAxis` parse scope; CLI/file-open setup outside that scope
remains charged. Parsing, export, validation, hashing and explicit pre-sample
GC are separate on both sides. No triangle tessellation, rendering, light or
physiology is included. Julia still records its per-event trace inside the
measured growth phase.

| Original case | Julia setup CPU ms | Growth CPU ms | Geometry CPU ms | Target allocated MB |
| --- | ---: | ---: | ---: | ---: |
| rauh8 | 0.580 | 197.780 | 6.114 | 149.154 |
| rauh14 | 0.629 | 1431.661 | 28.258 | 839.380 |
| merisier6 | 1.010 | 15.828 | 0.717 | 12.024 |
| merisier20 | 1.013 | 780.723 | 29.302 | 501.533 |

Phase values are medians individually; their sum need not equal the median of
the complete per-sample target. Allocation totals are cumulative allocated
bytes, not resident or retained memory. Allocations remain an improvement
opportunity, but no further small optimization is needed to satisfy this gate.

## Equivalent scientific work

Both inputs are byte-exact historical species FPAs, including original line
endings. The old Merisier mechanism fixture is a modified input and is excluded
from this acceptance. Native seed-1 sampling reproduces the observed LP64 C++
generator/discrete-law policy; a seed alone would not establish equivalence.

All shared axis fields, parent/LP/physical-carrier/whorl correspondences,
physiological ages, GU/test/product counts, birth times and actual last-event
clocks match exactly. Every surviving organ is covered. Every length, top and
bottom diameter, base, tip and all three raw placement vectors passes
`abs(actual-reference) <= 1e-6 + 1e-6*abs(reference)` in native units. No fitted
alignment, rescaling, normalization or relaxed tolerance is used. Every one of
the seven C++ processes reproduces its full reference snapshot bit-for-bit;
all eight Julia observations (first plus seven warm) also agree with each other.

The historical C++ key `bearer_test_index_zero_based` actually denotes a physical
internode carrier rank. Native schema 2 exposes that physical rank and the true
test rank separately; botanical state is not changed to repair observation names.
Geometry projects at the native scheduler's actual last event, rather than
assuming that event occurs at the requested horizon.

This is a final-growth followed by final-geometry comparison. Native geometry
intentionally preserves architectural RNG state and native staged continuation
is tested. The C++ manager consumes an extra random word after final geometry;
C++-identical internal RNG checkpoints or future growth after intervening C++
geometry calls are not claimed.

## Implementation and tests

The [portable native module](../../native/native.jl) uses typed index arenas,
cached parent/site links and a binary event heap. It creates no MTG/PSE node,
registry or Status in growth. Scientific apical kernels are reused; dimension
and orientation work is performed in the final analytic geometry pass rather
than rescanning full axes after every apical event. The historical C++ queue
uses sorted-vector insertion, which explains part of the large-tree advantage.

An independent fractional-age case exposed a lifecycle mismatch: C++ converts
maximum physiological age to a native integer. A maximum of 3.5 therefore gives
three GUs/48 organs, while retaining the fraction gives four GUs/64 organs. This
source consumer rule is now explicit; normalized parameter lookup values are
unchanged. Source Float32 conversion, operation order, paired and standalone
libm calls were qualified independently before accepting accumulated geometry.

**7,780 assertions pass through Kaimon**, covering the deterministic core,
complete original stage-2 geometry, original Merisier's age boundary, the small
fractional-age case, geometry RNG nonmutation and staged continuation. Exact
`@testitem` bodies were discovered and executed in isolated ordinary Test
modules; this was not a full TestItemRunner/package-suite run. Independent C++
primitive gates include 3,771 bending outputs and the matrix/scalar grids.

The default package engine and coupled visualizer still use the existing path.
This prototype is the fast architectural foundation; MTG/PSE materialization,
organ lifecycle/status transfer, light/carbon coupling and rendering must be
integrated at explicit boundaries and measured separately. Qualification covers
these original inputs/horizons, not all historical FPA mechanisms. Initial
native dormancy is explicitly guarded and the current product lane uses
Internode LP products. Applicable source attribution/license notices are kept
in the numerical ports and [license files](../../native/README.md).

## Reproduction and evidence

[Accepted ratios](accepted-ratios.json) independently join all raw reports and
strict receipts. [Validation summary](validation-summary.json),
[method](method.md), [repository tests](repository-tests.toml),
[artifact hashes](artifact-manifest.json) and
[portable source provenance](portable-source-provenance.json) pin the details.
The raw Julia template's legacy provisional flag is documented in the acceptance
join; its hashed strict comparison and `strict_cpp_passed=true` establish final
acceptance without rewriting raw observations.

The C++ binary is the same qualified GCC 15.2/O2 binary used in the
[earlier build provenance](../native-core-2026-10-28/cpp-build-provenance.json).
That directory ships its exact build command, two variadic numeric ABI repairs,
Darwin finite shim and additive post-clock observation patches. Raw C++ reports
here retain the command/input hashes; full large snapshots stay outside Git and
the acceptance receipt pins their hashes. Compact independent references and
byte-exact inputs are shipped in `test/fixtures/native_originals`.

The checkout [benchmark driver](../../../benchmark/native_core_benchmark.jl)
reproduces the same setup/growth/geometry clock bodies with portable includes;
a separate smoke run passed Merisier 6 and the complete strict C++ output gate.
Its clock-body equality is recorded in
[the body proof](portable-benchmark-body-proof.json). Invoke through Kaimon:

```julia
include(joinpath(pkgdir(AMAPSim), "benchmark", "native_core_benchmark.jl"))
input = joinpath(pkgdir(AMAPSim), "test", "fixtures", "native_originals", "merisier.fpa")
NativeCoreBenchmark.execute_case(input, 6.0, "merisier6";
    output_directory=mktempdir(), warm_samples=7,
    expected_axes=637, expected_organs=2334, expected_last=5.052600010001008)
```

The standalone driver exports a snapshot and leaves its times unqualified until
a complete independent C++ comparison passes. It does not silently reuse a
prebuilt plant or geometry. Julia 1.13.1/O2, one compute thread, one interactive
thread and one GC thread were verified; Revise was absent in measurement
processes. All 24 owned Julia children were stopped with guards/logs closed;
the controller and unrelated sessions were preserved.
