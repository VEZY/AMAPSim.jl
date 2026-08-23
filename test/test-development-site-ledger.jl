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

    realized_nodes = Dict(
        UInt64(node_id(node)) => node
        for node in traverse(realized_topology.scene, identity)
    )
    for record in realized_records
        axis = realized_nodes[record.axis_id]
        growth_unit = realized_nodes[record.growth_unit_id]
        cycle = realized_nodes[record.cycle_id]
        zone = realized_nodes[record.zone_id]
        test_site = realized_nodes[something(record.legacy_test_site_id)]
        internode = realized_nodes[something(record.realized_object_id)]
        @test symbol(axis) == :Axis
        @test symbol(growth_unit) == :GrowthUnit
        @test parent(cycle) === growth_unit
        @test parent(zone) === cycle
        bearer = growth_unit
        while bearer !== nothing && bearer !== axis
            bearer = parent(bearer)
        end
        @test bearer === axis
        @test symbol(test_site) == :TestSite
        @test symbol(internode) == :Internode
        @test parent(internode) === test_site
    end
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
    @test all(record -> record.event_id == first(tail_records).event_id, tail_records)
    @test all(record -> record.time == 0.5, tail_records)
    @test length(tail_plant.status.event_trace) == 1

    tail_test_sites = sort!(
        filter(traverse(tail_topology.scene, identity)) do node
            symbol(node) == :TestSite &&
                get(node_attributes(node), :AxisTestIndex, nothing) isa Integer
        end;
        by=node -> node[:AxisTestIndex],
    )
    @test getindex.(tail_test_sites, :AxisTestIndex) == [1, 2]
    @test getindex.(tail_test_sites, :CycleTestIndex) == [1, 2]
    @test getindex.(tail_test_sites, :GrowthUnitTestIndex) == [1, 2]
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
    @test record.legacy_test_site_id == UInt64(trace.test_site_id)
    @test record.realized_object_id !== nothing

    branch_axes = filter(traverse(topology.scene, identity)) do node
        symbol(node) == :Axis && node !== topology.axis
    end
    @test length(branch_axes) == 2
    @test all(
        branch -> UInt64(node_id(parent(branch))) == record.legacy_test_site_id,
        branch_axes,
    )
    @test all(branch -> branch[:BearerAxisID] == Int(record.axis_id), branch_axes)
    @test trace.immediate_branch_count == 2
end

@testitem "Developmental-site batches are node-independent and ordered" begin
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

    result = generate_plant(parameters; stage=1, seed=1)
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

    nodes = Dict(
        UInt64(node_id(node)) => node
        for node in traverse(result.topology.scene, identity)
    )
    for main_index in (1, 3)
        main = records[main_index]
        tail = records[main_index + 1]
        test_site = nodes[something(main.legacy_test_site_id)]
        internode = nodes[something(main.realized_object_id)]
        tail_site = nodes[something(tail.legacy_test_site_id)]
        @test index(internode) == internode[:OrganIndex] ==
              test_site[:GrowthUnitTestIndex] == main.growth_unit_test_index
        @test tail.growth_unit_test_index == main.growth_unit_test_index + 1
        @test tail.axis_test_index == main.axis_test_index + 1
        @test tail_site[:GrowthUnitTestIndex] == tail.growth_unit_test_index
        @test tail_site[:AxisTestIndex] == tail.axis_test_index
    end
end
