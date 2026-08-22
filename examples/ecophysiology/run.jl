using AMAPSim
using ArchimedLight
using Dates
using MultiScaleTreeGraph
using PlantBiophysics
using PlantGeom
using PlantMeteo
using PlantSimEngine
using Tables

# Reuse the reviewed coffee architecture, traits, and geometry instead of
# maintaining a second coffee parameterization in this coupling example.
include(joinpath(@__DIR__, "..", "coffee", "run.jl"))

const PAR_WATT_TO_MICROMOL = 4.57
const CARBON_MOLAR_MASS_G_PER_MICROMOL = 12.0e-6
const CENTIMETRES_TO_METRES = 0.01

PlantSimEngine.@process "leaf_carbon_gain" verbose = false
PlantSimEngine.@process "fixed_fraction_allocation" verbose = false

is_coffee_leaf(node) =
    MultiScaleTreeGraph.symbol(node) == :Internode &&
    MultiScaleTreeGraph.attribute(node, :OrganKind; default=nothing) === :leaf

"""Convert one leaf's net assimilation rate into carbon mass for the timestep."""
struct LeafCarbonGain <: AbstractLeaf_Carbon_GainModel end

PlantSimEngine.inputs_(::LeafCarbonGain) = (
    A=PlantSimEngine.Required(Real),
    leaf_area_m2=PlantSimEngine.Required(Real),
)
PlantSimEngine.outputs_(::LeafCarbonGain) = (carbon_gain_g=0.0,)

function _duration_seconds(environment)
    Dates.value(Dates.Millisecond(environment.duration)) / 1000.0
end

function PlantSimEngine.run!(
    ::LeafCarbonGain,
    status,
    environment,
    constants=nothing,
    context=nothing,
)
    status.carbon_gain_g =
        status.A * status.leaf_area_m2 * _duration_seconds(environment) *
        CARBON_MOLAR_MASS_G_PER_MICROMOL
    return nothing
end

"""Allocate plant carbon gain between three illustrative destination pools."""
struct FixedFractionAllocation{T<:Real} <: AbstractFixed_Fraction_AllocationModel
    leaf_fraction::T
    wood_fraction::T
    reserve_fraction::T

    function FixedFractionAllocation(
        leaf_fraction::T,
        wood_fraction::T,
        reserve_fraction::T,
    ) where {T<:Real}
        fractions = (leaf_fraction, wood_fraction, reserve_fraction)
        all(fraction -> 0 <= fraction <= 1, fractions) || throw(ArgumentError(
            "allocation fractions must be between zero and one",
        ))
        isapprox(sum(fractions), one(T); atol=eps(float(T)) * 16, rtol=0) ||
            throw(ArgumentError("allocation fractions must sum to one"))
        new{T}(fractions...)
    end
end

PlantSimEngine.inputs_(::FixedFractionAllocation) = (
    leaf_carbon_g=PlantSimEngine.Required(Vector{Float64}),
)
PlantSimEngine.outputs_(::FixedFractionAllocation) = (
    assimilated_carbon_g=0.0,
    leaf_pool_g=0.0,
    wood_pool_g=0.0,
    reserve_pool_g=0.0,
)

function PlantSimEngine.run!(
    model::FixedFractionAllocation,
    status,
    environment,
    constants=nothing,
    context=nothing,
)
    carbon = foldl(
        (total, value) -> total + Float64(value),
        status.leaf_carbon_g;
        init=0.0,
    )
    status.assimilated_carbon_g = carbon
    status.leaf_pool_g += model.leaf_fraction * carbon
    status.wood_pool_g += model.wood_fraction * carbon
    status.reserve_pool_g += model.reserve_fraction * carbon
    return nothing
end

function tutorial_atmosphere()
    Atmosphere(
        T=25.0,
        Wind=1.0,
        P=101.3,
        Rh=0.65,
        Cₐ=400.0,
        Ri_PAR_f=450.0,
        duration=Hour(1),
    )
end

function tutorial_light_weather()
    return (
        date=DateTime(2023, 6, 21, 12),
        step_duration=3600.0,
        latitude=8.0,
        Ri_PAR_f=450.0,
    )
end

function tutorial_light_options()
    LightOptions(
        turtle_sectors=8,
        all_in_turtle=true,
        pixel_size=0.01,
        scattering=false,
        cache_radiation=true,
        toricity=false,
        radiation_timestep_minutes=60.0,
        radiation_input_semantics=:interval_mean,
        nir_interception=false,
    )
end

function tutorial_light_models()
    models_for(
        "coffee" => (
            "Leaf" => translucent(par=0.15, nir=0.90),
            "*" => translucent(par=0.20, nir=0.50),
        ),
    )
end

function materialize_metres!(root)
    centimetres_to_metres = PlantGeom.scale3(CENTIMETRES_TO_METRES)
    pending = Any[root]
    while !isempty(pending)
        node = pop!(pending)
        if PlantGeom.has_geometry(node)
            mesh_cm = PlantGeom.refmesh_to_mesh(node)
            node[:type] = is_coffee_leaf(node) ? "Leaf" : "Internode"
            node[:geometry] = PlantGeom.Geometry(
                ref_mesh=PlantGeom.RefMesh(
                    "coffee_component_$(MultiScaleTreeGraph.node_id(node))",
                    mesh_cm,
                ),
                transformation=centimetres_to_metres,
            )
        end
        append!(pending, MultiScaleTreeGraph.children(node))
    end
    return root
end

function coffee_light_scene(snapshot)
    plant = deepcopy(snapshot.result.topology.plant)
    MultiScaleTreeGraph.reparent!(plant, nothing)
    materialize_metres!(plant)
    return make_scene(
        domain=(-1.0, -1.0, 1.0, 1.0),
        source_path="AMAPSim coffee horizon $(snapshot.horizon)",
    ) do builder
        add_plant!(
            builder,
            plant;
            group="coffee",
            id=1,
            source_length_unit="cm",
            scene_length_unit="m",
            source_to_scene_scale=CENTIMETRES_TO_METRES,
        )
    end
end

function run_light_stage(snapshot)
    scene = coffee_light_scene(snapshot)
    models = tutorial_light_models()
    options = tutorial_light_options()
    weather = tutorial_light_weather()
    report = check_simulation(scene, [weather]; models, options)
    isempty(report.errors) || error(join(report.errors, "\n"))
    simulation = LightSimulation(scene, models; options)
    step = run_light(simulation, weather)
    leaves = light_metric_values(
        simulation,
        step,
        :absorbed_par_flux;
        type="Leaf",
    )
    return (; simulation, step, leaves)
end

function initialize_leaf_physiology!(snapshot, light)
    atmosphere = tutorial_atmosphere()
    all_leaf_nodes = filter(
        is_coffee_leaf,
        MultiScaleTreeGraph.traverse(snapshot.result.topology.scene, identity),
    )
    for leaf in all_leaf_nodes
        leaf[:kind] = :leaf
        leaf[:aPPFD] = 0.0
        leaf[:leaf_area_m2] = 0.0
        leaf[:Tₗ] = atmosphere.T
        leaf[:Cₛ] = atmosphere.Cₐ
        leaf[:Dₗ] = atmosphere.VPD
    end

    areas = PlantGeom.node_areas(light.simulation.scene)
    for row in Tables.rows(light.leaves)
        leaf = MultiScaleTreeGraph.get_node(
            snapshot.result.topology.scene,
            row.source_topology_id,
        )
        leaf === nothing && error(
            "light component $(row.node_id) has no AMAPSim source node",
        )
        leaf[:aPPFD] = max(0.0, row.value) * PAR_WATT_TO_MICROMOL
        leaf[:leaf_area_m2] = areas[row.node_id]
    end
    return atmosphere
end

function physiology_applications(;
    photosynthesis_model=Fvcb(VcMaxRef=80.0, JMaxRef=140.0, RdRef=1.0),
    conductance_model=Medlyn(0.03, 12.0),
    allocation_model=FixedFractionAllocation(0.30, 0.50, 0.20),
)
    return (
        ModelSpec(
            photosynthesis_model;
            name=:photosynthesis,
            on=Many(scale=:Internode, kind=:leaf),
            calls=(
                :stomatal_conductance => One(
                    within=Self(),
                    application=:stomatal_conductance,
                ),
            ),
        ),
        ModelSpec(
            conductance_model;
            name=:stomatal_conductance,
            on=Many(scale=:Internode, kind=:leaf),
        ),
        ModelSpec(
            LeafCarbonGain();
            name=:leaf_carbon_gain,
            on=Many(scale=:Internode, kind=:leaf),
            inputs=(
                :A => One(
                    within=Self(),
                    application=:photosynthesis,
                    var=:A,
                    policy=HoldLast(),
                ),
            ),
        ),
        ModelSpec(
            allocation_model;
            name=:carbon_allocation,
            on=Many(scale=:Plant),
            inputs=(
                :leaf_carbon_g => Many(
                    scale=:Internode,
                    kind=:leaf,
                    within=Subtree(),
                    application=:leaf_carbon_gain,
                    var=:carbon_gain_g,
                ),
            ),
        ),
    )
end

function run_physiology_stage!(
    snapshot,
    light;
    applications=physiology_applications(),
)
    atmosphere = initialize_leaf_physiology!(snapshot, light)
    model = build_model(
        snapshot.result.topology;
        development_increment=0.0,
        applications,
        environment=atmosphere,
    )
    simulation = PlantSimEngine.run!(model; steps=1, outputs=:all)
    return (; model, simulation)
end

function leaf_results(model)
    rows = [
        (
            source_topology_id=MultiScaleTreeGraph.node_id(leaf.status.node),
            leaf_area_m2=Float64(leaf.status.leaf_area_m2),
            aPPFD=Float64(leaf.status.aPPFD),
            A=Float64(leaf.status.A),
            carbon_gain_g=Float64(leaf.status.carbon_gain_g),
        ) for leaf in model_objects(model; scale=:Internode, kind=:leaf)
        if leaf.status.leaf_area_m2 > 0
    ]
    sort!(rows; by=row -> row.source_topology_id)
end

function plant_result(model)
    plant = only(model_objects(model; scale=:Plant))
    return (
        assimilated_carbon_g=Float64(plant.status.assimilated_carbon_g),
        leaf_pool_g=Float64(plant.status.leaf_pool_g),
        wood_pool_g=Float64(plant.status.wood_pool_g),
        reserve_pool_g=Float64(plant.status.reserve_pool_g),
    )
end

"""
    run_example(; horizon=2, seed=CANONICAL_SEED,
                applications=physiology_applications())

Run one explicit AMAPSim → PlantGeom → ArchimedLight → PlantBiophysics →
PlantSimEngine allocation step. The forcing, photosynthesis parameters, PAR
conversion factor, and allocation fractions are tutorial assumptions rather
than a calibrated coffee ecophysiology model.
"""
function run_example(;
    horizon::Integer=2,
    seed::Integer=CANONICAL_SEED,
    applications=physiology_applications(),
)
    snapshot = grow_coffee(horizon; seed)
    light = run_light_stage(snapshot)
    physiology = run_physiology_stage!(snapshot, light; applications)
    leaves = leaf_results(physiology.model)
    plant = plant_result(physiology.model)

    isempty(leaves) && error("the selected coffee horizon produced no geometric leaves")
    all(row -> row.leaf_area_m2 > 0 && row.aPPFD >= 0, leaves) ||
        error("invalid leaf light or area values")
    isapprox(
        plant.assimilated_carbon_g,
        sum(row.carbon_gain_g for row in leaves);
        atol=1.0e-10,
        rtol=1.0e-10,
    ) || error("plant allocation does not conserve leaf carbon gain")
    isapprox(
        plant.assimilated_carbon_g,
        plant.leaf_pool_g + plant.wood_pool_g + plant.reserve_pool_g;
        atol=1.0e-10,
        rtol=1.0e-10,
    ) || error("allocation pools do not conserve plant carbon gain")

    return (; snapshot, light, physiology, leaves, plant)
end

function main()
    result = run_example()
    return (
        leaf_count=length(result.leaves),
        mean_absorbed_ppfd=sum(row.aPPFD for row in result.leaves) /
                           length(result.leaves),
        result.plant...,
    )
end

if abspath(PROGRAM_FILE) == @__FILE__
    main()
end
