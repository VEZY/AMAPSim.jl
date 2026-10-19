@testmodule CppPruningLoopGuard begin
    using AMAPSim
    using PlantSimEngine

    PlantSimEngine.@process "cpp_pruning_loop_guard" verbose=false

    struct PruningLoopGuard <: AbstractCpp_Pruning_Loop_GuardModel end
    PlantSimEngine.inputs_(::PruningLoopGuard) = NamedTuple()
    PlantSimEngine.outputs_(::PruningLoopGuard) = (
        pruning_guard_calls=0,
        pruning_guard_developed_gu_counts=Int[],
    )

    function PlantSimEngine.run!(::PruningLoopGuard, status, environment, constants=nothing, context=nothing)
        status.pruning_guard_calls < 4 || error("same-time pruning exceeded four processed events")
        status.pruning_guard_calls += 1
        runtime = PlantSimEngine.runtime_model(context)
        plant = only(PlantSimEngine.model_objects(runtime; scale=:Plant))
        summary = only(AMAPSim.summary_table(PlantSimEngine.source_node(runtime, plant)))
        push!(status.pruning_guard_developed_gu_counts, summary.developed_growth_unit_count)
        return nothing
    end
end

@testitem "Same-time fatal pruning consumes the selected event exactly once" setup=[CppPruningLoopGuard] begin
    using AMAPSim.Modeling
    using MultiScaleTreeGraph
    using PlantSimEngine
    using TOML

    case_root = joinpath(pkgdir(AMAPSim), "test", "fixtures", "cpp_mechanisms", "synthetic_death_total_pruning_stage1")
    expected = TOML.parsefile(joinpath(case_root, "expected.toml"))
    parameters = read_parameters(joinpath(case_root, "input.fpa"))
    @test getindex.(expected["events"], "time") == [1.0, 1.0]
    @test expected["events"][1]["completed_growth_unit_test_count"] == 1
    @test expected["events"][2]["pruning_action"] == "total_axis_pruning"

    # Exercise the guarded coordinator first: a shared queue regression fails
    # after four callbacks instead of hanging before the ordinary-loop check.
    for coordinated in (true, false)
        topology = build_initial_topology(parameters)
        observer = ModelSpec(CppPruningLoopGuard.PruningLoopGuard(); name=:pruning_guard, on=One(scale=:Scene))
        calls = (observe=One(scale=:Scene, application=:pruning_guard),)
        model = build_model(
            topology; development_increment=1.0, parameters,
            seed=expected["case"]["seed"], coordinate_plants=coordinated,
            applications=coordinated ? (observer,) : (),
            after_event_calls=coordinated ? calls : NamedTuple(),
        )
        run!(model; outputs=:none)
        plant = only(model_objects(model; scale=:Plant))
        events = event_table(model)
        @test length(events) == plant.status.processed_events == 2
        @test getproperty.(events, :time) == [1.0, 1.0]
        @test first(events).growth_unit_index == 1
        @test first(events).completed_growth_unit_test_count == 1
        @test first(events).bud_died
        @test last(events).pruning_action == :total_axis_pruning
        @test isempty(plant.status.event_queue)
        @test isempty(plant.status.bud_states)
        @test only(summary_table(topology)).axis_count == 0
        @test count(node -> symbol(node) == :GrowthUnit, traverse(topology.scene, identity)) == 0
        if coordinated
            status = only(model_objects(model; scale=:Scene)).status
            @test status.pruning_guard_calls == 2
            @test status.pruning_guard_developed_gu_counts == [1, 0]
        end
    end
end

@testitem "Traumatic birth uses the theoretical GU end even after early mortality" setup=[BotanicalArchitectureFixtures] begin
    using AMAPSim.Modeling
    using MultiScaleTreeGraph
    using PlantSimEngine

    # Verified source contract: endGu() assigns previousInstant=endInstant,
    # which anchors traumatic children. These cases distinguish that anchor
    # from both the lethal event and the previous event for early mortality.
    for (test_count, lethal_time, child_interval, child_time) in (
        (1.0, 1.0, 2.0, 3.0),
        (2.0, 0.5, 1.0, 2.0),
        (4.0, 0.25, 0.5, 1.5),
    )
        parameters = BotanicalArchitectureFixtures.parameters(
            maximum_test_count=test_count,
            preformed_count=test_count,
            survival_probability=0.0,
            lateral_nature=0.0,
            axillary_probability=1.0,
            immediate_initial_probability=0.0,
            bearing_axis_death_influence=1.0,
            traumatic_initial_probability=1.0,
            traumatic_minimum_jump=-4.0,
            traumatic_initial_rhythm=0.5,
            maximum_branching_order=1.0,
        )
        topology = build_initial_topology(parameters)
        model = build_model(topology; development_increment=lethal_time, parameters, seed=109)
        run!(model; outputs=:none)
        plant = only(model_objects(model; scale=:Plant))
        event = only(plant.status.event_trace)
        @test event.time == lethal_time
        @test event.bud_died && event.traumatic_branch_count == 1
        @test event.growth_unit_test_index == event.completed_growth_unit_test_count == 1
        @test event.axis_test_count == 1
        branch = only(filter(traverse(topology.scene, identity)) do node
            symbol(node) == :Axis && get(node_attributes(node), :BranchingType, nothing) == "traumatic"
        end)
        @test branch[:BirthTime] == 1.0
        child_id = UInt64(only(event.traumatic_branch_bud_ids))
        child_state = plant.status.bud_states[child_id]
        @test child_state.time_per_test == child_interval
        child_event = only(filter(collect(values(plant.status.event_queue.events))) do pending
            pending.bud_id == child_id
        end)
        @test child_event.time == child_time
        @test child_event.time > lethal_time
        child_nodes = filter(traverse(branch, identity)) do node
            symbol(node) in (:AnnualShoot, :Bud)
        end
        @test length(child_nodes) == 2
        @test all(node -> node[:BirthTime] == 1.0, child_nodes)
    end
end

@testitem "Capped later cycles retain the historical extra test budget" setup=[BotanicalArchitectureFixtures] begin
    using AMAPSim.Modeling
    using MultiScaleTreeGraph
    using PlantSimEngine

    # Independent v6 C++ captures of cycle-delayed-forced and
    # cycle-delayed-forced-cap (seeds89/1089) establish these counts. The cap
    # case ends with main rank3 but five completed tests, including two tails;
    # subtracting a mathematical completed count instead would yield four.
    for (second_count, elongation_probability, completed, realized, branch_counts) in (
        (2.0, 1.0, [1, 2, 3, 4], [true, true, true, true], [0, 1, 0, 0]),
        (4.0, 0.0, [1, 2, 5], [true, true, false], [0, 1, 0]),
    )
        parameters = BotanicalArchitectureFixtures.parameters(
            maximum_test_count=4.0,
            preformed_count=2.0,
            second_cycle_two_zone=0.0,
            second_cycle_preformed_count=second_count,
            second_cycle_preformed_elongation_probability=elongation_probability,
            initial_polycyclism_probability=0.0,
            maximum_growth_units=1.0,
            topology_counting_base=0.0,
            lateral_nature=0.0,
            axillary_probability=1.0,
            immediate_initial_probability=0.0,
            cycle_delayed_initial_probability=1.0,
            cycle_delayed_branched_state_probability=0.0,
            cycle_delayed_minimum_jump=-4.0,
            cycle_delayed_initial_rhythm=0.5,
            maximum_branching_order=1.0,
        )
        for seed in (89, 1089)
            result = generate_plant(parameters; stage=1, seed)
            parent_bud_id = UInt64(node_id(result.topology.bud))
            events = filter(event -> event.bud_id == parent_bud_id, event_table(result.model))
            @test getproperty.(events, :growth_unit_test_index) == collect(1:length(completed))
            @test getproperty.(events, :completed_growth_unit_test_count) == completed
            @test getproperty.(events, :axis_test_count) == completed
            @test getproperty.(events, :realized) == realized
            @test getproperty.(events, :cycle_delayed_branch_count) == branch_counts
            @test getproperty.(events, :time) == collect(1:length(completed)) .* 0.25
            @test last(events).cycle_tail_test_count == (elongation_probability == 0.0 ? 2 : 0)
            plant = only(model_objects(result.model; scale=:Plant))
            @test plant.status.bud_states[parent_bud_id].internode_count_on_axis == count(realized)
        end
    end
end

@testitem "Mortality in a later cycle tail preserves the scheduled GU end" setup=[BotanicalArchitectureFixtures] begin
    using AMAPSim.Modeling
    using MultiScaleTreeGraph
    using PlantSimEngine

    parameters = BotanicalArchitectureFixtures.parameters(
        maximum_test_count=4.0,
        preformed_count=1.0,
        second_cycle_two_zone=0.0,
        second_cycle_preformed_count=2.0,
        second_cycle_preformed_elongation_probability=0.0,
        initial_polycyclism_probability=0.0,
        maximum_growth_units=1.0,
        topology_counting_base=0.0,
        topology_counting_unit=0.0,
        # Basal positions0/1 survive; the first tail at position2 is fatal.
        survival_probability="0 1 1 0 0 3 1 1 2 1 3 0",
        lateral_nature=0.0,
        axillary_probability=1.0,
        immediate_initial_probability=0.0,
        cycle_delayed_initial_probability=0.0,
        bearing_axis_death_influence=1.0,
        traumatic_initial_probability=1.0,
        traumatic_minimum_jump=-4.0,
        traumatic_initial_rhythm=0.5,
        maximum_branching_order=1.0,
    )
    topology = build_initial_topology(parameters)
    model = build_model(topology; development_increment=0.5, parameters, seed=89)
    run!(model; outputs=:none)
    plant = only(model_objects(model; scale=:Plant))
    events = event_table(model)
    @test getproperty.(events, :time) == [0.25, 0.5]
    lethal = last(events)
    @test lethal.bud_died && !lethal.realized
    @test lethal.mortality_position == 1
    @test lethal.mortality_death_position == 2
    @test lethal.cycle_tail_test_count == 1
    @test lethal.growth_unit_test_index == 2
    @test lethal.completed_growth_unit_test_count == 3
    @test lethal.traumatic_branch_count == 1
    branch = only(filter(traverse(topology.scene, identity)) do node
        symbol(node) == :Axis && get(node_attributes(node), :BranchingType, nothing) == "traumatic"
    end)
    # The GU began at0.25 with interval0.25 and duration1. The failed main
    # test and its tail share time0.5; neither advances that fixed end clock.
    @test branch[:BirthTime] == 1.0
    child_id = UInt64(only(lethal.traumatic_branch_bud_ids))
    child_event = only(filter(collect(values(plant.status.event_queue.events))) do pending
        pending.bud_id == child_id
    end)
    @test child_event.time == 1.5
end
