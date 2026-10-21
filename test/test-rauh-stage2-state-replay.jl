@testmodule RauhStateReplayFixtures begin
    using AMAPSim, TOML, SHA
    include(joinpath(pkgdir(AMAPSim),"dev","rauh_stage2_state_replay.jl"))
    const StateReplay = AMAPSimRauhStage2StateReplay
    const Replay = StateReplay.Replay
    function reference()
        root = joinpath(pkgdir(AMAPSim),"test","fixtures","rauh_stage2_extended_profile_replay")
        index = TOML.parsefile(joinpath(root,"index.toml"))
        case = only(index["cases"])
        paths = Dict(key=>joinpath(root,case[key]["path"]) for key in ("input","tape","expected","raw"))
        for (key,path) in paths
            bytes2hex(sha256(read(path))) == case[key]["sha256"] || throw(ArgumentError("changed independent artifact"))
        end
        (;paths,expected=TOML.parsefile(paths["expected"]),zero=StateReplay.load_zero_reference())
    end
    function rng(data,observer;context=nothing)
        tape = Replay.read_tape(data.paths["tape"];allow_axillary=true,allow_rauh=true,max_uniforms=512)
        wanted = data.expected["calls"][1:3]
        provider = context === nothing ? r -> begin
            scope = r.preformation_scope
            (event_index=1,axis_id=1,time=.04,gu_index_zero_based=scope.gu_index_zero_based,
             cycle_index_zero_based=scope.initialization_cycle_index_zero_based,
             test_cursor_zero_based=scope.test_cursor_zero_based,role_code=r.role_code)
        end : context
        Replay.ResidenceTapeRNG(tape[1:3],wanted;calls=wanted,axillary_calls=Dict{String,Any}[],
            binomial_calls=Dict{String,Any}[],allow_axillary=true,allow_rauh=true,max_uniforms=512,
            context_provider=provider,state_observer=observer)
    end
    function caught(f)
        try
            f()
            nothing
        catch error
            error
        end
    end
    function first_preformation(data;change_result=false)
        zero = deepcopy(data.zero[1:1])
        change_result && (zero[1]["result"] = 4)
        observer = StateReplay.ZeroDrawObserver(zero)
        tape_rng = rng(data,observer)
        # This isolated fragment starts at the native checkpoint after two U;
        # it does not reconstruct or claim their initialization trajectory.
        tape_rng.cursor = tape_rng.law_cursor = 3
        parameters = AMAPSim.read_parameters(data.paths["input"])
        state = AMAPSim._build_apical_bud_state(parameters,UInt64(1),Float64,
            AMAPSim.VigorState(0.0,1.0,1),1.0)
        error = caught(() -> AMAPSim._prepare_cycle!(state,tape_rng,parameters))
        (;rng=tape_rng,state,error,observer)
    end
    function second_growth_unit_checkpoint(data;change_gu=false)
        zero = deepcopy(data.zero[43:43])
        zero[1]["zero_draw_index"] = 1 # Fragment ordinal only; source GU stays1.
        change_gu && (zero[1]["gu_index_zero_based"] = 0)
        observer = StateReplay.ZeroDrawObserver(zero)
        provider = r -> begin
            scope = r.preformation_scope
            (event_index=47,axis_id=1,time=1.04,gu_index_zero_based=scope.gu_index_zero_based,
             cycle_index_zero_based=scope.initialization_cycle_index_zero_based,
             test_cursor_zero_based=scope.test_cursor_zero_based,role_code=r.role_code)
        end
        tape = Replay.read_tape(data.paths["tape"];allow_axillary=true,allow_rauh=true,max_uniforms=512)
        tape_rng = Replay.ResidenceTapeRNG(tape,data.expected["residences"];
            calls=data.expected["calls"],axillary_calls=data.expected["axillary_calls"],
            binomial_calls=data.expected["binomial_calls"],allow_axillary=true,allow_rauh=true,
            max_uniforms=512,context_provider=provider,state_observer=observer)
        # Authored checkpoint after83U. No preceding events or draws are replayed.
        tape_rng.cursor = tape_rng.law_cursor = 84
        parameters = AMAPSim.read_parameters(data.paths["input"])
        state = AMAPSim._build_apical_bud_state(parameters,UInt64(1),Float64,
            AMAPSim.VigorState(1.0,1.0,1),1.0)
        state.growth_unit_index = 1
        @assert state.cycle_index == 0 && iszero(state.growth_unit_node_id)
        error = caught(() -> AMAPSim._prepare_cycle!(state,tape_rng,parameters))
        (;rng=tape_rng,state,error,observer,source=only(zero))
    end
    function first_categorical(data;change_vector=false,change_context=false,lateral_index=nothing,
        swap_owner=false,ambiguous_owner=false)
        source = first(filter(row -> row["law_kind"] == "categorical_deterministic",data.zero))
        zero = deepcopy(source)
        zero["zero_draw_index"] = 1 # Local fragment ordinal; native context stays unchanged.
        change_vector && (zero["probabilities"] = [1.0,0.0,0.0])
        change_context && (zero["query_reference_age"] = 1.0)
        observer = StateReplay.ZeroDrawObserver([zero])
        parameters = AMAPSim.read_parameters(data.paths["input"])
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
        provider = r -> (event_index=28,axis_id=1,time=.68,
            gu_index_zero_based=Int(topology.growth_unit[:GrowthUnitIndex])-1,
            cycle_index_zero_based=Int(topology.growth_cycle[:CycleIndex])-1,
            test_cursor_zero_based=Int(topology.phytomer[:LegacyGrowthUnitTestIndex])-1,
            role_code=r.role_code)
        tape = Replay.read_tape(data.paths["tape"];allow_axillary=true,allow_rauh=true,max_uniforms=512)
        tape_rng = Replay.ResidenceTapeRNG(tape,data.expected["residences"];
            calls=data.expected["calls"],axillary_calls=data.expected["axillary_calls"],
            binomial_calls=data.expected["binomial_calls"],allow_axillary=true,allow_rauh=true,
            max_uniforms=512,context_provider=provider,state_observer=observer)
        # Isolated source checkpoint after36U, not an initialization/history replay.
        tape_rng.cursor = tape_rng.law_cursor = 37
        state = (;test_index_within_growth_unit=17,test_index_within_cycle=17,test_count_on_axis=17,
            internode_count_within_growth_unit=17,internode_count_within_cycle=17,internode_count_on_axis=17,
            vigor=(;reference_age=1.0))
        scope_parameters = parameters
        if swap_owner || ambiguous_owner
            # Authored ownership-only variant: the unchanged genuine zone is
            # moved to LP2, or duplicated to make its owner ambiguous.
            productions = copy(parameters.lateral_productions)
            if swap_owner
                productions[1],productions[2] = productions[2],productions[1]
            else
                productions[2] = productions[1]
            end
            scope_parameters = (;axis=parameters.axis,lateral_productions=productions)
        end
        tape_rng.delayed_scope = (;parameters=scope_parameters,axis=topology.axis,growth_unit=topology.growth_unit,state,lateral_index)
        transition = Ref{Any}(nothing)
        error = caught() do
            transition[] = AMAPSim.sample_delayed_markov_state(tape_rng,
                parameters.lateral_productions[1].zones[2],0.0,0.0,nothing)
        end
        (;rng=tape_rng,observer,transition=transition[],error,topology)
    end
end

@testitem "Actual second-GU preparation observes the current GU at the native preformation phase" setup=[RauhStateReplayFixtures] begin
    using .RauhStateReplayFixtures: Replay,reference,second_growth_unit_checkpoint
    measured = second_growth_unit_checkpoint(reference())
    @test measured.source["event_index"] == 47
    @test measured.source["uniforms_before"] == 83
    @test (measured.source["n"],measured.source["p"],measured.source["result"]) == (5,1,5)
    @test measured.error === nothing
    # The original production kernel advances GU1→GU2 before initialization;
    # native createGu() likewise precedes CycleAMAP::init.
    @test measured.state.growth_unit_index == 2
    @test measured.state.cycle_index == 1
    @test measured.state.test_index_within_growth_unit == 0
    @test measured.state.cycle.preformed_internode_count == 5
    @test measured.state.cycle.has_neoformed_zone === true
    @test measured.rng.preformation_scope === nothing
    @test measured.rng.cursor == measured.rng.law_cursor == 84
    @test isempty(measured.rng.draws) && isempty(measured.rng.calls)
    @test measured.rng.audit.report === nothing
    @test measured.observer.cursor == 2
    observed = only(measured.observer.observations)
    @test (observed["gu_index_zero_based"],observed["cycle_index_zero_based"],observed["test_cursor_zero_based"]) == (1,0,-1)
    @test (observed["result"],observed["uniform_count"],observed["uniforms_before"]) == (5,0,83)
    changed = second_growth_unit_checkpoint(reference();change_gu=true)
    @test changed.error isa Replay.ReplayHalt
    @test changed.rng.audit.report["first_mismatch"] == Dict(
        "path"=>"zero_draws[1].gu_index_zero_based","expected"=>0,"observed"=>1)
    @test changed.rng.cursor == changed.rng.law_cursor == 84
    @test isempty(changed.rng.draws) && isempty(changed.observer.observations)
end

@testitem "Other actual lateral zero-draw shortcuts remain explicitly uncompared and cannot open a random law" setup=[RauhStateReplayFixtures] begin
    using .RauhStateReplayFixtures: StateReplay,Replay,reference,first_categorical,caught
    measured = first_categorical(reference();swap_owner=true)
    @test measured.error === nothing
    @test measured.transition.state === AMAPSim.DelayedType1
    @test measured.rng.cursor == measured.rng.law_cursor == 37
    @test isempty(measured.rng.draws) && isempty(measured.observer.observations)
    @test measured.observer.cursor == 1
    excluded = only(measured.observer.uncompared_observations)
    @test (excluded["lateral_production_index"],excluded["event_index"],excluded["axis_id"],excluded["time"]) == (2,28,1,.68)
    @test excluded["canonical_probabilities"] == [0,1,0]
    @test excluded["semantic_result_one_based"] == 2
    @test excluded["uniform_count"] == 0
    @test excluded["comparison_status"] == "not_compared_to_cpp_reference"
    candidate = copy(measured.rng)
    @test candidate.state_observer.uncompared_observations !== measured.observer.uncompared_observations
    @test candidate.state_observer.uncompared_observations == measured.observer.uncompared_observations
    @test caught(() -> AMAPSim.sample_categorical(measured.rng,[.5,.5,0.0])) isa Replay.ReplayHalt
    @test measured.rng.audit.report["status"] == "unsupported_call"
    @test measured.rng.audit.report["uncompared_zero_draw_count"] == 1
    @test measured.rng.audit.report["matched_zero_draw_prefix"] == 0
    @test measured.rng.cursor == 37 && isempty(measured.rng.draws)
    @test caught(() -> Replay.ensure_running(candidate)) isa Replay.ReplayHalt
    ambiguous = first_categorical(reference();ambiguous_owner=true)
    @test ambiguous.error isa Replay.ReplayHalt
    @test ambiguous.rng.audit.report["status"] == "unsupported_call"
    @test ambiguous.rng.cursor == 37 && isempty(ambiguous.rng.draws)
    @test isempty(ambiguous.observer.uncompared_observations)
    # An out-of-scope shortcut never satisfies an expected LP1 observation.
    omitted = first_categorical(reference();swap_owner=true)
    @test caught(() -> Replay.state_boundary!(omitted.observer,omitted.rng,:uniform,28)) isa Replay.ReplayHalt
    @test omitted.rng.audit.report["stop_kind"] == "missing_zero_draw_state"
end

@testitem "Ordered Rauh zero-draw evidence is tied to the independent raw and source partitions" setup=[RauhStateReplayFixtures] begin
    using .RauhStateReplayFixtures: StateReplay,reference
    data = reference()
    @test length(data.zero) == 180
    @test count(row -> row["law_kind"] == "binomial_deterministic",data.zero) == 80
    @test count(row -> row["law_kind"] == "categorical_deterministic",data.zero) == 100
    @test [row["zero_draw_index"] for row in data.zero] == collect(1:180)
    @test issorted([row["uniforms_before"] for row in data.zero])
    @test all(row -> row["call_index"] == 0 && row["uniform_count"] == 0,data.zero)
    @test data.zero[1]["uniforms_before"] == 2
    first_cat = first(filter(row -> row["law_kind"] == "categorical_deterministic",data.zero))
    @test (first_cat["event_index"],first_cat["zone_index_zero_based"],first_cat["growth_unit_test_count"]) == (28,1,17)
    @test first_cat["probabilities"] == [0,1,0]
    @test first_cat["semantic_result_one_based"] == 2
    @test_throws ArgumentError StateReplay.ZeroDrawObserver(reverse(data.zero))
    malformed = deepcopy(data.zero[1:1]); malformed[1]["uniform_count"] = 1
    @test_throws ArgumentError StateReplay.ZeroDrawObserver(malformed)
end

@testitem "Actual Rauh delayed kernel observes its neoformed zero-draw state and rejects changed context" setup=[RauhStateReplayFixtures] begin
    using .RauhStateReplayFixtures: Replay,reference,first_categorical
    measured = first_categorical(reference())
    @test measured.error === nothing
    @test measured.transition.previous_state === nothing
    @test measured.transition.state === AMAPSim.DelayedType1
    @test measured.transition.state_probabilities == (0.0,1.0,0.0)
    @test measured.rng.cursor == measured.rng.law_cursor == 37
    @test isempty(measured.rng.draws) && isempty(measured.rng.calls)
    observed = only(measured.observer.observations)
    @test observed["probabilities"] == [0,1,0]
    @test observed["cumulative_probabilities"] == [0,1,1]
    @test (observed["result_zero_based"],observed["semantic_result_one_based"]) == (1,2)
    @test (observed["query_reference_age"],observed["current_reference_age"],observed["bearer_reference_age"]) == (0,1,0)
    @test (observed["test_cursor_zero_based"],observed["branching_position_zero_based"],
        observed["zone_index_zero_based"],observed["growth_unit_test_count"]) == (16,0,1,17)
    @test measured.rng.categorical_scope === nothing
    @test measured.rng.audit.report === nothing
    @test measured.rng.delayed_scope.lateral_index === nothing
    explicit = first_categorical(reference();lateral_index=1)
    @test explicit.error === nothing
    @test explicit.observer.observations == measured.observer.observations
    for options in ((;change_vector=true),(;change_context=true))
        local changed = first_categorical(reference();options...)
        @test changed.error isa Replay.ReplayHalt
        @test changed.rng.audit.report["status"] == "first_divergence"
        @test changed.rng.audit.report["stop_kind"] == "zero_draw_state_divergence"
        @test changed.rng.cursor == changed.rng.law_cursor == 37
        @test isempty(changed.rng.draws) && isempty(changed.observer.observations)
        @test changed.rng.categorical_scope === nothing
    end
end

@testitem "Actual Rauh first preparation observes five deterministic internodes without another uniform" setup=[RauhStateReplayFixtures] begin
    using .RauhStateReplayFixtures: Replay,reference,first_preformation
    measured = first_preformation(reference())
    @test measured.error === nothing
    @test measured.state.cycle.preformed_test_count == measured.state.cycle.preformed_internode_count == 5
    @test measured.state.cycle.has_neoformed_zone === true
    @test measured.rng.cursor == measured.rng.law_cursor == 3
    @test isempty(measured.rng.draws) && isempty(measured.rng.calls)
    @test measured.observer.cursor == 2
    observed = only(measured.observer.observations)
    @test (observed["n"],observed["p"],observed["d"],observed["result"],observed["uniform_count"]) == (5,1,0,5,0)
    @test (observed["gu_index_zero_based"],observed["cycle_index_zero_based"],observed["test_cursor_zero_based"]) == (0,0,-1)
    @test observed["preformation_two_zone"] == 1
    @test measured.rng.preformation_scope === nothing
    @test measured.rng.audit.report === nothing
    changed = first_preformation(reference();change_result=true)
    @test changed.error isa Replay.ReplayHalt
    @test changed.rng.audit.report["stop_kind"] == "zero_draw_state_divergence"
    @test changed.rng.audit.report["first_mismatch"]["path"] == "zero_draws[1].result"
    @test changed.rng.cursor == changed.rng.law_cursor == 3
    @test isempty(changed.observer.observations)
end

@testitem "Zero-draw copies and missing-call boundaries stop before a further uniform" setup=[RauhStateReplayFixtures] begin
    using .RauhStateReplayFixtures: StateReplay,Replay,reference,rng,caught
    data = reference()
    original = rng(data,StateReplay.ZeroDrawObserver(data.zero[1:1]))
    candidate = copy(original)
    @test candidate.state_observer !== original.state_observer
    @test candidate.state_observer.reference === original.state_observer.reference
    @test candidate.state_observer.observations !== original.state_observer.observations
    candidate.state_observer.cursor = 2
    @test original.state_observer.cursor == 1
    candidate.cursor = 3
    @test Replay.state_boundary!(candidate.state_observer,candidate,:uniform,1) === nothing
    original.cursor = original.law_cursor = 3
    error = caught(() -> Replay.state_boundary!(original.state_observer,original,:uniform,1))
    @test error isa Replay.ReplayHalt
    @test original.audit.report["stop_kind"] == "missing_zero_draw_state"
    @test original.cursor == 3 && isempty(original.draws)
    @test candidate.audit === original.audit
    @test caught(() -> Replay.ensure_running(candidate)) isa Replay.ReplayHalt
    fresh = rng(data,StateReplay.ZeroDrawObserver(data.zero[1:1]))
    @test Replay.state_boundary!(fresh.state_observer,fresh,:event,0) === nothing
    @test caught(() -> Replay.state_boundary!(fresh.state_observer,fresh,:event,1)) isa Replay.ReplayHalt
    @test fresh.audit.report["matched_zero_draw_prefix"] == 0
end
