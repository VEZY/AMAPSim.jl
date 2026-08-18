# Young coffee architecture

This standalone example grows a young *Coffea arabica* plant from a complete
AMAPSim version-2 parameter file. The model is a research-backed teaching
example of a simplified Roux architectural programme; it is not a calibrated
cultivar, phenology, or yield model.

The generated topology contains an orthotropic PA1 trunk, opposite pairs of
immediate PA2 primary branches, and immediate nature-2 leaf axes. AMAPSim
decides when and where every organ occurs. During geometry reconstruction,
woody internodes use PlantGeom tubes while every leaf instances the same
normalized reference mesh. Leaves differ only by translation, rotation, and
scale; the mesh is not tessellated separately for each leaf.

## Run it

Start a Kaimon-controlled Julia session with this directory as its project,
then evaluate:

```julia
include("run.jl")
main()
```

The full run generates original SVG projections for the three documented developmental stages, validates
the final topology and geometry, checks reconstruction idempotence, evaluates
the 20 fixed seeds `2026:2045`, exports MTG and OPF plants, and renders the
reviewed views.

For a quicker check with three ensemble seeds and no rendering:

```julia
include("run.jl")
main(smoke=true, output_dir=mktempdir())
```

To inspect one plant without writing output files:

```julia
snapshot = grow_coffee()
validate_architecture(snapshot)
validate_geometry(snapshot)
```

Generated files are written to `output/`, which is ignored by Git. Pass an
explicit `output_dir` to preserve several runs independently.

## Reproducibility and scope

- `input/coffee_demo.fpa` contains every AMAPSim version-2 field used by the
  example, including explicitly neutralized processes.
- `input/parameter_provenance.toml` classifies the retained values as observed,
  derived, authored, implementation-derived, or tuned and records the source
  URLs and access dates.
- `geometry/coffee_leaf_reference.jl` constructs the repository-owned original
  reference mesh once. Its petiole attaches at the origin, the midrib follows
  `+x`, blade width follows `y`, and the upper surface faces `+z`.
- `run.jl` fixes the canonical seed, the 20-seed ensemble, acceptance checks,
  exports, and artifact hashes.
- `Project.toml` and `Manifest.toml` define the example environment using the
  sibling development checkouts recorded in the source table.

Lengths at the AMAPSim and PlantGeom boundary are centimetres. The integer
developmental stages are abstract AMAPSim horizons and have no calendar-time
interpretation in this example.
