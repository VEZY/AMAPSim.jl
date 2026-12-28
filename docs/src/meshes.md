# Reference meshes

Search by model, species or drawing code. Turn on **Skeleton** to see
where a leaf bends, then try **Wind** while you adjust the angles.

```@raw html
<p>Inspect <a href="?mesh=feujaca&amp;skeleton=compound&amp;overlay=skeleton#plantgeom-organ-library">a leaf with 24 side axes</a> or <a href="?mesh=feucafe&amp;skeleton=blade&amp;overlay=skeleton#plantgeom-organ-library">a coffee blade</a>.</p>
<iframe loading="lazy" id="plantgeom-organ-library" title="PlantGeom organ library" src="organ-library/index.html" width="100%" height="1120" style="border:0" allow="clipboard-write"></iframe>
```

**Copy Julia** gives you the expression to run after `using PlantGeom`.
**Save OBJ** exports the same static pose in local coordinates. Use
**Save GLB** to take the pose and its skeleton, when available, into a 3D
editor. Wind animates the preview only.

The AMAPSim symbol library, AMAP (CIRAD), is distributed under
[CC BY 4.0](https://creativecommons.org/licenses/by/4.0/). The gallery
keeps the credit and conversion details in each exported OBJ. The ten
procedural examples are part of PlantGeom under the MIT licence.

## Bend an existing drawing

In the **Skeleton** filter, choose **Estimated compound** and select
`feujaca`. Turn on **Skeleton** below the drawing. Change **Main bend** to
move all 24 side axes together. Now choose **Axis 3** under **Edit** or
click its line. Adjust **Axis bend** and **Axis twist** to change just
that part of the leaf.

To try this in Julia, give the third blade 35° of extra bend and 10° of
twist. The other blades keep their original angles.

```@example mesh-library
using AMAPSim, PlantGeom

bends = zeros(24)
twists = zeros(24)
bends[3] = 35
twists[3] = 10
leaf = reference_mesh("feujaca"; leaflet_bend=bends, leaflet_twist=twists)
leaf.name
```

Switch the filter to **Estimated blade** and select `feucafe`. Here a
single estimated midrib guides the whole coffee blade.

```@example mesh-library
coffee = reference_mesh("feucafe"; bend=15, twist=8)
coffee.name
```

PlantGeom estimates these axes from geometry. A side axis can follow a
lobe or a leaflet. The angles add to the existing curvature, and the load
that produced it is unknown. Some drawings omit the rachis or leave gaps
at the attachments. Thin lines bridge those gaps in the parametric
preview only. The Julia mesh and OBJ keep the original triangles.

To correct a guide, choose **Edit skeleton**, move the stations and try
**Test bend**. **Apply skeleton** saves a local copy in your browser.
Use **Save JSON** to reuse your changes in an AMAPSim simulation. With the
file saved beside your script, you can replace only the leaves on a tree.

```julia
blade = organ_prototype("feujaca"; skeleton="feujaca.skeleton.json", bend=15)
build_geometry!(tree; organ_prototypes=Dict(:Leaf => blade))
```

## Give a shoot a shape

AMAPSim determines which organs grow, where they attach and how large they
are. PlantGeom turns those measurements into surfaces. Start with a single
internode 4 cm long and 3 mm wide. The stem is a tube generated from its
dimensions. It needs no drawing file.

```@example mesh-library
shoot = build_initial_topology(internode_length=4.0, internode_width=0.3)
build_geometry!(shoot; internode_sides=8, cap_ends=true)
stem = shoot.internode[:geometry]
(; sides=stem.n_sides, caps=stem.cap_ends)
```

This uses `organ_prototype(:internode; n_sides=8, cap_ends=true)`. The shape
of the cross section becomes smoother as you increase `internode_sides`.
The botanical dimensions stay the same.

When your model creates a `:Leaf`, `:Flower` or `:Fruit`, `build_geometry!`
uses PlantGeom's `:broadleaf`, `:blossom` or `:berry` by default. An
`:Inflorescence` can also use a single schematic blossom. The bundled
Rauh and wild cherry models supply more specific drawings. The historical
[collection](collection.md) also has mappings for the coconut palm, beech,
two pines and a second cherry profile. An explicit
`organ_prototypes` entry takes priority for that role.

## Try a different leaf

A prototype is a recipe for placing a shape on each matching organ. Look
up the built-in leaf recipes and the changes each one supports.

```@example mesh-library
leaves = mesh_catalogue(; historical=false, organ=:leaf)
[(leaf.name, leaf.modes) for leaf in leaves]
```

Clear the filters, choose **Bipinnate leaf** and turn on **Skeleton**.
Bend the main rachis. Click a blue pinna and bend it to see its seven
leaflets follow. Pick one yellow leaflet to twist it on its own.

Compare **Pinnate leaf**, with leaflets directly on the rachis,
**Palmate leaf**, where five leaflets share one attachment, and **Lobed
leaf**, where the tissue between the lobes forms a single blade.

In Julia, give the third of eight pinnae a bend of 55°.

```@example mesh-library
leaf = reference_mesh(:bipinnate; bend=18, twist=8,
    branch_bend=[20, 20, 55, 20, 20, 20, 20, 20], branch_twist=6,
    leaflet_bend=14, leaflet_twist=8)
leaf.name
```

[Install the coffee example dependencies](@ref coffee-example-setup), then
try a tree blade on the [coffee example](coffee.md) in a fresh Julia session
with the same environment. Its model produces actual `:Leaf` nodes.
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
  organ. Try `organ_prototype("feulit2")`. Check the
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
Search for `merisier` to compare
the [wild cherry](cherry.md) leaves, flowers and fruits. The following
query lists the same species in Julia.

```julia
using PlantGeom
mesh_catalogue(; species="Wild cherry")
flower = reference_mesh("fleu101")
```

### Load your own drawing table

Put `tree.dta` beside `tree.fpa`. When you call `read_parameters("tree.fpa")`,
AMAPSim reads the table once. The physiological age of each growth unit
selects a number on the FPA symbol curve. The table links that local number
to a PlantGeom drawing.

Try swapping the blade of the Rauh model for `feucafe`. This small example
changes the appearance of the leaves while keeping the same growth rules.

```@example mesh-library
rauh = joinpath(pkgdir(AMAPSim), "test", "fixtures", "native_originals", "mod_Rauh.fpa")
parameters = mktempdir() do folder
    table = joinpath(folder, "alternative.dta")
    write(table, """
    6 symbole(s)
    entre-noeud 1 entn105 6
    entre-noeud 2 entn105 6
    entre-noeud 3 entn105 6
    entre-noeud 4 entn105 6
    fleur 5 fleu101 6
    feuille 6 feucafe 6
    """)
    read_parameters(rauh; drawings=table)
end
parameters.source.drawings.symbols[6]
```

Use `generate_plant(parameters; stage=2)` and `build_geometry!` as usual.
Keep using `product_symbols` to declare botanical identities independently.
The drawing reader uses the exact PlantGeom name, including aliases. It
ignores old directory paths and the material section. Numbered `entn`,
`nentn` and `fentn` stems use procedural tubes.

At import, AMAPSim warns about drawing names outside the catalogue
(`parameters.source.drawings.unresolved`) and missing IDs at the knots
of the FPA symbol curve (`parameters.source.drawings.undeclared`).
Interpolation can produce other IDs between knots. For example, a linear
change from 1 to 3 can select drawing 2. If it is absent, the organ uses
its default shape. The run manifest records both file digests.

The same keyword works with `generate_plant` and `import_fpa` when you give
them a file path. Pass `drawings=nothing` to skip automatic lookup. A
stream also skips it.
Without a table, AMAPSim recognizes reviewed FPA files by their SHA-256
digest. Renaming one preserves its match. A new file with the same name
can use entirely different drawing numbers.

### Fit and replace a drawing

The original LineTree convention gives each vertex a position along the
organ (`x` times its length), along the normal (`y` times the local
diameter) and along the secondary axis (`z` times that diameter). The
diameter varies linearly from base to tip. For instance, `feulit2` spans
0.30 across the drawing, giving a 9 cm blade at a constant 30 cm diameter.
If you explicitly supply `organ_prototype("feulit2")`, PlantGeom instead
fits the blade's full span to the node's `Width`.

Try replacing just the drawing of the inflorescences. The first OPF
uses `fleu101` and the second uses PlantGeom's generic blossom. The leaves
keep their `feulit2` drawing.

```julia
using AMAPSim, PlantGeom
path = joinpath(pkgdir(AMAPSim), "test", "fixtures", "native_originals", "mod_Rauh.fpa")
profile = joinpath(pkgdir(AMAPSim), "examples", "organs", "rauh.toml")
tree = generate_plant(path; stage=2, seed=1, product_symbols=profile)
build_geometry!(tree)
write_plant("rauh.opf", tree)
build_geometry!(tree; organ_prototypes=Dict(:Inflorescence => organ_prototype(:blossom)))
write_plant("rauh-blossom.opf", tree)
```

Both files keep the same [`:Inflorescence` nodes](@ref inspecting-products).
If you omit the profile, the raw FPA keeps the historical `:Internode`
symbol and you can target the floral drawing with `:Flower` instead.
For a new species, [identify the leaf-producing rules](53-coffee-growth-and-geometry.md)
and [measure the organs](shape.md). The **Reference mesh library** section
of `docs/README.md` explains how to compare drawings with the C++ reader.
