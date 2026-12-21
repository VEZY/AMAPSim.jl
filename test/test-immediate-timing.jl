@testitem "Immediate organ backdating cannot cross the simulation origin" setup=[BotanicalArchitectureFixtures] begin
    using AMAPSim.Modeling
    using PlantSimEngine
    import MultiScaleTreeGraph as MTG

    # As in Eucapf1Plante, the first dispatch changes the bearer's timing.
    # Here the budget drops from two tests to one, so the interval doubles
    # from 0.5 to 1.0 at t=0.5. Subtracting the new interval would give -0.5.
    for (rhythm, first_time) in ((4.0, 0.5), (0.5, 2.0))
        parameters = BotanicalArchitectureFixtures.parameters(
            maximum_test_count="0 2 1 2 2 1",
            maximum_growth_units=1.0,
            nondifferentiation_shift=1.0,
            differentiation_state_1_physiological_age=1.0,
            survival_probability=0.0,
            lateral_nature=2.0,
            axillary_probability=1.0,
            immediate_initial_rhythm=rhythm,
        )
        topology = build_initial_topology(parameters; stage=0)
        model = build_model(topology; development_increment=0.0, parameters, seed=1)
        status = only(model_objects(model; scale=:Plant)).status
        bearer = UInt64(MTG.node_id(topology.bud))
        @test status.bud_states[bearer].time_per_test == 0.5
        advance_to!(model, 0.5; outputs=:none)
        @test status.bud_states[bearer].time_per_test == 1.0
        event = first(event_table(model))
        @test event.time == 0.5
        child = MTG.get_node(topology.scene, only(event.immediate_branch_axis_ids))
        bud_id = only(event.immediate_branch_bud_ids)
        bud = MTG.get_node(topology.scene, bud_id)
        shoot = only(n for n in MTG.children(child) if MTG.symbol(n) == :AnnualShoot)
        @test child[:Nature] == 2
        @test child[:BirthTime] == shoot[:BirthTime] == bud[:BirthTime] == 0.0
        @test MTG.parent(child)[:BirthTime] == event.time
        @test status.bud_states[UInt64(bud_id)].time_per_test == 1 / rhythm
        if first_time > event.time
            @test length(event_table(model)) == 1
            advance_to!(model, first_time; outputs=:none)
        end
        events = event_table(model)
        @test issorted(getproperty.(events, :time))
        @test only(filter(e -> e.bud_id == bud_id, events)).time == first_time
    end
    @test_throws DomainError schedule_event!(BudEventQueue{Float64}(), 1, -0.1, :initial_dormancy)
end
