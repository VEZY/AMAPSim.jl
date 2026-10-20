@testmodule Stage2ProfileReplayFixtures begin
    using AMAPSim
    using SHA
    using TOML
    include(joinpath(pkgdir(AMAPSim),"dev","residence_profile_replay.jl"))
    const Replay = AMAPSimResidenceProfileReplay
    const STAGE2_INDEX_SHA = "a249f230faf94af52c8ab3bf8c83a0645850c6e315ab5409a5086b4f9c2ab073"

    # Authored protocol headers exercise admission only. They are not botanical
    # references and are never passed to a model build in the tests below.
    function protocol_header()
        Dict{String,Any}("schema_version"=>1,"requested_stage"=>2,
            "provenance"=>Dict{String,Any}("expected_data_origin"=>"native_cpp_stage2_profile_source"),
            "terminal"=>Dict{String,Any}("requested_stage"=>2,
                "requested_stage_completed"=>false,"stop_kind"=>"unsupported_random"),
            "events"=>Dict{String,Any}[],"branches"=>Dict{String,Any}[],
            "residences"=>Dict{String,Any}[],"axillary_calls"=>Dict{String,Any}[],
            "calls"=>Dict{String,Any}[])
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
    function retained_reference(group,index_sha,profile)
        root = joinpath(pkgdir(AMAPSim),"test","fixtures",group)
        index_path = joinpath(root,"index.toml")
        bytes2hex(sha256(read(index_path))) == index_sha ||
            throw(ArgumentError("changed independent replay index"))
        index = TOML.parsefile(index_path)
        for record in values(index["provenance"])
            record isa AbstractDict && artifact(pkgdir(AMAPSim),record)
        end
        case = only(filter(row -> row["profile"] == profile,index["cases"]))
        # Later profiles can retain a separate observer build without changing
        # the already published producer chain of the earlier profile.
        for record in values(get(case,"provenance",Dict{String,Any}()))
            record isa AbstractDict && artifact(pkgdir(AMAPSim),record)
        end
        paths = Dict(key=>artifact(root,case[key]) for key in
            ("input","tape","expected","raw","record_raw","capture_manifest",
             "record_capture_manifest","record_values","process_status","record_process_status"))
        return (;index,case,paths,expected=TOML.parsefile(paths["expected"]))
    end
    stage2_reference(profile) = retained_reference("stage2_profile_replay",STAGE2_INDEX_SHA,profile)
end

@testitem "Authentic Merisier stage-two source retains pruning dispatches and lifetime-safe identities" setup=[Stage2ProfileReplayFixtures] begin
    using .Stage2ProfileReplayFixtures: Replay,stage2_reference
    data = stage2_reference("merisier")
    index,case,paths,expected = data.index,data.case,data.paths,data.expected
    @test index["case_count"] == length(index["cases"]) == 2
    @test case["id"] == "merisier_stage2_prefix"
    @test case["requested_stage"] == expected["requested_stage"] == expected["terminal"]["requested_stage"] == 2
    @test case["profile_completed"] === false
    @test case["event_count"] == length(expected["events"]) == 101
    @test case["growth_event_count"] == count(row -> !haskey(row,"pruning_event"),expected["events"]) == 92
    @test case["pruning_event_count"] == count(row -> haskey(row,"pruning_event"),expected["events"]) == 9
    @test case["uniform_count"] == length(expected["calls"]) == 126
    @test length(expected["residences"]) == 122
    @test length(expected["axillary_calls"]) == 4
    @test case["raw"]["sha256"] == case["record_raw"]["sha256"]
    @test read(paths["raw"]) == read(paths["record_raw"])
    @test case["input"]["sha256"] == expected["provenance"]["input_sha256"] ==
        "cf316a3ecd559c69a8b8091b867386ad125c17818c4b3648d8314612d936742a"
    @test case["provenance"]["scope"] == "per_case_lifetime_safe_observer_build"
    @test case["provenance"]["source_tree_sha256"] == index["provenance"]["source_tree_sha256"]
    @test case["provenance"]["binary_sha256"] != index["provenance"]["binary_sha256"]
    @test case["provenance"]["extractor"]["sha256"] == expected["provenance"]["extractor_sha256"]
    for (key,artifact_key) in (("raw_sha256","raw"),("record_raw_sha256","record_raw"),
        ("uniform_tape_sha256","tape"),("capture_manifest_sha256","capture_manifest"),
        ("record_capture_manifest_sha256","record_capture_manifest"))
        @test expected["provenance"][key] == case[artifact_key]["sha256"]
    end
    @test expected["terminal"]["stop_kind"] == "unsupported_random"
    @test expected["terminal"]["profile_completed"] === false
    @test expected["terminal"]["requested_stage_completed"] === false
    @test expected["terminal"]["process_exitcode"] == 88
    @test expected["terminal"]["harness_exitcode"] == 0
    @test expected["terminal"]["capture_growth_event_count"] == 92
    @test expected["terminal"]["closed_dispatch_count"] == expected["terminal"]["event_count"] == 101
    @test expected["terminal"]["uniform_count"] == 126
    @test expected["terminal"]["law"] == "axillary_bernoulli_out_of_scope"
    @test expected["terminal"]["p"] == 0.39933332800865173
    @test expected["terminal"]["mechanism_source_code"] == 2
    @test expected["terminal"]["role_code"] == 6
    @test expected["terminal"]["gu_index_zero_based"] == 1
    @test expected["terminal"]["cycle_index_zero_based"] == 0
    @test expected["terminal"]["test_cursor_zero_based"] == 12
    @test expected["terminal"]["lateral_production_index"] == expected["terminal"]["whorl_slot"] == expected["terminal"]["whorl_size"] == 1
    @test expected["pending_event"]["event_index"] == 102
    @test expected["pending_event"]["axis_id"] == 1
    @test expected["pending_event"]["time"] == 1.0349999999999993
    @test [row["event_index"] for row in expected["events"]] == collect(1:101)
    @test [row["axis_id"] for row in expected["branches"]] == collect(2:41)
    @test [row["call_index"] for row in expected["calls"]] == collect(1:126)
    @test filter(row -> row["call_kind"] == "residence",expected["calls"]) == expected["residences"]
    @test filter(row -> row["call_kind"] == "axillary_bernoulli",expected["calls"]) == expected["axillary_calls"]
    pruning = filter(row -> haskey(row,"pruning_event"),expected["events"])
    @test [row["event_index"] for row in pruning] == [35,42,49,56,63,70,77,84,91]
    @test all(row -> row["pruning_event"] == "total_pruning" &&
        row["pruning_action"] == "total_axis_pruning",pruning)
    tape = Replay.read_tape(paths["tape"];allow_axillary=true)
    @test length(tape) == 126
    for (row,call) in zip(tape,expected["calls"])
        for key in (Replay.TAPE_FIELDS[1:12]...,Replay.AXILLARY_FIELDS...)
            @test getproperty(row,key) == call[string(key)]
        end
        @test row.value == call["uniform_value"]
    end
    @test Replay.checked_reference(expected;requested_stage=2,allow_axillary=true) == expected
end

@testitem "Stage two admission requires explicit matching source and terminal horizons" setup=[Stage2ProfileReplayFixtures] begin
    using .Stage2ProfileReplayFixtures: Replay,protocol_header
    header = protocol_header()
    @test Replay.checked_reference(header;requested_stage=2,allow_axillary=true) == header
    @test_throws ArgumentError Replay.checked_reference(header)
    @test_throws ArgumentError Replay.checked_reference(header;requested_stage=2)
    @test_throws ArgumentError Replay.checked_reference(header;requested_stage=1,allow_axillary=true)
    for value in (0,1,3,true,2.0)
        local changed = deepcopy(header)
        changed["requested_stage"] = value
        @test_throws ArgumentError Replay.checked_reference(changed;requested_stage=2,allow_axillary=true)
    end
    changed = deepcopy(header)
    delete!(changed,"requested_stage")
    @test_throws ArgumentError Replay.checked_reference(changed;requested_stage=2,allow_axillary=true)
    for value in (0,1,3,true,2.0,nothing)
        local changed = deepcopy(header)
        if value === nothing
            delete!(changed["terminal"],"requested_stage")
        else
            changed["terminal"]["requested_stage"] = value
        end
        @test_throws ArgumentError Replay.checked_reference(changed;requested_stage=2,allow_axillary=true)
    end
    for origin in ("native_cpp_axillary_profile_source","native_cpp_negative_endpoint_profile_source",
        "independent_cpp_observation","authored_synthetic")
        local changed = deepcopy(header)
        changed["provenance"]["expected_data_origin"] = origin
        @test_throws ArgumentError Replay.checked_reference(changed;requested_stage=2,allow_axillary=true)
    end
    # Old stage-one prefixes did not always carry a terminal horizon. Keep this
    # declared compatibility while refusing to reuse them for stage two.
    old_header = deepcopy(header)
    old_header["requested_stage"] = 1
    old_header["provenance"]["expected_data_origin"] = "native_cpp_negative_endpoint_profile_source"
    delete!(old_header["terminal"],"requested_stage")
    @test Replay.checked_reference(old_header) == old_header
    @test_throws ArgumentError Replay.checked_reference(old_header;requested_stage=2,allow_axillary=true)
end

@testitem "Stage two rejects invalid requests before reading inputs or initializing a model" setup=[Stage2ProfileReplayFixtures] begin
    using .Stage2ProfileReplayFixtures: Replay,protocol_header,caught
    mktempdir() do directory
        input = joinpath(directory,"must-not-be-read.fpa")
        tape = joinpath(directory,"must-not-be-read.txt")
        for (stage,error_type) in ((0,ArgumentError),(3,ArgumentError),(-1,DomainError),
            (true,ArgumentError),(2.0,ArgumentError),(big(typemax(Int))+1,ArgumentError))
            @test caught(() -> Replay.replay_residence_profile(input,tape,protocol_header();
                stage,allow_axillary=true)) isa error_type
        end
        for budget in (0,513,true)
            @test_throws ArgumentError Replay.replay_residence_profile(input,tape,protocol_header();
                stage=2,max_events=budget,allow_axillary=true)
        end
        changed = protocol_header()
        changed["requested_stage"] = 1
        error = caught(() -> Replay.replay_residence_profile(input,tape,changed;
            stage=2,allow_axillary=true))
        @test error isa ArgumentError
        @test occursin("independent C++ horizon",sprint(showerror,error))
        changed = protocol_header()
        changed["terminal"]["requested_stage"] = 1
        error = caught(() -> Replay.replay_residence_profile(input,tape,changed;
            stage=2,allow_axillary=true))
        @test error isa ArgumentError
        @test occursin("terminal stage",sprint(showerror,error))
        @test !ispath(input) && !ispath(tape)
    end
end

@testitem "Stage two retains the existing finite sixteen-column tape budget" setup=[Stage2ProfileReplayFixtures] begin
    using .Stage2ProfileReplayFixtures: Replay
    mktempdir() do directory
        path = joinpath(directory,"uniforms.txt")
        # Initialization endpoint residence, not an additional random law.
        row = "0 1 0 -1 -1 -1 4 3 -1 1 0 1 .25 0 0 0\n"
        write(path,repeat(row,256))
        @test length(Replay.read_tape(path;allow_axillary=true)) == 256
        write(path,repeat(row,257))
        @test_throws ArgumentError Replay.read_tape(path;allow_axillary=true)
        write(path,replace(row," 4 3 -1 1 "=>" 4 3 -1 .5 "))
        @test_throws ArgumentError Replay.read_tape(path;allow_axillary=true)
        write(path,replace(row," 4 3 -1 1 "=>" 6 2 1 .5 "))
        @test_throws ArgumentError Replay.read_tape(path;allow_axillary=true)
    end
end

@testitem "Stage two admission preserves the two completed historical stage-one replay modes" setup=[Stage2ProfileReplayFixtures] begin
    using .Stage2ProfileReplayFixtures: Replay,retained_reference
    rauh = retained_reference("lateral_birth_replay",
        "53554c0fd19f93ba719f3e8947cfa06f28255286ea4640b77471c4688603e3ad","rauh")
    # No stage or axillary keyword: retain both original defaults for Rauh.
    report = Replay.replay_residence_profile(rauh.paths["input"],rauh.paths["tape"],rauh.expected)
    @test report["status"] == "bounded_stage_matched"
    @test report["stop_kind"] == "requested_stage_reached"
    @test report["requested_stage"] == 1
    @test report["requested_stage_completed"] === true
    @test report["processed_event_count"] == report["matched_event_prefix"] == 29
    @test report["consumed_uniform_count"] == report["provided_uniform_count"] == 73
    @test report["matched_residence_prefix"] == 73
    @test !haskey(report,"matched_axillary_prefix")
    @test !haskey(report,"first_mismatch")
    @test report["completed"] === false
    @test report["global_parity_claim"] === false
    @test report["comparison_scope"] == "stage1_residences_and_sequential_events_without_geometry"

    merisier = retained_reference("axillary_profile_replay",
        "217397d5ab33030f55e1216a9a2b17686971d34eba8f4e4f30a7f2396d74d8f0","merisier")
    report = Replay.replay_residence_profile(merisier.paths["input"],merisier.paths["tape"],
        merisier.expected;allow_axillary=true)
    @test report["status"] == "bounded_stage_matched"
    @test report["stop_kind"] == "requested_stage_reached"
    @test report["requested_stage"] == 1
    @test report["requested_stage_completed"] === true
    @test report["processed_event_count"] == report["matched_event_prefix"] == 22
    @test report["consumed_uniform_count"] == report["provided_uniform_count"] == 38
    @test report["matched_call_prefix"] == 38
    @test report["matched_residence_prefix"] == 34
    @test report["matched_axillary_prefix"] == 4
    @test !haskey(report,"first_mismatch")
    @test report["completed"] === false
    @test report["global_parity_claim"] === false
    @test report["comparison_scope"] == "stage1_residences_delayed_axillary_and_sequential_events_without_geometry"
end

@testitem "Authentic Rauh stage-two reference retains its source unsupported boundary" setup=[Stage2ProfileReplayFixtures] begin
    using .Stage2ProfileReplayFixtures: Replay,stage2_reference
    data = stage2_reference("rauh")
    index,case,paths,expected = data.index,data.case,data.paths,data.expected
    @test index["schema_version"] == 1
    @test index["kind"] == "stage2_profile_reference"
    @test index["expected_data_origin"] == "native_cpp_stage2_profile_source"
    @test index["case_count"] == length(index["cases"])
    @test index["provenance"]["source_tree_sha256"] == "30459faa11d88eef06a09fb5cda7530f0b6b1a405de7f0373791e4a0983de273"
    @test index["provenance"]["requested_stage"] == case["requested_stage"] == expected["requested_stage"] == 2
    @test index["provenance"]["uniform_capacity"] == 256
    @test index["provenance"]["event_capacity"] == 512
    @test index["provenance"]["column_count"] == 16
    @test case["id"] == "rauh_stage2_prefix"
    @test case["profile_completed"] === false
    @test case["event_count"] == length(expected["events"]) == 29
    @test case["uniform_count"] == length(expected["calls"]) == length(expected["residences"]) == 73
    @test isempty(expected["axillary_calls"])
    @test case["raw"]["sha256"] == case["record_raw"]["sha256"]
    @test read(paths["raw"]) == read(paths["record_raw"])
    @test expected["provenance"]["input_sha256"] == case["input"]["sha256"] ==
        "d6579b1543f80fe5be360996e776699c2397776dca85a3a574a3e0d7e903ff56"
    for (key,artifact_key) in (("raw_sha256","raw"),("record_raw_sha256","record_raw"),
        ("uniform_tape_sha256","tape"),("capture_manifest_sha256","capture_manifest"),
        ("record_capture_manifest_sha256","record_capture_manifest"))
        @test expected["provenance"][key] == case[artifact_key]["sha256"]
    end
    @test expected["provenance"]["expected_data_origin"] == "native_cpp_stage2_profile_source"
    @test expected["terminal"]["requested_stage"] == 2
    @test expected["terminal"]["requested_stage_completed"] === false
    @test expected["terminal"]["profile_completed"] === false
    @test expected["terminal"]["stop_kind"] == "unsupported_random"
    @test expected["terminal"]["process_exitcode"] == 88
    @test expected["terminal"]["harness_exitcode"] == 0
    @test expected["terminal"]["law"] == "bernoulli"
    @test expected["terminal"]["p"] == Float64(Float32(.9))
    @test expected["terminal"]["uniform_count"] == 73
    @test expected["pending_event"]["event_index"] == 30
    @test expected["pending_event"]["axis_id"] == 29
    @test expected["pending_event"]["time"] == 1.04
    @test [row["call_index"] for row in expected["calls"]] == collect(1:73)
    @test all(row -> row["call_kind"] == "residence",expected["calls"])
    tape = Replay.read_tape(paths["tape"];allow_axillary=true)
    @test length(tape) == 73
    for (row,call) in zip(tape,expected["calls"])
        for key in (Replay.TAPE_FIELDS[1:12]...,Replay.AXILLARY_FIELDS...)
            @test getproperty(row,key) == call[string(key)]
        end
        @test row.value == call["uniform_value"]
    end
    @test Replay.checked_reference(expected;requested_stage=2,allow_axillary=true) == expected
    @test_throws ArgumentError Replay.checked_reference(expected;allow_axillary=true)
    @test_throws ArgumentError Replay.replay_residence_profile(paths["input"],paths["tape"],expected;
        stage=1,allow_axillary=true)
end

@testitem "Authentic Rauh stage-two replay matches the prefix then stops at the unreviewed Julia request" setup=[Stage2ProfileReplayFixtures] begin
    using .Stage2ProfileReplayFixtures: Replay,stage2_reference
    data = stage2_reference("rauh")
    report = Replay.replay_residence_profile(data.paths["input"],data.paths["tape"],data.expected;
        stage=2,allow_axillary=true)
    @test report["status"] == "unsupported_call"
    @test report["stop_kind"] == "unsupported_random_request"
    @test report["requested_stage"] == 2
    @test report["requested_stage_completed"] === false
    @test report["completed"] === false
    @test report["global_parity_claim"] === false
    @test report["processed_event_count"] == report["matched_event_prefix"] == 29
    @test report["last_processed_event_time"] == data.expected["events"][29]["time"] == 0.6401000100010001
    @test report["matched_draw_prefix"] == report["consumed_uniform_count"] == report["provided_uniform_count"] == 73
    @test report["matched_call_prefix"] == report["matched_residence_prefix"] == 73
    @test report["matched_axillary_prefix"] == 0
    @test report["first_mismatch"]["path"] == "random_request"
    @test occursin("Binomial",report["first_mismatch"]["observed"])
    @test !occursin("NegativeBinomial",report["first_mismatch"]["observed"])
    @test report["comparison_scope"] == "stage2_residences_delayed_axillary_and_sequential_events_without_geometry"
    # The native recorder stopped inside a Bernoulli call at this boundary;
    # Julia requested a Binomial distribution. No new transform was supplied,
    # and neither equal parameters nor a botanical mismatch are established.
    @test data.expected["terminal"]["law"] == "bernoulli"
    @test data.expected["terminal"]["p"] == Float64(Float32(.9))
    # The ordinary before-copy observer checked this actor/time before the
    # unsupported request; it did not compare that request's site or parameters.
    @test data.expected["pending_event"]["event_index"] == 30
    @test data.expected["pending_event"]["axis_id"] == 29
    @test data.expected["pending_event"]["time"] == 1.04
end

@testitem "Authentic Merisier stage-two replay stops before its first pruning clock discrepancy" setup=[Stage2ProfileReplayFixtures] begin
    using .Stage2ProfileReplayFixtures: Replay,stage2_reference
    data = stage2_reference("merisier")
    report = Replay.replay_residence_profile(data.paths["input"],data.paths["tape"],data.expected;
        stage=2,allow_axillary=true)
    @test report["status"] == "first_divergence"
    @test report["stop_kind"] == "next_event_divergence"
    @test report["requested_stage"] == 2
    @test report["requested_stage_completed"] === false
    @test report["completed"] === false
    @test report["global_parity_claim"] === false
    @test report["processed_event_count"] == report["matched_event_prefix"] == 34
    @test report["last_processed_event_time"] == data.expected["events"][34]["time"] == 1.0099999999999998
    @test report["consumed_uniform_count"] == report["matched_draw_prefix"] == report["matched_call_prefix"] == 38
    @test report["provided_uniform_count"] == 126
    @test report["matched_residence_prefix"] == 34
    @test report["matched_axillary_prefix"] == 4
    @test report["first_mismatch"]["path"] == "events[35].time"
    @test report["first_mismatch"]["expected"] == data.expected["events"][35]["time"] == 1.0101020336151123
    @test report["first_mismatch"]["observed"] == 1.010102010001
    @test report["first_mismatch"]["observed"] != report["first_mismatch"]["expected"]
    @test data.expected["events"][35]["axis_id"] == 2
    @test data.expected["events"][35]["pruning_event"] == "total_pruning"
    @test data.expected["events"][35]["pruning_action"] == "total_axis_pruning"
    @test all(row -> !haskey(row,"pruning_event"),data.expected["events"][1:34])
    # Later source rows and its unsupported probability at dispatch102 remain
    # retained evidence, rather than a prefix reached or compared by Julia.
    @test report["matched_event_prefix"] < data.expected["pending_event"]["event_index"] == 102
    @test report["status"] != "unsupported_call"
    @test report["comparison_scope"] == "stage2_residences_delayed_axillary_and_sequential_events_without_geometry"
end
