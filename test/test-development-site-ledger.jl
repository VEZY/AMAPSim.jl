@testitem "Developmental ledger mirrors realized, failed, and cycle-tail tests" setup=[
    BotanicalArchitectureFixtures,
] begin
    using AMAPSim.Modeling
    using MultiScaleTreeGraph
    using PlantSimEngine

    realized_parameters = BotanicalArchitectureFixtures.parameters()
    realized_topology = build_initial_topology(realized_parameters)
    realized_model = build_model(
        realized_topology;
        development_increment=1.0,
        parameters=realized_parameters,
        seed=42,
    )
    realized_plant = only(model_objects(realized_model; scale=:Plant))

    @test realized_plant.status.development_sites isa
          Vector{AMAPSim.DevelopmentSiteRecord{Float64}}
    @test isempty(realized_plant.status.development_sites)
    @test isconcretetype(AMAPSim.DevelopmentSiteRecord{Float64})
    @test Base.allocatedinline(AMAPSim.DevelopmentSiteRecord{Float64})
    @test :DevelopmentSiteRecord ∉ AMAPSim.Modeling.API
    @test !isdefined(AMAPSim.Modeling, :DevelopmentSiteRecord)

    run!(realized_model; outputs=:none)

    realized_records = realized_plant.status.development_sites
    @test length(realized_records) == 2
    @test getfield.(realized_records, :outcome) ==
          fill(AMAPSim.RealizedDevelopmentSite, 2)
    @test getfield.(realized_records, :trace_index) == [1, 2]
    @test getfield.(realized_records, :time) == [0.5, 1.0]
    @test getfield.(realized_records, :event_process) ==
          [:initial_dormancy, :apical_growth]
    @test getfield.(realized_records, :axis_test_index) == [1, 2]
    @test getfield.(realized_records, :axis_internode_index) == [1, 2]
    @test all(record -> record.axis_id == node_id(realized_topology.axis), realized_records)
    @test all(!isnothing(record.realized_object_id) for record in realized_records)
    @test all(isnothing(record.legacy_test_site_id) for record in realized_records)
    @test getfield.(realized_plant.status.event_trace, :organ_id) ==
          Int.(getfield.(realized_records, :realized_object_id))
    @test getfield.(realized_plant.status.event_trace, :organ_symbol) ==
          fill(:Internode, 2)
    @test getfield.(realized_plant.status.event_trace, :internode_id) ==
          getfield.(realized_plant.status.event_trace, :organ_id)

    realized_nodes = Dict(
        UInt64(node_id(node)) => node
        for node in traverse(realized_topology.scene, identity)
    )
    for record in realized_records
        axis = realized_nodes[record.axis_id]
        growth_unit = realized_nodes[record.growth_unit_id]
        cycle = realized_nodes[record.cycle_id]
        zone = realized_nodes[record.zone_id]
        internode = realized_nodes[something(record.realized_object_id)]
        phytomer = parent(internode)
        @test symbol(axis) == :Axis
        @test symbol(growth_unit) == :GrowthUnit
        @test parent(cycle) === growth_unit
        @test parent(zone) === cycle
        bearer = growth_unit
        while bearer !== nothing && bearer !== axis
            bearer = parent(bearer)
        end
        @test bearer === axis
        @test symbol(phytomer) == :Phytomer
        @test symbol(internode) == :Internode
        @test phytomer[:LegacyAxisTestIndex] == record.axis_test_index
        @test phytomer[:LegacyGrowthUnitTestIndex] == record.growth_unit_test_index
        @test phytomer[:LegacyCycleTestIndex] == record.cycle_test_index
        @test phytomer[:LegacyZoneTestIndex] == record.zone_test_index
        @test phytomer[:AxisPhytomerIndex] == record.axis_internode_index
        @test phytomer[:AxisInternodeIndex] == record.axis_internode_index
        @test index(internode) == internode[:OrganIndex] == 1
    end
    @test count(
        node -> symbol(node) == :Phytomer,
        traverse(realized_topology.scene, identity),
    ) == 2
    @test !any(
        node -> symbol(node) == :TestSite,
        traverse(realized_topology.scene, identity),
    )
    @test :branching_state ∉ fieldnames(AMAPSim.DevelopmentSiteRecord{Float64})

    tail_parameters = BotanicalArchitectureFixtures.parameters(
        preformed_elongation_probability=0.0,
    )
    tail_topology = build_initial_topology(tail_parameters)
    tail_model = build_model(
        tail_topology;
        development_increment=0.5,
        parameters=tail_parameters,
        seed=29,
    )
    tail_plant = only(model_objects(tail_model; scale=:Plant))
    run!(tail_model; outputs=:none)

    tail_records = tail_plant.status.development_sites
    @test getfield.(tail_records, :outcome) ==
          [AMAPSim.FailedDevelopmentSite, AMAPSim.CycleTailDevelopmentSite]
    @test getfield.(tail_records, :trace_index) == [1, 1]
    @test getfield.(tail_records, :axis_test_index) == [1, 2]
    @test getfield.(tail_records, :axis_internode_index) == [0, 0]
    @test all(isnothing(record.realized_object_id) for record in tail_records)
    @test all(isnothing(record.legacy_test_site_id) for record in tail_records)
    @test all(record -> record.event_id == first(tail_records).event_id, tail_records)
    @test all(record -> record.time == 0.5, tail_records)
    @test length(tail_plant.status.event_trace) == 1
    @test only(tail_plant.status.event_trace).organ_id === nothing
    @test only(tail_plant.status.event_trace).organ_symbol === nothing
    @test only(tail_plant.status.event_trace).internode_id === nothing

    tail_nodes = traverse(tail_topology.scene, identity)
    @test !any(node -> symbol(node) in (:Phytomer, :TestSite), tail_nodes)
    @test count(node -> symbol(node) == :Internode, tail_nodes) == 1
    @test tail_topology.internode[:RuntimeScaffold] === true
    @test parent(tail_topology.bud) === tail_topology.zone
    @test tail_topology.axis[:DevelopmentSiteCount] == 2
    @test tail_topology.axis[:PhytomerCount] == 0
    @test tail_topology.growth_unit[:DevelopmentSiteCount] == 0
    @test tail_topology.growth_unit[:PhytomerCount] == 0
    @test tail_topology.growth_cycle[:DevelopmentSiteCount] == 0
    @test tail_topology.growth_cycle[:PhytomerCount] == 0
    @test tail_topology.zone[:DevelopmentSiteCount] == 0
    @test tail_topology.zone[:PhytomerCount] == 0
    tail_nodes_by_id = Dict(
        UInt64(node_id(node)) => node for node in tail_nodes
    )
    active_growth_unit = tail_nodes_by_id[first(tail_records).growth_unit_id]
    active_cycle = tail_nodes_by_id[first(tail_records).cycle_id]
    active_zone = tail_nodes_by_id[first(tail_records).zone_id]
    @test active_growth_unit[:DevelopmentSiteCount] == 2
    @test active_growth_unit[:PhytomerCount] == 0
    @test active_cycle[:DevelopmentSiteCount] == 2
    @test active_cycle[:PhytomerCount] == 0
    @test active_zone[:DevelopmentSiteCount] == 2
    @test active_zone[:PhytomerCount] == 0
end

@testitem "Developmental ledger preserves bearer provenance and scalar type" setup=[
    BotanicalArchitectureFixtures,
] begin
    using AMAPSim.Modeling
    using MultiScaleTreeGraph
    using PlantSimEngine

    parameters = BotanicalArchitectureFixtures.parameters(
        lateral_nature=0.0,
        axillary_count=2.0,
        axillary_probability=1.0,
        immediate_branched_state_probability=0.0,
        maximum_branching_order=1.0,
    )
    topology = build_initial_topology(parameters)
    model = build_model(
        topology;
        development_increment=0.5f0,
        parameters,
        seed=61,
        time_type=Float32,
    )
    plant = only(model_objects(model; scale=:Plant))
    run!(model; outputs=:none)

    @test plant.status.development_sites isa
          Vector{AMAPSim.DevelopmentSiteRecord{Float32}}
    record = only(plant.status.development_sites)
    trace = only(plant.status.event_trace)
    @test record.time === 0.5f0
    @test record.outcome === AMAPSim.RealizedDevelopmentSite
    @test record.trace_index == 1
    @test record.bud_id == UInt64(node_id(topology.bud))
    @test record.axis_id == UInt64(node_id(topology.axis))
    @test record.legacy_test_site_id === nothing
    @test trace.test_site_id === nothing
    @test trace.phytomer_id !== nothing
    @test trace.organ_id == Int(something(record.realized_object_id))
    @test trace.organ_symbol === :Internode
    @test trace.internode_id == trace.organ_id
    @test record.realized_object_id !== nothing

    nodes = Dict(
        UInt64(node_id(node)) => node
        for node in traverse(topology.scene, identity)
    )
    internode = nodes[something(record.realized_object_id)]
    phytomer = parent(internode)
    @test symbol(phytomer) == :Phytomer
    @test UInt64(node_id(phytomer)) == UInt64(trace.phytomer_id)
    @test phytomer[:LegacyAxisTestIndex] == record.axis_test_index
    @test phytomer[:AxisPhytomerIndex] == record.axis_internode_index

    branch_axes = filter(collect(values(nodes))) do node
        symbol(node) == :Axis && node !== topology.axis
    end
    @test length(branch_axes) == 2
    @test all(
        branch -> parent(branch) === phytomer,
        branch_axes,
    )
    @test all(branch -> branch[:BearerAxisID] == Int(record.axis_id), branch_axes)
    @test all(branch -> branch[:BearerPhytomerID] == node_id(phytomer), branch_axes)
    @test all(
        branch -> branch[:BearerAxisPhytomerIndex] == phytomer[:AxisPhytomerIndex],
        branch_axes,
    )
    @test all(
        branch -> branch[:BearerAxisInternodeIndex] == phytomer[:AxisInternodeIndex],
        branch_axes,
    )
    @test all(branch -> branch[:BearerInternodeID] == node_id(internode), branch_axes)
    @test trace.immediate_branch_count == 2
end

@testitem "Bud counters author node-independent developmental-site batches" begin
    using AMAPSim

    state = (
        test_index_within_growth_unit=4,
        test_index_within_cycle=4,
        test_count_on_axis=9,
        internode_count_within_growth_unit=2,
        internode_count_within_cycle=2,
        internode_count_on_axis=7,
        neoformed_zone_started=false,
        neoformed_test_count=0,
    )
    plan = (
        cycle_tail_test_count=2,
        creates_test_site=true,
        realized=true,
        zone_kind=:preformed,
        zone_test_index=2,
    )
    batch = AMAPSim._development_site_batch(state, plan)
    # The append-only audit ledger is deliberately not an input to planning.
    # A change of authority must therefore change this explicit contract.
    @test !applicable(
        AMAPSim._development_site_batch,
        state,
        plan,
        AMAPSim.DevelopmentSiteRecord{Float64}[],
    )
    main = AMAPSim._main_development_site(batch)
    tails = [
        AMAPSim._cycle_tail_development_site(batch, index)
        for index in 1:batch.tail_count
    ]

    @test main.outcome === AMAPSim.RealizedDevelopmentSite
    @test main.zone_kind === :preformed
    @test main.zone_test_index == 2
    @test main.growth_unit_test_index == 2
    @test main.cycle_test_index == 2
    @test main.axis_test_index == 7
    @test getfield.(tails, :outcome) ==
          fill(AMAPSim.CycleTailDevelopmentSite, 2)
    @test getfield.(tails, :zone_test_index) == [3, 4]
    @test getfield.(tails, :growth_unit_test_index) == [3, 4]
    @test getfield.(tails, :cycle_test_index) == [3, 4]
    @test getfield.(tails, :axis_test_index) == [8, 9]
    @test all(site -> site.axis_internode_index == 7, tails)

    node_free_record = AMAPSim._development_site_record(
        AMAPSim.BudEvent(
            AMAPSim.EventID(UInt64(1)),
            UInt64(9),
            1.0,
            0,
            UInt64(1),
            :apical_growth,
        ),
        1,
        UInt64(1),
        UInt64(2),
        UInt64(3),
        UInt64(4),
        main;
        realized_object_id=UInt64(5),
    )
    @test isnothing(node_free_record.legacy_test_site_id)
    @test node_free_record.realized_object_id == UInt64(5)
    @test node_free_record.axis_id == UInt64(1)
    @test node_free_record.zone_id == UInt64(4)

    # Ending at neoformed-zone entry creates no numerical main test. Cycle-tail
    # fills still belong to the currently materialized preformed zone.
    no_main_state = merge(
        state,
        (
            test_index_within_growth_unit=2,
            test_index_within_cycle=2,
            test_count_on_axis=2,
            internode_count_within_growth_unit=0,
            internode_count_within_cycle=0,
            internode_count_on_axis=0,
        ),
    )
    no_main_plan = merge(
        plan,
        (
            creates_test_site=false,
            realized=false,
            zone_kind=:neoformed,
            zone_test_index=0,
        ),
    )
    no_main_batch = AMAPSim._development_site_batch(no_main_state, no_main_plan)
    @test isnothing(AMAPSim._main_development_site(no_main_batch))
    @test [
        AMAPSim._cycle_tail_development_site(no_main_batch, index).zone_kind
        for index in 1:no_main_batch.tail_count
    ] == fill(:preformed, 2)
    @test [
        AMAPSim._cycle_tail_development_site(
            no_main_batch,
            index,
        ).zone_test_index
        for index in 1:no_main_batch.tail_count
    ] == [1, 2]

    impossible_state = merge(
        no_main_state,
        (
            test_index_within_growth_unit=1,
            test_index_within_cycle=1,
            test_count_on_axis=1,
        ),
    )
    @test_throws DomainError AMAPSim._development_site_batch(
        impossible_state,
        no_main_plan,
    )

    zero_rank_plan = merge(
        plan,
        (
            cycle_tail_test_count=0,
            zone_test_index=0,
        ),
    )
    zero_rank_state = merge(
        state,
        (
            test_index_within_growth_unit=0,
            test_index_within_cycle=0,
            test_count_on_axis=0,
        ),
    )
    @test_throws DomainError AMAPSim._development_site_batch(
        zero_rank_state,
        zero_rank_plan,
    )
end

@testitem "Realized main tests keep their rank before cycle-tail fills" setup=[
    DevelopmentalSiteCharacterization,
] begin
    using AMAPSim
    using MultiScaleTreeGraph
    using PlantSimEngine

    source = DevelopmentalSiteCharacterization.fixture_result(
        "synthetic_unbranched_stage1",
    )
    parameters = let current=source.parameters
        for (name, value) in (
            (:first_cycle_preformed_test_count, 2.0),
            (:maximum_test_count, 2.0),
            (:first_cycle_preformed_elongation_probability, 0.5),
        )
            curve = getproperty(current.axis.growth, name)
            current = DevelopmentalSiteCharacterization.replace_growth_curve(
                current,
                name,
                DevelopmentalSiteCharacterization.constant_curve_like(curve, value),
            )
        end
        current
    end

    # Tail fills keep GU2's first dispatch at 1.5 and GU3's at 2.5;
    # integer horizon 2 therefore includes exactly two main/tail pairs.
    result = generate_plant(parameters; stage=2, seed=1)
    plant = only(model_objects(result.model; scale=:Plant))
    records = plant.status.development_sites
    @test getfield.(records, :outcome) == [
        AMAPSim.RealizedDevelopmentSite,
        AMAPSim.CycleTailDevelopmentSite,
        AMAPSim.RealizedDevelopmentSite,
        AMAPSim.CycleTailDevelopmentSite,
    ]
    @test getfield.(records, :trace_index) == [1, 1, 2, 2]
    @test getfield.(records, :growth_unit_test_index) == [1, 2, 1, 2]
    @test getfield.(records, :axis_test_index) == [1, 2, 3, 4]
    @test all(isnothing(record.legacy_test_site_id) for record in records)

    nodes = Dict(
        UInt64(node_id(node)) => node
        for node in traverse(result.topology.scene, identity)
    )
    for main_index in (1, 3)
        main = records[main_index]
        tail = records[main_index + 1]
        internode = nodes[something(main.realized_object_id)]
        phytomer = parent(internode)
        @test symbol(phytomer) == :Phytomer
        @test index(internode) == internode[:OrganIndex] == 1
        @test phytomer[:GrowthUnitPhytomerIndex] == 1
        @test phytomer[:AxisPhytomerIndex] == (main_index + 1) ÷ 2
        @test phytomer[:LegacyGrowthUnitTestIndex] == main.growth_unit_test_index
        @test phytomer[:LegacyAxisTestIndex] == main.axis_test_index
        @test phytomer[:AxisInternodeIndex] == main.axis_internode_index
        @test tail.growth_unit_test_index == main.growth_unit_test_index + 1
        @test tail.axis_test_index == main.axis_test_index + 1
        @test isnothing(tail.realized_object_id)
        zone = nodes[main.zone_id]
        @test zone[:DevelopmentSiteCount] == 2
        @test zone[:PhytomerCount] == 1
    end
    topology_nodes = traverse(result.topology.scene, identity)
    @test count(node -> symbol(node) == :Phytomer, topology_nodes) == 2
    @test count(node -> symbol(node) == :Internode, topology_nodes) == 3
    @test count(
        node -> symbol(node) == :Internode &&
                get(node_attributes(node), :RuntimeScaffold, false) === true,
        topology_nodes,
    ) == 1
    @test !any(node -> symbol(node) == :TestSite, topology_nodes)
    @test result.topology.axis[:DevelopmentSiteCount] == 4
    @test result.topology.axis[:PhytomerCount] == 2
end
