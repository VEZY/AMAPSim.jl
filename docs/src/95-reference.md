# [Reference](@id reference)

## Contents

For managed profiles, use [`prune_axis!`](@ref) to remove a living lateral axis and
[`management_table`](@ref) to inspect the cut history.

```@contents
Pages = ["95-reference.md"]
```

## Index

```@index
Pages = ["95-reference.md"]
```

## User workflow API

`using AMAPSim` imports only the concise composition and execution surface.
The release gate pins these names so adding an expert kernel cannot silently
expand every user's namespace.

| Purpose | Public names |
| --- | --- |
| Results and definition types | [`AxisCategory`](@ref), [`PlantTemplate`](@ref), [`PlantInstance`](@ref), [`SceneDefinition`](@ref), [`SwitchingModel`](@ref), [`AMAPSimParameters`](@ref), [`AMAPSimTopology`](@ref), [`GeneratedPlant`](@ref), [`LegacyParameterError`](@ref) |
| Native applications | [`Apply`](@ref), [`Plant`](@ref), [`Axes`](@ref), [`ApicalMeristems`](@ref), [`GrowthUnits`](@ref), [`Leaves`](@ref), [`select_model_variant`](@ref) |
| Axis initiation | [`AbstractAxisCategoryInitiationModel`](@ref), [`AxisInitiationContext`](@ref), [`CategoryInitiationModel`](@ref), [`PhysiologicalAgeInitiation`](@ref), [`select_axis_category`](@ref) |
| Native TOML exchange | [`ModelParameterSpec`](@ref), [`ModelRegistry`](@ref), [`register_model!`](@ref), [`registered_models`](@ref), [`read_native_scene`](@ref), [`write_native_scene`](@ref) |
| Plant profiles | [`PlantProfile`](@ref), [`ProfiledPlant`](@ref), [`profile_registry`](@ref), [`available_models`](@ref), [`describe_model`](@ref), [`read_profile`](@ref), [`validate_profile`](@ref), [`inspect_profile`](@ref), [`with_parameter`](@ref), [`write_profile`](@ref), [`profile_geometry`](@ref), [`profile_series`](@ref), [`profile_dimensions`](@ref), [`profile_parts`](@ref), [`profile_editor`](@ref), [`editor_profile`](@ref) |
| Optional Bonito editor | [`scene_editor`](@ref), [`editor_scene`](@ref), [`editor_toml`](@ref), [`load_editor_toml!`](@ref) |
| Reference-axis workshop | [`reference_axis_editor`](@ref) opens the Bonito and Makie app. [`read_reference_axis_project`](@ref) loads the model and its role assignments in Julia. |
| PlantSimEngine composition | [`ArchitectureDevelopment`](@ref), [`ArchitectureCoordinator`](@ref), [`build_initial_topology`](@ref), [`add_initial_plant!`](@ref), [`build_model`](@ref), [`replace_model`](@ref), [`compile_plant_template`](@ref), [`compile_scene`](@ref) |
| Generation and advancement | [`generate_plant`](@ref), [`advance_by!`](@ref), [`advance_to!`](@ref) |
| Pre-creation intentions | [`GrowthIntent`](@ref), [`growth_intent_key`](@ref) |
| Geometry and visualization | [PlantGeom organ library](meshes.md), [`build_geometry!`](@ref), [`plantviz`](@ref plot-amapsim) |
| Inspection tables | [`event_table`](@ref), [`snapshot_table`](@ref), [`summary_table`](@ref), [`geometry_table`](@ref) |
| Parameters and exchange | [`read_parameters`](@ref), [`import_fpa`](@ref), [`read_native_scene`](@ref), [`write_native_scene`](@ref), [`read_plant`](@ref), [`read_legacy_plant`](@ref), [`write_plant`](@ref) |
| Provenance | [`run_manifest`](@ref), [`write_run_manifest`](@ref) |
| Expert namespace | [`AMAPSim.Modeling`](@ref) |

```@autodocs
Modules = [AMAPSim]
Public = true
Private = false
```

## Model-implementer API

Pure botanical laws, parameter constructors, stochastic transitions, stable
event-queue operations, topology diagnostics, and geometry kernels are an
explicit second tier:

```julia
using AMAPSim
using AMAPSim.Modeling
```

This keeps ordinary generation concise while retaining direct, documented
access for researchers who implement, validate, or wrap a model kernel. Every
`Modeling` binding aliases the same definition available as
`AMAPSim.<name>`; it does not introduce a parallel type hierarchy.

```@docs
AMAPSim.Modeling
```

```@autodocs
Modules = [AMAPSim]
Public = false
Private = true
Filter = object -> any(
    name -> getfield(AMAPSim, name) === object,
    AMAPSim.Modeling.API,
)
```
