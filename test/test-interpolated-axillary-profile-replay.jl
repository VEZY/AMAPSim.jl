@testmodule InterpolatedAxillaryProfileReplayFixtures begin
    using AMAPSim
    using SHA
    using TOML
    import MultiScaleTreeGraph as MTG
    include(joinpath(pkgdir(AMAPSim),"dev","residence_profile_replay.jl"))
    const Replay = AMAPSimResidenceProfileReplay
    const P1 = 0.39933332800865173
    const P2 = 0.3986666798591614

    # Authored protocol cases, not independent botanical expectations. Actual
    # retained native profile evidence is checked in separate test items.
    function rows(;probability=P1,values=(.25,.75))
        [(event_index=102,axis_id=1,time=1.0349999999999993,
          gu_index_zero_based=1,cycle_index_zero_based=0,test_cursor_zero_based=12,
          role_code=6,law_code=2,n=1.0,p=probability,d=0,trial_index=1,value,
          lateral_production_index=1,whorl_slot=index,whorl_size=length(values))
         for (index,value) in enumerate(values)]
    end
    function calls(tape;results)
        length(tape) == length(results) || throw(ArgumentError("one authored result per row"))
        [merge(Dict{String,Any}(string(key)=>value for (key,value) in pairs(row)),
            Dict{String,Any}("call_index"=>index,"call_kind"=>"axillary_bernoulli",
                "phase"=>"axillary_slot","mechanism_source_code"=>2,
                "bearer_reference_age"=>1.0,"query_reference_age"=>1.0,
                "current_reference_age"=>2.0,"uniform_count"=>1,
                "uniform_value"=>row.value,"result"=>results[index]))
         for (index,row) in enumerate(tape)]
    end
    function rng(;tape=rows(),results=(1,0),allow_interpolated=true,context_change=NamedTuple())
        expected = calls(tape;results)
        return Replay.ResidenceTapeRNG(tape,Dict{String,Any}[];allow_axillary=true,
            allow_interpolated,calls=expected,axillary_calls=expected,
            context_provider=rng -> merge((event_index=102,axis_id=1,
                time=1.0349999999999993,gu_index_zero_based=1,cycle_index_zero_based=0,
                test_cursor_zero_based=12,role_code=6),context_change))
    end
    function enter!(rng;lp=1,query_age=1.0,current_age=2.0)
        rng.axillary_scope = (;lateral_production_index=lp,whorl_slot=0,
            whorl_size=length(rng.rows),bearer_reference_age=query_age,
            query_reference_age=query_age,current_reference_age=current_age)
        return rng
    end
    function header()
        Dict{String,Any}("schema_version"=>1,"requested_stage"=>2,
            "provenance"=>Dict{String,Any}("expected_data_origin"=>"native_cpp_interpolated_axillary_profile_source"),
            "terminal"=>Dict{String,Any}("requested_stage"=>2,"requested_stage_completed"=>false),
            "events"=>Dict{String,Any}[],"branches"=>Dict{String,Any}[],
            "calls"=>Dict{String,Any}[],"residences"=>Dict{String,Any}[],
            "axillary_calls"=>Dict{String,Any}[])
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
            throw(ArgumentError("artifact must have a relative path"))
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
        root = joinpath(pkgdir(AMAPSim),"test","fixtures","interpolated_axillary_profile_replay")
        index_path = joinpath(root,"index.toml")
        bytes2hex(sha256(read(index_path))) ==
            "1f2c3d3f74048c1b17fbc425f1cf523fcc94d40fd1ca23bcd17ee091a54ea1f4" ||
            throw(ArgumentError("changed independent interpolated replay index"))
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

    # Explicit fields reproduce the reviewed callback contract independently of
    # how TestItemRunner lowers closures from its generated setup modules.
    struct IsolatedAxillaryCallback{P,S,E}
        phytomer::P
        previous_state::S
        emitted::E
    end
    function (callback::IsolatedAxillaryCallback)(slot,size)
        MTG.symbol(callback.phytomer) == :Phytomer &&
            callback.previous_state === AMAPSim.DelayedType1 ||
            error("isolated native callsite changed")
        push!(callback.emitted,(slot,size))
    end

    function microcall(data,source_index,native_rank)
        source = only(filter(row -> row["call_index"] == source_index,data.expected["calls"]))
        tape = Replay.read_tape(data.paths["tape"];allow_axillary=true,allow_interpolated=true)
        # Only the isolated sampler's local call ordinal is rebased. The native
        # event/site/probability/uniform remain the retained C++ observations.
        expected = deepcopy(source)
        expected["call_index"] = 1
        parameters = AMAPSim.read_parameters(data.paths["input"])
        topology = AMAPSim.build_initial_topology(;runtime_scaffold=false)
        topology.growth_unit[:PhysiologicalAge] = 2.0
        topology.growth_unit[:GrowthUnitIndex] = 2
        topology.phytomer[:LegacyGrowthUnitTestIndex] = native_rank
        actual_context = rng -> (
            event_index=102,axis_id=1,time=1.0349999999999993,
            gu_index_zero_based=Int(topology.growth_unit[:GrowthUnitIndex])-1,
            cycle_index_zero_based=Int(topology.growth_cycle[:CycleIndex])-1,
            test_cursor_zero_based=Int(topology.phytomer[:LegacyGrowthUnitTestIndex])-1,
            role_code=6)
        tape_rng = Replay.ResidenceTapeRNG([tape[source_index]],Dict{String,Any}[];
            allow_axillary=true,allow_interpolated=true,calls=[expected],
            axillary_calls=[expected],context_provider=actual_context)
        tape_rng.delayed_scope = (;parameters,axis=topology.axis,
            growth_unit=topology.growth_unit,state=(;vigor=(;reference_age=2.0)),lateral_index=1)
        emitted = Tuple{Int,Int}[]
        callback = IsolatedAxillaryCallback(topology.phytomer,AMAPSim.DelayedType1,emitted)
        AMAPSim._foreach_emitted_axillary_slot!(callback,tape_rng,
            first(parameters.lateral_productions),1.0)
        return (;rng=tape_rng,emitted,source,actual_probability=AMAPSim.valueat(
            first(parameters.lateral_productions).global_parameters.axillary_probability,1.0))
    end
end

@testitem "Interpolated axillary replay requires a separate explicit origin and leaves earlier guards strict" setup=[InterpolatedAxillaryProfileReplayFixtures] begin
    using .InterpolatedAxillaryProfileReplayFixtures: Replay,P1,header,rows,rng,caught,enter!
    reference = header()
    @test Replay.checked_reference(reference;requested_stage=2,allow_axillary=true,
        allow_interpolated=true) == reference
    @test_throws ArgumentError Replay.checked_reference(reference;requested_stage=2,allow_axillary=true)
    @test_throws ArgumentError Replay.checked_reference(reference;requested_stage=2,allow_interpolated=true)
    @test_throws ArgumentError Replay.checked_reference(reference;requested_stage=1,
        allow_axillary=true,allow_interpolated=true)
    for origin in ("native_cpp_stage2_profile_source","native_cpp_axillary_profile_source",
        "native_cpp_negative_endpoint_profile_source","authored_synthetic")
        local changed = deepcopy(reference)
        changed["provenance"]["expected_data_origin"] = origin
        @test_throws ArgumentError Replay.checked_reference(changed;requested_stage=2,
            allow_axillary=true,allow_interpolated=true)
    end
    @test_throws ArgumentError rng(;allow_interpolated=false)
    old_rng = enter!(rng(tape=rows(probability=0.4000000059604645);allow_interpolated=false))
    @test caught(() -> AMAPSim.sample_bernoulli(old_rng,.3993333392834)) isa Replay.ReplayHalt
    @test old_rng.audit.report["status"] == "unsupported_call"
    @test old_rng.cursor == old_rng.law_cursor == 1
    @test isempty(old_rng.draws)
    mktempdir() do directory
        missing = joinpath(directory,"must-not-be-read.txt")
        @test_throws ArgumentError Replay.read_tape(missing;allow_interpolated=true)
        @test_throws ArgumentError Replay.replay_residence_profile(missing,missing,reference;
            stage=2,allow_interpolated=true)
        @test !ispath(missing)
    end
end

@testitem "Interpolated axillary probabilities are calculated then compared in Float32 before drawing" setup=[InterpolatedAxillaryProfileReplayFixtures] begin
    using .InterpolatedAxillaryProfileReplayFixtures: Replay,P1,P2,rows,rng,enter!,caught
    for probability in (P1,P2,0.4000000059604645,.5)
        local tape_rng = enter!(rng(tape=rows(;probability)))
        local actual_probability = probability == P1 ? .3993333392834 : probability
        @test AMAPSim.sample_bernoulli(tape_rng,actual_probability) === true
        @test AMAPSim.sample_bernoulli(tape_rng,actual_probability) === false
        @test [row["p"] for row in tape_rng.calls] == [probability,probability]
        @test [row["result"] for row in tape_rng.calls] == [1,0]
        @test [row.value for row in tape_rng.draws] == [.25,.75]
        @test tape_rng.cursor == tape_rng.law_cursor == 3
    end
    # Both probabilities are admitted by the new mode; the actual one must
    # nevertheless equal the source call. It must never be supplied from it.
    tape_rng = enter!(rng())
    @test caught(() -> AMAPSim.sample_bernoulli(tape_rng,P2)) isa Replay.ReplayHalt
    @test tape_rng.audit.report["status"] == "first_divergence"
    @test tape_rng.audit.report["stop_kind"] == "axillary_context_divergence"
    @test tape_rng.audit.report["first_mismatch"]["path"] == "calls[1].p"
    @test tape_rng.audit.report["first_mismatch"]["expected"] == P1
    @test tape_rng.audit.report["first_mismatch"]["observed"] == P2
    @test tape_rng.cursor == tape_rng.law_cursor == 1
    @test isempty(tape_rng.draws)
    @test tape_rng.active_call === nothing
end

@testitem "Interpolated axillary replay uses the native strict Float32 threshold at its boundary" setup=[InterpolatedAxillaryProfileReplayFixtures] begin
    using .InterpolatedAxillaryProfileReplayFixtures: P1,rows,rng,enter!
    values = (.25,.75,P1,prevfloat(P1),Float64(prevfloat(Float32(P1))),Float64(nextfloat(Float32(P1))))
    results = (1,0,0,0,1,0)
    tape_rng = enter!(rng(tape=rows(;values),results=results))
    for result in results
        @test AMAPSim.sample_bernoulli(tape_rng,.3993333392834) === Bool(result)
    end
    @test [row["result"] for row in tape_rng.calls] == collect(results)
    @test tape_rng.cursor == tape_rng.law_cursor == 7
    @test [row["whorl_slot"] for row in tape_rng.calls] == collect(1:6)
end

@testitem "Interpolated replay isolates candidate copies and rejects context or request drift" setup=[InterpolatedAxillaryProfileReplayFixtures] begin
    using Random
    using Distributions
    using .InterpolatedAxillaryProfileReplayFixtures: Replay,P1,rows,rng,enter!,caught
    source = enter!(rng())
    first_candidate,second_candidate = copy(source),copy(source)
    @test first_candidate.allow_interpolated === second_candidate.allow_interpolated === true
    @test AMAPSim.sample_bernoulli(first_candidate,P1) === true
    @test source.cursor == second_candidate.cursor == 1
    @test isempty(source.calls) && isempty(second_candidate.calls)
    @test source.axillary_scope.whorl_slot == 0
    @test AMAPSim.sample_bernoulli(second_candidate,P1) === true
    empty!(first_candidate.calls)
    @test length(second_candidate.calls) == 1
    for (change,path) in (((axis_id=2,),"axis_id"),((test_cursor_zero_based=11,),"test_cursor_zero_based"))
        local tape_rng = enter!(rng(;context_change=change))
        @test caught(() -> AMAPSim.sample_bernoulli(tape_rng,P1)) isa Replay.ReplayHalt
        @test tape_rng.audit.report["first_mismatch"]["path"] == "calls[1].$path"
        @test tape_rng.cursor == 1
        local first_stop = deepcopy(tape_rng.audit.report)
        @test caught(() -> AMAPSim.sample_bernoulli(tape_rng,P1)) isa Replay.ReplayHalt
        @test tape_rng.audit.report == first_stop
    end
    for (query,current,path) in ((2.0,2.0,"bearer_reference_age"),(1.0,1.0,"current_reference_age"))
        local tape_rng = enter!(rng();query_age=query,current_age=current)
        @test caught(() -> AMAPSim.sample_bernoulli(tape_rng,P1)) isa Replay.ReplayHalt
        @test tape_rng.audit.report["first_mismatch"]["path"] == "calls[1].$path"
        @test tape_rng.cursor == 1
    end
    for probability in (1e-50,prevfloat(1.0))
        local tape_rng = enter!(rng())
        @test caught(() -> AMAPSim.sample_bernoulli(tape_rng,probability)) isa Replay.ReplayHalt
        @test tape_rng.audit.report["status"] == "unsupported_call"
        @test tape_rng.cursor == 1
    end
    for request in (tape_rng -> rand(tape_rng),tape_rng -> rand(tape_rng,Bernoulli(P1)),
        tape_rng -> rand(tape_rng,Binomial(2,P1)))
        local tape_rng = enter!(rng())
        @test caught(() -> request(tape_rng)) isa Replay.ReplayHalt
        @test tape_rng.audit.report["status"] == "unsupported_call"
        @test tape_rng.cursor == 1
    end
    endpoint_rng = enter!(rng())
    @test AMAPSim.sample_bernoulli(endpoint_rng,0.0) === false
    @test AMAPSim.sample_bernoulli(endpoint_rng,1.0) === true
    @test endpoint_rng.cursor == endpoint_rng.law_cursor == 1
    @test isempty(endpoint_rng.draws)
end

@testitem "Interpolated tape parsing requires normalized active Float32 probabilities and finite budgets" setup=[InterpolatedAxillaryProfileReplayFixtures] begin
    using .InterpolatedAxillaryProfileReplayFixtures: Replay,P1,rows
    mktempdir() do directory
        path = joinpath(directory,"uniforms.txt")
        tape = rows()
        text = join((join(Tuple(row),' ') for row in tape),'\n')*"\n"
        write(path,"# authored sixteen-column protocol\n"*text)
        @test Replay.read_tape(path;allow_axillary=true,allow_interpolated=true) == tape
        @test_throws ArgumentError Replay.read_tape(path;allow_axillary=true)
        for probability in (0.0,1.0,-1.0,NaN,Inf,.3993333392834)
            local changed = [merge(row,(;p=probability)) for row in tape]
            write(path,join((join(Tuple(row),' ') for row in changed),'\n')*"\n")
            @test_throws ArgumentError Replay.read_tape(path;allow_axillary=true,allow_interpolated=true)
        end
        write(path,repeat(text,129))
        @test_throws ArgumentError Replay.read_tape(path;allow_axillary=true,allow_interpolated=true)
    end
end

@testitem "Authentic interpolated fixture retains the source prefix and the incomplete next dispatch" setup=[InterpolatedAxillaryProfileReplayFixtures] begin
    using .InterpolatedAxillaryProfileReplayFixtures: Replay,P1,reference
    data = reference()
    index,case,paths,expected = data.index,data.case,data.paths,data.expected
    @test index["schema_version"] == 1
    @test index["kind"] == "interpolated_axillary_profile_reference"
    @test index["expected_data_origin"] == "native_cpp_interpolated_axillary_profile_source"
    @test index["case_count"] == length(index["cases"]) == 1
    @test index["provenance"]["source_tree_sha256"] == "30459faa11d88eef06a09fb5cda7530f0b6b1a405de7f0373791e4a0983de273"
    @test index["provenance"]["column_count"] == 16
    @test index["provenance"]["uniform_capacity"] == 256
    @test index["provenance"]["event_capacity"] == 512
    @test case["id"] == "merisier_stage2_prefix"
    @test case["requested_stage"] == expected["requested_stage"] == expected["terminal"]["requested_stage"] == 2
    @test case["profile_completed"] === false
    @test case["event_count"] == length(expected["events"]) == 101
    @test case["growth_event_count"] == count(row -> !haskey(row,"pruning_event"),expected["events"]) == 92
    @test case["pruning_event_count"] == count(row -> haskey(row,"pruning_event"),expected["events"]) == 9
    @test case["uniform_count"] == length(expected["calls"]) == 142
    @test case["residence_count"] == length(expected["residences"]) == 130
    @test case["axillary_call_count"] == length(expected["axillary_calls"]) == 12
    @test case["raw"]["sha256"] == case["record_raw"]["sha256"]
    @test read(paths["raw"]) == read(paths["record_raw"])
    @test case["input"]["sha256"] == expected["provenance"]["input_sha256"] ==
        "cf316a3ecd559c69a8b8091b867386ad125c17818c4b3648d8314612d936742a"
    for (key,artifact_key) in (("raw_sha256","raw"),("record_raw_sha256","record_raw"),
        ("uniform_tape_sha256","tape"),("capture_manifest_sha256","capture_manifest"),
        ("record_capture_manifest_sha256","record_capture_manifest"))
        @test expected["provenance"][key] == case[artifact_key]["sha256"]
    end
    @test expected["terminal"]["stop_kind"] == "unsupported_random"
    @test expected["terminal"]["requested_stage_completed"] === false
    @test expected["terminal"]["profile_completed"] === false
    @test expected["terminal"]["process_exitcode"] == 88
    @test expected["terminal"]["harness_exitcode"] == 0
    @test expected["terminal"]["law"] == "categorical"
    @test expected["terminal"]["n"] == 3
    @test expected["terminal"]["role_code"] == 0 # Generic terminal, no qualified callsite.
    @test expected["terminal"]["uniform_count"] == 142
    @test expected["pending_event"]["event_index"] == 102
    @test expected["pending_event"]["axis_id"] == 1
    @test expected["pending_event"]["time"] == 1.0349999999999993
    @test [row["call_index"] for row in expected["calls"]] == collect(1:142)
    @test length(expected["branches"]) == 40 # Closed dispatches only;102 remains incomplete.
    @test [row["axis_id"] for row in expected["branches"]] == collect(2:41)
    interpolated = filter(row -> row["call_index"] >= 127,expected["axillary_calls"])
    @test [row["call_index"] for row in interpolated] == [127,130,131,134,135,138,139,142]
    @test [row["test_cursor_zero_based"] for row in interpolated] == [12,11,10,9,7,5,3,2]
    @test [row["result"] for row in interpolated] == [1,0,1,0,1,0,1,0]
    @test all(row -> row["p"] == P1 && row["query_reference_age"] ==
        row["bearer_reference_age"] == 1 && row["current_reference_age"] == 2 &&
        row["mechanism_source_code"] == 2 && row["lateral_production_index"] == 1,interpolated)
    tape = Replay.read_tape(paths["tape"];allow_axillary=true,allow_interpolated=true)
    @test length(tape) == 142
    for (row,call) in zip(tape,expected["calls"])
        for key in (Replay.TAPE_FIELDS[1:12]...,Replay.AXILLARY_FIELDS...)
            @test getproperty(row,key) == call[string(key)]
        end
        @test row.value == call["uniform_value"]
    end
    @test Replay.checked_reference(expected;requested_stage=2,allow_axillary=true,
        allow_interpolated=true) == expected
    @test_throws ArgumentError Replay.checked_reference(expected;requested_stage=2,allow_axillary=true)
    @test_throws ArgumentError Replay.read_tape(paths["tape"];allow_axillary=true)
end

@testitem "Native Merisier parameter interpolation reproduces two retained isolated axillary calls" setup=[InterpolatedAxillaryProfileReplayFixtures] begin
    using .InterpolatedAxillaryProfileReplayFixtures: P1,reference,microcall
    data = reference()
    # These small MTG callsite projections exercise the original slot kernel
    # and actual FPA curve. They do not simulate or claim the101-event history.
    for (source_index,native_rank,result,slots) in ((127,13,1,[(1,1)]),(130,12,0,Tuple{Int,Int}[]))
        local measured = microcall(data,source_index,native_rank)
        @test Float64(Float32(measured.actual_probability)) == measured.source["p"] == P1
        @test measured.rng.cursor == measured.rng.law_cursor == 2
        @test only(measured.rng.calls)["result"] == measured.source["result"] == result
        @test only(measured.rng.calls)["p"] == P1
        @test only(measured.rng.calls)["test_cursor_zero_based"] == native_rank-1
        @test only(measured.rng.calls)["query_reference_age"] == 1.0
        @test only(measured.rng.calls)["current_reference_age"] == 2.0
        @test only(measured.rng.draws).value == measured.source["uniform_value"]
        @test measured.emitted == slots
        @test measured.rng.audit.report === nothing
        @test measured.rng.axillary_scope === nothing
    end
end
