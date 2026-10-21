@testmodule DevelopmentalSiteCharacterization begin
    using AMAPSim
    using AMAPSim.Modeling
    using MultiScaleTreeGraph
    using PlantSimEngine
    using TOML

    const FIXTURE_ROOT = joinpath(pkgdir(AMAPSim), "test", "fixtures", "reference")

    function fixture_result(case_name)
        case_root = joinpath(FIXTURE_ROOT, case_name)
        fixture = TOML.parsefile(joinpath(case_root, "fixture.toml"))
        parameters = read_parameters(joinpath(case_root, fixture["parameter_file"]))
        return generate_plant(
            parameters;
            stage=fixture["stage"],
            seed=fixture["seed"],
        )
    end

    function enclosing_axis(node)
        current = node
        while current !== nothing && symbol(current) != :Axis
            current = parent(current)
        end
        return current
    end

    nodes_with_symbol(root, target) =
        filter(node -> symbol(node) == target, traverse(root, identity))

    direct_children_with_symbol(node, target) =
        filter(child -> symbol(child) == target, children(node))

    function source_internodes(axis)
        return filter(traverse(axis, identity)) do node
            symbol(node) == :Internode && enclosing_axis(node) === axis
        end
    end

    function branch_nodes(result, event, mechanism)
        root = result.topology.scene
        axis_ids = getproperty(event, Symbol(mechanism, :_branch_axis_ids))
        bud_ids = getproperty(event, Symbol(mechanism, :_branch_bud_ids))
        axes = MultiScaleTreeGraph.get_node.(Ref(root), Int.(axis_ids))
        buds = MultiScaleTreeGraph.get_node.(Ref(root), Int.(bud_ids))
        return (; axes, buds)
    end

    plant_status(result) = only(
        model_objects(result.model; scale=:Plant),
    ).status

    function replace_growth_curve(parameters, name, curve)
        replacement = NamedTuple{(name,)}((curve,))
        growth = AMAPSim.ParameterGroup(merge(parameters.axis.growth.values, replacement))
        axis = AMAPSim.AxisParameters(
            parameters.axis.topology,
            parameters.axis.differentiation,
            growth,
            parameters.axis.geometry,
        )
        return AMAPSim.AMAPSimParameters(
            parameters.source,
            parameters.initialization,
            axis,
            parameters.lateral_productions,
            parameters.legacy,
        )
    end

    function constant_curve_like(curve, value)
        return AMAPSim.ParameterCurve(
            copy(curve.positions),
            fill(Float64(value), length(curve.values));
            interpolation=curve.interpolation,
        )
    end

    function terminal_curve_value(curve, value)
        values = copy(curve.values)
        values[end] = Float64(value)
        return AMAPSim.ParameterCurve(
            copy(curve.positions),
            values;
            interpolation=curve.interpolation,
        )
    end
end

@testitem "Developmental attempts distinguish realized, failed, and cycle-tail sites" setup=[
    DevelopmentalSiteCharacterization,
] begin
    using AMAPSim
    using AMAPSim.Modeling
    using MultiScaleTreeGraph

    realized = DevelopmentalSiteCharacterization.fixture_result(
        "synthetic_unbranched_stage1",
    )
    realized_events = AMAPSim.event_table(realized.model)
    @test getproperty.(realized_events, :realized) == [true, true]
    @test all(isnothing, getproperty.(realized_events, :test_site_id))
    @test all(
        value -> !isnothing(value),
        getproperty.(realized_events, :phytomer_id),
    )
    @test all(
        value -> !isnothing(value),
        getproperty.(realized_events, :internode_id),
    )
    for event in realized_events
        phytomer = MultiScaleTreeGraph.get_node(
            realized.topology.scene,
            event.phytomer_id,
        )
        internode = MultiScaleTreeGraph.get_node(
            realized.topology.scene,
            event.internode_id,
        )
        @test symbol(phytomer) == :Phytomer
        @test parent(internode) === phytomer
        @test only(
            DevelopmentalSiteCharacterization.direct_children_with_symbol(
                phytomer,
                :Internode,
            ),
        ) === internode
        @test phytomer[:LegacyGrowthUnitTestIndex] ==
              event.growth_unit_test_index
        @test phytomer[:BirthTime] == event.time
    end
    final_phytomer = MultiScaleTreeGraph.get_node(
        realized.topology.scene,
        last(realized_events).phytomer_id,
    )
    realized_bud = only(
        DevelopmentalSiteCharacterization.nodes_with_symbol(
            realized.topology.scene,
            :Bud,
        ),
    )
    @test parent(realized_bud) === final_phytomer
    @test isempty(
        DevelopmentalSiteCharacterization.nodes_with_symbol(
            realized.topology.scene,
            :TestSite,
        ),
    )

    failed = DevelopmentalSiteCharacterization.fixture_result(
        "synthetic_failed_test_stage1",
    )
    failed_event = only(AMAPSim.event_table(failed.model))
    failed_bud = only(
        DevelopmentalSiteCharacterization.nodes_with_symbol(
            failed.topology.scene,
            :Bud,
        ),
    )
    @test failed_event.realized === false
    @test failed_event.phytomer_id === nothing
    @test failed_event.test_site_id === nothing
    @test failed_event.internode_id === nothing
    @test symbol(parent(failed_bud)) == :Zone
    @test isempty(
        DevelopmentalSiteCharacterization.nodes_with_symbol(
            failed.topology.scene,
            :Phytomer,
        ),
    )
    failed_record = only(
        DevelopmentalSiteCharacterization.plant_status(failed).development_sites,
    )
    @test failed_record.outcome === AMAPSim.FailedDevelopmentSite
    @test failed_record.growth_unit_test_index ==
          failed_event.growth_unit_test_index
    @test failed_record.time == failed_event.time
    @test failed_record.legacy_test_site_id === nothing

    failed_parameters = failed.parameters
    preformed_count = failed_parameters.axis.growth.first_cycle_preformed_test_count
    cycle_tail_parameters = DevelopmentalSiteCharacterization.replace_growth_curve(
        failed_parameters,
        :first_cycle_preformed_test_count,
        DevelopmentalSiteCharacterization.constant_curve_like(preformed_count, 2.0),
    )
    maximum_test_count = cycle_tail_parameters.axis.growth.maximum_test_count
    cycle_tail_parameters = DevelopmentalSiteCharacterization.replace_growth_curve(
        cycle_tail_parameters,
        :maximum_test_count,
        DevelopmentalSiteCharacterization.constant_curve_like(
            maximum_test_count,
            2.0,
        ),
    )
    # Tail fills keep GU2's first dispatch at 1.5 and GU3's at 2.5;
    # integer horizon 2 therefore includes exactly two main/tail pairs.
    cycle_tail = generate_plant(cycle_tail_parameters; stage=2, seed=711)
    tail_events = AMAPSim.event_table(cycle_tail.model)
    site_records =
        DevelopmentalSiteCharacterization.plant_status(cycle_tail).development_sites
    @test length(tail_events) == 2
    @test all(event -> event.realized === false, tail_events)
    @test all(event -> event.phytomer_id === nothing, tail_events)
    @test all(event -> event.test_site_id === nothing, tail_events)
    @test all(event -> event.growth_unit_test_index == 1, tail_events)
    @test all(event -> event.cycle_tail_test_count == 1, tail_events)
    @test all(event -> event.cycle_tail_survival_test_count == 1, tail_events)
    @test isempty(
        filter(
            node -> symbol(node) in (:Phytomer, :TestSite),
            traverse(cycle_tail.topology.scene, identity),
        ),
    )
    @test length(site_records) == 4
    main_records = filter(
        record -> record.outcome === AMAPSim.FailedDevelopmentSite,
        site_records,
    )
    tail_records = filter(
        record -> record.outcome === AMAPSim.CycleTailDevelopmentSite,
        site_records,
    )
    @test getproperty.(main_records, :growth_unit_test_index) == [1, 1]
    @test getproperty.(main_records, :cycle_test_index) == [1, 1]
    @test getproperty.(main_records, :axis_test_index) == [1, 3]
    @test getproperty.(tail_records, :growth_unit_test_index) == [2, 2]
    @test getproperty.(tail_records, :cycle_test_index) == [2, 2]
    @test getproperty.(tail_records, :axis_test_index) == [2, 4]
    for (main_record, tail_record) in zip(main_records, tail_records)
        @test tail_record.axis_id == main_record.axis_id
        @test tail_record.growth_unit_id == main_record.growth_unit_id
        @test tail_record.cycle_id == main_record.cycle_id
        @test tail_record.zone_id == main_record.zone_id
        @test tail_record.axis_test_index == main_record.axis_test_index + 1
        @test tail_record.realized_object_id === nothing
        @test tail_record.legacy_test_site_id === nothing
    end
    tail_bud = only(
        DevelopmentalSiteCharacterization.nodes_with_symbol(
            cycle_tail.topology.scene,
            :Bud,
        ),
    )
    @test symbol(parent(tail_bud)) == :Zone
end

@testitem "Branch mechanisms retain event order, bearer identity, and geometry inputs" setup=[
    DevelopmentalSiteCharacterization,
] begin
    using AMAPSim
    using AMAPSim.Modeling
    using MultiScaleTreeGraph

    cases = (
        (
            name="synthetic_immediate_stage1",
            mechanism=:immediate,
            branching_type="immediate",
            expected_count=2,
            birth=:event,
        ),
        (
            name="synthetic_delayed_stage1",
            mechanism=:delayed,
            branching_type="delayed_type_1",
            expected_count=2,
            birth=:event,
        ),
        (
            name="synthetic_traumatic_stage1",
            mechanism=:traumatic,
            branching_type="traumatic",
            expected_count=1,
            birth=:theoretical_growth_unit_end,
        ),
    )

    for case in cases
        result = DevelopmentalSiteCharacterization.fixture_result(case.name)
        count_field = Symbol(case.mechanism, :_branch_count)
        event = only(filter(
            row -> getproperty(row, count_field) > 0,
            AMAPSim.event_table(result.model),
        ))
        branches = DevelopmentalSiteCharacterization.branch_nodes(
            result,
            event,
            case.mechanism,
        )
        @test length(branches.axes) == case.expected_count
        @test length(branches.buds) == case.expected_count
        @test issorted(node_id.(branches.axes))

        for (axis, bud) in zip(branches.axes, branches.buds)
            phytomer = parent(axis)
            bearer_axis = MultiScaleTreeGraph.get_node(
                result.topology.scene,
                axis[:BearerAxisID],
            )
            bearer_internode = MultiScaleTreeGraph.get_node(
                result.topology.scene,
                axis[:BearerInternodeID],
            )
            @test symbol(phytomer) == :Phytomer
            @test parent(bearer_internode) === phytomer
            @test axis[:BearerPhytomerID] == node_id(phytomer)
            @test DevelopmentalSiteCharacterization.enclosing_axis(phytomer) ===
                  bearer_axis
            @test axis[:BearerAxisInternodeIndex] ==
                  phytomer[:AxisPhytomerIndex]
            @test axis[:BearerAxisPhytomerIndex] ==
                  phytomer[:AxisPhytomerIndex]
            @test axis[:BranchingType] == case.branching_type
            @test phytomer[:BranchingState] == case.branching_type
            @test link(axis) == :+
            @test DevelopmentalSiteCharacterization.enclosing_axis(bud) === axis
            @test axis[:WhorlSlot] in 1:axis[:WhorlSize]
            @test isfinite(Float64(axis[:Phyllotaxy]))
            @test isfinite(Float64(axis[:YInsertionAngle]))
            @test axis[:InsertionPositionFromTip] isa Integer
        end

        if case.birth === :event
            @test all(axis -> axis[:BirthTime] == event.time, branches.axes)
        else
            @test event.bud_died === true
            # This one-test GU ends at the lethal event. The historical
            # source anchors traumatic children at its theoretical end.
            @test all(axis -> axis[:BirthTime] == event.time, branches.axes)
            @test all(axis -> axis[:BirthTime] == 1.0, branches.axes)
        end
    end

    delayed = DevelopmentalSiteCharacterization.fixture_result(
        "synthetic_delayed_stage1",
    )
    delayed_event = only(filter(
        row -> row.delayed_branch_count > 0,
        AMAPSim.event_table(delayed.model),
    ))
    delayed_axes = DevelopmentalSiteCharacterization.branch_nodes(
        delayed,
        delayed_event,
        :delayed,
    ).axes
    @test getindex.(delayed_axes, :BearerAxisInternodeIndex) == [1, 2]
    @test getindex.(delayed_axes, :BearerAxisPhytomerIndex) == [1, 2]
    @test all(axis -> symbol(parent(axis)) == :Phytomer, delayed_axes)
    @test delayed_event.test_site_id === nothing
    @test delayed_event.phytomer_id == node_id(parent(last(delayed_axes)))
end

@testitem "Nature-two multiplicity remains general while the coffee rule stays scoped" setup=[
    DevelopmentalSiteCharacterization,
] begin
    using AMAPSim
    using AMAPSim.Modeling
    using MultiScaleTreeGraph

    parameter_path = joinpath(
        pkgdir(AMAPSim),
        "examples",
        "coffee",
        "input",
        "coffee_demo.fpa",
    )
    parameters = read_parameters(parameter_path)
    leaf_production = parameters.lateral_productions[3].global_parameters

    @test getfield.(parameters.lateral_productions, :name) == [
        "Primary branch pairs",
        "Secondary proleptic branches",
        "Opposite leaf pairs",
    ]
    @test [valueat(leaf_production.nature, age) for age in 0:3] == [2, 2, 2, 2]
    @test [valueat(leaf_production.axillary_count, age) for age in 0:3] ==
          [2, 2, 2, 0]
    @test valueat(parameters.axis.growth.maximum_test_count, 3) == 1
    @test valueat(parameters.axis.topology.maximum_growth_unit_count, 3) == 1

    coffee = generate_plant(parameters; stage=1, seed=2026)
    coffee_axes = filter(
        DevelopmentalSiteCharacterization.nodes_with_symbol(
            coffee.topology.scene,
            :Axis,
        ),
    ) do axis
        get(node_attributes(axis), :Nature, nothing) == 2
    end
    coffee_counts = length.(
        DevelopmentalSiteCharacterization.source_internodes.(coffee_axes),
    )
    # The corrected Nature-2 birth gives each foliar program time to realize
    # its complete, profile-specific test count by H1.
    @test length(coffee_axes) == 20
    @test count(==(0), coffee_counts) == 0
    @test count(==(1), coffee_counts) == 20
    @test all(==(1), coffee_counts)
    @test all(axis -> !AMAPSim._axis_allows_lateral_branching(axis), coffee_axes)
    @test all(coffee_axes) do axis
        !any(traverse(axis, identity)) do node
            node !== axis && symbol(node) == :Axis
        end
    end

    outside_profile_parameters =
        DevelopmentalSiteCharacterization.replace_growth_curve(
            parameters,
            :first_cycle_preformed_test_count,
            DevelopmentalSiteCharacterization.terminal_curve_value(
                parameters.axis.growth.first_cycle_preformed_test_count,
                3.0,
            ),
        )
    outside_profile_parameters =
        DevelopmentalSiteCharacterization.replace_growth_curve(
            outside_profile_parameters,
            :maximum_test_count,
            DevelopmentalSiteCharacterization.terminal_curve_value(
                outside_profile_parameters.axis.growth.maximum_test_count,
                3.0,
            ),
        )
    outside_profile = generate_plant(outside_profile_parameters; stage=1, seed=2026)
    outside_profile_axes = filter(
        DevelopmentalSiteCharacterization.nodes_with_symbol(
            outside_profile.topology.scene,
            :Axis,
        ),
    ) do axis
        get(node_attributes(axis), :Nature, nothing) == 2
    end
    outside_profile_counts = length.(
        DevelopmentalSiteCharacterization.source_internodes.(outside_profile_axes),
    )
    @test length(outside_profile_axes) == 20
    @test count(==(0), outside_profile_counts) == 0
    @test count(==(2), outside_profile_counts) == 0
    @test count(==(3), outside_profile_counts) == 20
    @test maximum(outside_profile_counts) == 3
    @test all(
        axis -> !AMAPSim._axis_allows_lateral_branching(axis),
        outside_profile_axes,
    )
    @test all(outside_profile_axes) do axis
        !any(traverse(axis, identity)) do node
            node !== axis && symbol(node) == :Axis
        end
    end
end
