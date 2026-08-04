# Plant input and output

AMAPSim uses MTG with explicit structural, state, provenance, and geometry
attributes as its first supported architectural output. MultiScaleTreeGraph
already supplies the parser, writer, and round-trip contract, so AMAPSim adds
only a small user-facing boundary:

```julia
parameters = read_parameters("species.fpa")
topology = build_initial_topology(parameters)
write_plant("plant.mtg", topology)
restored = read_plant("plant.mtg")
```

[`write_plant`](@ref) infers MTG from the `.mtg` extension, refuses to replace
an existing file unless `overwrite=true`, and publishes through a temporary
file in the destination directory. Pass `format=:mtg` when the path has no
extension. [`read_plant`](@ref) returns the ordinary MultiScaleTreeGraph root,
so traversal, attribute access, and downstream PlantGeom reconstruction remain
available without an opaque AMAPSim wrapper.

OPF and OPS+OPF are deliberately not advertised yet. Supporting them requires
a selected historical dialect, reviewed reference files, a defined treatment
of organ prototypes and meshes, and exact round-trip or compatibility tests.
Requests for `.opf` currently fail explicitly instead of silently writing an
MTG under the wrong extension.
