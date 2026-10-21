@testmodule MerisierZeroInterfaceFixtures begin
    using AMAPSim
    include(joinpath(pkgdir(AMAPSim),"dev","rauh_stage2_state_replay.jl"))
    const StateReplay = AMAPSimRauhStage2StateReplay
    const Replay = StateReplay.Replay
    curve(value) = AMAPSim.ParameterCurve([0.0],[Float64(value)])
    function caught(f)
        try
            f()
            nothing
        catch error
            error
        end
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
            categorical_calls=Dict{String,Any}[],allow_axillary=true,allow_interpolated=true,
            allow_categorical=true,context_provider=provider,state_observer=observer)
    end
    function binomial_reference(n,p,result)
        # Authored analytic interface contract, not independent C++ evidence.
        Dict{String,Any}("zero_draw_index"=>1,"source_record_index"=>1,"uniforms_before"=>0,
            "law_kind"=>"binomial_deterministic","event_index"=>1,"axis_id"=>1,"time"=>1.0,
            "gu_index_zero_based"=>1,"cycle_index_zero_based"=>0,"test_cursor_zero_based"=>-1,
            "role_code"=>8,"law_code"=>1,"n"=>Float64(n),"p"=>Float64(Float32(p)),"d"=>0,
            "trial_index"=>1,"rounded_n"=>n,"preformation_callsite_code"=>1,
            "initialization_cycle_index_zero_based"=>0,"preformation_max_test_count"=>25,
            "preformation_two_zone"=>0,"growth_unit_test_count_before"=>0,
            "query_reference_age"=>1.0,"current_reference_age"=>1.0,
            "result"=>result,"result_before_shift"=>result,"uniform_count"=>0)
    end
    function cycle_checkpoint(n,p;expected_result=(p == 1 ? n : 0),change=nothing,observer_enabled=true)
        growth = AMAPSim.ParameterGroup((;first_cycle_two_zone_probability=curve(0),
            first_cycle_preformed_test_count=curve(n),first_cycle_preformed_elongation_probability=curve(p),
            first_cycle_preformed_distribution_shift=curve(0)))
        reference = binomial_reference(n,p,expected_result)
        change === nothing || (reference[first(change)] = last(change))
        observer = observer_enabled ? StateReplay.ZeroDrawObserver([reference];compare_lp23=true) : nothing
        provider = r -> begin
            scope = r.preformation_scope
            (event_index=1,axis_id=1,time=1.0,gu_index_zero_based=scope.gu_index_zero_based,
             cycle_index_zero_based=scope.initialization_cycle_index_zero_based,
             test_cursor_zero_based=scope.test_cursor_zero_based,role_code=r.role_code)
        end
        tape_rng = rng(observer;provider)
        state = (;growth_unit_index=2,cycle_index=1,growth_unit_test_count=25,vigor=(;reference_age=1.0))
        tape_rng.preformation_scope = (;parameters=(;axis=(;growth)),state,inside_initialize=false,
            gu_index_zero_based=0,cycle_index_zero_based=0,test_cursor_zero_based=-1,growth_unit_test_count_before=0)
        cycle = Ref{Any}(nothing)
        error = caught() do
            cycle[] = AMAPSim.initialize_cycle(tape_rng,growth,1.0,1,25)
        end
        (;rng=tape_rng,observer,cycle=cycle[],error)
    end
end

@testmodule MerisierZeroNativeFixtures begin
    using AMAPSim, SHA, TOML
    include(joinpath(pkgdir(AMAPSim),"dev","merisier_stage2_state_replay.jl"))
    const Native = AMAPSimMerisierStage2StateReplay
    const StateReplay = Native.StateReplay
    const Replay = Native.Replay
    function reference()
        data = Native.load_reference()
        paths = Dict(key=>joinpath(pkgdir(AMAPSim),data.index["dependencies"][key]["path"])
            for key in ("input","tape","base_expected"))
        (;data.rows,data.final_state,data.index,paths,expected=TOML.parsefile(paths["base_expected"]))
    end
    function caught(f)
        try
            f()
            nothing
        catch error
            error
        end
    end
    function rng(data,observer;provider)
        tape = Replay.read_tape(data.paths["tape"];allow_axillary=true,
            allow_interpolated=true,allow_categorical=true)
        Replay.ResidenceTapeRNG(tape,data.expected["residences"];
            calls=data.expected["calls"],axillary_calls=data.expected["axillary_calls"],
            categorical_calls=data.expected["categorical_calls"],allow_axillary=true,
            allow_interpolated=true,allow_categorical=true,context_provider=provider,
            state_observer=observer)
    end
    function first_preformation(data;change=nothing)
        source = first(filter(row -> row["law_kind"] == "binomial_deterministic",data.rows))
        wanted = deepcopy(source)
        wanted["zero_draw_index"] = 1 # Local fragment ordinal only; native payload unchanged.
        change === nothing || (wanted[first(change)] = last(change))
        observer = StateReplay.ZeroDrawObserver([wanted];compare_lp23=true)
        provider = r -> begin
            scope = r.preformation_scope
            (event_index=1,axis_id=1,time=.0025,gu_index_zero_based=scope.gu_index_zero_based,
                cycle_index_zero_based=scope.initialization_cycle_index_zero_based,
                test_cursor_zero_based=scope.test_cursor_zero_based,role_code=r.role_code)
        end
        tape_rng = rng(data,observer;provider)
        # Tiny source checkpoint after2U, not a replay of initialization/history.
        tape_rng.cursor = tape_rng.law_cursor = 3
        parameters = AMAPSim.read_parameters(data.paths["input"])
        state = AMAPSim._build_apical_bud_state(parameters,UInt64(1),Float64,
            AMAPSim.VigorState(0.0,1.0,1),1.0)
        error = caught(() -> AMAPSim._prepare_cycle!(state,tape_rng,parameters))
        (;rng=tape_rng,observer,state,error,source)
    end
    function signed_categorical(data;change=nothing)
        source = first(filter(row -> row["law_kind"] == "categorical_deterministic" &&
            any(value -> value < 0,row["probabilities"]),data.rows))
        wanted = deepcopy(source)
        wanted["zero_draw_index"] = 1 # Native event/site/LP/probabilities remain unchanged.
        change === nothing || (wanted[first(change)] = last(change))
        observer = StateReplay.ZeroDrawObserver([wanted];compare_lp23=true)
        parameters = AMAPSim.read_parameters(data.paths["input"])
        topology = AMAPSim.build_initial_topology(;runtime_scaffold=false)
        topology.growth_unit[:PhysiologicalAge] = 1.0
        topology.growth_unit[:GrowthUnitIndex] = 1
        topology.growth_unit[:DevelopmentSiteCount] = 13
        topology.growth_cycle[:CycleIndex] = 1
        topology.zone[:ZoneIndex] = 2
        for key in (:LegacyGrowthUnitTestIndex,:LegacyCycleTestIndex,:LegacyAxisTestIndex,
            :GrowthUnitInternodeIndex,:CycleInternodeIndex,:AxisInternodeIndex)
            topology.phytomer[key] = 11
        end
        provider = r -> (event_index=21,axis_id=1,time=.032499999999999994,
            gu_index_zero_based=Int(topology.growth_unit[:GrowthUnitIndex])-1,
            cycle_index_zero_based=Int(topology.growth_cycle[:CycleIndex])-1,
            test_cursor_zero_based=Int(topology.phytomer[:LegacyGrowthUnitTestIndex])-1,
            role_code=r.role_code)
        tape_rng = rng(data,observer;provider)
        # Source checkpoint after28U; the13-site GU is represented by one bearer.
        # Its legacy rank11 gives reverse scan position2. No prior trajectory is claimed.
        tape_rng.cursor = tape_rng.law_cursor = 29
        state = (;test_index_within_growth_unit=13,test_index_within_cycle=13,test_count_on_axis=13,
            internode_count_within_growth_unit=13,internode_count_within_cycle=13,internode_count_on_axis=13,
            vigor=(;reference_age=1.0))
        tape_rng.delayed_scope = (;parameters,axis=topology.axis,growth_unit=topology.growth_unit,
            state,lateral_index=1)
        transition = Ref{Any}(nothing)
        error = caught() do
            transition[] = AMAPSim.sample_delayed_markov_state(tape_rng,
                parameters.lateral_productions[1].zones[2],0.0,2.0,AMAPSim.DelayedType1)
        end
        (;rng=tape_rng,observer,transition=transition[],error,source)
    end
end

@testitem "Independent Merisier zero-draw evidence and initial Cycle135 checkpoint retain native scope" setup=[MerisierZeroNativeFixtures] begin
    using .MerisierZeroNativeFixtures: Native,Replay,reference,first_preformation
    data = reference()
    @test Native.INDEX_SHA == "34c216590dc4ee2ae9e351ca6c65126e6fcbad71fba2e78e91a0ace2a27aa860"
    @test length(data.rows) == 108
    @test count(row -> row["law_kind"] == "binomial_deterministic",data.rows) == 53
    categories = filter(row -> row["law_kind"] == "categorical_deterministic",data.rows)
    @test length(categories) == 55
    @test all(row -> row["lateral_production_index"] == 1,categories)
    @test [row["zero_draw_index"] for row in data.rows] == collect(1:108)
    @test issorted([row["source_record_index"] for row in data.rows])
    @test all(row -> row["uniform_count"] == 0,data.rows)
    native_final = Native.Final.canonical_reference(data.final_state)
    @test Dict(key=>length(rows) for (key,rows) in native_final) == Dict(
        "axes"=>55,"growth_units"=>44,"cycles"=>44,"zones"=>48,"tests"=>105,"internodes"=>105)
    @test sum(length,values(native_final)) == 401
    # The final arrays here authenticate C++ observations only; no Julia final
    # state or full123-event trajectory is validated by this tiny checkpoint.
    measured = first_preformation(data)
    @test measured.error === nothing
    @test measured.rng.allow_rauh === false && measured.rng.allow_categorical === true
    @test measured.rng.max_uniforms == 256
    @test measured.rng.cursor == measured.rng.law_cursor == 3
    @test isempty(measured.rng.draws) && isempty(measured.rng.calls)
    @test measured.rng.audit.report === nothing
    @test measured.rng.preformation_scope === nothing
    @test measured.state.growth_unit_index == measured.state.cycle_index == 1
    @test measured.state.test_index_within_growth_unit == 0
    @test measured.state.cycle.preformed_internode_count == 3
    @test measured.state.cycle.has_neoformed_zone === true
    @test measured.observer.cursor == 2
    observed = only(measured.observer.observations)
    @test (observed["n"],observed["p"],observed["result"],observed["uniform_count"]) == (3,1,3,0)
    @test (observed["gu_index_zero_based"],observed["cycle_index_zero_based"],
        observed["test_cursor_zero_based"]) == (0,0,-1)
    @test (observed["query_reference_age"],observed["current_reference_age"],
        observed["preformation_max_test_count"],observed["preformation_two_zone"]) == (0,0,400,1)
    @test observed["uniforms_before"] == measured.source["uniforms_before"] == 2
    changed = first_preformation(data;change="preformation_max_test_count"=>399)
    @test changed.error isa Replay.ReplayHalt
    @test changed.rng.audit.report["stop_kind"] == "zero_draw_state_divergence"
    @test changed.rng.cursor == 3 && isempty(changed.rng.draws)
    mktempdir() do root
        write(joinpath(root,"index.toml"),"schema_version = 1\n")
        @test_throws ArgumentError Native.load_reference(root)
    end
end

@testitem "Genuine Merisier signed legacy CDF shortcut observes actual bearer and preserves zero U" setup=[MerisierZeroNativeFixtures] begin
    using .MerisierZeroNativeFixtures: Replay,reference,signed_categorical
    data = reference()
    measured = signed_categorical(data)
    @test measured.error === nothing
    @test measured.transition.state === AMAPSim.DelayedType1
    @test measured.transition.state_probabilities == (0.0,1.0,0.0)
    @test measured.rng.cursor == measured.rng.law_cursor == 29
    @test isempty(measured.rng.draws) && isempty(measured.rng.calls)
    @test measured.rng.audit.report === nothing
    @test measured.rng.categorical_scope === nothing
    @test measured.observer.cursor == 2
    @test isempty(measured.observer.uncompared_observations)
    observed = only(measured.observer.observations)
    # Literal source-order cumulative transition, not a nonnegative PMF.
    @test observed["probabilities"] == measured.source["probabilities"] == [1,1,-1]
    @test observed["cumulative_probabilities"] == measured.source["cumulative_probabilities"] == [1,2,1]
    @test (observed["result_zero_based"],observed["semantic_result_one_based"],
        observed["categorical_previous_family"]) == (0,2,2)
    @test (observed["test_cursor_zero_based"],observed["zone_index_zero_based"],
        observed["direction"],observed["branching_position_zero_based"]) == (10,1,1,2)
    @test (observed["query_reference_age"],observed["current_reference_age"],
        observed["growth_unit_test_count"],observed["uniforms_before"]) == (0,1,13,28)
    for change in ("categorical_previous_family"=>0,"test_cursor_zero_based"=>11,
        "probabilities"=>[1.0,0.0,0.0])
        local changed = signed_categorical(data;change)
        @test changed.error isa Replay.ReplayHalt
        @test changed.rng.audit.report["stop_kind"] == "zero_draw_state_divergence"
        @test changed.rng.cursor == changed.rng.law_cursor == 29
        @test isempty(changed.rng.draws) && isempty(changed.observer.observations)
    end
end

@testitem "Categorical lane observes original analytic Cycle135 zero-draw shortcuts without enabling Rauh" setup=[MerisierZeroInterfaceFixtures] begin
    using .MerisierZeroInterfaceFixtures: Replay,cycle_checkpoint
    for (n,p,result) in ((5,1.0,5),(5,0.0,0),(0,.5,0))
        local measured = cycle_checkpoint(n,p;expected_result=result)
        @test measured.error === nothing
        @test measured.cycle.preformed_internode_count == result
        @test measured.rng.allow_rauh === false
        @test measured.rng.allow_categorical === true
        @test measured.rng.max_uniforms == 256
        @test measured.rng.cursor == measured.rng.law_cursor == 1
        @test isempty(measured.rng.draws) && isempty(measured.rng.calls)
        @test measured.observer.cursor == 2
        local observed = only(measured.observer.observations)
        @test (observed["n"],observed["p"],observed["result"],observed["uniform_count"]) == (n,p,result,0)
        @test (observed["gu_index_zero_based"],observed["cycle_index_zero_based"],observed["test_cursor_zero_based"]) == (1,0,-1)
        @test measured.rng.active_call === nothing
        @test measured.rng.audit.report === nothing
    end
    ordinary = cycle_checkpoint(5,1.0;observer_enabled=false)
    @test ordinary.error === nothing
    @test ordinary.cycle.preformed_internode_count == 5
    @test Replay.cycle_state_observation_enabled(ordinary.rng) === false
end

@testitem "Merisier zero-only cycle context is transactional and cannot consume a new stochastic law" setup=[MerisierZeroInterfaceFixtures] begin
    using .MerisierZeroInterfaceFixtures: Replay,cycle_checkpoint,caught
    measured = cycle_checkpoint(5,1.0)
    candidate = copy(measured.rng)
    @test candidate.state_observer !== measured.observer
    @test candidate.state_observer.observations == measured.observer.observations
    @test candidate.state_observer.compare_lp23 === true
    empty!(candidate.state_observer.observations)
    @test length(measured.observer.observations) == 1
    changed = cycle_checkpoint(5,1.0;change="gu_index_zero_based"=>0)
    @test changed.error isa Replay.ReplayHalt
    @test changed.rng.audit.report["first_mismatch"] == Dict(
        "path"=>"zero_draws[1].gu_index_zero_based","expected"=>0,"observed"=>1)
    @test changed.rng.cursor == 1 && isempty(changed.rng.draws)
    stochastic = cycle_checkpoint(1,.5)
    @test stochastic.error isa Replay.ReplayHalt
    @test stochastic.rng.audit.report["status"] == "unsupported_call"
    @test occursin("stochastic Cycle135",stochastic.rng.audit.report["first_mismatch"]["observed"])
    @test stochastic.rng.cursor == stochastic.rng.law_cursor == 1
    @test isempty(stochastic.rng.draws) && isempty(stochastic.observer.observations)
    copied = copy(stochastic.rng)
    @test caught(() -> Replay.ensure_running(copied)) isa Replay.ReplayHalt
end
