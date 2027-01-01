# Grow your first plant

[Grow a wild cherry](cherry.md) in the browser. Choose stage 2, turn
the tree and switch to **Branches**. Follow one side branch (a **lateral axis**)
back to the stem that supports it (its **bearer**). Then
[reconstruct the history of a shoot](read-coffee.md) or follow the steps
below to run AMAPSim in Julia.

## [Install AMAPSim](@id install-amapsim)

Open Julia 1.12 or later. Run this once in the Julia environment you want
to use for the tutorial. Julia's package manager fetches the development
version of AMAPSim from GitHub and installs its dependencies.

```julia
import Pkg
Pkg.add(url="https://github.com/VEZY/AMAPSim.jl.git")
```

## Run one individual

The wild cherry's version 2 FPA file contains its growth rules.
`pkgdir(AMAPSim)` locates the installed package and `joinpath` builds the
path to the file from there. You can run the example from any folder.
Start at stage 1 with a fixed seed so you can repeat the run. Ask for
geometry after growth finishes.

```@example first
using AMAPSim
path = joinpath(pkgdir(AMAPSim), "test", "fixtures", "native_originals", "merisier.fpa")
tree = generate_plant(path; stage=1, seed=1, outputs=:none)
s = only(summary_table(tree))
(axes=s.axis_count, phytomers=s.developed_phytomer_count, organs=length(geometry_table(tree; require_geometry=false)))
```

Look for **22 developed phytomers**. A [phytomer](20-botanical-concepts.md)
is a repeating unit of a shoot built around a node. In this example each
`Phytomer` record carries one product. The FPA alone labels products as
internodes, even when a drawing represents a leaf. The initial collar helps
place the plant and does not count towards this total.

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

### [Looking at a tree while it grows](@id preview-a-tree)

You can inspect a plant and keep growing it. With the default geometry
stream, a branch gets the same random orientation whether you drew the
younger tree or waited until the final stage. Try comparing the tree
you just drew at stage 2 with one grown directly to stage 6.

```@example first
advance_to!(tree.simulation, 6)
build_geometry!(tree)
direct = generate_plant(path; stage=6, seed=1)
build_geometry!(direct)
isequal(geometry_table(tree), geometry_table(direct)) # true
```

The seed in `generate_plant` controls growth. To choose another set of
orientations, start with a fresh plant and use the same geometry seed
at each stage. For example, pass `rng=Random.Xoshiro(7)` after
`import Random`. A saved orientation takes precedence over a new seed.
See [how geometry draws are assigned](@ref geometry-streams).

If a light model uses its own geometry stream, use that same stream for
previews from the start. Otherwise draw a copy with
`build_geometry!(deepcopy(tree.topology); parameters=tree.parameters)`.
Keep the light and carbon schedules fixed. Applying those processes on
extra dates can change growth itself.

## [Draw and change a plant](@id first-plant-workshop)

The interactive workshop needs two extra packages. Install them once in
the Julia environment where you [installed AMAPSim](@ref install-amapsim).

```julia
import Pkg
Pkg.add(["Bonito", "WGLMakie"])
```

You can start the workshop in the same Julia session.

```julia
using AMAPSim
include(joinpath(pkgdir(AMAPSim), "examples", "reference_axis", "run.jl"))
server = serve_reference_axis()
```

Open the printed local link and keep Julia running. Choose **Whole plant**,
**Range**, stages **0** through **3**, seed **1**, then **Simulate**.
Move **Displayed stage**. Try **Skeleton** before **Organ surfaces**.
The workshop starts with historical LP64 sampling. Select **Julia architecture
(PlantSimEngine)** to use the same generator as the code above.
For example, with the original file at stage 6 and seed 1 the historical
workshop gives 2,334 organs. The public Julia generator gives 1,989.
See [how the examples were checked](@ref release-evidence). Use
`close(server)` to stop the workshop.

Try [the step-by-step exercise](calibrate.md) to turn measurements into a
model you can save and reopen. For your own species choose **New plant → Single axis**. Follow
[the field protocol](field.md) or go straight to
[three branching experiments](axes.md). The [scene editor](66-native-editor.md)
is for putting several templates and processes together.

## Which file should I edit?

| What you want to change | Where to work | What to keep |
|:--|:--|:--|
| Branching, dimensions and botanical roles | Reference-axis workshop | **Save project** in **Project files** downloads a version 2 `.axis.toml` file. |
| The appearance of a leaf or internode | **Organ surfaces** in the workshop | The same project keeps imported shapes and shared appearance settings. |
| Plants in a scene, process models and instance overrides | [Native scene editor](66-native-editor.md) | Download the validated scene TOML and keep the registry used to open it. |
| How organs expand over time | [Geometry in Julia](49-geometry-kernels.md) | Keep the Julia code that defines your expansion laws. |

Try changing a leaf. Import its shape from a `.headeropf` file if needed.
Choose **Organ surfaces**, click a leaf and try **Width scale** under
**Organ appearance**. **Apply to all** updates every organ using that symbol.
Save the project to keep the change. Length scale, width scale, bend and
material color affect the preview. To change the dimensions used in a
simulation, edit the botanical laws.

Use **Export FPA** to exchange the numerical model or **Export FPA + CFG** to
include its layout. Reopen the workshop project to recover the shapes and
assigned roles as well. A scene TOML and a workshop project have different
formats, even though both file names end in `.toml`.
