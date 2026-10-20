@testmodule PruningClockRoundingFixtures begin
    using AMAPSim
    import MultiScaleTreeGraph as MTG

    function curve(value)
        parameter = AMAPSim.ParameterCurve([0.0],[0.0])
        # Deliberate invalid post-construction values exercise the retained
        # runtime guards; the public curve constructor already rejects them.
        parameter.values[1] = Float64(value)
        return parameter
    end
    function context(clock; death_delay=9999.0,end_delay=9999.0,coefficient=0.0,
        died=false,ended=true,age=1.0)
        topology = AMAPSim.build_initial_topology(;runtime_scaffold=false)
        age === nothing || (topology.growth_unit[:PhysiologicalAge] = age)
        topology_parameters = AMAPSim.ParameterGroup((
            pruning_lag_after_axis_death=curve(death_delay),
            pruning_lag_after_axis_end=curve(end_delay),
            progressive_pruning_coefficient=curve(coefficient),
        ))
        parameters = (;axis=(;topology=topology_parameters))
        event = AMAPSim.BudEvent(AMAPSim.EventID(UInt64(1)),
            UInt64(MTG.node_id(topology.bud)),clock,0,UInt64(1),:apical_growth)
        return (;parameters,axis=topology.axis,event,plan=(;bud_died=died,axis_ended=ended))
    end
    function pruning(clock;kwargs...)
        data = context(clock;kwargs...)
        return AMAPSim._plan_initial_pruning(data.parameters,data.axis,data.event,data.plan)
    end
end

@testitem "Initial pruning reproduces the native Float32 clock and staged lag arithmetic" setup=[PruningClockRoundingFixtures] begin
    using .PruningClockRoundingFixtures: pruning
    # Retained native Merisier source observation, Bud.cpp:152-188:
    # f32(f32(clock) + f32(f32(end_lag) + f32(2*EPSILON))).
    native = pruning(0.0101000100010001;end_delay=1.0)
    @test native.process === :total_pruning
    @test native.time === 1.0101020336151123
    @test native.reference_age === 0.0
    @test native.coefficient === 0.0
    @test native.time != 1.010102010001 # Previous double-precision result.

    # This binary32 rounding boundary distinguishes narrowing the operands
    # before addition from narrowing only the completed double calculation.
    @test pruning(16777217.0;died=true,ended=false,death_delay=1.0).time === 16777216.0
    @test Float64(Float32(16777217.0+1.0)) === 16777218.0
    @test pruning(0.0;end_delay=1.00000006).time === 1.0000021457672119
    @test Float64(Float32(1.00000006+2e-6)) === 1.0000020265579224
    @test pruning(0.0;end_delay=1e-50).time === 1.9999999949504854e-6
    @test pruning(Float32(.7);died=true,ended=false,death_delay=0.0).time === Float32(.7)
end

@testitem "Initial pruning preserves zero-lag retrograde dates and selects death versus end in source precision" setup=[PruningClockRoundingFixtures] begin
    using .PruningClockRoundingFixtures: pruning
    death = pruning(.7;died=true,ended=false,death_delay=0.0)
    @test death.time === 0.699999988079071
    @test death.time < .7
    @test death.process === :total_pruning
    @test pruning(.7;end_delay=0.0).time === 0.7000020146369934
    @test pruning(.7;died=true,ended=true,death_delay=0.0,end_delay=0.0).time === death.time
    @test pruning(0.0;died=true,ended=true,death_delay=2.0,end_delay=1.0).time === 1.0000020265579224
    @test pruning(0.0;died=true,ended=true,death_delay=1.0,end_delay=2.0).time === 1.0
    @test pruning(0.0;died=true,ended=true,death_delay=1.00000206,
        end_delay=1.00000006).time === 1.0000020265579224
    @test pruning(.7;died=false,ended=false) === nothing
    @test pruning(.7;age=nothing) === nothing
    @test pruning(.7;age=0.0).reference_age === 0.0
    @test pruning(.7;age=2.0).reference_age === 1.0
end

@testitem "Initial pruning keeps the inactive native sentinel in the minimum" setup=[PruningClockRoundingFixtures] begin
    using .PruningClockRoundingFixtures: pruning
    @test pruning(1.25;died=true,ended=false,death_delay=20000.0).time === 10000.25
    @test pruning(1.25;end_delay=20000.0).time === 10000.25
    @test pruning(1.25;died=true,ended=true,death_delay=20000.0,end_delay=20000.0).time === 20001.25
    # An unused parameter is not evaluated or substituted for the sentinel.
    @test pruning(1.25;died=false,ended=true,death_delay=NaN,end_delay=0.0).time === 1.2500020265579224
    @test pruning(1.25;died=true,ended=false,death_delay=0.0,end_delay=NaN).time === 1.25
end

@testitem "Initial pruning compares the rounded total against the existing unrounded progressive date" setup=[PruningClockRoundingFixtures] begin
    using .PruningClockRoundingFixtures: pruning
    progressive = pruning(.7;end_delay=0.999998,coefficient=1.0)
    @test progressive.process === :progressive_pruning
    @test progressive.time === 1.7
    @test progressive.time != Float64(Float32(1.7))
    @test pruning(.7;end_delay=0.999998,coefficient=0.0).time === 1.7000000476837158
    # The strict native '<' comparison selects total pruning on an exact tie.
    tie = pruning(.25;end_delay=0.999998,coefficient=1.0)
    @test tie.process === :total_pruning
    @test tie.time === 1.25
    # Coefficient precision is deliberately unchanged in this focused patch.
    # This preserves the existing API rather than claiming full coefficient parity.
    tiny = pruning(.7;end_delay=2.0,coefficient=1e-50)
    @test tiny.process === :progressive_pruning
    @test tiny.coefficient === 1e-50
end

@testitem "Initial pruning validates delays before narrowing and rejects nonfinite native results" setup=[PruningClockRoundingFixtures] begin
    using .PruningClockRoundingFixtures: pruning
    for value in (-1.0,-1e-6,-1e-50)
        @test_throws DomainError pruning(.7;end_delay=value)
        @test_throws DomainError pruning(.7;died=true,ended=false,death_delay=value)
    end
    for value in (NaN,Inf,-Inf,1e40)
        @test_throws ArgumentError pruning(.7;end_delay=value)
        @test_throws ArgumentError pruning(.7;died=true,ended=false,death_delay=value)
    end
    for clock in (NaN,Inf,1e40)
        @test_throws ArgumentError pruning(clock;end_delay=0.0)
    end
    @test_throws ArgumentError pruning(3e38;died=true,ended=true,
        death_delay=3e38,end_delay=3e38)
    @test_throws ArgumentError pruning(Float16(65000);died=true,ended=true,
        death_delay=1000.0,end_delay=1000.0)
    for coefficient in (NaN,Inf,-Inf)
        @test_throws ArgumentError pruning(.7;coefficient)
    end
    @test_throws DomainError pruning(.7;coefficient=-1.0)
end

@testitem "The native event queue retains the promoted pruning date without clamping" setup=[PruningClockRoundingFixtures] begin
    using .PruningClockRoundingFixtures: pruning
    native = pruning(.7;died=true,ended=false,death_delay=0.0)
    queue = AMAPSim.BudEventQueue{Float64}(;ordering=:legacy)
    event_id = AMAPSim.schedule_event!(queue,1,native.time,native.process)
    @test queue[event_id].time === 0.699999988079071
    @test AMAPSim.peek_event(queue).time < .7
    @test AMAPSim.peek_event(queue).process === :total_pruning
    @test native.time isa Float64
end
