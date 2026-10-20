@testmodule AxillaryProfileReplayFixtures begin
    using AMAPSim
    using SHA
    using TOML
    include(joinpath(pkgdir(AMAPSim),"dev","residence_profile_replay.jl"))
    const Replay = AMAPSimResidenceProfileReplay

    # Authored protocol data; independent C++ evidence is tested separately.
    function rows(; values=(0.25,0.75),size=length(values))
        [(event_index=1,axis_id=1,time=0.5,gu_index_zero_based=0,
          cycle_index_zero_based=0,test_cursor_zero_based=0,role_code=6,
          law_code=2,n=1.0,p=Float64(Float32(.4)),d=0,trial_index=1,value,
          lateral_production_index=1,whorl_slot=index,whorl_size=size)
         for (index,value) in enumerate(values)]
    end
    function calls(tape=rows())
        [merge(Dict{String,Any}(string(key)=>value for (key,value) in pairs(row)),
            Dict{String,Any}("call_index"=>index,"call_kind"=>"axillary_bernoulli",
                "phase"=>"axillary_slot","mechanism_source_code"=>2,
                "bearer_reference_age"=>0.0,"query_reference_age"=>0.0,
                "current_reference_age"=>1.0,"uniform_count"=>1,
                "uniform_value"=>row.value,"result"=>row.value == .25 ? 1 : 0))
         for (index,row) in enumerate(tape)]
    end
    function rng(; tape=rows(),expected=calls(tape),context_change=NamedTuple())
        Replay.ResidenceTapeRNG(tape,Dict{String,Any}[];allow_axillary=true,
            calls=expected,axillary_calls=expected,context_provider=rng -> merge(
                (event_index=1,axis_id=1,time=0.5,gu_index_zero_based=0,
                 cycle_index_zero_based=0,test_cursor_zero_based=0,role_code=6),
                context_change))
    end
    function enter!(rng; lp=1,size=2,age=0.0)
        rng.axillary_scope = (; lateral_production_index=lp,whorl_slot=0,
            whorl_size=size,bearer_reference_age=age,query_reference_age=age,
            current_reference_age=1.0)
        rng
    end
    function caught(f)
        try
            f()
            nothing
        catch error
            error
        end
    end
    function parameters(;probability=.4)
        input = joinpath(pkgdir(AMAPSim),"test","fixtures","binomial_replay","input.fpa")
        p = AMAPSim.read_parameters(input)
        curve(value) = AMAPSim.ParameterCurve([0.0],[Float64(value)])
        lateral = only(p.lateral_productions)
        global_parameters = AMAPSim.ParameterGroup(merge(lateral.global_parameters.values,
            (; axillary_count=curve(2),axillary_probability=curve(probability))))
        lateral = AMAPSim.LateralProductionParameters(lateral.name,global_parameters,
            (AMAPSim.MarkovModel,lateral.branching_models[2:end]...),lateral.zones;organ_symbol=lateral.organ_symbol)
        return AMAPSim.AMAPSimParameters(p.source,p.initialization,p.axis,[lateral],p.legacy)
    end
    function artifact(root,record)
        Set(keys(record)) == Set(("path","sha256")) || throw(ArgumentError("invalid artifact record"))
        relative = record["path"]
        relative isa String && !isabspath(relative) && !occursin('\\',relative) ||
            throw(ArgumentError("artifact must be package-relative"))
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
        root = joinpath(pkgdir(AMAPSim),"test","fixtures","axillary_profile_replay")
        index_path = joinpath(root,"index.toml")
        bytes2hex(sha256(read(index_path))) ==
            "217397d5ab33030f55e1216a9a2b17686971d34eba8f4e4f30a7f2396d74d8f0" ||
            throw(ArgumentError("changed independent axillary index"))
        index = TOML.parsefile(index_path)
        for row in values(index["provenance"])
            row isa AbstractDict && artifact(pkgdir(AMAPSim),row)
        end
        case = only(index["cases"])
        paths = Dict(key=>artifact(root,case[key]) for key in
            ("input","tape","raw","capture_manifest","expected","record_raw",
             "record_capture_manifest","record_values","process_status","record_process_status"))
        return (;index,case,paths,expected=TOML.parsefile(paths["expected"]))
    end
end

@testitem "Axillary replay supplies Float32 Bernoulli decisions only in its declared scope" setup=[AxillaryProfileReplayFixtures] begin
    using Random
    using Distributions
    using .AxillaryProfileReplayFixtures: Replay,rng,enter!,rows,caught

    tape_rng = enter!(rng())
    @test AMAPSim.sample_bernoulli(tape_rng,.4) === true
    @test AMAPSim.sample_bernoulli(tape_rng,.4) === false
    @test tape_rng.cursor == tape_rng.law_cursor == 3
    @test [row["result"] for row in tape_rng.calls] == [1,0]
    @test [row["whorl_slot"] for row in tape_rng.calls] == [1,2]
    @test [row.value for row in tape_rng.draws] == [.25,.75]
    @test isempty(Replay.residence_calls(tape_rng))
    @test length(Replay.axillary_calls(tape_rng)) == 2
    @test tape_rng.active_call === nothing

    # These Float64 values differ, but both become the source's exact Float32
    # threshold. Strict source '<' therefore rejects both, rather than '<='.
    for value in (Float64(Float32(.4)),prevfloat(Float64(Float32(.4))))
        local threshold_rng = enter!(rng(tape=rows(values=(value,)));size=1)
        @test AMAPSim.sample_bernoulli(threshold_rng,.4) === false
        @test only(threshold_rng.calls)["result"] == 0
        @test threshold_rng.cursor == 2
    end

    untouched = rng()
    @test AMAPSim.sample_bernoulli(untouched,0.0) === false
    @test AMAPSim.sample_bernoulli(untouched,1.0) === true
    @test untouched.cursor == untouched.law_cursor == 1
    @test isempty(untouched.draws)
    @test caught(() -> rand(untouched,Bernoulli(.4))) isa Replay.ReplayHalt
    @test untouched.audit.report["status"] == "unsupported_call"
    @test untouched.cursor == 1
end

@testitem "Axillary replay follows the original slot loop and isolates successful candidate copies" setup=[AxillaryProfileReplayFixtures] begin
    import MultiScaleTreeGraph as MTG
    using .AxillaryProfileReplayFixtures: Replay,rng,enter!,parameters

    tape_rng = rng()
    p = parameters()
    topology = AMAPSim.build_initial_topology(;runtime_scaffold=false)
    topology.growth_unit[:PhysiologicalAge] = 1
    phytomer = topology.phytomer
    previous_state = AMAPSim.DelayedType1
    tape_rng.delayed_scope = (; parameters=p,axis=topology.axis,
        growth_unit=topology.growth_unit,state=(;vigor=(;reference_age=1.0)),lateral_index=1)
    emitted = Tuple{Int,Int}[]
    # A test item evaluates at module scope; the production callback instead
    # closes over function-local bearer/state values. Reproduce that scope.
    let phytomer=phytomer, previous_state=previous_state
        AMAPSim._foreach_emitted_axillary_slot!(tape_rng,only(p.lateral_productions),0.0) do slot,size
            @test MTG.symbol(phytomer) == :Phytomer # Actual captured bearer, independently of the tape.
            @test previous_state === AMAPSim.DelayedType1
            @test tape_rng.axillary_scope === nothing
            push!(emitted,(slot,size))
        end
    end
    @test emitted == [(1,2)]
    @test tape_rng.cursor == 3
    @test tape_rng.axillary_scope === nothing
    @test [row["whorl_slot"] for row in tape_rng.calls] == [1,2]

    # Earlier immediate or other deterministic emissions retain the original
    # loop without requiring a delayed observer scope or consuming the tape.
    for probability in (0.0,1.0)
        local deterministic_rng = rng()
        local deterministic_parameters = parameters(;probability)
        local slots = Tuple{Int,Int}[]
        AMAPSim._foreach_emitted_axillary_slot!(deterministic_rng,
            only(deterministic_parameters.lateral_productions),0.0) do slot,size
            push!(slots,(slot,size))
        end
        @test slots == (probability == 0 ? Tuple{Int,Int}[] : [(1,2),(2,2)])
        @test deterministic_rng.cursor == deterministic_rng.law_cursor == 1
        @test isempty(deterministic_rng.draws)
    end

    source = enter!(rng())
    first_candidate = copy(source)
    second_candidate = copy(source)
    @test AMAPSim.sample_bernoulli(first_candidate,.4) === true
    @test first_candidate.cursor == 2
    @test source.cursor == second_candidate.cursor == 1
    @test isempty(source.draws) && isempty(second_candidate.draws)
    @test source.axillary_scope.whorl_slot == 0
    @test AMAPSim.sample_bernoulli(second_candidate,.4) === true
    @test second_candidate.calls == first_candidate.calls
    empty!(first_candidate.calls)
    @test length(second_candidate.calls) == 1
    @test source.cursor == 1 # Discarding a successful candidate consumes no live stream.
end

@testitem "Axillary replay rejects changed probability, context, order, and unsupported requests before consumption" setup=[AxillaryProfileReplayFixtures] begin
    using Random
    using Distributions
    using .AxillaryProfileReplayFixtures: Replay,rng,enter!,rows,calls,caught

    for probability in (.5,.2)
        local tape_rng = enter!(rng())
        @test caught(() -> AMAPSim.sample_bernoulli(tape_rng,probability)) isa Replay.ReplayHalt
        @test tape_rng.audit.report["status"] == "unsupported_call"
        @test tape_rng.cursor == tape_rng.law_cursor == 1
        @test isempty(tape_rng.draws) && isempty(tape_rng.calls)
        @test tape_rng.active_call === nothing
    end
    for (change,path) in (((axis_id=2,),"axis_id"),((time=.6,),"time"))
        local tape_rng = enter!(rng(context_change=change))
        @test caught(() -> AMAPSim.sample_bernoulli(tape_rng,.4)) isa Replay.ReplayHalt
        @test tape_rng.audit.report["first_mismatch"]["path"] == "calls[1].$path"
        @test tape_rng.cursor == tape_rng.law_cursor == 1
        @test isempty(tape_rng.draws)
        first_stop = deepcopy(tape_rng.audit.report)
        @test caught(() -> AMAPSim.sample_bernoulli(tape_rng,.4)) isa Replay.ReplayHalt
        @test tape_rng.audit.report == first_stop
    end
    tape_rng = enter!(rng();lp=2)
    @test caught(() -> AMAPSim.sample_bernoulli(tape_rng,.4)) isa Replay.ReplayHalt
    @test tape_rng.audit.report["first_mismatch"]["path"] == "calls[1].lateral_production_index"
    @test tape_rng.cursor == 1
    for request in (tape_rng -> rand(tape_rng),tape_rng -> rand(tape_rng,Binomial(2,.4)))
        local tape_rng = enter!(rng())
        @test caught(() -> request(tape_rng)) isa Replay.ReplayHalt
        @test tape_rng.audit.report["status"] == "unsupported_call"
        @test tape_rng.cursor == 1
    end
    tape = rows(size=3)
    tape_rng = enter!(rng(tape=tape);size=3)
    AMAPSim.sample_bernoulli(tape_rng,.4)
    AMAPSim.sample_bernoulli(tape_rng,.4)
    @test caught(() -> AMAPSim.sample_bernoulli(tape_rng,.4)) isa Replay.ReplayHalt
    @test tape_rng.audit.report["status"] == "reference_boundary_reached"
    @test tape_rng.cursor == tape_rng.law_cursor == 3
    bad = calls()
    bad[2]["call_index"] = 1
    @test_throws ArgumentError rng(expected=bad)
    bad_tape = [merge(row,(;p=.5)) for row in rows()]
    @test_throws ArgumentError rng(tape=bad_tape)
end

@testitem "Axillary replay parsing is explicitly opt in and binds sixteen numeric columns" setup=[AxillaryProfileReplayFixtures] begin
    using .AxillaryProfileReplayFixtures: Replay,rows
    mktempdir() do directory
        path = joinpath(directory,"uniforms.txt")
        text = join((join(Tuple(row),' ') for row in rows()),'\n')*"\n"
        write(path,"# Independently declared numeric context\n\n"*text)
        @test Replay.read_tape(path;allow_axillary=true) == rows()
        @test_throws ArgumentError Replay.read_tape(path)
        write(path,replace(text,"0.25"=>"NaN"))
        @test_throws ArgumentError Replay.read_tape(path;allow_axillary=true)
        write(path,repeat(text,129))
        @test_throws ArgumentError Replay.read_tape(path;allow_axillary=true)
        write(path,text*"\0")
        @test_throws ArgumentError Replay.read_tape(path;allow_axillary=true)
    end
end

@testitem "Axillary callback observation fails closed outside the retained bearer contract" setup=[AxillaryProfileReplayFixtures] begin
    using .AxillaryProfileReplayFixtures: Replay,rng,parameters,caught
    p = parameters()
    topology = AMAPSim.build_initial_topology(;runtime_scaffold=false)
    topology.growth_unit[:PhysiologicalAge] = 1
    for mode in (:missing_capture,:wrong_axis,:wrong_delayed_state)
        local tape_rng = rng()
        local axis = mode == :wrong_axis ? AMAPSim.build_initial_topology().axis : topology.axis
        tape_rng.delayed_scope = (; parameters=p,axis,growth_unit=topology.growth_unit,
            state=(;vigor=(;reference_age=1.0)),lateral_index=1)
        local phytomer = topology.phytomer
        local previous_state = mode == :wrong_delayed_state ? AMAPSim.DelayedType2 : AMAPSim.DelayedType1
        local callback = mode == :missing_capture ? ((slot,size) -> nothing) :
            ((slot,size) -> (phytomer,previous_state))
        @test caught(() -> AMAPSim._foreach_emitted_axillary_slot!(callback,tape_rng,
            only(p.lateral_productions),0.0)) isa Replay.ReplayHalt
        @test tape_rng.audit.report["status"] == "unsupported_call"
        @test tape_rng.cursor == tape_rng.law_cursor == 1
        @test isempty(tape_rng.draws) && isempty(tape_rng.calls)
        @test tape_rng.axillary_scope === nothing
    end
end

@testitem "Authentic axillary fixture binds the complete source trace and the interleaved call partitions" setup=[AxillaryProfileReplayFixtures] begin
    using .AxillaryProfileReplayFixtures: Replay,reference
    data = reference()
    index,case,paths,expected = data.index,data.case,data.paths,data.expected
    @test index["schema_version"] == 1
    @test index["kind"] == "axillary_profile_reference"
    @test index["case_count"] == length(index["cases"]) == 1
    @test index["expected_data_origin"] == "native_cpp_axillary_profile_source"
    @test index["provenance"]["source_tree_sha256"] == "30459faa11d88eef06a09fb5cda7530f0b6b1a405de7f0373791e4a0983de273"
    @test index["provenance"]["column_count"] == 16
    @test case["id"] == "merisier_stage1"
    @test case["profile_completed"] === true
    @test case["event_count"] == length(expected["events"]) == 22
    @test case["uniform_count"] == length(expected["calls"]) == 38
    @test case["residence_count"] == length(expected["residences"]) == 34
    @test case["axillary_call_count"] == length(expected["axillary_calls"]) == 4
    @test case["raw"]["sha256"] == case["record_raw"]["sha256"]
    @test read(paths["raw"]) == read(paths["record_raw"])
    @test expected["provenance"]["input_sha256"] == case["input"]["sha256"] ==
        "cf316a3ecd559c69a8b8091b867386ad125c17818c4b3648d8314612d936742a"
    for (key,artifact_key) in (("raw_sha256","raw"),("record_raw_sha256","record_raw"),
        ("uniform_tape_sha256","tape"),("capture_manifest_sha256","capture_manifest"),
        ("record_capture_manifest_sha256","record_capture_manifest"))
        @test expected["provenance"][key] == case[artifact_key]["sha256"]
    end
    @test expected["terminal"]["stop_kind"] == "stage_complete"
    @test expected["terminal"]["process_exitcode"] == 1
    @test expected["terminal"]["harness_exitcode"] == 0
    @test expected["terminal"]["requested_stage_completed"] === true
    @test [row["call_index"] for row in expected["calls"]] == collect(1:38)
    @test filter(row -> row["call_kind"] == "residence",expected["calls"]) == expected["residences"]
    @test filter(row -> row["call_kind"] == "axillary_bernoulli",expected["calls"]) == expected["axillary_calls"]
    @test [row["call_index"] for row in expected["axillary_calls"]] == [28,29,32,33]
    @test [row["test_cursor_zero_based"] for row in expected["axillary_calls"]] == [11,10,9,8]
    @test [row["uniform_value"] for row in expected["axillary_calls"]] == [.625,.25,.625,.25]
    @test [row["result"] for row in expected["axillary_calls"]] == [0,1,0,1]
    @test all(row -> row["mechanism_source_code"] == 2 && row["lateral_production_index"] == 1 &&
        row["whorl_slot"] == row["whorl_size"] == 1 && row["bearer_reference_age"] ==
        row["query_reference_age"] == 0 && row["current_reference_age"] == 1,
        expected["axillary_calls"])
    tape = Replay.read_tape(paths["tape"];allow_axillary=true)
    @test length(tape) == 38
    for (row,call) in zip(tape,expected["calls"])
        for key in (Replay.TAPE_FIELDS[1:12]...,Replay.AXILLARY_FIELDS...)
            @test getproperty(row,key) == call[string(key)]
        end
        @test row.value == call["uniform_value"]
    end
    @test_throws ArgumentError Replay.read_tape(paths["tape"])
    @test_throws ArgumentError Replay.checked_reference(expected)
    @test length(expected["branches"]) == 11
    @test length(expected["axes"]) == 12
    delayed = filter(row -> row["mechanism"] == "delayed_type_1",expected["branches"])
    @test [row["bearer_test_index"] for row in delayed] == [11,9]
    @test [row["birth_time"] for row in delayed] == [1.0,1.0]
    @test sum(row["realized_count"] for row in expected["axes"]) == 22
    @test sum(row["test_count"] for row in expected["axes"]) == 22
    @test sum(row["growth_unit_count"] for row in expected["axes"]) == 10
end

@testitem "Authentic Merisier replay matches stage one with the source axillary decisions" setup=[AxillaryProfileReplayFixtures] begin
    using .AxillaryProfileReplayFixtures: Replay,reference
    data = reference()
    paths,expected = data.paths,data.expected
    report = Replay.replay_residence_profile(paths["input"],paths["tape"],expected;allow_axillary=true)
    @test report["status"] == "bounded_stage_matched"
    @test report["stop_kind"] == "requested_stage_reached"
    @test report["requested_stage_completed"] === true
    @test report["completed"] === false
    @test report["global_parity_claim"] === false
    @test !haskey(report,"first_mismatch")
    @test report["processed_event_count"] == report["matched_event_prefix"] == 22
    @test report["last_processed_event_time"] == expected["events"][22]["time"] == 0.030100010001000096
    @test report["consumed_uniform_count"] == report["provided_uniform_count"] == 38
    @test report["matched_call_prefix"] == length(report["calls"]) == 38
    @test report["matched_residence_prefix"] == length(report["residences"]) == 34
    @test report["matched_axillary_prefix"] == length(report["axillary_calls"]) == 4
    @test [row["result"] for row in report["axillary_calls"]] == [0,1,0,1]
    @test [row["test_cursor_zero_based"] for row in report["axillary_calls"]] == [11,10,9,8]
    @test [row["axis_id"] for row in report["axillary_calls"]] == [1,1,1,1]
    @test [row["current_reference_age"] for row in report["axillary_calls"]] == [1,1,1,1]
    for (actual,source) in zip(report["calls"],expected["calls"])
        for key in (string.(Replay.CONTEXT_FIELDS)...,"call_index","call_kind","law_code",
            "n","p","d","trial_index","query_reference_age","current_reference_age",
            "result","uniform_count","uniform_value",string.(Replay.AXILLARY_FIELDS)...)
            @test actual[key] == source[key]
        end
        if source["call_kind"] == "axillary_bernoulli"
            @test actual["mechanism_source_code"] == source["mechanism_source_code"] == 2
            @test actual["bearer_reference_age"] == source["bearer_reference_age"] == 0
        end
    end
    @test report["comparison_scope"] == "stage1_residences_delayed_axillary_and_sequential_events_without_geometry"
end

@testitem "Authentic axillary replay stops at the first changed context or result without feeding it back" setup=[AxillaryProfileReplayFixtures] begin
    using .AxillaryProfileReplayFixtures: Replay,reference
    data = reference()
    paths,expected = data.paths,data.expected
    for (field,value) in (("bearer_reference_age",1),("query_reference_age",1),("current_reference_age",2))
        local changed = deepcopy(expected)
        for partition in ("calls","axillary_calls")
            only(filter(row -> row["call_index"] == 28,changed[partition]))[field] = value
        end
        local report = Replay.replay_residence_profile(paths["input"],paths["tape"],changed;allow_axillary=true)
        @test report["status"] == "first_divergence"
        @test report["stop_kind"] == "axillary_context_divergence"
        @test report["first_mismatch"]["path"] == "calls[28].$field"
        @test report["processed_event_count"] == report["matched_event_prefix"] == 20
        @test report["consumed_uniform_count"] == report["matched_call_prefix"] == 27
        @test report["matched_residence_prefix"] == 27
        @test report["matched_axillary_prefix"] == 0
        @test report["requested_stage_completed"] === false
    end
    changed = deepcopy(expected)
    for partition in ("calls","axillary_calls")
        only(filter(row -> row["call_index"] == 28,changed[partition]))["result"] = 1
    end
    report = Replay.replay_residence_profile(paths["input"],paths["tape"],changed;allow_axillary=true)
    @test report["status"] == "first_divergence"
    @test report["stop_kind"] == "axillary_result_divergence"
    @test report["first_mismatch"]["path"] == "calls[28].result"
    @test report["first_mismatch"]["expected"] == 1
    @test report["first_mismatch"]["observed"] == 0
    @test report["processed_event_count"] == 20
    @test report["consumed_uniform_count"] == 28
    @test report["matched_call_prefix"] == report["matched_residence_prefix"] == 27
    @test report["matched_axillary_prefix"] == 0

    # A successful axillary decision invokes real child initialization. Its
    # next residence is source call30, not residence index30; reject its altered
    # age before the child sampler can consume another uniform.
    changed = deepcopy(expected)
    for partition in ("calls","residences")
        only(filter(row -> row["call_index"] == 30,changed[partition]))["query_reference_age"] = 237
    end
    report = Replay.replay_residence_profile(paths["input"],paths["tape"],changed;allow_axillary=true)
    @test report["status"] == "first_divergence"
    @test report["stop_kind"] == "residence_context_divergence"
    @test report["first_mismatch"]["path"] == "calls[30].query_reference_age"
    @test report["processed_event_count"] == 20
    @test report["consumed_uniform_count"] == report["matched_call_prefix"] == 29
    @test report["matched_residence_prefix"] == 27
    @test report["matched_axillary_prefix"] == 2
end
