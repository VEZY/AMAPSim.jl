# The field tree in WebAssembly

[Branching lab](../src/branching-lab.md) runs a small Julia simulation whenever
an input changes. The guide ships `src/assets/branching/tree.wasm` relative to
the docs directory. The browser needs JavaScript and WebAssembly GC. Only
this page requests the module. The four static diagrams remain available on
[Build the axes](../src/axes.md) if loading fails.

## Scope

`field_tree.jl` specializes the four workshop files for one realized
internode at the first test of each growth unit. Every eligible site
branches. The founding axis has order 0. Delayed axes start at unit end.
Immediate ones can start in the same unit, subject to the limit on
successive immediate orders. The model tracks unextended axes as well.

The compiler reads the shared constants from `tree-delayed.fpa`. Constant
laws and a bounded axis queue let Julia specialize AMAPSim's timing,
branching limits, dimensions, insertion and bending functions. The code
also reproduces the relative frame update for these files (mode 9). It
assumes stages 0–8 and orders 0–2. Editing a control starts a fresh
simulation. Arbitrary FPA parsing, stochastic development, organ meshes,
MTG construction and PlantSimEngine scheduling stay in native Julia.

`model.mjs` validates the inputs and reads the kernel's output. `grow`
returns a Wasm GC array. `read_value` accesses it by zero-based index.
The header stores row, axis and segment counts. Each row has twelve
values in this order.

- Local axis ID, parent ID (0 for the founder), attachment rank, order,
  birth time and segment rank.
- Base x, y, z and tip x, y, z, in cm.

Rank zero marks an axis without segments. Its endpoints coincide at
the insertion point. Axis IDs are local to the result. Compare topologies
by parent and attachment rank.

## Check the shipped module

With Node 24, run `node docs/wasm/check.mjs` from the repository root for
the four stage-3 checkpoints, 864 combinations at slider limits, invalid
inputs, stage zero and replay.

For the comparison used by the Docs workflow, set
`ENV["AMAPSIM_CHECK_WASM"] = "true"` before running the
[guide tests](../README.md) in the docs project. `reference.jl` reads each
workshop file and runs `generate_plant`, `snapshot_table`, `build_geometry!`
and `geometry_table` independently of the browser kernel. Node runs the
shipped bytecode through the same interface as the page. It checks topology,
rank, unextended axes, birth time (absolute tolerance 1e-12) and both
endpoints (1e-5 cm) in 85 cases. These cover the four unedited files, the
extra immediate order, stages 0–8 and combined edits to geometry.

## Rebuild after a model change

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

The build writes a candidate and the native reference into `scratch`.
It runs the full comparison before returning the candidate path, size,
SHA-256 and case count. Inspect the result, then copy only the verified
binary while the session is still open.

```julia
target = joinpath(pkgdir(AMAPSim), "docs", "src", "assets", "branching", "tree.wasm")
cp(result.candidate, target; force=true)
```

Refresh the corresponding SHA-256 in `docs/assets.toml` and
`docs/src/92-release-checklist.md`. Run the site tests, serve the local
export over HTTP and compare B and C. Close the compiler session when
finished. The temporary directory is removed on normal Julia exit.

The version guard in `compiler_compat.jl` follows the ArchimedLight
WasmTarget demo. It supplies Julia 1.13.1's required `external_linkage`
keyword to the collector in this process only. A Wasm-only method overlay
keeps array error formatting out of the module. The build keeps only
`grow` and `read_value` before size optimization. No installed compiler
files change. Recheck both adaptations before upgrading WasmTarget.
