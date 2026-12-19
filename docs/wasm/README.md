# AMAPSim in WebAssembly

The [field tree](../src/branching-lab.md) teaches how a shoot branches.
The [wild cherry](../src/cherry.md) shows how a change of random seed
affects one historical species model. Both run locally in the browser.

## Wild cherry

Select **Seed 1** and **Stage 2**. The first 25 leaves use the PlantGeom
`feumeri2` drawing. Select **Branches** to look through them. At stage 6,
seed 1 has 534 leaves and seed 2 has 336. Moving back to a stage repeats
the same draws. **Grow** keeps the final plant in frame for all six stages.

### From the FPA file to a browser model

`cherry_profile.jl` reads the original `test/fixtures/native_originals/merisier.fpa`
and checks its hash. For each reachable physiological age it runs the native
apical planner to determine the sequence of preformed and neoformed sites.
It extracts probabilities, type-1 jumps, dimensions and insertion laws.
The first 601 entries of `laws.json` index these age records. The remaining
entries use the named unit and site offsets in `cherry.jl`. No coordinates,
realized branches or random draws are stored in that table.

For integer stages 1–6, every woody axis in this profile uses one unit
per stage, with the same test interval. The browser visits the axes in
native event order at each test. The delayed Markov scan runs from tip to
base before the final immediate leaf. The model consumes the LP64 draws
and identifiers of leaves shed by the observation stage. It retains the
live leaves and the buds awaiting their first unit. The historical insertion
and bending routines then place the organs in 3D. A row of rank zero
represents a bud. The drawing code anchors it to its parent for display.

The specialization depends on the original timing, terminal ages, one-season
leaves, deterministic vigor increments and branching laws. Changing the FPA
requires checking these assumptions again. The browser accepts seeds 1–100.
To extend the time range or use an arbitrary profile, run native Julia.
The public `generate_plant` path uses a different random generator.

### Rebuild and compare wild cherry

Use the pinned compiler environment described below in a fresh Kaimon
session. The build needs Node 24 and about 110 MB of temporary space for
the independent native reference. Set `scratch` to a task-specific temporary
directory.

```julia
using AMAPSim
include(joinpath(pkgdir(AMAPSim), "docs", "wasm", "compile_cherry.jl"))
scratch = mktempdir(; prefix="amapsim-cherry-")
result = CherryBuild.build(scratch)
```

The compiler substitutes Julia trigonometry for system libm calls and
widens the Float32 multiply-add before rounding back to frame precision.
Only the Wasm compiler session uses these methods. The build tests the
candidate with `check_cherry.mjs` before returning three files.

```julia
target = joinpath(pkgdir(AMAPSim), "docs", "src", "assets", "cherry")
for path in (result.candidate, result.laws, result.mesh)
    cp(path, joinpath(target, basename(path)); force=true)
end
```

Update the hashes in `docs/assets.toml` and `docs/src/92-release-checklist.md`.
Run `node docs/wasm/check_cherry.mjs` for quick checks of the shipped
module, controls and triangle buffers. The full guide tests with
`AMAPSIM_CHECK_WASM=true` use the same comparison as the compiler.

- For seed 1 at stage 2, the independent C++ fixture checks the complete
  axis digest and all 71 organs by physical path. Its original absolute
  and relative geometry tolerances are both 1e-6.
- For all 600 seed and stage combinations, `cherry_reference.jl` runs the
  native LP64 engine independently. Node checks every axis, attachment,
  order, age, growth unit, organ rank, length, diameter and draw count.
  Birth times allow 1e-12 model units, coordinates 0.001 cm and frame
  components 0.0001. The check covers numerical agreement with the model.
  Biological validation requires independent measurements.

The wild cherry Wasm module uses the [GNU GPL](../../dev/native/LICENSE.GPL-3.0-or-later)
and incorporates the historical generator by Agner Fog and the
[LGPL](../../dev/native/LICENSE.LGPL-3.0-or-later) routines by Jean-François
Barczi and contributors. See [the source notices](../../dev/native/random.jl).
The drawing is credited to the AMAPSim symbol library, AMAP (CIRAD), via
PlantGeom, under [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/).
The exported coordinates follow LineTree axes and winding, rounded to four
decimal places.

## Field tree

[Branching lab](../src/branching-lab.md) runs a small Julia simulation whenever
the stage or a growth parameter changes. The guide ships `src/assets/branching/tree.wasm` relative to
the docs directory. The browser needs JavaScript and WebAssembly GC. Only
this page requests the module. The four static diagrams remain available on
[Build the axes](../src/axes.md) if loading fails.

### Scope

`field_tree.jl` specializes the four workshop files for one realized
internode at the first test of each growth unit. Every eligible site
branches. The founding axis has order 0. Delayed axes start at unit end.
Immediate ones can start in the same unit, subject to the limit on
successive immediate orders. The model tracks unextended axes as well.

The compiler reads the shared constants from `tree-delayed.fpa`. Constant
laws and a bounded axis queue let Julia specialize AMAPSim's timing,
branching limits, dimensions, insertion and bending functions. The code
also reproduces the relative frame update for these files (mode 9). It
assumes stages 0–8 and orders 0–2. Arbitrary FPA parsing, stochastic development,
MTG construction and PlantSimEngine scheduling stay in native Julia.

`model.mjs` validates the inputs and reads the kernel's output. `grow`
returns a Wasm GC array. `read_value` accesses it by zero-based index.
The header stores row, axis and segment counts. Each row has eighteen
values in this order.

- Local axis ID, parent ID (0 for the founder), attachment rank, order,
  birth time and segment rank.
- Base x, y, z and tip x, y, z, in cm.
- The radial unit vector at the node, computed from the bent local frame
  and divergence, then the basal and distal diameters in cm. The two
  diameters are equal in these files.
- The display code for the second node of a lateral (1 for a flower,
  2 for a berry on further extension, 0 elsewhere).

Rank zero marks an axis without segments. Its endpoints coincide at
the insertion point. Axis IDs are local to the result. Compare topologies
by parent and attachment rank.

### From a skeleton to a leafy tree

The three views share one simulation and one camera. E opens at stage 6
with delayed branching up to order 2, a 33° branch angle and 137.5°
divergence. The plant view attaches a blade at every realized internode
and uses the display codes above. These extra organs illustrate placement.
They have no effect on the branching queue or the measurements.

`meshes.jl` exports six PlantGeom unit meshes to `organs.json`. Coordinates
are integers in units of 0.0001, triangle indices are zero-based and local
+X follows the organ. `geometry.mjs` scales each stem section by its
diameter and places the blades, buds, flowers and berries. A single
indexed buffer contains wood and buds first, then the crown. The branch
view draws only the first range. The gallery and lab share the WebGL 2
shader in `motion/surface.js` for flexion and wind. The canvas skeleton
works independently if WebGL or the template file is unavailable.

### Check the shipped module

With Node 24, run `node docs/wasm/check.mjs` from the repository root for
the four stage-3 checkpoints, 864 combinations at slider limits, invalid
inputs, stage zero and replay. The same test checks both blade shapes,
triangle ranges, buds, flowers and berries, and that placement preserves
the original growth result.

For the comparison used by the Docs workflow, set
`ENV["AMAPSIM_CHECK_WASM"] = "true"` before running the
[guide tests](../README.md) in the docs project. `reference.jl` reads each
workshop file and runs `generate_plant`, `snapshot_table`, `build_geometry!`
and `geometry_table` independently of the browser kernel. Node runs the
shipped bytecode through the same interface as the page. It checks topology,
rank, unextended axes, birth time (absolute tolerance 1e-12), diameters
(1e-6 cm) and endpoints (1e-5 cm) in 85 cases. At the first segment of
each lateral, the native radial offset checks the insertion direction.
These cases cover the four unedited files, the
extra immediate order, stages 0–8 and combined edits to geometry.

### Rebuild after a model change

Start a fresh Kaimon session with the **docs/wasm** project, Julia 1.13.1
and Node 24 on PATH. The compiler environment is separate from the docs
and package projects. Its manifest pins WasmTarget 0.5.3 and Binaryen.
Use a task-specific temporary directory.

```julia
import Pkg
Pkg.instantiate()
using AMAPSim
include(joinpath(pkgdir(AMAPSim), "docs", "wasm", "compile.jl"))
scratch = mktempdir(; prefix="amapsim-wasm-")
result = BranchingBuild.build(scratch)
```

The build writes a candidate, the templates and the native reference into
`scratch`. It runs the comparison before returning the paths, binary size,
SHA-256 and case count. Inspect the result, then copy the two verified
assets while the session is still open.

```julia
target = joinpath(pkgdir(AMAPSim), "docs", "src", "assets", "branching")
cp(result.candidate, joinpath(target, "tree.wasm"); force=true)
cp(result.meshes, joinpath(target, "organs.json"); force=true)
```

Refresh the corresponding SHA-256 in `docs/assets.toml` and
`docs/src/92-release-checklist.md`. Two compiler sessions can produce
different byte sequences with identical model outputs. The hashes identify
the shipped files. Use the parity checks to validate a new build.
Run the site tests, serve the local
export over HTTP and compare B and C. Close the compiler session when
finished. The temporary directory is removed on normal Julia exit.

The version guard in `compiler_compat.jl` follows the ArchimedLight
WasmTarget demo. It supplies Julia 1.13.1's required `external_linkage`
keyword to the collector in this process only. A Wasm-only method overlay
keeps array error formatting out of the module. The build keeps only
`grow` and `read_value` before size optimization. No installed compiler
files change. Recheck both adaptations before upgrading WasmTarget.
