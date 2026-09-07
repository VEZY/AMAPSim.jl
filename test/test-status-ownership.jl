@testitem "PlantSimEngine Status is registry-owned, never an MTG attribute" begin
    using AMAPSim
    using MultiScaleTreeGraph
    using PlantSimEngine

    function assert_status_migration_error(error, context)
        @test error isa ArgumentError
        message = sprint(showerror, error)
        @test occursin(context, message)
        @test occursin("delete!(node, :plantsimengine_status)", message)
        @test occursin("regenerate the persisted MTG/OPF", message)
        @test occursin("PlantSimEngine.model_status(model, node)", message)
    end

    polluted = build_initial_topology()
    polluted.plant[:plantsimengine_status] = :obsolete_runtime_state
    build_error = try
        build_model(polluted; development_increment=0.0)
        nothing
    catch error
        error
    end
    assert_status_migration_error(
        build_error,
        "AMAPSim model status initialization",
    )
    @test polluted.plant[:plantsimengine_status] === :obsolete_runtime_state

    native_error = try
        AMAPSim._native_initial_status(polluted.plant)
        nothing
    catch error
        error
    end
    assert_status_migration_error(
        native_error,
        "native scene status initialization",
    )

    delete!(polluted.plant, :plantsimengine_status)
    @test !haskey(node_attributes(polluted.plant), :plantsimengine_status)
    topology = polluted
    model = build_model(topology; development_increment=0.0)
    @test all(traverse(topology.scene, identity)) do node
        !haskey(node_attributes(node), :plantsimengine_status)
    end
    @test all(model_objects(model)) do object
        node = source_node(model, object)
        model_status(model, node) === object.status
    end
    second_model = build_model(topology; development_increment=0.0)
    @test model_status(model, topology.plant) !==
          model_status(second_model, topology.plant)
    @test source_node(model, topology.plant) === topology.plant
    @test source_node(second_model, topology.plant) === topology.plant

    category = AxisCategory(:ownership_axis; initial_physiological_age=1)
    template = PlantTemplate(:ownership; axis_categories=(category,))
    native_model = compile_scene(SceneDefinition(plants=(
        PlantInstance(:ownership_1, template),
    )))
    @test all(model_objects(native_model)) do object
        node = source_node(native_model, object)
        model_status(native_model, node) === object.status &&
            !haskey(node_attributes(node), :plantsimengine_status)
    end

    axis = only(model_objects(native_model; scale=:Axis))
    leaf_status = add_organ!(
        source_node(native_model, axis),
        native_model,
        :/,
        :Leaf,
        8;
        index=1,
    )
    leaf_node = source_node(native_model, leaf_status)
    @test model_status(native_model, leaf_node) === leaf_status
    @test !haskey(node_attributes(leaf_node), :plantsimengine_status)
end
