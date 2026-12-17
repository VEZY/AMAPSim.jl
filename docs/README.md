# Build and review the AMAPSim guide

Use the docs project in a fresh Kaimon session and work from the repository
root. The docs project points at the local AMAPSim checkout and pins
PlantSimEngine and PlantGeom. The static export includes the growth controls
and the parameter filter. Running the local reference-axis workshop is optional.

```julia
import Pkg
Pkg.instantiate()
include("docs/test/runtests.jl")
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
