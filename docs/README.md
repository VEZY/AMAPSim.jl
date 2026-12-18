# Build and review the AMAPSim guide

Use the docs project in a fresh Kaimon session and work from the repository
root. The docs project points at the local AMAPSim checkout and pins
PlantSimEngine and PlantGeom. The static export includes the growth controls
and the parameter filter. Running the local reference-axis workshop is optional.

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

The normal build includes six schematic shapes. An optional local Julia
artifact holds the AMAPsim SMB surfaces and their DTA associations. The
repository contains only its tree hash. Loading AMAPSim never downloads it.
Keep the historical archive and any build that embeds it local unless you
have permission to redistribute the drawings.

From a Kaimon session at the package root, install the matching archive.

```julia
include("dev/mesh_library.jl")
MeshLibrary.install("/path/to/AMAPSim-symbols.tar.gz")
using AMAPSim
filter(row -> row.name == "fleu101", mesh_catalogue())
```

If you have the original `AmapSimEnv` tree instead, use the following build
command after including the script above. It reads `symboles/*.smb` and
the `.dta` tables beside `.fpa` files in `bdd/`. The builder checks the
pinned tree hash. Only maintainers reviewing a different library should
pass `pin=true` to change `Artifacts.toml`.

```julia
report = MeshLibrary.build("/path/to/AmapSimEnv";
    archive="/path/to/AMAPSim-symbols.tar.gz")
report.rejected
```

This revision has 1,024 usable historical names, 938 distinct SMB files by
SHA-256 and 154 associations to 31 names in 25 example drawing tables.
The import skips 20 files without a readable indexed surface. The artifact
records their names and the rejection reasons. The original source files
remain unchanged. The reader preserves the reference coordinates and uses
a triangle fan for each polygon, dropping zero-area triangles. It does not
read complete LineTree scenes, textures or material properties.

For a **local** site with the installed artifact, build from the docs project
in Kaimon. CI always exports the schematic collection alone.

```julia
using Documenter, AMAPSim
withenv("AMAPSIM_DOCS_MESHES" => "true") do
    include(joinpath(pkgdir(AMAPSim), "docs", "test", "runtests.jl"))
end
```

Open `meshes.html?mesh=fleu101`. Compare the profiles for `mod_Rauh` and
`merisier`, rotate the mesh, and export an OBJ to check its surface in an
external viewer. The OBJ has the same local coordinates as the Julia mesh.

For a local cross-check, compile the existing standalone SMB observer against
the original OutputObj sources. Then compare the complete historical build
with that reader. Replace the two paths with your local copies.

```sh
obj=/path/to/thevitisnew/src/VitisPlugins/OutputObj
g++ -std=gnu++11 -fpermissive -I"$obj" reference/legacy/cpp/smb_symbol_observer.cpp \
    "$obj/common.cpp" -o /tmp/smb-observer
python3 dev/check_mesh_gallery.py /tmp/smb-observer /path/to/AmapSimEnv/symboles
```
