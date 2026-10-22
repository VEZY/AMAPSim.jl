# PERF-3: upstream reconstruction and alias contracts

[PlantGeom PR #177](https://github.com/VEZY/PlantGeom.jl/pull/177) moves the
identity-derivative fix into PlantGeom and gives numeric aliases an explicit,
documented contract. The same Rauh/Merisier geometry and complete RNG states
are preserved. With this candidate, AMAPSim's temporary zero-Euler adapter
provides no consistent additional speedup on these profiles.

AMAPSim still uses its published PlantGeom dependency and retains the adapter.
Remove it in a focused follow-up after upstream review/release and dependency
migration, using this protocol again. No production dependency is switched to
an unmerged branch. Merge, version choice and release remain with the user.

## Source changes

PlantGeom branch `codex/perf3-reconstruction-contract`, head `abd4da3`:

- `bc63f67`: materialize `UniformScaling` derivatives as 3×3 matrices without
  throwing; preserve unsupported, wrong-size and nonfinite fallback behavior.
  Include identity, translation, general affine and large-coordinate tests.
- `9c16fa7`: skip absent/`nothing`/`missing` numeric aliases; the first supplied
  value in mapping order must be numeric, otherwise it raises an explicit
  error before any fallback or order override. Once valid, lower-priority
  aliases are not inspected. Document priority and migration.
  Existing numeric conversion, units, boolean/text parsers and finite-value
  policies remain unchanged. There is no historical alias mode.
- `abd4da3`: protect strict explicit endpoints next to inclined terrain, scene
  units/placement, raw mesh coordinates and OPF/OPS round trips.

Baseline PlantGeom is `2933d88`; all `.jl` files under its `src/` are byte-identical
with registered 0.20.0. AMAPSim production source is unchanged from `0278e59`;
`e07b547` adapts its existing Euler test to compare both successful and explicit
error outcomes against ordinary PlantGeom reconstruction, while checking source
Euler attributes and full RNG bytes. Sympodial validation is unchanged.

## Protocol and exactness

Julia 1.13.1, Apple M3 Max, one Julia/GC/BLAS thread. Two fresh,
Kaimon-controlled `--compile=yes -O2` processes run **sequentially**, with a
420-second hard cap each. Their pinned environments differ only by PlantGeom
source path; all other package entries match. The candidate keeps version
0.20.0 in its metadata because no version/release is made in this PR.

The [driver](drivers/amap-upstream.jl) reuses the previous frozen 26-state input
set at seed 1, horizons `0:0.25:3`, without regenerating biological trajectories.
Within each process the existing paired benchmark compares the byte-pinned
pre-adapter AMAP geometry implementation with current production geometry.
Each horizon has one priming pair plus three warm pairs on fresh detached copies,
with alternating call order and `Xoshiro(0)`. Execution stops at the first difference.

All **104 pairs per process** match exactly. Between processes, **1,456 canonical
digest comparisons** match: botanical state, geometry objects, persisted
attributes, geometry tables, raw per-owner meshes, merged vertices/faces/owners
and full geometry RNG state. Complete serialized RNG bytes also match directly.
All **312 warm geometry records** report zero compilation/recompilation.
The independent [audit](audits/independent-audit.json) passes **13,030 checks**,
binding compact records to raw reports, source hashes, manifests and receipts.
The [second audit](audits/upstream-audit.json) verifies all 11 successful child
processes, unchanged source guards and frozen inputs.

## Reconstruction timings

Median [minimum, maximum] **milliseconds**, over 36 warm nonzero horizons per
profile. These distributions mix plant sizes; they are descriptive observations
from one process per PlantGeom source, not process-level confidence intervals.
Copying, fingerprinting, raw materialization, merging and I/O are outside the
geometry timer.

| Profile | Published source, no AMAP adapter | Upstream source, no adapter | Upstream source, with adapter |
| --- | ---: | ---: | ---: |
| Rauh | 72.567 [3.379, 314.037] | 10.285 [0.696, 55.524] | 10.516 [0.705, 131.623] |
| Merisier | 15.962 [9.058, 67.770] | 2.266 [1.418, 8.773] | 2.343 [1.440, 10.447] |

Median matched-workload speedup ratios without the adapter are 6.466× and
6.818×. With corrected PlantGeom, within-process no-adapter/adapter ratios are
0.995 and 0.968: there is no consistent benefit from injecting Euler zeros.
This reproduces the gain already available through AMAPSim's adapter; it is
not a further sixfold speedup over current optimized AMAPSim.

At horizon 3 alone, no-adapter median times are 292.532 → 48.365 ms for Rauh
and 64.754 → 8.245 ms for Merisier. Summing the 12 nonzero geometry calls per
repetition gives median totals 1.443847 → 0.217190 s and
0.364050 → 0.049776 s. These are geometry-only sums on frozen states.

Without the adapter, median allocated bytes rise slightly, from
10,839,400 → 10,869,816 for Rauh and 2,081,424 → 2,087,504 for Merisier
(about 0.3%). The upstream adapter uses 10,922,000 and 2,098,128 bytes.
Raw timing/GC/compilation/allocation records remain in the
[baseline](runs/amap-geometry-baseline/comparison.toml) and
[candidate](runs/amap-geometry-candidate/comparison.toml) reports.
The complete wrappers take **257.596 / 259.786 s**, both under 420 s.

## Validation and limits

- PlantGeom: **535 focused assertions**, then **all 1,285 unfiltered package
  assertions**, including automated visual-reference comparisons and doctests.
  Ordinary optimized full suite: 234.596 s under 600 s.
- AMAPSim: **2,879 architecture/geometry assertions per source**; 88.547 / 93.494 s
  under 240 s, using byte-identical discovery copies of the six affected files.
- Modern VPalm in XPalm `857d378`: **179 headless functional assertions per
  source**, exact canonical small static and dynamic ranks 2→3→4 signatures,
  plus **23 original bend assertions per source** in `-O2`, including the
  allocation bound. Source checkouts and main branches are preserved.
- Full PlantGeom documentation reached its **600-second cap during
  `ExpandTemplates`**. It is incomplete. The exact new migration section builds
  separately to HTML in **5.070 s under 90 s**, without deployment. This focused
  page build does not qualify the complete VitePress site.

Initial `-O0 --inline=no` full-suite/VPalm runs failed existing allocation-zero
or allocation-budget assertions. The assertions were not relaxed; they pass in
ordinary optimized execution. Earlier setup/driver attempts (include path,
Documenter root, CSV direct dependency and provenance import) are retained
separately, with corrected drivers. Their failures do not enter timing summaries.
The reference loader's Julia 1.13 world-age warning is unchanged from the
previous benchmark; calls use `invokelatest` in fresh children.

This is not a new GL/display FPS result, manual visual qualification, complete
VPalm/XPalm suite, long-duration stress test, full VPalm export qualification,
or C++ visual-parity claim. VPalm signatures cover ordered coordinates, faces,
owners, attributes, units, identities and explicit RNG, not normals/UV/materials.

## Next bounded lot

Profile an axial helper before changing MultiScaleTreeGraph. Reuse its traversal
mechanisms, handle the starting node independently of its incoming `+` link,
separate selection from branch stopping, and test intermediate/compressed levels,
order, depth and cold/warm caches. AMAP axis ownership must not silently impose
its meaning on VPalm leaves attached by `+`. No MTG code is changed in this lot.

Then prototype deterministic local-mesh reuse in PlantGeom, retaining random
placement evaluation and draw order. Cover prototype/shape, dimensions/units,
pose/predecessors/support, topology/owner, options and constraints in invalidation;
unknown hook dependencies, coupled curvature or allometry fall back to wider/full
reconstruction. Reuse those invalidations for light/export consumers. PlantGeom
owns these scientific contracts and physical deformations; the visualization
extension owns GPU buffers, purely visual wind and display cadence. This is a
design/prototype priority, not an implemented cache or wind model.

[Inventory](selected-artifacts.json) binds the copied drivers, environments,
logs and receipts. Complete canonical VPalm TOML payloads are losslessly gzipped.
The frozen binary remains local; its hash and reproducible generation receipt
are retained, and its driver is in the preceding PERF-3 evidence lot.
