module AMAPSim

import MultiScaleTreeGraph
import PlantGeom
import EzXML
using PlantGeom: plantviz
import PlantSimEngine
import Tables
import TOML
import LinearAlgebra

"""
    scene_editor(scene; registry=ModelRegistry(), readonly=false)

Create the optional Bonito native-scene editor. A method is installed when
Bonito v5 is loaded; Bonito remains outside AMAPSim's core dependencies.
"""
function scene_editor end

"""Open the optional Bonito editor on a local plant profile."""
function profile_editor end

"""Return the last validated profile of a Bonito profile editor."""
function editor_profile end

"""
    reference_axis_editor(path; historical_replay=nothing)
    reference_axis_editor(; name="AMAPsimPlant", historical_replay=nothing)

Open an FPA v2 file or a saved reference-axis workshop as a Bonito app.
Omit the path to start from AmapSimEdit's new-plant defaults.
Load Bonito and WGLMakie before calling this function. Each browser session
edits its own copy and can replay the edited architecture at several stages.
The workshop in `examples/reference_axis` also supplies the historical LP64
replay through `historical_replay` and makes it the initial simulation mode.
"""
function reference_axis_editor end

"""Return the last valid [`SceneDefinition`](@ref) held by a scene editor."""
function editor_scene end

"""
    editor_toml(editor; draft=false)

Return the canonical TOML for the last valid editor scene. With `draft=true`,
return the possibly invalid unsaved text retained by the editor.
"""
function editor_toml end

"""
    load_editor_toml!(editor, source) -> Bool

Try to load native TOML into an editor transactionally. Return `true` on
success. Invalid input remains visible as a draft and leaves the current valid
scene unchanged.
"""
function load_editor_toml! end

using DataStructures: PriorityQueue
using Distributions: Bernoulli, Binomial, Categorical, Geometric, NegativeBinomial, Normal, cdf, quantile
using Interpolations: Constant, Flat, Gridded, Linear, Previous, extrapolate, interpolate
using MultiScaleTreeGraph: Node,
    NodeMTG,
    index,
    link,
    node_id,
    scale,
    symbol,
    traverse
using PlantGeom: emit_internode!
using Random: AbstractRNG, Xoshiro, rand
using SHA

include("parameters/types.jl")
include("parameters/interpolation.jl")
include("parameters/legacy_schema.jl")
include("parameters/legacy_fpa.jl")
include("parameters/reference_axis_project.jl")
include("native/categories.jl")
include("native/physiological_age.jl")
include("native/initiation.jl")
include("native/applications.jl")
include("stochastic/sampling.jl")
include("development/event_queue.jl")
include("development/growth_intents.jl")
include("development/site_ledger.jl")
include("development/kernels.jl")
include("development/branching.jl")
include("development/bearer_branching.jl")
include("development/axis_growth.jl")
include("development/geometry.jl")
include("development/apical_plan.jl")
include("topology/schema.jl")
include("topology/validation.jl")
include("native/templates.jl")
include("native/replacement.jl")
include("native/switching.jl")
include("native/registry.jl")
include("native/toml_exchange.jl")
include("models/architecture_development.jl")
include("development/bud_break.jl")
include("native/fpa_import.jl")
include("geometry/drawings.jl")
include("geometry/reconstruction.jl")
include("outputs/mtg.jl")
include("outputs/legacy_architecture.jl")
include("outputs/tables.jl")
include("outputs/manifest.jl")
include("generation.jl")
include("geometry/expansion.jl")
include("geometry/secondary_growth.jl")
include("native/leaf_models.jl")
include("native/profiles.jl")
include("native/management.jl")
include("native/series.jl")
include("geometry/profile_geometry.jl")
include("geometry/details.jl")
include("geometry/grass.jl")
include("geometry/tiller.jl")
include("geometry/sheaths.jl")
include("geometry/coordination.jl")
include("geometry/woody.jl")
include("geometry/bearing.jl")
include("geometry/broadleaf_parts.jl")
include("geometry/head.jl")
include("geometry/cohorts.jl")
include("geometry/pinnate.jl")
include("outputs/profile_parts.jl")
include("modeling.jl")

export AMAPSimParameters,
    AMAPSimTopology,
    ArchitectureCoordinator,
    ArchitectureDevelopment,
    AbstractAxisCategoryInitiationModel,
    ApicalMeristems,
    Apply,
    AxisInitiationContext,
    AxisCategory,
    Axes,
    GeneratedPlant,
    GrowthUnits,
    GrowthIntent,
    CategoryInitiationModel,
    LegacyParameterError,
    Leaves,
    Modeling,
    ModelParameterSpec,
    ModelRegistry,
    PlantProfile,
    ProfiledPlant,
    profile_registry,
    read_profile,
    write_profile,
    inspect_profile,
    validate_profile,
    with_parameter,
    describe_model,
    available_models,
    profile_geometry,
    profile_series,
    profile_dimensions,
    profile_parts,
    management_table,
    prune_axis!,
    profile_editor,
    editor_profile,
    Plant,
    PlantInstance,
    PlantTemplate,
    PhysiologicalAgeInitiation,
    SceneDefinition,
    SwitchingModel,
    advance_by!,
    advance_to!,
    add_initial_plant!,
    build_model,
    build_initial_topology,
    build_geometry!,
    compile_plant_template,
    compile_scene,
    event_table,
    editor_scene,
    editor_toml,
    geometry_table,
    generate_plant,
    growth_intent_key,
    import_fpa,
    load_editor_toml!,
    plantviz,
    read_parameters,
    read_reference_axis_project,
    read_native_scene,
    read_plant,
    read_legacy_plant,
    reference_axis_editor,
    register_model!,
    registered_models,
    replace_model,
    run_manifest,
    scene_editor,
    select_axis_category,
    select_model_variant,
    snapshot_table,
    summary_table,
    write_native_scene,
    write_plant,
    write_run_manifest

end
