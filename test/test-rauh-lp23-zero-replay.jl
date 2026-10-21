@testmodule RauhLP23ZeroFixtures begin
    using AMAPSim, SHA
    include(joinpath(pkgdir(AMAPSim),"dev","rauh_stage2_state_replay.jl"))
    const StateReplay = AMAPSimRauhStage2StateReplay
    const Replay = StateReplay.Replay
    function caught(f)
        try
            f()
            nothing
        catch error
            error
        end
    end
    function synthetic_reference(owner)
        # Explicit authored endpoint/ownership contract. This is NOT a claim
        # about the first native LP2/LP3 call or its historical context.
        Dict{String,Any}("zero_draw_index"=>1,"source_record_index"=>1,"uniforms_before"=>0,
            "law_kind"=>"categorical_deterministic","event_index"=>1,"axis_id"=>1,"time"=>1.0,
            "gu_index_zero_based"=>0,"cycle_index_zero_based"=>0,"test_cursor_zero_based"=>16,
            "role_code"=>7,"law_code"=>4,"n"=>3,"p"=>0.0,"d"=>0,"trial_index"=>1,
            "categorical_callsite_code"=>1,"categorical_previous_family"=>255,
            "probabilities"=>[0.0,1.0,0.0],"cumulative_probabilities"=>[0.0,1.0,1.0],
            "result"=>1,"result_zero_based"=>1,"semantic_result_one_based"=>2,"uniform_count"=>0,
            "lateral_production_index"=>owner,"whorl_slot"=>0,"whorl_size"=>0,
            "bearer_reference_age"=>0.0,"query_reference_age"=>0.0,"current_reference_age"=>1.0,
            "direction"=>1,"branching_position_zero_based"=>0.0,"zone_index_zero_based"=>1,
            "growth_unit_test_count"=>17)
    end
    function rng(observer;provider)
        tape = [(event_index=0,axis_id=1,time=0.0,gu_index_zero_based=-1,cycle_index_zero_based=-1,
            test_cursor_zero_based=-1,role_code=4,law_code=3,n=-1.0,p=1.0,d=0,trial_index=1,
            value=.25,lateral_production_index=0,whorl_slot=0,whorl_size=0,
            probability_0=0.0,probability_1=0.0,probability_2=0.0,categorical_old_state=-1)]
        calls = [merge(Dict{String,Any}(string(key)=>value for (key,value) in pairs(only(tape))),
            Dict{String,Any}("call_index"=>1,"call_kind"=>"residence","query_reference_age"=>0.0,
                "current_reference_age"=>0.0,"result"=>0,"uniform_count"=>1,"uniform_value"=>.25))]
        Replay.ResidenceTapeRNG(tape,calls;calls,axillary_calls=Dict{String,Any}[],
            binomial_calls=Dict{String,Any}[],allow_axillary=true,allow_rauh=true,max_uniforms=512,
            context_provider=provider,state_observer=observer)
    end
    function authored_checkpoint(owner;compare_lp23=true,change=nothing,ambiguous=false)
        owner in (2,3) || throw(ArgumentError("authored ownership variant is LP2 or LP3"))
        path = joinpath(pkgdir(AMAPSim),"test","fixtures","rauh_stage2_extended_profile_replay","rauh_stage2","input.fpa")
        bytes2hex(sha256(read(path))) == "d6579b1543f80fe5be360996e776699c2397776dca85a3a574a3e0d7e903ff56" ||
            throw(ArgumentError("changed genuine Rauh input"))
        parameters = AMAPSim.read_parameters(path)
        # Use the genuine LP1 zone's known endpoint at an AUTHORED owner2/3.
        # The source file and its parameter objects remain unchanged.
        productions = copy(parameters.lateral_productions)
        productions[1],productions[owner] = productions[owner],productions[1]
        ambiguous && (productions[owner == 2 ? 3 : 2] = productions[owner])
        scope_parameters = (;axis=parameters.axis,lateral_productions=productions)
        topology = AMAPSim.build_initial_topology(;runtime_scaffold=false)
        topology.growth_unit[:PhysiologicalAge] = 1.0
        topology.growth_unit[:GrowthUnitIndex] = 1
        topology.growth_unit[:DevelopmentSiteCount] = 17
        topology.growth_cycle[:CycleIndex] = 1
        topology.zone[:ZoneIndex] = 2
        for key in (:LegacyGrowthUnitTestIndex,:LegacyCycleTestIndex,:LegacyAxisTestIndex,
            :GrowthUnitInternodeIndex,:CycleInternodeIndex,:AxisInternodeIndex)
            topology.phytomer[key] = 17
        end
        reference = synthetic_reference(owner)
        change === nothing || (reference[first(change)] = last(change))
        observer = StateReplay.ZeroDrawObserver([reference];compare_lp23)
        provider = r -> (event_index=1,axis_id=1,time=1.0,
            gu_index_zero_based=Int(topology.growth_unit[:GrowthUnitIndex])-1,
            cycle_index_zero_based=Int(topology.growth_cycle[:CycleIndex])-1,
            test_cursor_zero_based=Int(topology.phytomer[:LegacyGrowthUnitTestIndex])-1,role_code=r.role_code)
        tape_rng = rng(observer;provider)
        state = (;test_index_within_growth_unit=17,test_index_within_cycle=17,test_count_on_axis=17,
            internode_count_within_growth_unit=17,internode_count_within_cycle=17,internode_count_on_axis=17,
            vigor=(;reference_age=1.0))
        tape_rng.delayed_scope = (;parameters=scope_parameters,axis=topology.axis,
            growth_unit=topology.growth_unit,state,lateral_index=nothing)
        transition = Ref{Any}(nothing)
        error = caught() do
            transition[] = AMAPSim.sample_delayed_markov_state(tape_rng,
                parameters.lateral_productions[1].zones[2],0.0,0.0,nothing)
        end
        (;rng=tape_rng,observer,transition=transition[],error)
    end
end

@testmodule RauhLP23NativeFixtures begin
    using AMAPSim, SHA, TOML
    include(joinpath(pkgdir(AMAPSim),"dev","rauh_lp23_zero_replay.jl"))
    const Native = AMAPSimRauhLP23ZeroReplay
    const StateReplay = Native.StateReplay
    const Replay = StateReplay.Replay
    function reference()
        rows = Native.load_reference()
        root = joinpath(pkgdir(AMAPSim),"test","fixtures","rauh_stage2_extended_profile_replay")
        index = TOML.parsefile(joinpath(root,"index.toml"))
        case = only(index["cases"])
        paths = Dict(key=>joinpath(root,case[key]["path"]) for key in ("input","tape","expected"))
        for (key,path) in paths
            bytes2hex(sha256(read(path))) == case[key]["sha256"] || throw(ArgumentError("changed independent input"))
        end
        (;rows,paths,expected=TOML.parsefile(paths["expected"]))
    end
    function checkpoint(data,lp;change=nothing)
        lp in (2,3) || throw(ArgumentError("native checkpoint is LP2 or LP3"))
        source = first(filter(row -> row["law_kind"] == "categorical_deterministic" &&
            row["lateral_production_index"] == lp,data.rows))
        wanted = deepcopy(source)
        wanted["zero_draw_index"] = 1 # Fragment ordinal only; native payload stays unchanged.
        change === nothing || (wanted[first(change)] = last(change))
        observer = StateReplay.ZeroDrawObserver([wanted];compare_lp23=true)
        parameters = AMAPSim.read_parameters(data.paths["input"])
        topology = AMAPSim.build_initial_topology(;runtime_scaffold=false)
        topology.growth_unit[:PhysiologicalAge] = 1.0
        topology.growth_unit[:GrowthUnitIndex] = 1
        topology.growth_unit[:DevelopmentSiteCount] = 17
        topology.growth_cycle[:CycleIndex] = 1
        topology.zone[:ZoneIndex] = 1
        for key in (:LegacyGrowthUnitTestIndex,:LegacyCycleTestIndex,:LegacyAxisTestIndex,
            :GrowthUnitInternodeIndex,:CycleInternodeIndex,:AxisInternodeIndex)
            topology.phytomer[key] = 1
        end
        provider = r -> (event_index=28,axis_id=1,time=.68,
            gu_index_zero_based=Int(topology.growth_unit[:GrowthUnitIndex])-1,
            cycle_index_zero_based=Int(topology.growth_cycle[:CycleIndex])-1,
            test_cursor_zero_based=Int(topology.phytomer[:LegacyGrowthUnitTestIndex])-1,role_code=r.role_code)
        tape = Replay.read_tape(data.paths["tape"];allow_axillary=true,allow_rauh=true,max_uniforms=512)
        tape_rng = Replay.ResidenceTapeRNG(tape,data.expected["residences"];
            calls=data.expected["calls"],axillary_calls=data.expected["axillary_calls"],
            binomial_calls=data.expected["binomial_calls"],allow_axillary=true,allow_rauh=true,
            max_uniforms=512,context_provider=provider,state_observer=observer)
        # Independently captured checkpoints: LP2 follows60U, LP3 follows72U.
        # These tiny fragments do not reconstruct the preceding trajectory.
        tape_rng.cursor = tape_rng.law_cursor = lp == 2 ? 61 : 73
        state = (;test_index_within_growth_unit=17,test_index_within_cycle=17,test_count_on_axis=17,
            internode_count_within_growth_unit=17,internode_count_within_cycle=17,internode_count_on_axis=17,
            vigor=(;reference_age=1.0))
        tape_rng.delayed_scope = (;parameters,axis=topology.axis,growth_unit=topology.growth_unit,
            state,lateral_index=lp)
        transition,error = nothing,nothing
        try
            transition = AMAPSim.sample_delayed_markov_state(tape_rng,
                parameters.lateral_productions[lp].zones[1],0.0,0.0,nothing)
        catch caught_error
            error = caught_error
        end
        (;rng=tape_rng,observer,transition,error,source)
    end
end

@testitem "Independent native LP2 LP3 zero-draw supplement authenticates its ordered partitions" setup=[RauhLP23NativeFixtures] begin
    using SHA, TOML
    using .RauhLP23NativeFixtures: Native,reference
    data = reference()
    @test Native.INDEX_SHA == "636f1d9de9d1d1a7e14ba0d126f439a8741d2ee30ede8f85ba0e659c14201a66"
    @test length(data.rows) == 308
    @test count(row -> row["law_kind"] == "binomial_deterministic",data.rows) == 80
    for (lp,n) in ((1,100),(2,53),(3,75))
        @test count(row -> row["law_kind"] == "categorical_deterministic" &&
            row["lateral_production_index"] == lp,data.rows) == n
    end
    @test [row["zero_draw_index"] for row in data.rows] == collect(1:308)
    @test issorted([row["source_record_index"] for row in data.rows])
    @test all(row -> row["uniform_count"] == 0,data.rows)
    @test first(filter(row -> row["lateral_production_index"] == 2,data.rows))["zero_draw_index"] == 30
    @test first(filter(row -> row["lateral_production_index"] == 3,data.rows))["zero_draw_index"] == 47
    mktempdir() do root
        write(joinpath(root,"index.toml"),"schema_version = 1\n")
        @test_throws ArgumentError Native.load_reference(root)
    end
end

@testitem "Genuine Rauh LP2 LP3 native checkpoints use unmodified groups and actual bearer nodes" setup=[RauhLP23NativeFixtures] begin
    using .RauhLP23NativeFixtures: Replay,reference,checkpoint
    data = reference()
    for lp in (2,3)
        local measured = checkpoint(data,lp)
        @test measured.error === nothing
        @test measured.rng.audit.report === nothing
        @test measured.rng.cursor == measured.rng.law_cursor == (lp == 2 ? 61 : 73)
        @test isempty(measured.rng.draws) && isempty(measured.rng.calls)
        @test isempty(measured.observer.uncompared_observations)
        @test measured.observer.cursor == 2
        local observed = only(measured.observer.observations)
        @test observed["lateral_production_index"] == lp
        @test observed["probabilities"] == measured.source["probabilities"] == (lp == 2 ? [0,1,0] : [1,0,0])
        @test observed["cumulative_probabilities"] == measured.source["cumulative_probabilities"] == (lp == 2 ? [0,1,1] : [1,1,1])
        @test observed["result_zero_based"] == measured.source["result_zero_based"] == (lp == 2 ? 1 : 0)
        @test Int(measured.transition.state)+1 == observed["semantic_result_one_based"] == (lp == 2 ? 2 : 1)
        @test (observed["test_cursor_zero_based"],observed["zone_index_zero_based"],observed["direction"],
            observed["branching_position_zero_based"]) == (0,0,0,0)
        @test (observed["query_reference_age"],observed["current_reference_age"],
            observed["bearer_reference_age"],observed["growth_unit_test_count"]) == (0,1,0,17)
        @test measured.rng.categorical_scope === nothing
    end
    for change in ("test_cursor_zero_based"=>1,"categorical_previous_family"=>0)
        local changed = checkpoint(data,2;change)
        @test changed.error isa Replay.ReplayHalt
        @test changed.rng.audit.report["stop_kind"] == "zero_draw_state_divergence"
        @test changed.rng.cursor == changed.rng.law_cursor == 61
        @test isempty(changed.rng.draws) && isempty(changed.observer.observations)
    end
end

@testitem "LP2 LP3 zero-draw comparison is a strict opt-in carried by candidate copies" setup=[RauhLP23ZeroFixtures] begin
    using .RauhLP23ZeroFixtures: Replay,StateReplay,authored_checkpoint
    @test Replay.compare_lp23_enabled(nothing) === false
    @test Replay.compare_lp23_enabled(StateReplay.ZeroDrawObserver(Dict{String,Any}[])) === false
    for invalid in (0,1,nothing,"true")
        @test_throws ArgumentError StateReplay.ZeroDrawObserver(Dict{String,Any}[];compare_lp23=invalid)
    end
    measured = authored_checkpoint(2;compare_lp23=false)
    @test measured.error === nothing
    @test isempty(measured.observer.observations)
    @test length(measured.observer.uncompared_observations) == 1
    @test measured.observer.cursor == 1
    enabled = authored_checkpoint(2)
    candidate = copy(enabled.rng)
    @test Replay.compare_lp23_enabled(enabled.observer) === true
    @test Replay.compare_lp23_enabled(candidate.state_observer) === true
    @test candidate.state_observer !== enabled.observer
    @test candidate.state_observer.observations == enabled.observer.observations
    empty!(candidate.state_observer.observations)
    @test length(enabled.observer.observations) == 1
    @test candidate.cursor == enabled.rng.cursor == 1
    @test candidate.law_cursor == enabled.rng.law_cursor == 1
end

@testitem "Authored LP2 LP3 ownership checkpoints observe original endpoint results without a draw" setup=[RauhLP23ZeroFixtures] begin
    using .RauhLP23ZeroFixtures: Replay,authored_checkpoint
    for owner in (2,3)
        local measured = authored_checkpoint(owner)
        @test measured.error === nothing
        @test measured.transition.state === AMAPSim.DelayedType1
        @test measured.transition.state_probabilities == (0.0,1.0,0.0)
        @test measured.rng.cursor == measured.rng.law_cursor == 1
        @test isempty(measured.rng.draws) && isempty(measured.rng.calls)
        @test isempty(measured.observer.uncompared_observations)
        @test measured.observer.cursor == 2
        local observed = only(measured.observer.observations)
        @test observed["lateral_production_index"] == owner
        @test observed["probabilities"] == [0,1,0]
        @test observed["cumulative_probabilities"] == [0,1,1]
        @test (observed["result_zero_based"],observed["semantic_result_one_based"],observed["uniform_count"]) == (1,2,0)
        @test (observed["test_cursor_zero_based"],observed["branching_position_zero_based"],observed["zone_index_zero_based"]) == (16,0,1)
        @test measured.rng.categorical_scope === nothing
        @test measured.rng.audit.report === nothing
    end
end

@testitem "LP2 LP3 context ambiguity and stochastic requests stop before any uniform" setup=[RauhLP23ZeroFixtures] begin
    using .RauhLP23ZeroFixtures: Replay,authored_checkpoint,caught
    for change in ("test_cursor_zero_based"=>15,"categorical_previous_family"=>0,
        "probabilities"=>[1.0,0.0,0.0],"lateral_production_index"=>1)
        local measured = authored_checkpoint(2;change)
        @test measured.error isa Replay.ReplayHalt
        @test measured.rng.audit.report["status"] == "first_divergence"
        @test measured.rng.audit.report["stop_kind"] == "zero_draw_state_divergence"
        @test measured.rng.cursor == measured.rng.law_cursor == 1
        @test isempty(measured.rng.draws) && isempty(measured.observer.observations)
    end
    ambiguous = authored_checkpoint(2;ambiguous=true)
    @test ambiguous.error isa Replay.ReplayHalt
    @test ambiguous.rng.audit.report["status"] == "unsupported_call"
    @test ambiguous.rng.cursor == 1 && isempty(ambiguous.rng.draws)
    measured = authored_checkpoint(3)
    candidate = copy(measured.rng)
    @test caught(() -> AMAPSim.sample_categorical(measured.rng,[.5,.5,0.0])) isa Replay.ReplayHalt
    @test measured.rng.audit.report["status"] == "unsupported_call"
    @test measured.rng.cursor == measured.rng.law_cursor == 1
    @test isempty(measured.rng.draws)
    @test caught(() -> Replay.ensure_running(candidate)) isa Replay.ReplayHalt
end
