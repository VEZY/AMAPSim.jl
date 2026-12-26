# Build and review the AMAPSim guide

The [published guide](https://vezy.github.io/AMAPSim.jl/) opens the latest
release, or [dev](https://vezy.github.io/AMAPSim.jl/dev/) before the first
release. Use the version menu in the top bar to switch guides.

Use the docs project in a fresh Kaimon session and work from the repository
root. The docs project points at the local AMAPSim checkout. PlantSimEngine
0.16 and PlantGeom 0.21.1 come from General. The static export includes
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

Open the [branching lab](http://127.0.0.1:8000/branching-lab.html) in a
browser with WebAssembly GC. With WebGL 2, E opens with PlantGeom organs.
Switch between Skeleton, Branches and Plant, then try Wind. The stage and
measurements should stay fixed. Without WebGL 2, the skeleton is still
interactive. Compare B and C at stage 3 and check that four axes give six
and nine segments. Set `ENV["AMAPSIM_CHECK_WASM"] = "true"`
before the test include to compare the two shipped modules with 134 native
field trees, 700 wild cherries and 800 Rauh simulations, as in CI (Node 24). On the
[wild cherry page](http://127.0.0.1:8000/cherry.html) compare seeds 1
and 2 at stage 6, then return to seed 1 at stage 2 and count 25 leaves.
On [Rauh](http://127.0.0.1:8000/rauh.html) the same two seeds at stage 2
give five and four inflorescences. At stage 4, set **Branching** to 60%.
The same seeds give 58 and 67 developed branches. In **Plant**, turn
**Leaf insertion** from 45° to 90° without changing the branch count.
The test suite compares 64 additional edited cases against native Julia.
Follow the [calibration exercise](http://127.0.0.1:8000/calibrate.html)
and check for a prediction of seven segments versus six observed. Open the
fitted tree in 3D from the last step. F should show seven segments with
a combined length of 9.8 cm at stage 3.
See the [compiler and validation notes](wasm/README.md) to regenerate
the modules and their PlantGeom drawings.

## Reproduce the Rubi calibration

Open [Calibrating Rubi](http://127.0.0.1:8000/54-coffee-calibration.html).
At 100 cm², check 3.53 mm for the refitted section and 5.20 mm for
the gallery. Switch the dashed line to the diameter floor (3.58 mm).
Zoom in on small branches. In the stem plot, compare rank 1 from
both ends and inspect the interpolated diameter at mid-length.

The page uses checked-in aggregate results. A normal build runs
without access to the individual trees. Follow the [Rubi calibration
example](../examples/coffee/calibration/README.md) to fit from the public
summaries or to reproduce every figure from authorized individual data.

For a full check, use a Julia session in `examples/ecophysiology`. Set
`RUBI_SOURCE` to an absolute path to the ZIP or the local tar artifact.

```julia
using AMAPSim
include(joinpath(pkgdir(AMAPSim), "examples", "coffee", "calibration", "replay.jl"))
RubiReplay.replay(ENV["RUBI_SOURCE"])
```

The optional `output` keyword writes the verified summary to a new file.
The runner discards the private tables after the comparison. When changing
a model, inspect the first difference reported by the check before updating
the figures. The calibration README lists the seven inputs for a manual run.

At horizon 3, check that the history plot reaches 615.9 emitted and
538.5 standing leaves. The script matches sites by branching order,
axis size and relative rank. It shortens a simulated shoot's development
window when its first emission would predate its insertion. It recalibrates
foliage and diameters on the same nine training trees for each held-out
tree. Check the positional comparison on long branches (167 of 504
basal and 482 of 504 apical positions with a blade). The two baselines
use training trees only. For a rank missing in training, use the order
mean. Only the conditional history adds estimated fallen blades to the
recorded foliage. The simulated predictor uses no recorded blade areas
or counts from the held-out tree.

Review the group sizes, parameters, held-out errors and mass estimates
before updating the figures. The Julia script fits the curves on individual
branches and publishes only summaries. Keep the checks in `docs/test`,
the asset hashes in `docs/assets.toml`, the release checklist and the
[calibration decisions](src/54-coffee-calibration.md) together.

## Replay the coffee light experiment

On the Arabica coffee page, follow the link to the neighbour experiment.
At age 1.5 with the older tree to the east, the four internodes should add
up to about 13.81 cm. Turn off light-dependent elongation to recover 16 cm.
Turn off phototropism too to bring the tip back to the vertical guide.

The browser loads the twelve recorded scenarios only near the viewer.
To regenerate them, open a fresh Kaimon session in `examples/ecophysiology`.
See the [coupling setup](src/59-leaf-photosynthesis-and-allocation.md).

```julia
import Pkg
Pkg.instantiate()
using AMAPSim
include(joinpath(pkgdir(AMAPSim), "docs", "coffee_light.jl"))
CoffeeLightReplay.generate()
```

This writes `docs/src/assets/coffee-light/data.js` from the same
`run_example` as the tutorial. The exporter records the projected
geometry at each of four leader emissions. Update the changed asset
hashes in `docs/assets.toml` and `docs/src/92-release-checklist.md`.

## Verify the field reading exercise

Open [Read a coffee tree](http://127.0.0.1:8000/read-coffee.html). In **Tip**,
replay each history and check the scale scars and dead tips. In **Timing**,
watch the first bud develop over three steps. Count lateral internodes
at node 1, with 0, 1, 2 for syllepsis and 0, 0, 1 for prolepsis.
Check the same sequence in **G · Follow one bud**. In **Axes**, reveal the two orders
and check their overhead view. **Rank** shows one primary with 17 metamers
at rank 8 and two with 6 each at rank 18. **Spread** shows 5 to 22 extended
secondary axes. Run `node docs/test/reading.mjs` to check the event records,
diagrams and local CSV reader. CI also runs it with the Wasm tests.

The woody axis records come from the root Julia project. To refresh them in
a Kaimon session, use a temporary directory and compare the candidate to the
version under `docs/src/assets/branching`.

```julia
include("docs/coffee_skeletons.jl")
scratch = mktempdir(; prefix="coffee-skeletons-")
candidate = joinpath(scratch, "coffee-skeletons.mjs")
CoffeeSkeletons.generate(candidate)
read(candidate) == read(joinpath("docs", "src", "assets", "branching", basename(candidate)))
```

The example keeps the 20 declared seeds and the final horizon. Each row
holds the one-based parent row (0 for the trunk), attachment rank, rounded
azimuth in degrees, initiation tick and each internode emission tick.
There are 10,000 ticks per stage. The slider replays the trunk events and
all concurrent or earlier lateral events. Confirm the rank examples and
population statistics after any change. Update the asset ledger and release
checklist together. Keep field files out of the web assets.

## Publish a version

The Docs workflow updates `dev` on documentation builds from `main`. A push
of a tag such as `v0.1.0` requests a build of that tag from the workflow on
`main`, the branch allowed to deploy to Pages. The tagged commit must belong
to the history of `main`, and the tag must match the package version in
`Project.toml`. Preview tags such as `v0.1.0-rc1` are excluded.

When TagBot uses the repository token, it requests a guide explicitly for
each new stable release. With an SSH key, the tag push starts Docs directly.
To retry a failed publication, select **Actions → Docs → Run workflow** on
`main` and enter the tag in **release**. Leaving the field blank runs the
checks only. Pull requests also run just the checks.

The `docs-pages` branch stores verified snapshots. Each publication
regenerates Bonito’s `versions.js`, the links at the original URLs and
the `stable/` redirects to the highest release. Retrying a release leaves
its archived guide unchanged. Run `python3 docs/test/versions_test.py` to
exercise the first release and later updates locally without creating tags.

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

## Refresh the interactive plants

The 3D viewer opens at the final stages of the nine growth plates. To refresh
coffee, wild cherry and Rauh, use a Kaimon session in the root environment.

```julia
include("docs/plant_motion.jl")
PlantMotion.generate()
```

For all nine, supply the database to
`PlantMotion.generate("/path/to/AmapSimEnv/bdd/ParameterFiles.Plant")`.
The exporter writes only the geometry in `docs/src/assets/motion`.
Wild cherry and Rauh run the same Wasm profiles as their experiment pages.
Their single recorded stages remain available offline. The other seven
profiles store one Julia snapshot per integer stage, through the limits in
`docs/plant_motion.jl`. Each frame shares triangle indices and stores
coordinates at 1/30,000 of its extent. Stems and eucalyptus blades share
unit templates across frames. Coffee blades retain five rails at 15 positions
through stage 3 and three rails at eight positions for stages 4–6.
Pine axes use a minimum display diameter.
The coconut palm uses one guide per leaflet, spanning all five drawings.

Review the changed scenes and update the same two SHA-256 inventories.
On the gallery page, compare each still plant with its growth plate. Check
that changing the bend keeps the base fixed, wind pauses and resumes, and
**Reset** restores the opening stage. For eucalyptus, choose **Max** 32,
press **Grow** and check for 1,232 organs. Raise the limit to 40 and
look for 2,218 organs. The browser requests one scene at a
time. It shows the last WebP image if WebGL 2 is unavailable.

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
