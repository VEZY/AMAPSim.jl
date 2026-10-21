@testmodule RauhExtendedReplayFixtures begin
    using AMAPSim
    using SHA
    using TOML
    include(joinpath(pkgdir(AMAPSim),"dev","residence_profile_replay.jl"))
    const Replay = AMAPSimResidenceProfileReplay
    function rows(count)
        [(event_index=0,axis_id=1,time=0.0,gu_index_zero_based=-1,cycle_index_zero_based=-1,
          test_cursor_zero_based=-1,role_code=4,law_code=3,n=-1.0,p=1.0,d=0,trial_index=1,
          value=(.125,.625,.25,.75)[mod1(index,4)],lateral_production_index=0,whorl_slot=0,
          whorl_size=0,probability_0=0.0,probability_1=0.0,probability_2=0.0,categorical_old_state=-1)
         for index in 1:count]
    end
    function calls(tape)
        [merge(Dict{String,Any}(string(key)=>value for (key,value) in pairs(row)),
            Dict{String,Any}("call_index"=>index,"call_kind"=>"residence",
                "query_reference_age"=>0.0,"current_reference_age"=>0.0,
                "result"=>0,"uniform_count"=>1,"uniform_value"=>row.value))
         for (index,row) in enumerate(tape)]
    end
    function rng(tape;max_uniforms=512)
        expected = calls(tape)
        Replay.ResidenceTapeRNG(tape,expected;allow_axillary=true,allow_rauh=true,max_uniforms,
            calls=expected,axillary_calls=Dict{String,Any}[],binomial_calls=Dict{String,Any}[],
            context_provider=rng -> (event_index=0,axis_id=1,time=0.0,
                gu_index_zero_based=-1,cycle_index_zero_based=-1,test_cursor_zero_based=-1,role_code=4))
    end
    function header()
        Dict{String,Any}("schema_version"=>1,"requested_stage"=>2,
            "provenance"=>Dict{String,Any}("expected_data_origin"=>"native_cpp_rauh_stage2_extended_profile_source",
                "uniform_capacity"=>512,"event_capacity"=>512),
            "terminal"=>Dict{String,Any}("requested_stage"=>2,"requested_stage_completed"=>false,"capacity"=>512),
            "events"=>Dict{String,Any}[],"branches"=>Dict{String,Any}[],"calls"=>Dict{String,Any}[],
            "residences"=>Dict{String,Any}[],"axillary_calls"=>Dict{String,Any}[],"binomial_calls"=>Dict{String,Any}[])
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
        fixtures = joinpath(pkgdir(AMAPSim),"test","fixtures")
        root = joinpath(fixtures,"rauh_stage2_extended_profile_replay")
        index_path = joinpath(root,"index.toml")
        bytes2hex(sha256(read(index_path))) ==
            "7eb78dc696f1f9bcb3664c9111192bbecdf0216574934acaa70124d6fe0d7cfa" ||
            throw(ArgumentError("changed independent extended Rauh index"))
        index = TOML.parsefile(index_path)
        for record in values(index["provenance"])
            record isa AbstractDict && artifact(pkgdir(AMAPSim),record)
        end
        case = only(index["cases"])
        paths = Dict(key=>artifact(root,case[key]) for key in
            ("input","tape","expected","raw","record_raw","capture_manifest",
             "record_capture_manifest","record_values","process_status","record_process_status"))
        old_root = joinpath(fixtures,"rauh_stage2_profile_replay")
        old_index_path = joinpath(old_root,"index.toml")
        bytes2hex(sha256(read(old_index_path))) ==
            "84ec2e5e1acea218d3e9c919a98bcbaa1193f9aca4f296aa3e7988410111c54a" ||
            throw(ArgumentError("changed previous256-uniform fixture"))
        old_case = only(TOML.parsefile(old_index_path)["cases"])
        old_raw_path = artifact(old_root,old_case["raw"])
        old_expected_path = artifact(old_root,old_case["expected"])
        return (;index,case,paths,expected=TOML.parsefile(paths["expected"]),
            old_raw_path,old_expected=TOML.parsefile(old_expected_path))
    end

    # A three-call kernel fragment straddles the old bound. The actual FPA and
    # authored parent/constructor states produce queries72,75,76. Only local
    # call ordinals are rebased; no preceding event history is simulated.
    function continuation(data;tamper_query=false)
        tape = Replay.read_tape(data.paths["tape"];allow_axillary=true,allow_rauh=true,max_uniforms=512)
        expected = deepcopy(data.expected["calls"][255:257])
        for (index,row) in enumerate(expected)
            row["call_index"] = index
        end
        tamper_query && (expected[3]["query_reference_age"] = 77)
        actor = Ref(16)
        context_provider = rng -> (event_index=162,axis_id=actor[],time=1.3600000000000003,
            gu_index_zero_based=actor[] == 16 ? 0 : -1,
            cycle_index_zero_based=actor[] == 16 ? 0 : -1,
            test_cursor_zero_based=actor[] == 16 ? 8 : -1,role_code=rng.role_code)
        tape_rng = Replay.ResidenceTapeRNG(tape[255:257],expected;allow_axillary=true,
            allow_rauh=true,max_uniforms=512,calls=expected,axillary_calls=Dict{String,Any}[],
            binomial_calls=Dict{String,Any}[],context_provider)
        parameters = AMAPSim.read_parameters(data.paths["input"])
        parent,child,error = nothing,nothing,nothing
        try
            parent = AMAPSim.advance_vigor(tape_rng,parameters,AMAPSim.VigorState(71.0,71.0,1))
            actor[] = 98
            child = AMAPSim._legacy_initial_vigor(tape_rng,parameters,76)
        catch caught
            caught isa Replay.ReplayHalt || rethrow()
            error = caught
        end
        return (;rng=tape_rng,parent,child,error)
    end
end

@testitem "Extended Rauh capacity requires its explicit stage two origin and source budgets" setup=[RauhExtendedReplayFixtures] begin
    using .RauhExtendedReplayFixtures: Replay,header
    reference = header()
    @test Replay.checked_reference(reference;requested_stage=2,allow_axillary=true,
        allow_rauh=true,max_uniforms=512) == reference
    @test_throws ArgumentError Replay.checked_reference(reference;requested_stage=2,allow_axillary=true,allow_rauh=true)
    @test_throws ArgumentError Replay.checked_reference(reference;requested_stage=1,allow_axillary=true,allow_rauh=true,max_uniforms=512)
    @test_throws ArgumentError Replay.checked_reference(reference;requested_stage=2,allow_axillary=true,max_uniforms=512)
    @test_throws ArgumentError Replay.checked_reference(reference;requested_stage=2,
        allow_axillary=true,allow_interpolated=true,allow_categorical=true,max_uniforms=512)
    for capacity in (0,255,257,511,513,1024,true,512.0)
        @test_throws ArgumentError Replay.checked_reference(reference;requested_stage=2,
            allow_axillary=true,allow_rauh=true,max_uniforms=capacity)
    end
    old_origin = deepcopy(reference)
    old_origin["provenance"]["expected_data_origin"] = "native_cpp_rauh_stage2_profile_source"
    old_origin["provenance"]["uniform_capacity"] = 256
    old_origin["terminal"]["capacity"] = 256
    @test Replay.checked_reference(old_origin;requested_stage=2,allow_axillary=true,allow_rauh=true) == old_origin
    @test_throws ArgumentError Replay.checked_reference(old_origin;requested_stage=2,
        allow_axillary=true,allow_rauh=true,max_uniforms=512)
    for (key,value) in (("uniform_capacity",256),("event_capacity",256),("uniform_capacity",true))
        local changed = deepcopy(reference)
        changed["provenance"][key] = value
        @test_throws ArgumentError Replay.checked_reference(changed;requested_stage=2,
            allow_axillary=true,allow_rauh=true,max_uniforms=512)
    end
    missing_budget = deepcopy(reference)
    delete!(missing_budget["provenance"],"uniform_capacity")
    @test_throws ArgumentError Replay.checked_reference(missing_budget;requested_stage=2,
        allow_axillary=true,allow_rauh=true,max_uniforms=512)
    for change in (("capacity",256),("uniform_count",513),("uniform_count",true))
        local changed = deepcopy(reference)
        changed["terminal"][change[1]] = change[2]
        @test_throws ArgumentError Replay.checked_reference(changed;requested_stage=2,
            allow_axillary=true,allow_rauh=true,max_uniforms=512)
    end
end

@testitem "Extended Rauh constructor and transactional copies retain only the reviewed capacity" setup=[RauhExtendedReplayFixtures] begin
    using .RauhExtendedReplayFixtures: Replay,rows,rng
    tape = rows(512)
    @test_throws ArgumentError rng(tape;max_uniforms=256)
    @test_throws ArgumentError rng(rows(513))
    source = rng(tape)
    @test source.max_uniforms == 512
    source.role_code = 4
    source.current_reference_age = 0.0
    source.query_reference_age = 0.0
    # A small sampler loop crosses the old capacity without running a plant.
    @test all(AMAPSim._sample_legacy_shifted_count(source,-1.0,1.0,0;
        policy=AMAPSim.StandardSampling()) == 0 for _ in 1:257)
    @test source.cursor == source.law_cursor == 258
    @test length(source.calls) == length(source.draws) == 257
    candidate = copy(source)
    @test candidate.max_uniforms == source.max_uniforms == 512
    @test AMAPSim._sample_legacy_shifted_count(candidate,-1.0,1.0,0;policy=AMAPSim.StandardSampling()) == 0
    @test candidate.cursor == 259 && source.cursor == 258
    @test length(candidate.calls) == 258 && length(source.calls) == 257
    @test rng(rows(256);max_uniforms=256).max_uniforms == 256
end

@testitem "Extended Rauh tape text and row bounds remain finite while earlier readers stay at256" setup=[RauhExtendedReplayFixtures] begin
    using .RauhExtendedReplayFixtures: Replay,rows
    mktempdir() do directory
        local path = joinpath(directory,"tape.txt")
        local tape = rows(512)
        write(path,join((join(Tuple(row),' ') for row in tape),'\n')*"\n")
        @test Replay.read_tape(path;allow_axillary=true,allow_rauh=true,max_uniforms=512) == tape
        @test_throws ArgumentError Replay.read_tape(path;allow_axillary=true,allow_rauh=true)
        @test_throws ArgumentError Replay.read_tape(path;allow_axillary=true,allow_interpolated=true,
            allow_categorical=true,max_uniforms=512)
        write(path,join((join(Tuple(row),' ') for row in rows(513)),'\n'))
        @test_throws ArgumentError Replay.read_tape(path;allow_axillary=true,allow_rauh=true,max_uniforms=512)
        local one_row = join(Tuple(first(tape)),' ')*"\n"
        write(path,"#"*repeat("x",70000)*"\n"*one_row)
        @test_throws ArgumentError Replay.read_tape(path;allow_axillary=true,allow_rauh=true)
        @test Replay.read_tape(path;allow_axillary=true,allow_rauh=true,max_uniforms=512) == tape[1:1]
        write(path,"#"*repeat("x",131072)*"\n"*one_row)
        @test_throws ArgumentError Replay.read_tape(path;allow_axillary=true,allow_rauh=true,max_uniforms=512)
        write(path,"#\0\n"*one_row)
        @test_throws ArgumentError Replay.read_tape(path;allow_axillary=true,allow_rauh=true,max_uniforms=512)
    end
end

@testitem "Independent extended Rauh source retains the previous raw prefix and reaches its own stage boundary" setup=[RauhExtendedReplayFixtures] begin
    using SHA
    using .RauhExtendedReplayFixtures: Replay,reference
    data = reference()
    expected,case = data.expected,data.case
    @test data.index["kind"] == "rauh_stage2_extended_profile_reference"
    @test data.index["status"] == "cpp_stage_complete_no_julia_acceptance_implied"
    @test data.index["expected_data_origin"] == expected["provenance"]["expected_data_origin"] ==
        "native_cpp_rauh_stage2_extended_profile_source"
    @test expected["provenance"]["uniform_capacity"] == expected["provenance"]["event_capacity"] == 512
    @test case["id"] == "rauh_stage2"
    @test expected["provenance"]["input_sha256"] == case["input"]["sha256"] ==
        "d6579b1543f80fe5be360996e776699c2397776dca85a3a574a3e0d7e903ff56"
    @test expected["provenance"]["uniform_tape_sha256"] == case["tape"]["sha256"]
    @test expected["provenance"]["raw_sha256"] == case["raw"]["sha256"]
    @test read(data.paths["raw"]) == read(data.paths["record_raw"])
    prefix = expected["provenance"]["previous_256_uniform_reference"]
    raw,old_raw = read(data.paths["raw"]),read(data.old_raw_path)
    prefix_bytes = prefix["compared_prefix_bytes"]
    @test prefix["exact_raw_prefix_preserved"] === true
    @test prefix["excluded_previous_record"] == "endpoint_terminal:uniform_budget:256"
    @test bytes2hex(sha256(old_raw)) == prefix["previous_raw_sha256"]
    @test 0 < prefix_bytes < length(old_raw) < length(raw)
    @test raw[1:prefix_bytes] == old_raw[1:prefix_bytes]
    @test bytes2hex(sha256(raw[1:prefix_bytes])) == prefix["compared_prefix_sha256"]
    @test expected["calls"][1:256] == data.old_expected["calls"]
    # Full-stage extraction normalizes record metadata; shared fields in the
    # earlier partial projection retain their independently observed values.
    for key in ("events","branches")
        @test all(all(old[field] == current[field] for field in intersect(keys(old),keys(current)))
            for (old,current) in zip(data.old_expected[key],expected[key]))
    end
    @test expected["terminal"]["requested_stage_completed"] === true
    @test expected["terminal"]["profile_completed"] === true
    @test expected["terminal"]["stop_kind"] == "stage_complete"
    @test expected["terminal"]["process_exitcode"] == 1
    @test expected["terminal"]["harness_exitcode"] == 0
    @test !haskey(expected,"pending_event") && !haskey(expected,"pending_residence")
    @test length(expected["events"]) == case["event_count"] == 219
    @test expected["growth_event_count"] == case["growth_event_count"] == 207
    @test count(row -> haskey(row,"pruning_event"),expected["events"]) == case["pruning_event_count"] == 12
    @test length(expected["branches"]) == case["branch_count"] == 161
    @test length(expected["axes"]) == case["final_axis_count"] == 150
    @test length(expected["calls"]) == case["uniform_count"] == 414
    @test length(expected["residences"]) == case["residence_count"] == 409
    @test length(expected["binomial_calls"]) == case["binomial_call_count"] == 5
    @test filter(row -> row["role_code"] in (4,5),expected["calls"]) == expected["residences"]
    @test filter(row -> row["role_code"] == 8,expected["calls"]) == expected["binomial_calls"]
    @test isempty(expected["axillary_calls"]) && !haskey(expected,"categorical_calls")
    @test length(expected["binomial_deterministic"]) == case["binomial_deterministic_count"] == 80
    @test length(expected["categorical_deterministic"]) == case["categorical_deterministic_count"] == 100
    @test (expected["calls"][257]["axis_id"],expected["calls"][257]["role_code"],
        expected["calls"][257]["query_reference_age"],expected["calls"][257]["current_reference_age"]) == (98,5,76,75)
    tape = Replay.read_tape(data.paths["tape"];allow_axillary=true,allow_rauh=true,max_uniforms=512)
    @test length(tape) == 414
    @test_throws ArgumentError Replay.read_tape(data.paths["tape"];allow_axillary=true,allow_rauh=true)
    @test Replay.checked_reference(expected;requested_stage=2,allow_axillary=true,allow_rauh=true,max_uniforms=512) == expected
    @test_throws ArgumentError Replay.checked_reference(expected;requested_stage=2,allow_axillary=true,allow_rauh=true)
end

@testitem "Actual Rauh vigor kernels cross source calls255 through257 and reject a changed query before the third draw" setup=[RauhExtendedReplayFixtures] begin
    using .RauhExtendedReplayFixtures: reference,continuation
    data = reference()
    measured = continuation(data)
    @test measured.error === nothing
    @test measured.parent.reference_age == 71 && measured.parent.next_reference_age == 72
    @test measured.child.reference_age == 75 && measured.child.next_reference_age == 76
    @test measured.rng.max_uniforms == 512
    @test measured.rng.cursor == measured.rng.law_cursor == 4
    @test length(measured.rng.draws) == length(measured.rng.calls) == 3
    @test [row.value for row in measured.rng.draws] == [.125,.625,.25]
    @test [row["axis_id"] for row in measured.rng.calls] == [16,98,98]
    @test [row["role_code"] for row in measured.rng.calls] == [5,4,5]
    @test [row["query_reference_age"] for row in measured.rng.calls] == [72,75,76]
    @test measured.rng.audit.report === nothing
    guarded = continuation(data;tamper_query=true)
    @test guarded.error !== nothing
    @test guarded.rng.audit.report["status"] == "first_divergence"
    @test guarded.rng.audit.report["first_mismatch"]["path"] == "calls[3].query_reference_age"
    @test guarded.rng.audit.report["first_mismatch"]["expected"] == 77
    @test guarded.rng.audit.report["first_mismatch"]["observed"] == 76
    @test guarded.rng.cursor == guarded.rng.law_cursor == 3
    @test length(guarded.rng.draws) == length(guarded.rng.calls) == 2
end
