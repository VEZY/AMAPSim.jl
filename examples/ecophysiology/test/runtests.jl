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
    @test length(applications) == 4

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
        @test get(attributes, :radiative_mesh_area, nothing) === nothing
        @test leaf[:Tₗ] == atmosphere.T
        @test leaf[:Cₛ] == atmosphere.Cₐ
        @test leaf[:Dₗ] == atmosphere.VPD
    end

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
    carbon_area = producer_rows(:leaf_carbon_gain, :radiative_mesh_area)
    carbon_assimilation = producer_rows(:leaf_carbon_gain, :A)
    @test length(photosynthesis_light) == 14
    @test length(carbon_area) == 14
    @test length(carbon_assimilation) == 14
    @test all(row.source_application_ids == [:archimed_light]
              for row in photosynthesis_light)
    @test all(row.source_application_ids == [:archimed_light]
              for row in carbon_area)
    @test all(row.source_application_ids == [:photosynthesis]
              for row in carbon_assimilation)

    light_variables = Set(propertynames(archimed_light_outputs(:coupling)))
    light_writers = filter(
        row -> :archimed_light in row.application_ids,
        PlantSimEngine.Diagnostics.explain_writers(simulation),
    )
    @test length(light_writers) == 14 * length(light_variables)
    @test all(row.object_id in leaf_node_ids for row in light_writers)
    @test Set(row.variable for row in light_writers) == light_variables

    duration_seconds = _duration_seconds(tutorial_atmosphere())
    for object in leaf_objects
        status = object.status
        @test status.radiative_mesh_area > 0
        @test isfinite(status.aPPFD) && status.aPPFD >= 0
        @test isfinite(status.A)
        @test isfinite(status.carbon_gain_g) && status.carbon_gain_g > 0
        expected_carbon = status.A * status.radiative_mesh_area *
                          duration_seconds * CARBON_MOLAR_MASS_G_PER_MICROMOL
        @test status.carbon_gain_g ≈ expected_carbon atol=1.0e-12 rtol=1.0e-12
    end

    for object in PlantSimEngine.model_objects(model)
        object.scale === :Leaf && continue
        @test !hasproperty(object.status, :radiative_mesh_area)
        @test !hasproperty(object.status, :aPPFD)
    end

    plant = result.plant
    leaf_carbon = sum(row.carbon_gain_g for row in result.leaves)
    pool_carbon = plant.leaf_pool_g + plant.wood_pool_g + plant.reserve_pool_g
    @test plant.assimilated_carbon_g ≈ leaf_carbon atol=1.0e-10 rtol=1.0e-10
    @test plant.assimilated_carbon_g ≈ pool_carbon atol=1.0e-10 rtol=1.0e-10
    @test plant.leaf_pool_g ≈ 0.30 * plant.assimilated_carbon_g atol=1.0e-12 rtol=1.0e-12
    @test plant.wood_pool_g ≈ 0.50 * plant.assimilated_carbon_g atol=1.0e-12 rtol=1.0e-12
    @test plant.reserve_pool_g ≈ 0.20 * plant.assimilated_carbon_g atol=1.0e-12 rtol=1.0e-12
end
