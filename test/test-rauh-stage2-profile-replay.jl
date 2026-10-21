@testmodule RauhStageTwoReplayFixtures begin
    using AMAPSim
    using SHA
    using TOML
    include(joinpath(pkgdir(AMAPSim),"dev","residence_profile_replay.jl"))
    const Replay = AMAPSimResidenceProfileReplay
    const NATIVE_P = 0.8999999761581421
    const FPA_P = 0.899999976158
    function rows(;values=(.25,.95),n=1.0,p=NATIVE_P,shift=0)
        [(event_index=30,axis_id=29,time=1.04,gu_index_zero_based=0,
          cycle_index_zero_based=0,test_cursor_zero_based=-1,role_code=8,
          law_code=1,n,p,d=shift,trial_index=1,value,lateral_production_index=0,
          whorl_slot=0,whorl_size=0,probability_0=0.0,probability_1=0.0,
          probability_2=0.0,categorical_old_state=-1) for value in values]
    end
    function calls(tape;results=(1,0),max_tests=1,target_cycle=0)
        length(tape) == length(results) || throw(ArgumentError("one authored trial result per row"))
        [merge(Dict{String,Any}(string(key)=>value for (key,value) in pairs(row)),
            Dict{String,Any}("call_index"=>index,"call_kind"=>"preformation_binomial",
                "phase"=>"cycle_preformation","preformation_callsite_code"=>1,
                "rounded_n"=>1,"query_reference_age"=>77.0,"current_reference_age"=>77.0,
                "initialization_cycle_index_zero_based"=>target_cycle,"preformation_max_test_count"=>max_tests,
                "result"=>results[index]+row.d,"result_before_shift"=>results[index],
                "trial_result"=>results[index],"uniform_value"=>row.value,"uniform_count"=>1))
         for (index,row) in enumerate(tape)]
    end
    function rng(;tape=rows(),results=(1,0),max_tests=1,target_cycle=0,
        expected=nothing,context_change=NamedTuple())
        expected === nothing && (expected=calls(tape;results,max_tests,target_cycle))
        Replay.ResidenceTapeRNG(tape,Dict{String,Any}[];allow_axillary=true,allow_rauh=true,
            calls=expected,axillary_calls=Dict{String,Any}[],binomial_calls=expected,
            context_provider=rng -> merge((event_index=30,axis_id=29,time=1.04,
                gu_index_zero_based=0,cycle_index_zero_based=target_cycle,
                test_cursor_zero_based=-1,role_code=8),context_change))
    end
    function enter!(rng;query=77.0,current=77.0,max_tests=1,target_cycle=0)
        rng.preformation_scope = (;inside_initialize=true,query_reference_age=query,
            current_reference_age=current,initialization_cycle_index_zero_based=target_cycle,
            preformation_max_test_count=max_tests)
        return rng
    end
    function header()
        Dict{String,Any}("schema_version"=>1,"requested_stage"=>2,
            "provenance"=>Dict{String,Any}("expected_data_origin"=>"native_cpp_rauh_stage2_profile_source"),
            "terminal"=>Dict{String,Any}("requested_stage"=>2,"requested_stage_completed"=>false),
            "events"=>Dict{String,Any}[],"branches"=>Dict{String,Any}[],"calls"=>Dict{String,Any}[],
            "residences"=>Dict{String,Any}[],"axillary_calls"=>Dict{String,Any}[],
            "binomial_calls"=>Dict{String,Any}[])
    end
    function caught(f)
        try
            f()
            nothing
        catch error
            error
        end
    end
    function artifact(root,record)
        Set(keys(record)) == Set(("path","sha256")) || throw(ArgumentError("invalid artifact record"))
        relative = record["path"]
        relative isa String && !isabspath(relative) && !occursin('\\',relative) ||
            throw(ArgumentError("artifact requires a relative path"))
        parts = split(relative,'/')
        all(part -> !(part in ("", ".", "..")),parts) || throw(ArgumentError("invalid artifact path"))
        path = realpath(root)
        for part in parts
            path = joinpath(path,part)
            islink(path) && throw(ArgumentError("symlinked artifact"))
        end
        isfile(path) && bytes2hex(sha256(read(path))) == record["sha256"] ||
            throw(ArgumentError("artifact SHA mismatch"))
        return path
    end
    function reference()
        root = joinpath(pkgdir(AMAPSim),"test","fixtures","rauh_stage2_profile_replay")
        index_path = joinpath(root,"index.toml")
        bytes2hex(sha256(read(index_path))) ==
            "84ec2e5e1acea218d3e9c919a98bcbaa1193f9aca4f296aa3e7988410111c54a" ||
            throw(ArgumentError("changed independent Rauh stage-two index"))
        index = TOML.parsefile(index_path)
        for record in values(index["provenance"])
            record isa AbstractDict && artifact(pkgdir(AMAPSim),record)
        end
        case = only(index["cases"])
        paths = Dict(key=>artifact(root,case[key]) for key in
            ("input","tape","expected","raw","record_raw","capture_manifest",
             "record_capture_manifest","record_values","process_status","record_process_status"))
        return (;index,case,paths,expected=TOML.parsefile(paths["expected"]))
    end
    # Isolate the real preparation/cap kernel at the retained native call74.
    # The actual FPA and an authored age78 bud seed supply the parameters;
    # this does not reconstruct the preceding29 events or the later prefix.
    function microcall(data)
        source = first(data.expected["binomial_calls"])
        tape = Replay.read_tape(data.paths["tape"];allow_axillary=true,allow_rauh=true)
        expected = deepcopy(source)
        expected["call_index"] = 1
        parameters = AMAPSim.read_parameters(data.paths["input"])
        state = AMAPSim._build_apical_bud_state(parameters,UInt64(1),Float64,
            AMAPSim.VigorState(77.0,77.0,1),1.0)
        before = (growth_unit_index=state.growth_unit_index,cycle_index=state.cycle_index,
            test_index=state.test_index_within_growth_unit)
        context_provider = rng -> begin
            scope = rng.preformation_scope
            (event_index=30,axis_id=29,time=1.04,gu_index_zero_based=scope.gu_index_zero_based,
                cycle_index_zero_based=scope.initialization_cycle_index_zero_based,
                test_cursor_zero_based=scope.test_cursor_zero_based,role_code=rng.role_code)
        end
        tape_rng = Replay.ResidenceTapeRNG([tape[74]],Dict{String,Any}[];allow_axillary=true,
            allow_rauh=true,calls=[expected],axillary_calls=Dict{String,Any}[],
            binomial_calls=[expected],context_provider)
        prepared = AMAPSim._prepare_cycle!(state,tape_rng,parameters)
        actual_probability = AMAPSim.valueat(AMAPSim._cycle_parameter(parameters.axis.growth,
            1,:_preformed_elongation_probability),77.0)
        return (;rng=tape_rng,state,prepared,before,source,actual_probability)
    end
end

@testitem "Rauh stage two requires a separate origin and one-trial preformation lane" setup=[RauhStageTwoReplayFixtures] begin
    using .RauhStageTwoReplayFixtures: Replay,header,rows
    reference = header()
    @test Replay.checked_reference(reference;requested_stage=2,allow_axillary=true,allow_rauh=true) == reference
    @test_throws ArgumentError Replay.checked_reference(reference;requested_stage=2,allow_rauh=true)
    @test_throws ArgumentError Replay.checked_reference(reference;requested_stage=2,allow_axillary=true)
    @test_throws ArgumentError Replay.checked_reference(reference;requested_stage=1,allow_axillary=true,allow_rauh=true)
    @test_throws ArgumentError Replay.checked_reference(reference;requested_stage=2,
        allow_axillary=true,allow_rauh=true,allow_interpolated=true)
    for origin in ("native_cpp_stage2_profile_source","native_cpp_interpolated_axillary_profile_source",
        "native_cpp_categorical_profile_source","authored_synthetic")
        local changed = deepcopy(reference)
        changed["provenance"]["expected_data_origin"] = origin
        @test_throws ArgumentError Replay.checked_reference(changed;requested_stage=2,allow_axillary=true,allow_rauh=true)
    end
    @test Replay.checked_row(first(rows());allow_axillary=true,allow_rauh=true).role_code == 8
    @test_throws ArgumentError Replay.checked_row(first(rows());allow_axillary=true)
    for change in ((n=2.0,),(role_code=6,),(p=.9,),(trial_index=2,),
        (lateral_production_index=1,),(probability_1=1.0,))
        @test_throws ArgumentError Replay.checked_row(merge(first(rows()),change);allow_axillary=true,allow_rauh=true)
    end
end

@testitem "Rauh native preformation trial preserves the original count and shift kernel" setup=[RauhStageTwoReplayFixtures] begin
    using .RauhStageTwoReplayFixtures: NATIVE_P,FPA_P,rows,rng,enter!
    tape_rng = enter!(rng())
    @test AMAPSim.sample_shifted_count(tape_rng,1.0,FPA_P,0) == 1
    @test AMAPSim.sample_shifted_count(tape_rng,1.0,FPA_P,0) == 0
    @test [row["trial_result"] for row in tape_rng.calls] == [1,0]
    @test all(row -> row["p"] == NATIVE_P && row["rounded_n"] == 1,tape_rng.calls)
    @test tape_rng.cursor == tape_rng.law_cursor == 3
    @test [row.result for row in tape_rng.draws] == [true,false]
    shifted = enter!(rng(tape=rows(shift=3),max_tests=4);max_tests=4)
    @test AMAPSim.sample_shifted_count(shifted,1.0,FPA_P,3) == 4
    @test AMAPSim.sample_shifted_count(shifted,1.0,FPA_P,3) == 3
    @test [row["result_before_shift"] for row in shifted.calls] == [1,0]
    @test [row["d"] for row in shifted.calls] == [3,3]
end

@testitem "Rauh trial Float32 ties and actual rounding are guarded before consuming uniforms" setup=[RauhStageTwoReplayFixtures] begin
    using .RauhStageTwoReplayFixtures: Replay,NATIVE_P,FPA_P,rows,rng,enter!,caught
    values = (Float64(prevfloat(Float32(NATIVE_P))),prevfloat(NATIVE_P),NATIVE_P,.95)
    results = (1,0,0,0)
    tape_rng = enter!(rng(tape=rows(;values),results=results))
    for result in results
        @test AMAPSim.sample_shifted_count(tape_rng,1.0,FPA_P,0) == result
    end
    @test tape_rng.cursor == 5
    for n in (.5-1e-10,1.5-1e-10,2.0)
        local guarded = enter!(rng())
        @test caught(() -> AMAPSim.sample_shifted_count(guarded,n,FPA_P,0)) isa Replay.ReplayHalt
        @test guarded.audit.report["status"] == "unsupported_call"
        @test guarded.cursor == guarded.law_cursor == 1
        @test isempty(guarded.draws)
    end
    @test floor(Int,(.5-1e-10)+.5) == 0
    @test floor(Int,Float64(Float32(.5-1e-10))+.5) == 1
    for p in (1e-50,prevfloat(1.0))
        local guarded = enter!(rng())
        @test caught(() -> AMAPSim.sample_shifted_count(guarded,1.0,p,0)) isa Replay.ReplayHalt
        @test guarded.cursor == 1
    end
end

@testitem "Rauh preformation compares actual context count and probability before its draw" setup=[RauhStageTwoReplayFixtures] begin
    using .RauhStageTwoReplayFixtures: Replay,FPA_P,NATIVE_P,rows,rng,enter!,caught
    for (change,path) in (((axis_id=28,),"axis_id"),((gu_index_zero_based=1,),"gu_index_zero_based"),
        ((test_cursor_zero_based=0,),"test_cursor_zero_based"))
        local guarded = enter!(rng(;context_change=change))
        @test caught(() -> AMAPSim.sample_shifted_count(guarded,1.0,FPA_P,0)) isa Replay.ReplayHalt
        @test guarded.audit.report["first_mismatch"]["path"] == "calls[1].$path"
        @test guarded.cursor == 1
    end
    for (kwargs,path) in (((;query=76.0),"query_reference_age"),((;current=78.0),"current_reference_age"),
        ((;target_cycle=1),"initialization_cycle_index_zero_based"),((;max_tests=2),"preformation_max_test_count"))
        local guarded = enter!(rng();kwargs...)
        @test caught(() -> AMAPSim.sample_shifted_count(guarded,1.0,FPA_P,0)) isa Replay.ReplayHalt
        @test guarded.audit.report["first_mismatch"]["path"] == "calls[1].$path"
        @test guarded.cursor == guarded.law_cursor == 1
    end
    guarded = enter!(rng())
    @test caught(() -> AMAPSim.sample_shifted_count(guarded,1.0,.8,0)) isa Replay.ReplayHalt
    @test guarded.audit.report["first_mismatch"]["path"] == "calls[1].p"
    @test isempty(guarded.draws)
    invalid = enter!(rng())
    @test_throws ArgumentError AMAPSim.sample_shifted_count(invalid,NaN,FPA_P,0)
    @test_throws ArgumentError AMAPSim.sample_shifted_count(invalid,1.0,FPA_P,Inf)
    @test isempty(invalid.draws)
end

@testitem "Rauh candidate copies isolate scopes and preserve deterministic shortcuts and strict next-law stops" setup=[RauhStageTwoReplayFixtures] begin
    using Random
    using Distributions
    using .RauhStageTwoReplayFixtures: Replay,FPA_P,rng,enter!,caught
    source = enter!(rng())
    left,right = copy(source),copy(source)
    @test left.allow_rauh && right.allow_rauh
    @test AMAPSim.sample_shifted_count(left,1.0,FPA_P,0) == 1
    @test source.cursor == right.cursor == 1
    @test isempty(source.calls) && isempty(right.calls)
    @test AMAPSim.sample_shifted_count(right,1.0,FPA_P,0) == 1
    @test length(right.calls) == 1
    deterministic = enter!(rng())
    @test AMAPSim.sample_shifted_count(deterministic,0.0,FPA_P,0) == 0
    @test AMAPSim.sample_shifted_count(deterministic,1.0,0.0,0) == 0
    @test AMAPSim.sample_shifted_count(deterministic,1.0,1.0,0) == 1
    @test deterministic.cursor == 1 && isempty(deterministic.calls)
    for request in (r -> AMAPSim.sample_bernoulli(r,.4),r -> rand(r,Binomial(1,FPA_P)),
        r -> rand(r,Categorical([.2,.8])),r -> rand(r))
        local guarded = enter!(rng())
        @test caught(() -> request(guarded)) isa Replay.ReplayHalt
        @test guarded.audit.report["status"] == "unsupported_call"
        @test guarded.cursor == 1
        local stop = deepcopy(guarded.audit.report)
        @test caught(() -> AMAPSim.sample_shifted_count(guarded,1.0,FPA_P,0)) isa Replay.ReplayHalt
        @test guarded.audit.report == stop
    end
end

@testitem "Independent Rauh stage-two fixture retains the bounded source prefix and pending child call" setup=[RauhStageTwoReplayFixtures] begin
    using .RauhStageTwoReplayFixtures: Replay,NATIVE_P,reference
    data = reference()
    expected,case = data.expected,data.case
    @test case["id"] == "rauh_stage2_prefix"
    @test data.index["expected_data_origin"] == expected["provenance"]["expected_data_origin"] ==
        "native_cpp_rauh_stage2_profile_source"
    @test data.index["provenance"]["source_tree_sha256"] ==
        "30459faa11d88eef06a09fb5cda7530f0b6b1a405de7f0373791e4a0983de273"
    @test read(data.paths["raw"]) == read(data.paths["record_raw"])
    @test expected["provenance"]["input_sha256"] == case["input"]["sha256"] ==
        "d6579b1543f80fe5be360996e776699c2397776dca85a3a574a3e0d7e903ff56"
    @test expected["provenance"]["uniform_tape_sha256"] == case["tape"]["sha256"]
    @test expected["provenance"]["raw_sha256"] == case["raw"]["sha256"]
    @test expected["provenance"]["capture_manifest_sha256"] == case["capture_manifest"]["sha256"]
    @test expected["requested_stage"] == expected["terminal"]["requested_stage"] == 2
    @test expected["terminal"]["profile_completed"] === false
    @test expected["terminal"]["requested_stage_completed"] === false
    @test expected["terminal"]["stop_kind"] == case["stop_kind"] == "uniform_budget"
    @test expected["terminal"]["process_exitcode"] == 89
    @test expected["terminal"]["harness_exitcode"] == 0
    @test length(expected["events"]) == case["event_count"] == 161
    @test count(row -> haskey(row,"pruning_event"),expected["events"]) == case["pruning_event_count"] == 4
    @test expected["growth_event_count"] == case["growth_event_count"] == 157
    @test length(expected["branches"]) == 96
    @test length(expected["calls"]) == case["uniform_count"] == 256
    @test length(expected["residences"]) == case["residence_count"] == 251
    @test length(expected["binomial_calls"]) == length(expected["binomial_trials"]) == case["binomial_call_count"] == 5
    @test isempty(expected["axillary_calls"])
    @test !haskey(expected,"categorical_calls")
    # These native0U records are retained evidence, not direct sampler matches.
    @test length(expected["binomial_deterministic"]) == case["binomial_deterministic_count"] == 55
    @test length(expected["categorical_deterministic"]) == case["categorical_deterministic_count"] == 36
    @test filter(row -> row["role_code"] in (4,5),expected["calls"]) == expected["residences"]
    @test filter(row -> row["role_code"] == 8,expected["calls"]) == expected["binomial_calls"]
    @test [row["call_index"] for row in expected["binomial_calls"]] == [74,76,78,80,82]
    @test [row["axis_id"] for row in expected["binomial_calls"]] == [29,28,27,26,25]
    for (aggregate,trial) in zip(expected["binomial_calls"],expected["binomial_trials"])
        @test (aggregate["n"],aggregate["rounded_n"],aggregate["p"],aggregate["d"],
            aggregate["preformation_max_test_count"],aggregate["preformation_two_zone"]) == (1,1,NATIVE_P,0,25,0)
        @test all(key -> aggregate[key] == trial[key],("call_index","event_index","axis_id",
            "n","p","d","trial_index","trial_result","uniform_float"))
        @test aggregate["result"] == trial["trial_result"]+aggregate["d"]
    end
    @test count(row -> row["event_index"] <= 161,expected["calls"]) == 254
    @test count(row -> row["event_index"] == 162,expected["calls"]) == 2
    @test expected["pending_event"]["event_index"] == expected["pending_residence"]["event_index"] == 162
    @test expected["pending_event"]["axis_id"] == 16
    @test expected["pending_residence"]["axis_id"] == expected["terminal"]["axis_id"] == 98
    @test expected["pending_residence"]["role_code"] == 5
    @test (expected["pending_residence"]["query_reference_age"],expected["pending_residence"]["current_reference_age"]) == (76,75)
    tape = Replay.read_tape(data.paths["tape"];allow_axillary=true,allow_rauh=true)
    @test length(tape) == 256
    for (row,wanted) in zip(tape,expected["calls"])
        @test Tuple(getproperty(row,key) for key in Replay.CATEGORICAL_TAPE_FIELDS) ==
            Tuple(key == :value ? wanted["uniform_value"] : wanted[string(key)] for key in Replay.CATEGORICAL_TAPE_FIELDS)
    end
    @test Replay.checked_reference(expected;requested_stage=2,allow_axillary=true,allow_rauh=true) == expected
    @test_throws ArgumentError Replay.checked_reference(expected;requested_stage=2,allow_axillary=true)
end

@testitem "Native Rauh FPA and real cycle preparation reproduce an isolated preformation call" setup=[RauhStageTwoReplayFixtures] begin
    using .RauhStageTwoReplayFixtures: NATIVE_P,FPA_P,reference,microcall
    measured = microcall(reference())
    @test measured.before == (growth_unit_index=0,cycle_index=0,test_index=0)
    @test measured.prepared.starts_growth_unit === true
    @test measured.state.growth_unit_index == measured.state.cycle_index == 1
    @test measured.state.growth_unit_test_count == 25
    @test measured.state.cycle.preformed_test_count == 1
    @test measured.state.cycle.preformed_internode_count == measured.source["result"] == 1
    @test measured.actual_probability == FPA_P
    @test Float64(Float32(measured.actual_probability)) == NATIVE_P
    @test measured.rng.cursor == measured.rng.law_cursor == 2
    @test length(measured.rng.calls) == length(measured.rng.draws) == 1
    @test measured.rng.draws[1].value == measured.source["uniform_value"] == .75
    @test measured.rng.calls[1]["p"] == NATIVE_P
    @test measured.rng.calls[1]["trial_result"] == measured.source["trial_result"] == 1
    @test (measured.rng.calls[1]["gu_index_zero_based"],measured.rng.calls[1]["cycle_index_zero_based"],
        measured.rng.calls[1]["test_cursor_zero_based"]) == (0,0,-1)
    @test measured.rng.calls[1]["initialization_cycle_index_zero_based"] == 0
    @test measured.rng.calls[1]["preformation_max_test_count"] == 25
    @test measured.rng.preformation_scope === nothing
    @test measured.rng.active_call === nothing
    @test measured.rng.audit.report === nothing
end
