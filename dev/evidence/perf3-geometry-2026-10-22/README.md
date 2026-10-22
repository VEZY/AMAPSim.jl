# PERF-3: exact geometry reconstruction optimization

Default Rauh/Merisier geometry now avoids the repeated exception used by
PlantGeom 0.20 to convert an absent Euler rotation. The production change is
limited to the disposable geometry view; biological rules, source attributes,
geometry outputs and architecture/geometry random streams are preserved.
The optimized core is committed as `8af115b`, against reference `9c53fb1`.

## Change and compatibility boundary

The partial [Rauh profile](runs/profile/process.log) identified
`PlantGeom.transformation_matrix4` as the largest visible sampled hotspot:
the derivative of an identity transformation is the unsized uniform scaling
`I`; conversion to `Matrix{Float64}` throws before the basis-vector fallback.

AMAPSim supplies an explicit zero Euler rotation in its temporary organ view
when default prototypes are used and **all nine Euler attribute aliases are
absent throughout the requested scope**. Any existing alias, including `nothing`,
`missing` or an invalid value, retains the ordinary reconstruction path. This
scope-wide guard prevents a newly introduced uppercase column from shadowing
a lowercase alias on another organ. Custom prototypes also retain the ordinary
path because they may use an Euler attribute as a mesh parameter alias.
The added attribute is never copied back to the source tree. No dependency,
topology, persistent cache or public API was changed.

## Paired protocol

The [bounded driver](../../../benchmark/perf3_geometry.jl) prepares one incremental
trajectory per profile at seed 1, on `0:0.25:3`. The 26 frozen scenes are created
in a Kaimon-controlled `-O0 --inline=no` process, with complete live source,
scheduler/status and serialized architecture-RNG guards. Preparation performs
no geometry reconstruction.

A fresh Kaimon-controlled process uses ordinary `--compile=yes -O2`, inlining,
one Julia/GC/BLAS thread, Julia 1.13.1 on Apple M3 Max,
PlantGeom 0.20.0, MultiScaleTreeGraph 0.16.0 and PlantSimEngine 0.15.1.
It loads three renamed functions from the
[byte-pinned reference source](sources/baseline-reconstruction.jl), leaving
production methods intact and verifying 75 unchanged shared declarations.

Each state receives one priming pair followed by three warm pairs, with
alternating reference/candidate order. Each call reconstructs a fresh deep
copy with `Xoshiro(0)`, eight internode sides and uncapped ends. The protocol
stops at the first difference. It checks exactly, without rounding or tolerance:

- Persisted attributes, geometry objects and geometry tables.
- Per-owner raw meshes, merged vertices/faces and face-owner maps.
- Complete serialized geometry-RNG state and immutable frozen scenes/parameters.

The 104 pairs include 78 warm pairs. All **156 warm geometry timing records**
report zero compilation and recompilation. Copying, fingerprinting,
materialization, merging and report I/O are outside the geometry timer.
These are descriptive same-process measurements of frozen states, rather than
independent process replications or confidence intervals.

## Before and after

Geometry reconstruction, median [minimum, maximum] in **milliseconds**, over
36 nonzero-target warm observations per profile. These distributions mix plant
sizes; each horizon has three observations.

| Profile | Reference | Optimized |
| --- | ---: | ---: |
| Rauh | 80.000 [3.687, 427.976] | 11.367 [1.147, 58.870] |
| Merisier | 16.311 [9.343, 97.833] | 2.798 [1.826, 18.028] |

The median of the **individual paired speedup ratios** is 6.634× for Rauh and
5.769× for Merisier. At horizon 3 alone, median reconstruction falls from
324.238 to 48.532 ms for Rauh, and from 77.883 to 10.194 ms for Merisier.

Summing the 12 nonzero reconstructions within each repetition gives median
[minimum, maximum] seconds of 1.580915 [1.567892, 1.753631] →
0.239659 [0.238301, 0.242801] for Rauh, and
0.393278 [0.392643, 0.412850] → 0.061761 [0.061144, 0.068141] for Merisier.
These sums cover geometry calls on frozen states, not complete simulated or
displayed trajectories.

There is a small allocation tradeoff:

| Median allocated metric | Rauh reference → optimized | Merisier reference → optimized |
| --- | ---: | ---: |
| Bytes | 10,839,960 → 10,917,952 | 2,081,424 → 2,095,600 |
| Allocation count | 151,431.5 → 153,146.5 | 28,503 → 28,847 |

Allocated bytes rise by about 0.7%, and allocation counts by 1.1–1.2%.
The raw [paired report](runs/comparison-final/comparison.toml) and
[independent audit](audits/geometry-independent.json) retain per-horizon data,
compiler/GC counters, source hashes and derived summaries.

## Validation and budgets

- **104/104 pairs match exactly**, audited independently with 8,970 checks.
  Final comparison: **278.002 s**, under the 420-second process cap.
- **2,695 affected architecture/geometry assertions pass**, including modes
  1–8, leaves, bearer deviation, persisted frames, scoped cleanup and the new
  Euler/custom-prototype regressions. Runner: 84.856 s; elapsed: 89.775 s,
  under a 240-second cap. [Log](runs/focused-final/process.log).
- **149 controller assertions pass**, including direct/incremental scientific
  and complete RNG equality, detached observation/history and final geometry.
  Elapsed: 61.108 s, under a 180-second cap. [Log](runs/controller/process.log).
- Frozen input preparation completed in **100.558 s**, under 180 seconds.
  Every successful child closed without a signal or timeout. The
  [final validation receipt](audits/validation-final.json) binds tested sources
  and logs. No new unfiltered global package suite was run.

Earlier attempts are retained separately. The initial profile hit its
240-second cap during Merisier biological LLVM compilation after yielding a
useful partial Rauh profile. The first A/B attempt stopped before any pair
because the harness compared documentation line-node filenames; normalization
was corrected. An initial targeted run had 2,692 passes and two incorrect new
test expectations: source-attribute copying omits `nothing`, while `missing`
remains invalid for sympodial Euler realization. The corrected test checks
both paths against the unadapted reference. The production optimization did
not change after the successful A/B run. These attempts are excluded from the
reported timing statistics.

The frozen binary remains in the local validation archive. Its hash and full
generation receipt are delivered in
[frozen-inputs.bin.toml](runs/inputs/frozen-inputs.bin.toml); the benchmark driver
can regenerate it from the pinned FPA inputs. Preparation-time source copies
are retained under `sources/`; they differ only in the later strict Euler-key
guard and harness line-node normalization. Preparation never called geometry.
The reference loader emits a Julia 1.13 world-age warning when retrieving its
new private binding; reference and production calls use `invokelatest` in a fresh child.

This lot measures geometry. It does not provide a new GL display/frame-rate,
startup, long-duration RAM/VRAM or visual C++ parity result. The earlier
[interactive pilot](../perf3-2026-10-22/README.md) remains a dated result.
PERF-3 stays open for these broader interaction budgets and stress tests.
Copied provenance is in [selected-artifacts.json](selected-artifacts.json);
[artifact-inventory.json](artifact-inventory.json) hashes the delivered bundle.
