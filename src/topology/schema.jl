"""
Numerical MTG scales used by the AMAPSim architecture schema.

The logical hierarchy is represented by symbols as well as numerical scales.
Axes always remain at `axis` scale; a lateral axis records its physical
attachment site by stable node ID rather than changing scale.
"""
const AMAPSIM_MTG_SCALES = (
    scene=0,
    plant=1,
    axis=2,
    annual_shoot=3,
    growth_unit=4,
    growth_cycle=5,
    zone=6,
    phytomer=7,
    # Legacy v0.1 input only. Canonical v0.3 scenes never emit TestSite.
    test_site=7,
    organ=8,
)

"""Symbols used by the initial AMAPSim MTG schema."""
const AMAPSIM_MTG_SYMBOLS = (
    scene=:Scene,
    plant=:Plant,
    axis=:Axis,
    annual_shoot=:AnnualShoot,
    growth_unit=:GrowthUnit,
    growth_cycle=:GrowthCycle,
    zone=:Zone,
    phytomer=:Phytomer,
    # Legacy v0.1 input only. Canonical v0.3 scenes never emit TestSite.
    test_site=:TestSite,
    internode=:Internode,
    bud=:Bud,
    leaf=:Leaf,
)

const _AMAPSIM_LEGACY_MTG_SCHEMA_VERSION = "0.1"
const _AMAPSIM_PREVIOUS_MTG_SCHEMA_VERSION = "0.2"
const _AMAPSIM_MTG_SCHEMA_VERSION = "0.3"

function _reject_mtg_runtime_status(node, context::AbstractString)
    attributes = MultiScaleTreeGraph.node_attributes(node)
    haskey(attributes, :plantsimengine_status) || return nothing
    throw(ArgumentError(
        "$context cannot initialize MTG node $(node_id(node)): " *
        "attribute :plantsimengine_status is obsolete runtime state. " *
        "Remove it from each affected node with " *
        "delete!(node, :plantsimengine_status), or regenerate the persisted " *
        "MTG/OPF with the current writer, " *
        "and retrieve runtime state with PlantSimEngine.model_status(model, node).",
    ))
end

"""
    AMAPSimTopology

Handles to the nodes created by [`build_initial_topology`](@ref). The fields are
ordinary MultiScaleTreeGraph nodes; `scene` is the graph root.
"""
struct AMAPSimTopology{N}
    scene::N
    plant::N
    axis::N
    annual_shoot::N
    growth_unit::N
    growth_cycle::N
    zone::N
    phytomer::Union{Nothing,N}
    internode::N
    bud::N
end

function _validate_topology_count(value::Integer, name::AbstractString; allow_zero=false)
    valid = allow_zero ? value >= 0 : value > 0
    valid || throw(
        DomainError(value, "$name must be $(allow_zero ? "non-negative" : "positive")"),
    )
    value <= typemax(Int) || throw(ArgumentError("$name does not fit in Int"))
    return Int(value)
end

function _validate_topology_measure(value::Real, name::AbstractString)
    isfinite(value) || throw(ArgumentError("$name must be finite"))
    value >= 0 || throw(DomainError(value, "$name cannot be negative"))
    return Float64(value)
end

function _validate_position(position)
    length(position) == 3 || throw(ArgumentError("plant position must contain three values"))
    all(value -> value isa Real && isfinite(value), position) ||
        throw(ArgumentError("plant position must contain three finite real values"))
    return Float64.(Tuple(position))
end

function _amapsim_node(parent, link, symbol, index, scale; attributes=NamedTuple())
    return Node(parent, NodeMTG(link, symbol, index, scale), attributes)
end

function _new_amapsim_scene()
    scales = AMAPSIM_MTG_SCALES
    symbols = AMAPSIM_MTG_SYMBOLS
    return Node(
        NodeMTG(:/, symbols.scene, 1, scales.scene),
        (Schema="AMAPSim.jl", SchemaVersion=_AMAPSIM_MTG_SCHEMA_VERSION),
    )
end

"""
    build_initial_topology(; kwargs...) -> AMAPSimTopology

Build a minimal AMAPSim scene containing one plant, main axis, annual shoot,
growth unit, growth cycle, zone, internode, and apical bud. A deliberately
botanical seed (`runtime_scaffold=false`) places the organs below a real
`Phytomer`; the parameter-derived runtime scaffold deliberately has no
phytomer because it is not a developed botanical unit.

`stage` is retained as the nonnegative integer legacy developmental horizon
associated with the architecture. It is not a calendar, thermal, physiological
age, or calibrated phenological unit.
"""
function build_initial_topology(;
    kwargs...,
)
    return add_initial_plant!(_new_amapsim_scene(); kwargs...)
end

"""
    build_initial_topology(parameters; kwargs...) -> AMAPSimTopology

Build the topology seed using the initial physiological age, truncated
internode length, and truncated internode diameter from `parameters`. The
parameter-derived internode is marked as a runtime scaffold: it retains the
legacy truncated-node values for provenance and process initialization, but it
is not a developed AMAPSim internode and geometry/output workflows omit it.
Explicit keywords may override those defaults, including
`runtime_scaffold=false` for a deliberately geometric seed.
"""
function build_initial_topology(
    parameters::AMAPSimParameters;
    plant_index::Integer=1,
    stage::Integer=0,
    axis_category::Union{Nothing,AxisCategory}=nothing,
    physiological_age::Union{Nothing,Integer}=nothing,
    position=(0.0, 0.0, 0.0),
    internode_length::Real=parameters.initialization.initial_truncated_internode_length,
    internode_width::Real=parameters.initialization.initial_truncated_internode_diameter,
    runtime_scaffold::Bool=true,
)
    resolved_age = _resolved_initial_physiological_age(
        axis_category,
        physiological_age,
        parameters.initialization.initial_physiological_age,
    )
    return build_initial_topology(
        ;
        plant_index,
        stage,
        axis_category,
        physiological_age=resolved_age,
        position,
        internode_length,
        internode_width,
        runtime_scaffold,
    )
end

"""
    add_initial_plant!(scene; kwargs...) -> AMAPSimTopology

Add one minimally initialized plant below an existing AMAPSim scene. Plant
indices must be unique within the scene; graph node IDs remain monotonic across
all plants. When `axis_category` is supplied, its initial physiological age is
used unless the same value is given explicitly through `physiological_age`.
The new axis and apical bud receive only their scale-specific age attributes.
Legacy aliases are accepted only through explicit plant-file normalization.
"""
function add_initial_plant!(
    scene::Node;
    plant_index::Integer=1,
    stage::Integer=0,
    axis_category::Union{Nothing,AxisCategory}=nothing,
    physiological_age::Union{Nothing,Integer}=nothing,
    position=(0.0, 0.0, 0.0),
    internode_length::Real=0.0,
    internode_width::Real=0.0,
    runtime_scaffold::Bool=false,
)
    parent(scene) === nothing || throw(ArgumentError("scene must be an MTG root"))
    symbol(scene) == AMAPSIM_MTG_SYMBOLS.scene ||
        throw(ArgumentError("scene root must have symbol :Scene"))
    scale(scene) == AMAPSIM_MTG_SCALES.scene ||
        throw(ArgumentError("scene root must be at MTG scale zero"))
    plant_index = _validate_topology_count(plant_index, "plant index")
    duplicate_index = any(
        node -> symbol(node) == AMAPSIM_MTG_SYMBOLS.plant && index(node) == plant_index,
        traverse(scene, identity),
    )
    duplicate_index && throw(ArgumentError("plant index $plant_index already exists"))
    stage = _validate_topology_count(stage, "stage"; allow_zero=true)
    physiological_age = _resolved_initial_physiological_age(
        axis_category,
        physiological_age,
        1,
    )
    physiological_age isa Integer || throw(ArgumentError(
        "initial topology physiological age must be an integer",
    ))
    physiological_age = _validate_topology_count(
        physiological_age,
        "initial topology physiological age",
    )
    age_attributes = _axis_meristem_initialization_attributes(
        physiological_age;
        category=axis_category,
    )
    x, y, z = _validate_position(position)
    internode_length = _validate_topology_measure(internode_length, "internode length")
    internode_width = _validate_topology_measure(internode_width, "internode width")

    scales = AMAPSIM_MTG_SCALES
    symbols = AMAPSIM_MTG_SYMBOLS
    scope_counts = runtime_scaffold ?
                   (DevelopmentSiteCount=0, PhytomerCount=0) :
                   (DevelopmentSiteCount=1, PhytomerCount=1)

    plant = _amapsim_node(
        scene,
        :+,
        symbols.plant,
        plant_index,
        scales.plant;
        attributes=(X=x, Y=y, Z=z, Stage=stage),
    )
    axis = _amapsim_node(
        plant,
        :/,
        symbols.axis,
        1,
        scales.axis;
        attributes=merge(
            (
                Order=0,
                ReiterationOrder=0,
                InitialPhyllotaxyAngle=0.0,
                Nature=0,
                State="active",
            ),
            scope_counts,
            age_attributes.axis,
        ),
    )
    annual_shoot = _amapsim_node(
        axis,
        :/,
        symbols.annual_shoot,
        1,
        scales.annual_shoot;
        attributes=(AnnualShootIndex=1,),
    )
    axis[:InitializationBearerID] = node_id(annual_shoot)
    growth_unit = _amapsim_node(
        annual_shoot,
        :/,
        symbols.growth_unit,
        1,
        scales.growth_unit;
        attributes=merge((GrowthUnitIndex=1,), scope_counts),
    )
    growth_cycle = _amapsim_node(
        growth_unit,
        :/,
        symbols.growth_cycle,
        1,
        scales.growth_cycle;
        attributes=merge((CycleIndex=1,), scope_counts),
    )
    zone = _amapsim_node(
        growth_cycle,
        :/,
        symbols.zone,
        1,
        scales.zone;
        attributes=merge((ZoneIndex=1, ZoneKind="preformed"), scope_counts),
    )
    phytomer = runtime_scaffold ? nothing : _amapsim_node(
        zone,
        :/,
        symbols.phytomer,
        1,
        scales.phytomer;
        attributes=(
            AxisPhytomerIndex=1,
            GrowthUnitPhytomerIndex=1,
            CyclePhytomerIndex=1,
            ZonePhytomerIndex=1,
            LegacyAxisTestIndex=1,
            LegacyGrowthUnitTestIndex=1,
            LegacyCycleTestIndex=1,
            LegacyZoneTestIndex=1,
            AxisInternodeIndex=1,
            GrowthUnitInternodeIndex=1,
            CycleInternodeIndex=1,
            BranchingState="undifferentiated",
        ),
    )
    organ_parent = isnothing(phytomer) ? zone : phytomer
    internode = emit_internode!(
        organ_parent;
        index=1,
        scale=scales.organ,
        link=:/,
        length=internode_length,
        width=internode_width,
        thickness=internode_width,
        attributes=(OrganIndex=1, RuntimeScaffold=runtime_scaffold),
        bump_scene=false,
    )
    bud = _amapsim_node(
        organ_parent,
        :/,
        symbols.bud,
        1,
        scales.organ;
        attributes=merge((State="active",), age_attributes.meristem),
    )

    return AMAPSimTopology(
        scene,
        plant,
        axis,
        annual_shoot,
        growth_unit,
        growth_cycle,
        zone,
        phytomer,
        internode,
        bud,
    )
end


"""
    add_initial_plant!(scene, parameters; kwargs...) -> AMAPSimTopology

Add a topology seed to `scene`, taking its initial age and truncated internode
dimensions from `parameters`. The parameter-derived internode is a non-geometric
runtime scaffold by default. Explicit keywords may override those defaults.
"""
function add_initial_plant!(
    scene::Node,
    parameters::AMAPSimParameters;
    plant_index::Integer=1,
    stage::Integer=0,
    axis_category::Union{Nothing,AxisCategory}=nothing,
    physiological_age::Union{Nothing,Integer}=nothing,
    position=(0.0, 0.0, 0.0),
    internode_length::Real=parameters.initialization.initial_truncated_internode_length,
    internode_width::Real=parameters.initialization.initial_truncated_internode_diameter,
    runtime_scaffold::Bool=true,
)
    resolved_age = _resolved_initial_physiological_age(
        axis_category,
        physiological_age,
        parameters.initialization.initial_physiological_age,
    )
    return add_initial_plant!(
        scene;
        plant_index,
        stage,
        axis_category,
        physiological_age=resolved_age,
        position,
        internode_length,
        internode_width,
        runtime_scaffold,
    )
end

function _is_runtime_scaffold(node)
    value = get(MultiScaleTreeGraph.node_attributes(node), :RuntimeScaffold, false)
    (value === nothing || ismissing(value)) && return false
    value isa Bool || throw(ArgumentError(
        "RuntimeScaffold must be a boolean on node $(node_id(node))",
    ))
    return value
end

"""
    topology_signature(root)

Return a deterministic structural signature in graph traversal order. It is
intended for regression comparisons and deliberately excludes attributes.
"""
function topology_signature(root::Node)
    return traverse(root) do node
        (
            id=node_id(node),
            parent_id=isnothing(parent(node)) ? nothing : node_id(parent(node)),
            link=link(node),
            symbol=symbol(node),
            index=index(node),
            scale=scale(node),
        )
    end
end
