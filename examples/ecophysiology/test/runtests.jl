using AMAPSim
using ArchimedLight
using MultiScaleTreeGraph
using PlantBiophysics
using PlantGeom
using PlantMeteo
using PlantSimEngine
using Test

include(joinpath(@__DIR__, "..", "run.jl"))

@testset "Native Leaf distributed light and physiology" begin
    applications = physiology_applications()
    @test length(applications) == 5

    leaf_carbon_contracts = PlantSimEngine.variable_contracts(LeafCarbonGain())
    allocation_contracts = PlantSimEngine.variable_contracts(
        FixedFractionAllocation(0.30, 0.50, 0.20),
    )
    expected_botanical_contract = PlantSimEngine.variable_contracts(
        RadiativeMeshToLeafPPFD(),
    ).botanical_leaf_area
    @test leaf_carbon_contracts.botanical_leaf_area ==
          expected_botanical_contract
    carbon_contract = leaf_carbon_contracts.carbon_gain_g
    @test (
        carbon_contract.unit,
        carbon_contract.basis,
        carbon_contract.temporal,
        carbon_contract.aggregation,
        carbon_contract.extent,
    ) == (:gram_carbon, :organ, :step, :total, :extensive)
    @test allocation_contracts.leaf_carbon_g ==
          carbon_contract

    for retired in (
        :run_light_stage_manual,
        :_leaf_light_update_plan,
        :apply_leaf_light!,
        :run_physiology_stage_manual!,
        :_run_example_manual,
    )
        @test !isdefined(Main, retired)
    end

    preflight = grow_coffee(1; seed=CANONICAL_SEED)
    atmosphere = tutorial_atmosphere()
    initialize_leaf_physiology!(preflight, atmosphere)
    preflight_leaves = filter(
        is_coffee_leaf,
        MultiScaleTreeGraph.traverse(preflight.result.topology.scene, identity),
    )

    @test length(preflight_leaves) == 14
    for leaf in preflight_leaves
        attributes = MultiScaleTreeGraph.node_attributes(leaf)
        @test get(attributes, :aPPFD, nothing) === nothing
        @test get(attributes, :aPPFD_leaf_mean, nothing) === nothing
        @test get(attributes, :radiative_mesh_area, nothing) === nothing
        @test leaf[:botanical_leaf_area] ≈
              Float64(leaf[:EstimatedLeafAreaCm2]) *
              SQUARE_CENTIMETRES_TO_SQUARE_METRES
        @test leaf[:Tₗ] == atmosphere.T
        @test leaf[:Cₛ] == atmosphere.Cₐ
        @test leaf[:Dₗ] == atmosphere.VPD
    end

    invalid_snapshot = grow_coffee(1; seed=CANONICAL_SEED)
    invalid_leaves = filter(
        is_coffee_leaf,
        MultiScaleTreeGraph.traverse(
            invalid_snapshot.result.topology.scene,
            identity,
        ),
    )
    last(invalid_leaves)[:EstimatedLeafAreaCm2] = 0.0
    physiology_state(leaf) = begin
        attributes = MultiScaleTreeGraph.node_attributes(leaf)
        return (
            Tₗ=get(attributes, :Tₗ, nothing),
            Cₛ=get(attributes, :Cₛ, nothing),
            Dₗ=get(attributes, :Dₗ, nothing),
            botanical_leaf_area=get(attributes, :botanical_leaf_area, nothing),
        )
    end
    state_before_invalid_initialization = Dict(
        MultiScaleTreeGraph.node_id(leaf) => physiology_state(leaf)
        for leaf in invalid_leaves
    )
    @test_throws "invalid botanical area" initialize_leaf_physiology!(
        invalid_snapshot,
        atmosphere,
    )
    @test all(
        physiology_state(leaf) ==
        state_before_invalid_initialization[MultiScaleTreeGraph.node_id(leaf)]
        for leaf in invalid_leaves
    )

    direct_snapshot = grow_coffee(1; seed=CANONICAL_SEED)
    direct_atmosphere = tutorial_atmosphere()
    initialize_leaf_physiology!(direct_snapshot, direct_atmosphere)
    direct_light = prepare_light_stage(direct_snapshot)
    direct_writer = distributed_light_application(direct_light)
    direct_model = build_model(
        direct_snapshot.result.topology;
        development_increment=0.0,
        applications=(
            ModelSpec(
                Fvcb(VcMaxRef=80.0, JMaxRef=140.0, RdRef=1.0);
                name=:photosynthesis,
                on=Many(scale=:Leaf),
                inputs=(
                    :aPPFD => One(
                        within=Self(),
                        application=:archimed_light,
                        var=:aPPFD,
                        policy=HoldLast(),
                    ),
                ),
                calls=(
                    :stomatal_conductance => One(
                        within=Self(),
                        application=:stomatal_conductance,
                    ),
                ),
            ),
            ModelSpec(
                Medlyn(0.03, 12.0);
                name=:stomatal_conductance,
                on=Many(scale=:Leaf),
            ),
            direct_writer.application,
        ),
        environment=direct_atmosphere,
    )
    contract_error = try
        PlantSimEngine.Advanced.refresh_bindings!(direct_model)
        nothing
    catch error
        error
    end
    @test contract_error isa ErrorException
    contract_error_message = sprint(showerror, contract_error)
    @test occursin("Incompatible variable contracts", contract_error_message)
    @test occursin(
        "basis producer=:radiative_mesh_area, consumer=:leaf_area",
        contract_error_message,
    )

    result = run_example(; horizon=1, seed=CANONICAL_SEED, applications)
    @test length(result.leaves) == 14

    topology = result.snapshot.result.topology.scene
    topology_leaf_ids = Set{Int}()
    for row in result.leaves
        node = MultiScaleTreeGraph.get_node(topology, Int(row.organ_id))
        @test node !== nothing
        @test MultiScaleTreeGraph.symbol(node) == :Leaf
        push!(topology_leaf_ids, MultiScaleTreeGraph.node_id(node))
    end

    model = result.physiology.model
    simulation = result.physiology.simulation
    leaf_objects = collect(PlantSimEngine.model_objects(model; scale=:Leaf))
    leaf_object_ids = Set(object.id for object in leaf_objects)
    leaf_node_ids = Set(object.id.value for object in leaf_objects)
    @test length(leaf_objects) == 14
    @test topology_leaf_ids == leaf_node_ids

    runtime_cache = getproperty(result.physiology.light_kernel, :runtime_cache)
    @test runtime_cache !== nothing
    owner_map = getproperty(runtime_cache, :owner_map)
    @test PlantGeom.source_owner_map_iscurrent(
        owner_map,
        result.light.simulation.scene,
        model,
    )
    @test Set(getproperty(runtime_cache, :target_ids)) == leaf_object_ids
    @test length(owner_map) >= 14
    @test all(key.source_instance_id > 0 for key in keys(owner_map))
    @test any(
        scene_id != owner.source_node_id for (scene_id, owner) in
        PlantGeom.source_owners(result.light.simulation.scene) if owner !== nothing
    )

    schedule = Dict(
        row.application_id => row
        for row in PlantSimEngine.Diagnostics.explain_schedule(simulation)
    )
    @test schedule[:archimed_light].execution_index <
          schedule[:radiative_to_leaf_ppfd].execution_index <
          schedule[:photosynthesis].execution_index <
          schedule[:leaf_carbon_gain].execution_index <
          schedule[:carbon_allocation].execution_index
    @test schedule[:archimed_light].execution_index <
          schedule[:leaf_carbon_gain].execution_index
    @test schedule[:stomatal_conductance].manual_call_only

    bindings = PlantSimEngine.Diagnostics.explain_bindings(simulation)
    function producer_rows(application_id, input)
        filter(
            row -> row.application_id == application_id && row.input == input,
            bindings,
        )
    end

    photosynthesis_light = producer_rows(:photosynthesis, :aPPFD)
    raw_light = producer_rows(:radiative_to_leaf_ppfd, :aPPFD_radiative)
    radiative_area = producer_rows(:radiative_to_leaf_ppfd, :radiative_mesh_area)
    carbon_assimilation = producer_rows(:leaf_carbon_gain, :A)
    carbon_gather = producer_rows(:carbon_allocation, :leaf_carbon_g)
    @test length(photosynthesis_light) == 14
    @test length(raw_light) == 14
    @test length(radiative_area) == 14
    @test length(carbon_assimilation) == 14
    @test length(carbon_gather) == 1
    @test all(row.source_application_ids == [:radiative_to_leaf_ppfd]
              for row in photosynthesis_light)
    @test all(row.source_application_ids == [:archimed_light]
              for row in raw_light)
    @test all(row.source_application_ids == [:archimed_light]
              for row in radiative_area)
    @test all(row.source_application_ids == [:photosynthesis]
              for row in carbon_assimilation)
    @test only(carbon_gather).source_application_ids == [:leaf_carbon_gain]
    @test all(row.policy isa HoldLast for row in carbon_assimilation)
    @test only(carbon_gather).policy isa HoldLast

    light_variables = Set(propertynames(archimed_light_outputs(:coupling)))
    light_writers = filter(
        row -> :archimed_light in row.application_ids,
        PlantSimEngine.Diagnostics.explain_writers(simulation),
    )
    @test length(light_writers) == 14 * length(light_variables)
    @test all(row.object_id in leaf_node_ids for row in light_writers)
    @test Set(row.variable for row in light_writers) == light_variables

    duration_seconds = _duration_seconds(tutorial_atmosphere())
    raw_and_converted_differ = false
    for object in leaf_objects
        status = object.status
        raw_aPPFD = last(PlantSimEngine.outputs(simulation)[
            (:archimed_light, object.id, :aPPFD)
        ])[2]
        raw_radiative_area = last(PlantSimEngine.outputs(simulation)[
            (:archimed_light, object.id, :radiative_mesh_area)
        ])[2]
        @test status.radiative_mesh_area > 0
        @test isfinite(status.aPPFD) && status.aPPFD >= 0
        @test isfinite(status.aPPFD_leaf_mean) && status.aPPFD_leaf_mean >= 0
        source_leaf = PlantSimEngine.source_node(model, object)
        expected_botanical_area =
            Float64(source_leaf[:EstimatedLeafAreaCm2]) *
            SQUARE_CENTIMETRES_TO_SQUARE_METRES
        @test status.botanical_leaf_area ≈ expected_botanical_area
        @test status.aPPFD ≈ status.aPPFD_leaf_mean
        @test status.radiative_mesh_area ≈ raw_radiative_area
        @test raw_aPPFD * raw_radiative_area ≈
              status.aPPFD_leaf_mean * status.botanical_leaf_area atol=1.0e-12 rtol=1.0e-12
        result_row = only(row for row in result.leaves if row.organ_id == object.id.value)
        @test result_row.aPPFD_radiative ≈ raw_aPPFD
        @test result_row.radiative_mesh_area ≈ raw_radiative_area
        raw_and_converted_differ |= !isapprox(
            raw_aPPFD,
            status.aPPFD_leaf_mean;
            atol=1.0e-12,
            rtol=1.0e-12,
        )
        @test isfinite(status.A)
        @test isfinite(status.carbon_gain_g) && status.carbon_gain_g > 0
        expected_carbon = status.A * status.botanical_leaf_area *
                          duration_seconds * CARBON_MOLAR_MASS_G_PER_MICROMOL
        @test status.carbon_gain_g ≈ expected_carbon atol=1.0e-12 rtol=1.0e-12
    end
    @test raw_and_converted_differ

    for object in PlantSimEngine.model_objects(model)
        object.scale === :Leaf && continue
        @test !hasproperty(object.status, :radiative_mesh_area)
        @test !hasproperty(object.status, :aPPFD)
        @test !hasproperty(object.status, :aPPFD_leaf_mean)
        @test !hasproperty(object.status, :botanical_leaf_area)
    end

    @test all(
        row -> row.aPPFD_radiative * row.radiative_mesh_area ≈
               row.aPPFD_leaf_mean * row.botanical_leaf_area,
        result.leaves,
    )

    plant = result.plant
    leaf_carbon = sum(row.carbon_gain_g for row in result.leaves)
    pool_carbon = plant.leaf_pool_g + plant.wood_pool_g + plant.reserve_pool_g
    @test plant.assimilated_carbon_g ≈ leaf_carbon atol=1.0e-10 rtol=1.0e-10
    @test plant.assimilated_carbon_g ≈ pool_carbon atol=1.0e-10 rtol=1.0e-10
    @test plant.leaf_pool_g ≈ 0.30 * plant.assimilated_carbon_g atol=1.0e-12 rtol=1.0e-12
    @test plant.wood_pool_g ≈ 0.50 * plant.assimilated_carbon_g atol=1.0e-12 rtol=1.0e-12
    @test plant.reserve_pool_g ≈ 0.20 * plant.assimilated_carbon_g atol=1.0e-12 rtol=1.0e-12
end
