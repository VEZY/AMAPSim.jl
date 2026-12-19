# Grow your first plant

To try branching rules without installing Julia, [grow a small tree in
your browser](branching-lab.md).

Start with a wild cherry (*merisier*). You can [watch the simulation](cherry.md)
without installing anything. To change it, use a local checkout of AMAPSim.jl
and Julia 1.12 or later. These examples use the development version and
its pinned PlantSimEngine dependency.

## Run one individual

Open Julia in the repository root with the root project active
(`julia --project=.` in a terminal). In a fresh checkout run
`import Pkg; Pkg.instantiate()` once. If you have an older manifest, check
that PlantSimEngine resolves to the revision in the root `Project.toml`.

```@example first
using AMAPSim
path = joinpath(pkgdir(AMAPSim), "test", "fixtures", "native_originals", "merisier.fpa")
tree = generate_plant(path; stage=1, seed=1, outputs=:none)
build_geometry!(tree)
s = only(summary_table(tree))
(axes=s.axis_count, phytomers=s.developed_phytomer_count, organs=length(geometry_table(tree)))
```

Look for **22 developed phytomers**. Each has a product. The initial collar
helps place the plant and does not count towards this total. The FPA alone
labels products as internodes, even when a drawing represents a leaf.

```@example first
advance_to!(tree.simulation, 2)
build_geometry!(tree)
length(geometry_table(tree))
```

The same individual now has 71 geometric records. `advance_to!` takes a target,
so the second call advances by one unit. To go back, regenerate the plant with
the same seed. For a permanent copy use `write_plant("cherry.opf", tree)`
after reconstruction. An OPF stores the scene. Keep the parameters, seed and
engine to rerun development.

## Draw and change a plant

Open a second Julia session in `examples/reference_axis` with that directory
as the active project. This environment includes Bonito and WGLMakie.

```julia
import Pkg
Pkg.instantiate()
include("run.jl")
server = serve_reference_axis()
```

Open the printed local link and keep Julia running. Choose **Whole plant**,
**Range**, stages **0** through **3**, seed **1**, then **Simulate**.
Move **Displayed stage**. Try **Skeleton** before **Organ surfaces**.
The workshop starts with historical LP64 sampling. Select **Julia architecture
(PlantSimEngine)** to use the same generator as the code above. Use
`close(server)` to stop the workshop.

For your own species choose **New plant → Single axis**. Follow
[the field protocol](field.md) or go straight to
[three branching experiments](axes.md). The [scene editor](66-native-editor.md)
is for putting several templates and processes together.
