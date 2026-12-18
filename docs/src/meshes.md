# Reference meshes

Choose a drawing to inspect it in 3D. Search by **mesh name** or **model**.
Drag to turn the shape, or focus it and use the arrow keys.

```@raw html
<div class="mesh-bank" data-mesh-bank>
  <div class="mesh-find">
    <input type="search" aria-label="Search meshes and models" placeholder="Search shapes or models" autocomplete="off">
    <select aria-label="Drawing category"><option value="">All shapes</option></select>
    <output aria-live="polite">Loading…</output>
  </div>
  <div class="mesh-detail" hidden>
    <div class="mesh-stage">
      <canvas tabindex="0" aria-label="Rotate the selected mesh with arrow keys"></canvas>
      <div class="mesh-view"><button data-wire aria-pressed="false">Wireframe</button><button data-reset>Reset view</button></div>
    </div>
    <div class="mesh-info">
      <span data-origin></span><strong data-name></strong>
      <div data-size></div>
      <div data-uses></div>
      <code data-snippet></code>
      <div class="mesh-actions"><button data-copy>Copy Julia</button><button data-export>Save OBJ</button></div>
    </div>
  </div>
  <div class="mesh-results"></div>
  <div class="mesh-pages"><button data-prev>← Previous</button><span></span><button data-next>Next →</button></div>
  <noscript>Enable JavaScript for the interactive views. The Julia examples below work independently.</noscript>
</div>
```

## Use a shape in Julia

Each entry gives you a fresh `PlantGeom.RefMesh`. Its `mesh` field holds
the points and triangles. The viewer fits each drawing to its own frame.
It uses illustrative colours and leaves the coordinates unchanged.

```@example mesh-library
using AMAPSim, PlantGeom

drawings = mesh_catalogue(; historical=false)
[(d.name, d.category) for d in drawings]
```

Give an internode its length and diameter, then assign a prototype. The
prototype scales the reference shape to the dimensions on the plant.

```@example mesh-library
shoot = build_initial_topology(internode_length=4.0, internode_width=0.3)
shape = reference_mesh("internode")
prototype = PlantGeom.RefMeshPrototype(shape; warn=false)
build_geometry!(shoot; organ_prototypes=Dict(:Internode => prototype))
(length(PlantGeom.GeometryBasics.coordinates(shape.mesh)),
 length(PlantGeom.GeometryBasics.faces(shape.mesh)))
```

For an architecture that produces `:Leaf` nodes, use a leaf drawing with
`organ_prototypes=Dict(:Leaf => PlantGeom.RefMeshPrototype(reference_mesh("blade"); warn=false))`.
The reconstruction API currently accepts `:Internode` and `:Leaf`. Other
drawings can be inspected with `mesh(reference_mesh("blossom").mesh)` after
loading WGLMakie. A flower mesh alone does not create a flowering rule.

## Load the historical library

With the matching local archive, run this once from your AMAPSim checkout.
The installer checks the pinned Julia artifact hash. The archive is separate
from the repository. You can also build it from the original `AmapSimEnv`
folder with the instructions in `docs/README.md`.

```julia
include(joinpath(pkgdir(AMAPSim), "dev", "mesh_library.jl"))
MeshLibrary.install("/path/to/AMAPSim-symbols.tar.gz")
flower = reference_mesh("fleu101")
filter(row -> any(s -> startswith(s, "mod_Rauh "), row.uses), mesh_catalogue())
```

## Read the historical names

The six built-in forms are schematic. If the optional AMAPsim library is
installed, `mesh_catalogue()` also lists the locally available SMB drawings.
The **model and number** pairs in the viewer come from DTA tables paired
with FPA files. A number is local to one table. A listed association means
the file declares the drawing. It may never be used during a particular run.

For [Rauh](rauh.md), law 14 selects a drawing number at each physiological
age. The drawing table assigns `entn105` to numbers 1–4, `fleu101` to 5
and `feulit2` to 6. All six rows share the label `entre-noeud`. Read the
shape and the production together before you assign a botanical role.
The [merisier](cherry.md) instead has several different leaf, flower and
fruit shapes. **Unclassified** means we have not established the drawing
category. Two names can refer to identical coordinates.

For SMB drawings the longitudinal coordinate is `x`. The two transverse
coordinates follow the normal and secondary axes of the organ. The viewer
triangulates the surface and omits zero-area triangles. It does not import
textures or simulate the original materials.

See [Give organs shape](shape.md) for dimension measurements and
[Interactive visualization](65-interactive-visualization.md) for a whole plant.
