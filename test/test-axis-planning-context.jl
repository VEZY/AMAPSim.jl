@testmodule AxisPlanningContextFixtures begin
    using AMAPSim
    using MultiScaleTreeGraph
    using PlantSimEngine

    function scene()
        root = Node(NodeMTG(:/, :Scene, 1, 0))
        axis = Node(root, NodeMTG(:/, :Axis, 1, 3), (DevelopmentSiteCount=10,))
        gu = Node(axis, NodeMTG(:/, :GrowthUnit, 1, 4),
            (PhysiologicalAge=2.0, DevelopmentSiteCount=4, PhytomerCount=3))
        cycle = Node(gu, NodeMTG(:/, :GrowthCycle, 1, 5),
            (DevelopmentSiteCount=4, PhytomerCount=3))
        zone = Node(cycle, NodeMTG(:/, :Zone, 1, 6), (ZoneIndex=1,))
        attributes(rank) = (AxisInternodeIndex=rank, LegacyGrowthUnitTestIndex=rank,
            LegacyCycleTestIndex=rank, LegacyAxisTestIndex=rank)
        first = Node(zone, NodeMTG(:/, :Phytomer, 1, 7), attributes(1))
        second = Node(zone, NodeMTG(:<, :Phytomer, 2, 7), attributes(2))
        fourth = Node(axis, NodeMTG(:<, :Phytomer, 4, 7), attributes(4))
        child_axis = Node(first, NodeMTG(:+, :Axis, 1, 3))
        nested = Node(child_axis, NodeMTG(:/, :Phytomer, 1, 7), attributes(2))
        other_axis = Node(root, NodeMTG(:+, :Axis, 2, 3))
        return (; root, axis, gu, cycle, zone, first, second, fourth, child_axis, nested, other_axis)
    end

    function outcome(f)
        try
            return (:value, f())
        catch error
            return (:error, typeof(error), sprint(showerror, error))
        end
    end

    function parameters(; base=0, unit=0)
        curve(value) = AMAPSim.ParameterCurve([0.0], [Float64(value)])
        return (axis=(topology=(topology_counting_base=curve(base),
            topology_counting_unit=curve(unit)),),)
    end
end

@testitem "Per-pass axis index preserves sparse and duplicate neighbor scans" setup=[AxisPlanningContextFixtures] begin
    using .AxisPlanningContextFixtures: scene
    using MultiScaleTreeGraph
    source = scene()
    context = AMAPSim._AxisPlanningContext(source.axis)
    @test !context.initialized
    for phytomer in (source.first, source.second, source.fourth), direction in (0, 1)
        @test AMAPSim._adjacent_axis_phytomer(source.axis, phytomer, direction, context) ===
              AMAPSim._adjacent_axis_phytomer(source.axis, phytomer, direction)
    end
    @test context.initialized
    @test context.indexable
    @test AMAPSim._adjacent_axis_phytomer(source.axis, source.first, 1, context) === source.second
    @test AMAPSim._adjacent_axis_phytomer(source.axis, source.second, 1, context) === nothing
    @test AMAPSim._adjacent_axis_phytomer(source.axis, source.fourth, 0, context) === nothing
    @test source.nested ∉ values(context.by_rank)
    duplicate = Node(source.zone, NodeMTG(:<, :Phytomer, 5, 7), (AxisInternodeIndex=2,))
    rebuilt = AMAPSim._AxisPlanningContext(source.axis)
    @test AMAPSim._adjacent_axis_phytomer(source.axis, source.first, 1, rebuilt) === source.second
    @test_throws ArgumentError AMAPSim._adjacent_axis_phytomer(
        source.other_axis, source.first, 1, rebuilt)
end

@testitem "Planning scopes keep live values and compressed hierarchy fallback" setup=[AxisPlanningContextFixtures] begin
    using .AxisPlanningContextFixtures: scene, parameters
    source = scene()
    context = AMAPSim._AxisPlanningContext(source.axis)
    for phytomer in (source.first, source.second, source.fourth), scope in (:Axis, :GrowthUnit, :GrowthCycle)
        @test AMAPSim._planning_scope(phytomer, scope, context) ===
              AMAPSim._normalization_scope(phytomer, scope)
    end
    @test AMAPSim._planning_zone(source.second, context) === source.zone
    @test_throws ArgumentError AMAPSim._planning_zone(source.fourth, context)
    @test AMAPSim._planning_reference_age(source.second, 9.0, context) === 1.0
    source.gu[:PhysiologicalAge] = 3.0
    @test AMAPSim._planning_reference_age(source.second, 9.0, context) === 2.0
    @test AMAPSim._planning_reference_age(source.fourth, 9.0, context) === 9.0
    p = parameters()
    for phytomer in (source.second, source.fourth), direction in (0, 1)
        @test AMAPSim._branching_position_for_existing_phytomer(
            phytomer, p, 2.0, direction; planning_context=context) ==
              AMAPSim._branching_position_for_existing_phytomer(phytomer, p, 2.0, direction)
    end
    source.gu[:DevelopmentSiteCount] = 6
    @test AMAPSim._branching_position_for_existing_phytomer(
        source.second, p, 2.0, 1; planning_context=context) == 4
end

@testitem "Fresh planning passes see reparenting and pruning" setup=[AxisPlanningContextFixtures] begin
    using .AxisPlanningContextFixtures: scene
    using MultiScaleTreeGraph
    source = scene()
    before = AMAPSim._AxisPlanningContext(source.axis)
    @test AMAPSim._adjacent_axis_phytomer(source.axis, source.first, 1, before) === source.second
    reparent!(source.second, source.other_axis)
    after_move = AMAPSim._AxisPlanningContext(source.axis)
    @test AMAPSim._adjacent_axis_phytomer(source.axis, source.first, 1, after_move) === nothing
    # The nested axis still owns its own rank-2 phytomer.
    @test source.nested ∉ values(after_move.by_rank)
    reparent!(source.second, source.zone)
    after_return = AMAPSim._AxisPlanningContext(source.axis)
    @test AMAPSim._adjacent_axis_phytomer(source.axis, source.first, 1, after_return) === source.second
    prune!(source.second)
    after_prune = AMAPSim._AxisPlanningContext(source.axis)
    @test AMAPSim._adjacent_axis_phytomer(source.axis, source.first, 1, after_prune) === nothing
end

@testitem "Edited rank types retain the original scan and error semantics" setup=[AxisPlanningContextFixtures] begin
    using .AxisPlanningContextFixtures: scene, outcome
    using MultiScaleTreeGraph
    source = scene()
    source.second[:AxisInternodeIndex] = 2.0
    context = AMAPSim._AxisPlanningContext(source.axis)
    @test AMAPSim._adjacent_axis_phytomer(source.axis, source.first, 1, context) === source.second
    @test !context.indexable
    missing_rank = Node(source.zone, NodeMTG(:<, :Phytomer, 5, 7), (AxisInternodeIndex=missing,))
    rebuilt = AMAPSim._AxisPlanningContext(source.axis)
    for phytomer in (source.first, source.fourth), direction in (0, 1)
        @test outcome(() -> AMAPSim._adjacent_axis_phytomer(source.axis, phytomer, direction, rebuilt)) ==
              outcome(() -> AMAPSim._adjacent_axis_phytomer(source.axis, phytomer, direction))
    end
end

@testitem "Indexed planning is an explicit private plant policy" setup=[AxisPlanningContextFixtures] begin
    using MultiScaleTreeGraph
    using PlantSimEngine
    topology = AMAPSim.build_initial_topology()
    baseline = AMAPSim.build_model(topology; development_increment=0.0)
    baseline_status = model_status(baseline, topology.plant)
    @test !hasproperty(baseline_status, :axis_planning_runtime)
    @test AMAPSim._axis_planning_context(baseline_status, topology.axis) === nothing
    second_topology = AMAPSim.build_initial_topology()
    indexed = AMAPSim.build_model(second_topology; development_increment=0.0,
        indexed_axis_planning=true)
    indexed_status = model_status(indexed, second_topology.plant)
    @test indexed_status.axis_planning_runtime isa AMAPSim._IndexedAxisPlanning
    first = AMAPSim._axis_planning_context(indexed_status, second_topology.axis)
    second = AMAPSim._axis_planning_context(indexed_status, second_topology.axis)
    @test first !== second
    @test !first.initialized && !second.initialized
    @test !haskey(node_attributes(second_topology.plant), :axis_planning_runtime)
end
