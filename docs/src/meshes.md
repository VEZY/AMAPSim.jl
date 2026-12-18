# Reference meshes

Choose a shape, drag it to inspect both faces and use **Save OBJ** for a
copy in local coordinates. **Copy Julia** gives you the same shape after
`using PlantGeom`. A local collection also lets you search by a model name,
a species or a historical drawing code.

Try **Pinnate leaf** and turn on **Skeleton**. Bend the rachis, then
choose a single leaflet under **Edit** and change its twist. Compare with
**Palmate leaf**, where the five leaflets share one attachment, or **Lobed
leaf**, where the tissue between the lobes forms a single blade. **Wind**
animates the preview only. Julia and OBJ keep the static geometry.

```@raw html
<iframe id="plantgeom-organ-library" title="PlantGeom organ library" src="organ-library/index.html" width="100%" height="1120" style="border:0" allow="clipboard-write"></iframe>
```

## Give a shoot a shape

AMAPSim determines which organs grow, where they attach and how large they
are. PlantGeom turns those measurements into surfaces. Start with a single
internode 4 cm long and 3 mm wide. The stem is a tube generated from its
dimensions. It needs no drawing file.

```@example mesh-library
using AMAPSim, PlantGeom

shoot = build_initial_topology(internode_length=4.0, internode_width=0.3)
build_geometry!(shoot; internode_sides=8, cap_ends=true)
stem = shoot.internode[:geometry]
(; sides=stem.n_sides, caps=stem.cap_ends)
```

This uses `organ_prototype(:internode; n_sides=8, cap_ends=true)`. The shape
of the cross section becomes smoother as you increase `internode_sides`.
The botanical dimensions stay the same.

## Try a different leaf

A prototype is a recipe for placing a shape on each matching organ. Look
up the built-in leaf recipes and the changes each one supports.

```@example mesh-library
leaves = mesh_catalogue(; historical=false, organ=:leaf)
[(leaf.name, leaf.modes) for leaf in leaves]
```

Try a tree blade on the [coffee example](coffee.md) in a fresh session
with the root project active. Its model produces actual `:Leaf` nodes.
The example below keeps the simulated organs and substitutes a simple
blade for the measured coffee outline.

```julia
using AMAPSim, PlantGeom
include(joinpath(pkgdir(AMAPSim), "examples", "coffee", "run.jl"))
tree = grow_coffee(3; seed=2026, reconstruct_geometry=false).result
blade = organ_prototype(:broadleaf; bend=15, twist=8)
build_geometry!(tree; organ_prototypes=Dict(:Leaf => blade))
write_plant("broadleaf.opf", tree)
```

Open the OPF in a viewer, or use `plantviz(tree.topology; reconstruct_geometry=false)`
with [WGLMakie](65-interactive-visualization.md). Try `:cereal` in place
of `:broadleaf` and compare the outlines. Both use the same insertion point,
initial tangent (+X), width direction (+Y) and upper face (+Z). Measure
length along the midrib. The cereal outline alone will not make a coffee
leaf narrower. Its width still comes from the plant.

Choose the recipe according to what you measured.

- **Fixed** keeps the drawing's existing relief and scales it to fit the
  organ. With the local archive, try `organ_prototype("feulit2")`. Check the
  insertion point and tangent before using a historical shape.
- **Parametric** prescribes the final shape. Above, the tip turns 15°
  toward local −Z and the blade twists 8° around the midrib.
- **Mechanical** starts from an unloaded shape. For example, try
  `organ_prototype(:broadleaf; rest_bend=5, load=0.001, rigidity=2.0)`.
  With centimetres, use N/cm for the uniform load and N cm² for flexural
  rigidity. These illustrative values model a small extra deflection
  under gravity. A drooping drawing alone cannot tell you its unloaded
  curvature or stiffness.

## Interpret historical names

In the [Rauh model](rauh.md), drawing numbers 1–4 map to the internode
`entn105`, 5 to the flower `fleu101` and 6 to the leaf `feulit2`. The table
calls all six rows *entre-noeud*. Check the production that uses a drawing
before assigning its botanical role. A table entry tells you which model
declares the shape. Its appearance in a run depends on development.

The gallery groups aliases and leaves out procedural stems and scenery.
With the optional local archive installed, search for `merisier` to compare
the [wild cherry](cherry.md) leaves, flowers and fruits. The following
query lists the same species in Julia.

```julia
using PlantGeom
mesh_catalogue(; species="Wild cherry")
flower = reference_mesh("fleu101")
```

`build_geometry!` accepts `:Leaf` and `:Internode` prototypes. Inspecting a
flower drawing does not create a flowering rule. For a raw FPA file,
identify the leaf-producing rules first as in the
[coffee model](53-coffee-growth-and-geometry.md). See
[Give organs shape](shape.md) for measurements. The **Reference mesh library**
section of `docs/README.md` in your AMAPSim checkout explains how to install
the local archive.
