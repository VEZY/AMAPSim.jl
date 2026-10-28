# Native Julia architecture checkpoint — 28 October 2026

A different architecture reaches the requested C++ performance range on a
qualified deterministic lane. The experimental [native engine](../../native/README.md)
uses typed integer-linked arenas and a binary event heap, with no MTG/PSE
node, registry or Status creation inside growth. A complete Float32 analytic
geometry pass is charged after growth, including dimensions, attachment,
bending and all three raw basis vectors.

This is a code checkpoint during the larger native-engine work, **not completion
of original Rauh/Merisier qualification**. The default package runtime is
unchanged. The shipped stage-1 branching cases are the qualified scope of this
first scalar kernel; later first-GU conversions, pruning and variable/stochastic
laws belong to the separate full-engine work.

## Equivalent work and measurements

Seven fresh warm Julia runs and seven fresh C++ processes per case execute
identical input bytes, requested horizon and scientific output requirements.
The target includes fresh parameter-to-native configuration conversion,
arena/queue initialization, growth and retained analytic geometry. Parsing,
loading/JIT, process startup, output export, hashing and validation are separate.
The complete target is timed, rather than only the prepared growth kernel.
Every accepted Julia phase records zero compilation and recompilation.

| Matched stage-1 workload | Julia CPU ms | C++ CPU ms | Julia / C++ CPU | Julia / C++ wall |
| --- | ---: | ---: | ---: | ---: |
| 3 axes / 46 organs | 0.365 | 0.285 | 1.2807 | 1.1881 |
| 4,993 axes / 17,056 organs | 2.344 | 113.964 | 0.02057 | 0.02051 |
| 34,113 axes / 86,944 organs | 11.857 | 2,718.076 | 0.004362 | 0.004318 |

All three cases meet the user's 1.5x CPU ceiling within this stated scope.
The large gains are algorithm/data-layout results, not a universal language
claim: the historical C++ scheduler performs sorted-vector insertion, whereas
the native Julia scheduler is a real binary heap. The Julia kernel also avoids
repeated full-axis dimension reconstruction and generic framework bookkeeping.
These cases are authored computational fixtures, not biological calibration.

Every axis, parent/site/LP/whorl correspondence, physiological age, birth time,
growth-unit/product/test count and organ is compared. Each base, tip, length,
top/bottom diameter and all three raw frame vectors passes
`abs(actual-reference) <= 1e-6 + 1e-6*abs(reference)`. No alignment, fitting,
coordinate rescaling or relaxed tolerance is used. Raw C++ near-vertical guards
are retained, including the reference-main translation that previously shifted
nested origins by about 1e-5. Parsing that distinction correctly fixed the
failed initial deep-tree geometry run; failed timings were not admitted.

The C++ and Julia targets both construct analytic cone information. Neither
computes transformed triangle meshes, rendering, light or physiology. This
checkpoint does not claim equality of internal PRNG states for the guarded
deterministic lane, or that MTG/PSE boundary projections are free.

## Diagnosis and continuing work

Source inspection found larger issues than individual allocation sites:

- The old Julia growth path traverses, filters and sorts an axis's phytomers,
  recomputes dimensions and scans lateral insertion angles after each test.
  Long axes therefore pay repeated work that C++ performs during final geometry.
- Branch phyllotaxy and first-product queries also reconstruct predecessor/site
  information through graph traversal.
- Ordinary Julia births materialize a logical hierarchy, generic attribute
  storage and independent PSE registry/status/lifecycle data. The native arena
  stores the botanical state needed for growth directly and leaves ecosystem
  materialization to an explicit boundary.
- Generic geometry reconstruction builds a temporary graph view and copies
  attributes. The native pass writes analytic geometry directly into organ
  records.

The large workload proves that Julia is not intrinsically limited to the old
10x gap. Qualification of byte-exact **original** Rauh and Merisier inputs is
still active. Some prior Merisier mechanism/performance fixtures are modified
inputs; those remain useful mechanism checks but cannot establish original
species parity. Source-compatible discrete laws and the observed native LP64
PRNG are being checked independently before larger original-species timings.
No result on those originals is implied by this deterministic table.

## Code, tests and provenance

`dev/native/core.jl` retains the validated stage-1 computational path. After the
first measurement, a source-attribution/license header and an explicit rejection
of later branching horizons were added; later first-GU timing requires the full
engine.
It is an explicit development module, not an alternate runtime secretly used
by existing public APIs. Its C++-derived geometry ports retain LGPL-3.0-or-later
attribution and license texts; this does not relicense the surrounding MIT
package.

The repository regression helper passes **1,626 assertions** through Kaimon.
It checks complete independent C++ architecture digests on all 4,993 axes,
full geometry of the 46-organ case, selected nested/terminal geometry
checkpoints and rejection of an unsupported stochastic FPA. The performance
qualification separately compared every geometry component in the 86,944-organ
case. No external executable/network is required for those repository tests.

[Target comparison](qualified-native-core-target-comparison.json),
[Julia observations](native-originfix-target-summary.json),
[C++ small](cpp-branch46.json), [C++ depth 3](cpp-depth3.json),
[C++ depth 4](cpp-depth4.json), [fixture derivation](fixture-derivation.json)
and [provenance](provenance.json) retain the numerical results and source hashes.
Large snapshots remain outside Git; independent compact regression checkpoints
are shipped in `test/fixtures/native_arena`.

All Julia work used Kaimon, Julia 1.13.1/O2, one compute thread, one interactive
thread and one GC thread, without Revise in measurement processes. C++ and
Julia measurement windows were serialized. Existing user sessions and unrelated
work were preserved. Cold compilation, fixed child lifetimes and process
cleanup are reported separately from warm engine times; no old cumulative
micro-optimization budget is used as a stopping condition for the user's larger
equivalent-C++ target.
