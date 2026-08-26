@testitem "Public advancement validates and reaches exact horizons" begin
    using AMAPSim.Modeling
    using MultiScaleTreeGraph
    using PlantSimEngine

    topology = build_initial_topology()
    model = build_model(topology; development_increment = 0.0)
    plant = only(model_objects(model; scale = :Plant))
    first_event =
        schedule_event!(plant.status.event_queue, node_id(topology.bud), 0.5, :noop)
    second_event =
        schedule_event!(plant.status.event_queue, node_id(topology.bud), 2.0, :noop)

    simulation = advance_by!(model, 0.0; outputs = :none)
    @test simulation isa Simulation
    @test simulation.model === model
    @test plant.status.development_time == 0.0
    @test plant.status.processed_events == 0

    @test advance_to!(simulation, 0.5) === simulation
    @test plant.status.development_time == 0.5
    @test plant.status.development_increment == 0.5
    @test plant.status.processed_events == 1
    @test plant.status.last_event_id == first_event.value

    advance_by!(simulation, 99.5)
    @test plant.status.development_time == 100.0
    @test plant.status.processed_events == 2
    @test plant.status.last_event_id == second_event.value

    previous = (
        time = plant.status.development_time,
        increment = plant.status.development_increment,
        processed = plant.status.processed_events,
    )
    for invalid in (-1.0, Inf, -Inf, NaN)
        @test_throws Exception advance_by!(simulation, invalid)
        @test_throws Exception advance_to!(simulation, invalid)
        @test plant.status.development_time == previous.time
        @test plant.status.development_increment == previous.increment
        @test plant.status.processed_events == previous.processed
    end
    @test_throws DomainError advance_to!(simulation, 99.0)
    @test_throws ArgumentError advance_by!(simulation, "one")
    @test_throws ArgumentError advance_to!(simulation, nothing)
    @test plant.status.development_time == previous.time
    @test plant.status.development_increment == previous.increment
end

@testitem "Public advancement validates every plant before mutation" begin
    using AMAPSim.Modeling
    using MultiScaleTreeGraph
    using PlantSimEngine

    first = build_initial_topology(plant_index = 1)
    second = add_initial_plant!(first.scene; plant_index = 2)
    model =
        build_model([first, second]; development_increment = 0.25f0, time_type = Float32)
    plants = sort!(
        collect(model_objects(model; scale = :Plant));
        by = object -> index(source_node(model, object)),
    )
    plants[1].status.development_time = 0.25f0
    plants[2].status.development_time = 0.75f0
    previous_increments =
        getproperty.(getproperty.(plants, :status), :development_increment)

    @test_throws DomainError advance_to!(model, 0.5)
    @test getproperty.(getproperty.(plants, :status), :development_increment) ==
          previous_increments
    @test getproperty.(getproperty.(plants, :status), :development_time) ==
          Float32[0.25, 0.75]

    simulation = advance_to!(model, 1.0)
    @test getproperty.(getproperty.(plants, :status), :development_increment) ==
          Float32[0.75, 0.25]
    @test getproperty.(getproperty.(plants, :status), :development_time) ==
          Float32[1.0, 1.0]
    @test current_step(simulation) == 1
end

@testitem "Stage generation exposes reproducible ordinary runtime state" setup=[
    BotanicalArchitectureFixtures,
] begin
    using AMAPSim.Modeling
    using MultiScaleTreeGraph
    using PlantSimEngine

    parameters = BotanicalArchitectureFixtures.parameters(maximum_growth_units = 4.0)
    direct = generate_plant(parameters; stage = 4, seed = 19, position = (1, 2.5, -3))
    repeated = generate_plant(parameters; stage = 4, seed = 19, position = (1, 2.5, -3))

    @test direct isa GeneratedPlant
    @test direct.model isa CompositeModel
    @test direct.simulation isa Simulation
    @test direct.simulation.model === direct.model
    @test direct.requested_stage == 4
    @test direct.seed === UInt64(19)
    @test direct.topology.plant[:Stage] == 4
    @test (
        direct.topology.plant[:X],
        direct.topology.plant[:Y],
        direct.topology.plant[:Z],
    ) == (1.0, 2.5, -3.0)
    direct_plant = only(model_objects(direct.model; scale = :Plant))
    @test direct_plant.status.development_time == 4.0
    @test current_step(direct.simulation) == 1
    @test topology_signature(direct) == topology_signature(repeated)
    @test event_table(direct) == event_table(repeated)
    @test summary_table(direct) == summary_table(direct.topology)
    @test snapshot_table(direct) == snapshot_table(direct.topology)

    incremental_topology = build_initial_topology(parameters)
    incremental_model = build_model(
        incremental_topology;
        development_increment = 0.0,
        parameters,
        seed = 19,
    )
    incremental = advance_by!(incremental_model, 1.5)
    advance_by!(incremental, 2.5)
    incremental_topology.plant[:Stage] = 4
    @test topology_signature(direct) == topology_signature(incremental_topology.scene)
    @test event_table(direct) == event_table(incremental_model)

    zero = generate_plant(parameters; stage = 0, seed = 19)
    @test only(model_objects(zero.model; scale = :Plant)).status.development_time == 0.0
    @test current_step(zero.simulation) == 1

    @test_throws ArgumentError generate_plant(parameters; stage = 1.5)
    @test_throws ArgumentError generate_plant(parameters; stage = true)
    @test_throws DomainError generate_plant(parameters; stage = -1)
    @test_throws ArgumentError generate_plant(parameters; stage = 1, seed = 1.5)
end

@testitem "Generated plants delegate parameter, geometry, and output workflows" setup=[
    BotanicalArchitectureFixtures,
] begin
    using AMAPSim.Modeling
    using MultiScaleTreeGraph
    using PlantGeom

    parameters = BotanicalArchitectureFixtures.parameters(maximum_growth_units = 3.0)
    mktempdir() do directory
        parameter_path = joinpath(directory, "synthetic.fpa")
        AMAPSim._write_legacy_parameters(parameter_path, parameters)
        result = generate_plant(parameter_path; stage = 2, seed = 7)

        @test result.parameters.source.path == abspath(parameter_path)
        @test !isempty(event_table(result))
        unbuilt_geometry = geometry_table(result; require_geometry = false)
        @test !isempty(unbuilt_geometry)
        @test all(
            row -> row.internode_id != node_id(result.topology.internode),
            unbuilt_geometry,
        )

        mtg_path = joinpath(directory, "plant.mtg")
        @test write_plant(mtg_path, result) == abspath(mtg_path)
        restored_mtg = read_plant(mtg_path)
        @test only(summary_table(restored_mtg)) == only(summary_table(result))

        @test build_geometry!(result) === result
        @test all(row -> !ismissing(row.tip_x), geometry_table(result))
        opf_path = joinpath(directory, "plant.opf")
        @test write_plant(opf_path, result) == abspath(opf_path)
        restored_opf = read_plant(opf_path)
        @test topology_signature(restored_opf) == topology_signature(result)
        restored_scaffold = MultiScaleTreeGraph.get_node(
            restored_opf,
            node_id(result.topology.internode),
        )
        @test restored_scaffold[:RuntimeScaffold] === true
        @test !PlantGeom.has_geometry(restored_scaffold)

        manifest_path = joinpath(directory, "run.toml")
        @test write_run_manifest(
            manifest_path,
            result;
            outputs = (mtg_path, opf_path),
            include_geometry = true,
        ) == abspath(manifest_path)
        @test run_manifest(result; include_geometry = true)["plants"][1]["development_time"] ==
              2.0
    end
end

@testitem "Generated plants keep mode-8 light direction explicit" setup=[
    BotanicalArchitectureFixtures,
] begin
    using AMAPSim.Modeling
    using MultiScaleTreeGraph

    parameters = BotanicalArchitectureFixtures.parameters(
        maximum_test_count = 2.0,
        preformed_count = 2.0,
        maximum_growth_units = 2.0,
        lateral_nature = 0.0,
        axillary_count = 1.0,
        axillary_probability = 1.0,
        immediate_branched_state_probability = 0.0,
        maximum_branching_order = 1.0,
        phyllotaxy_angle = 0.6,
        initial_organ_insertion_angle = 0.8,
        insertion_type = 8.0,
        geometric_randomness_ratio = 0.0,
    )
    result = generate_plant(parameters; stage = 1, seed = 765)

    @test_throws ArgumentError build_geometry!(result)
    @test build_geometry!(result; light_direction = (-3.0, 2.0, 1.0)) === result

    branch_axis = only(filter(traverse(result.topology.scene, identity)) do node
        symbol(node) == :Axis && node !== result.topology.axis
    end)
    branch_internode = only(filter(traverse(branch_axis, identity)) do node
        symbol(node) == :Internode
    end)
    @test (
        branch_internode[:GeometryLightDirectionX],
        branch_internode[:GeometryLightDirectionY],
        branch_internode[:GeometryLightDirectionZ],
    ) == (-3.0, 2.0, 1.0)
end
