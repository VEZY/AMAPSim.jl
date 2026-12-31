# AMAPSim in WebAssembly

Start with [a five-step calibration](../src/calibrate.md) or experiment with
branch order in the [field tree](../src/branching-lab.md). The two historical
examples run a second, shared module. No simulation server is required.

## Historical profiles

| Example | Input | Whole stages | PlantGeom drawings |
| --- | --- | --- | --- |
| [Wild cherry](../src/cherry.md) | `merisier.fpa` | 1–7 | `feumeri2` |
| [Rauh architecture](../src/rauh.md) | `mod_Rauh.fpa` | 1–8 | `feulit2`, `fleu101` |

Both examples accept seeds 1–100. At stage 6 on wild cherry, change seed 1
to 2 to see the leaf count fall from 534 to 336. For Rauh try stage 2.
The number of axes stays at 150 and the number of inflorescences falls
from five to four.

### Adjust Rauh in the browser

The original branching probability is 100% at eligible sites. Flower
elongation is the only stochastic outcome across these 100 seeds. Set
**Branching** to 60% at stage 4, then switch from seed 1 to 2. The
number of extended woody side axes changes from 58 to 67. **Leaf
insertion** sets the angle to the parent axis before leaf bending.

The profile exports zero-based offsets into the kernel's parameter table.
The browser writes the first production's nonzero `repbaxil` steps and
the leaf `anginsinit` value at FPA age 80 before running `grow`. The latter
uses the native Float32 degree conversion. The two archived profile
tables keep their original angular factor in the comparison importer. The original file, disabled
sites and floral probability stay unchanged. These controls are specific
to Rauh. Wild cherry has an age-dependent branching curve.

### From an FPA file to a browser model

`profiles.jl` lists the reviewed inputs. At build time
`historical_profile.jl` checks each file hash, runs the native apical
planner at each reachable age and extracts the unit timing, branching
probabilities, age jumps, dimensions and insertion laws. The profile JSON
identifies the drawings and holds the numerical table. A short header
precedes the offsets by zero-based reference age. Each `UNIT` contains
one `SITE` per node and two `SCAN` records per site. The layouts are in
`historical.jl`. No coordinates, realized branches or random draws are
stored in the profile.

The same `growth.wasm` reads either table. The runtime visits axes in LP64
event order. At a unit boundary the first delayed production scans from tip
to base. A second production can scan from base to tip. Wild cherry uses
a two-state transition and an axillary trial. In Rauh a single preformed
test can fail on a floral axis. The result still records the completed unit.
A zero rank with no completed unit represents a waiting bud. Those with a
completed unit get no mesh. A terminal axis and its descendants disappear
when its pruning lag expires. The engine fixes the unit and physiological
age limits at each axis's birth. This matters for the short shoots that
disappear at stage 7 on wild cherry. The engine retains the random draws and IDs
of leaves shed by the observation stage.

The profiles share one seasonal clock, a deterministic sequence of sites
on woody axes, deterministic vigor increments and one-season leaves.
A generic FPA reader and the native event scheduler remain in Julia.
Changing a file or adding a profile requires reviewing these assumptions,
the production order, insertion modes, ages, pruning and the chosen
horizon. Use native Julia for other files, fractional stages or longer
runs. The public `generate_plant` path uses a different random generator.

### Rebuild both profiles

Use the pinned compiler environment described below in a fresh Kaimon
session, with Node 24 on PATH. The build reuses the same module and
streams one native reference at a time (about 110 MB per profile).
Set `scratch` to a task-specific temporary directory.

```julia
using AMAPSim
include(joinpath(pkgdir(AMAPSim), "docs", "wasm", "compile_historical.jl"))
scratch = mktempdir(; prefix="amapsim-history-")
result = HistoricalBuild.build(scratch)
```

The compiler substitutes Julia trigonometry for system libm calls and
widens the Float32 multiply-add before rounding back to frame precision.
Only the Wasm compiler session uses these methods. Review the counts,
module size and digest before copying the verified output.

```julia
target = joinpath(pkgdir(AMAPSim), "docs", "src", "assets", "historical")
for name in ("growth.wasm", "rauh.json", "merisier.json",
             "feulit2.json", "fleu101.json", "feumeri2.json")
    cp(joinpath(scratch,name), joinpath(target,name); force=true)
end
```

Refresh the corresponding hashes in `docs/assets.toml` and
`docs/src/92-release-checklist.md`. Run
`node docs/wasm/check_historical.mjs` for the shipped module, controls,
organ counts and triangle buffers. The full guide tests with
`AMAPSIM_CHECK_WASM=true` perform these additional comparisons.

- For seed 1 at stage 2, the independent C++ fixtures check each complete
  axis digest and all 71 cherry and 195 Rauh organs by physical path. The
  original absolute and relative tolerances are both 1e-6.
- Across 700 cherry and 800 Rauh cases, `historical_reference.jl` runs the
  native LP64 engine independently. Node checks axes, attachments, order,
  age, growth units, rank, length, diameter and draw count. Birth times
  allow 1e-12 model units, coordinates 0.001 cm and frame components 0.0001.
  Trigonometric rounding can exceed the stricter C++ criterion on other
  stages and seeds. Use native geometry for that precision. Biological
  validation requires independent measurements.
- For 64 additional Rauh cases, the native test edits a copy of the
  FPA parameters in memory, serializes and reads it back, then compares
  growth, random draws and geometry at each stage. The standalone Node
  check also verifies seed independence of all original vegetative rows.

The historical Wasm module uses the [GNU GPL](../../dev/native/LICENSE.GPL-3.0-or-later)
and incorporates the historical generator by Agner Fog and the
[LGPL](../../dev/native/LICENSE.LGPL-3.0-or-later) routines by Jean-François
Barczi and contributors. See the [source notices](../../dev/native/random.jl).
The drawings are credited to the AMAPSim symbol library, AMAP (CIRAD), via
PlantGeom, under [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/).
The exported coordinates follow LineTree axes and winding, rounded to four
decimal places.

## Field tree

[Branching lab](../src/branching-lab.md) runs a small Julia simulation whenever
the stage or a growth parameter changes. The guide ships `src/assets/branching/tree.wasm` relative to
the docs directory. The browser needs JavaScript and WebAssembly GC.
The branching lab and the calibration exercise share this module. The
four static diagrams remain available on
[Build the axes](../src/axes.md) if loading fails.

### Scope

`field_tree.jl` specializes the four workshop files for one realized
internode at the first test of each growth unit. Every eligible site
branches. The founding axis has order 0. Delayed axes start at unit end.
Immediate ones can start in the same unit, subject to the limit on
successive immediate orders. The model tracks unextended axes as well.

**Timing** and **G · Follow one bud** share the optional two-node profile
in `model.mjs`. Set the local growth rhythm to 0.5 units per step, with two
tests per unit and two preformed internodes. Both tests succeed. Set
`rcsautramiant` to −2 (absolute PA2) for the immediate lateral, so that
the first position within a unit also uses the lateral insertion angle.
The delayed axis starts at unit end, step 2. Each lateral needs one more
step to emit its first internode. The two views isolate node 1 after the
simulation. The native comparison checks every attachment before filtering.
This profile accepts order 1 through step 3. The other examples continue
to use the original workshop parameters.

The compiler reads the shared constants from `tree-delayed.fpa`. Constant
laws and a bounded axis queue let Julia specialize AMAPSim's timing,
branching limits, dimensions, insertion and bending functions. The code
uses the same `π / 180` conversion as the FPA reader. Its tuple frames
implement mode-9 insertion, gravity bending and radial attachment without
a forced tilt at the poles. It assumes stages 0–12 and orders 0–2. Arbitrary FPA parsing, stochastic development,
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
the four stage-3 checkpoints, 1,248 combinations at slider limits, invalid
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
(1e-6 cm) and endpoints (1e-5 cm) in 134 cases. At the first segment of
each lateral, the native radial offset checks the insertion direction.
These cases cover the four original files, the fitted tree downloaded
from the tutorial, the extra immediate order, stages 0–12, combined edits to geometry
and both two-node profiles at steps 0–3.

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
