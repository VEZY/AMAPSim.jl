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
    test_site=:TestSite,
    internode=:Internode,
    bud=:Bud,
    leaf=:Leaf,
)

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
    test_site::N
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

"""
    build_initial_topology(; kwargs...) -> AMAPSimTopology

Build a minimal AMAPSim scene containing one plant, main axis, annual shoot,
growth unit, growth cycle, zone, test site, realized internode, and apical bud.
This is the topology seed used before the developmental kernels add further
sites or lateral axes.

No simulation clock or public time unit is chosen here. `stage` is retained as
an integer architecture attribute only.
"""
function build_initial_topology(;
    plant_index::Integer=1,
    stage::Integer=0,
    physiological_age::Integer=1,
    position=(0.0, 0.0, 0.0),
    internode_length::Real=0.0,
    internode_width::Real=0.0,
)
    plant_index = _validate_topology_count(plant_index, "plant index")
    stage = _validate_topology_count(stage, "stage"; allow_zero=true)
    physiological_age = _validate_topology_count(
        physiological_age,
        "physiological age",
    )
    x, y, z = _validate_position(position)
    internode_length = _validate_topology_measure(internode_length, "internode length")
    internode_width = _validate_topology_measure(internode_width, "internode width")

    scales = AMAPSIM_MTG_SCALES
    symbols = AMAPSIM_MTG_SYMBOLS

    scene = Node(
        NodeMTG(:/, symbols.scene, 1, scales.scene),
        (Schema="AMAPSim.jl", SchemaVersion="0.1"),
    )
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
        attributes=(Order=0, Nature=0, PhysiologicalAge=physiological_age, State="active"),
    )
    annual_shoot = _amapsim_node(
        axis,
        :/,
        symbols.annual_shoot,
        1,
        scales.annual_shoot;
        attributes=(AnnualShootIndex=1,),
    )
    growth_unit = _amapsim_node(
        annual_shoot,
        :/,
        symbols.growth_unit,
        1,
        scales.growth_unit;
        attributes=(GrowthUnitIndex=1,),
    )
    growth_cycle = _amapsim_node(
        growth_unit,
        :/,
        symbols.growth_cycle,
        1,
        scales.growth_cycle;
        attributes=(CycleIndex=1,),
    )
    zone = _amapsim_node(
        growth_cycle,
        :/,
        symbols.zone,
        1,
        scales.zone;
        attributes=(ZoneIndex=1, ZoneKind="preformed"),
    )
    test_site = _amapsim_node(
        zone,
        :/,
        symbols.test_site,
        1,
        scales.test_site;
        attributes=(
            TestSiteIndex=1,
            RealizedInternode=true,
            BranchingState="undifferentiated",
        ),
    )
    internode = emit_internode!(
        test_site;
        index=1,
        scale=scales.organ,
        link=:/,
        length=internode_length,
        width=internode_width,
        thickness=internode_width,
        attributes=(OrganIndex=1,),
        bump_scene=false,
    )
    bud = _amapsim_node(
        test_site,
        :/,
        symbols.bud,
        1,
        scales.organ;
        attributes=(PhysiologicalAge=physiological_age, State="active"),
    )

    return AMAPSimTopology(
        scene,
        plant,
        axis,
        annual_shoot,
        growth_unit,
        growth_cycle,
        zone,
        test_site,
        internode,
        bud,
    )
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
