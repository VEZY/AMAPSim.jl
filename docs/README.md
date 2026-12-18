# Build and review the AMAPSim guide

The [published guide](https://vezy.github.io/AMAPSim.jl/) follows `main`.
The Docs workflow builds and checks the site, then publishes the verified
`docs/build` directory through GitHub Pages. Pull requests, tags and manual
workflow runs validate the site without replacing the public version.

Use the docs project in a fresh Kaimon session and work from the repository
root. The docs project points at the local AMAPSim checkout and pins
PlantSimEngine. PlantGeom 0.21 comes from General. The static export includes
the growth controls and the parameter filter. Running the local reference-axis workshop is optional.

```julia
import Pkg
Pkg.instantiate()
using AMAPSim, Documenter
include(joinpath(pkgdir(AMAPSim), "docs", "test", "runtests.jl"))
```

Serve the output from the checkout with
`python3 -m http.server 8000 --bind 127.0.0.1 --directory docs/build`.
Open [the home page](http://127.0.0.1:8000/). Test the stage slider and
keyboard controls, check the four silhouettes under **Build the axes**, and
search for **immediate probability** in the catalogue. The catalogue and
teaching silhouettes are regenerated from the schema and FPA files during
each export.

## Refresh the growth plates

The site uses the committed WebP images. The following optional regeneration
step renders real simulations into RGBA frames with a depth buffer and a
fixed camera for each sequence. It needs no GPU. Start in the **root** Julia project, which includes the coffee driver’s Distributions and Tables dependencies.

```julia
include("docs/growth.jl")
frames = mktempdir(; cleanup=false)
GrowthGallery.generate(frames)
println(frames)
```

To also render the six historical profiles, use a local copy of the AMAPsim
database and run the following in the same session.

```julia
include("docs/archived_growth.jl")
ArchivedGrowth.generate(frames, "/path/to/AmapSimEnv/bdd/ParameterFiles.Plant")
```

Run `python3 docs/encode_growth.py /path/to/frames` with Pillow installed.
Append `--archive` only if all nine sequences are available. Each row of
a sheet contains five frames. The last frame doubles as the fallback image.
Check the projected plant, frame counts, final stage and seed against each
gallery caption before updating the SHA-256 values in `docs/assets.toml` and
`docs/src/92-release-checklist.md`. Rebuild and run the static checks again.

## Reference mesh library

The [AMAPSim example](src/meshes.md) embeds the PlantGeom organ gallery.
The default build includes ten procedural examples and 818 historical
shapes, including in CI. The PlantGeom package contains 908 original SMB
drawings with aliases grouped for browsing. These drawings are from the
AMAPSim symbol library, AMAP (CIRAD), under
[CC BY 4.0](https://creativecommons.org/licenses/by/4.0/).
The gallery needs no extra archive or installation.

From the docs project in Kaimon, build and test the site.

```julia
using Documenter, AMAPSim
include(joinpath(pkgdir(AMAPSim), "docs", "test", "runtests.jl"))
```

Open `meshes.html?mesh=bipinnate` to try the recursive skeleton and wind.
Use `meshes.html?mesh=feujaca&skeleton=compound&overlay=skeleton` to
inspect the 24 estimated side axes, or change the drawing to `feucafe`
and the filter to `skeleton=blade` for a single estimated midrib.
Search for `mod_Rauh` and `merisier`, rotate the mesh, and export an OBJ
to check its surface in an external viewer. The OBJ has the same local
coordinates as the static Julia mesh. Use `mesh_catalogue(; species="Wild cherry")`
to find a drawing in Julia.

### Compare with the full legacy archive

For C++ parity checks only, use the complete archive including scenery
and internodes. From a Kaimon session at the package root, install the
matching archive.

```julia
using PlantGeom
include(joinpath(pkgdir(PlantGeom), "dev", "install_drawings.jl"))
install_drawings("/path/to/AMAPSim-symbols.tar.gz")
```

If you have the original `AmapSimEnv` tree instead, use the following build
command. It reads `symboles/*.smb` and
the `.dta` tables beside `.fpa` files in `bdd/`. The builder checks the
result against PlantGeom's `Artifacts.toml`. It never changes the pin.

```julia
include("dev/mesh_library.jl")
report = MeshLibrary.build("/path/to/AmapSimEnv";
    archive="/path/to/AMAPSim-symbols.tar.gz")
report.rejected
```

The raw archive has 1,024 readable historical names, 938 distinct SMB files by
SHA-256 and 154 associations to 31 names in 25 example drawing tables.
The import skips 20 files without a readable indexed surface. The artifact
records their names and the rejection reasons. The original source files
remain unchanged. The reader preserves the reference coordinates and uses
a triangle fan for each polygon, dropping zero-area triangles. It does not
read complete LineTree scenes, textures or material properties.

For a local cross-check, export all 1,024 original surfaces from the installed
artifact, including aliases and drawings excluded from the gallery. Use a fresh
Kaimon session at the AMAPSim package root.

```julia
include("dev/mesh_library.jl")
open(MeshLibrary.write_surfaces, "/tmp/amapsim-meshes.tsv", "w")
```

Compile the standalone SMB observer against the original OutputObj sources.
Then compare the coordinates and triangle indices with that reader.

```sh
obj=/path/to/thevitisnew/src/VitisPlugins/OutputObj
g++ -std=gnu++11 -fpermissive -I"$obj" reference/legacy/cpp/smb_symbol_observer.cpp \
    "$obj/common.cpp" -o /tmp/smb-observer
python3 dev/check_mesh_gallery.py /tmp/smb-observer /path/to/AmapSimEnv/symboles \
    /tmp/amapsim-meshes.tsv
```
