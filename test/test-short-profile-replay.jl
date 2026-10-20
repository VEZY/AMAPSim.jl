@testmodule ShortProfileReplayFixtures begin
    using AMAPSim
    using SHA
    using TOML

    include(joinpath(pkgdir(AMAPSim), "dev", "short_profile_replay.jl"))
    const Replay = AMAPSimShortProfileReplay
    digest(path) = bytes2hex(open(SHA.sha256, path))

    # Authored unit-test data exercise the observer's guards. Scientific
    # expectations below are loaded separately from the retained C++ capture.
    function unit_reference()
        Dict{String,Any}("checkpoint" => Dict{String,Any}(
            "phase"=>"initial_nondifferentiation", "event_index"=>0,
            "axis_id"=>1, "time"=>0.0, "gu_index_zero_based"=>-1,
            "cycle_index_zero_based"=>-1, "test_cursor_zero_based"=>-1,
            "role_code"=>4, "law_code"=>3, "n"=>-1, "p"=>1.0,
            "d"=>0, "trial_index"=>1, "result"=>0, "uniform_count"=>1,
            "uniform_value"=>0.25,
            "reference_age"=>0, "profile_completed"=>false,
        ))
    end

    unit_row(; value=0.25) = (event_index=0, axis_id=1, time=0.0,
        gu_index_zero_based=-1, cycle_index_zero_based=-1,
        test_cursor_zero_based=-1, role_code=4, law_code=3,
        n=-1, p=1.0, d=0, trial_index=1, value)

    function caught(f)
        try
            f()
            return nothing
        catch error
            return error
        end
    end

    function artifact(root, record)
        Set(keys(record)) == Set(("path", "sha256")) ||
            throw(ArgumentError("unexpected short-profile artifact fields"))
        relative = record["path"]
        relative isa String && !isabspath(relative) && !occursin('\\', relative) ||
            throw(ArgumentError("short-profile artifact path must be relative"))
        parts = split(relative, '/')
        all(part -> !(part in ("", ".", "..")), parts) ||
            throw(ArgumentError("short-profile artifact path must be normalized"))
        occursin(r"^[0-9a-f]{64}$", record["sha256"]) ||
            throw(ArgumentError("missing short-profile artifact pin"))
        path = realpath(root)
        for part in parts
            path = joinpath(path, part)
            islink(path) && throw(ArgumentError("symlinked short-profile artifact"))
        end
        isfile(path) || throw(ArgumentError("missing short-profile artifact"))
        digest(path) == record["sha256"] ||
            throw(ArgumentError("short-profile artifact SHA mismatch"))
        return path
    end
end

@testitem "Authentic Rauh and Merisier replays stop at the independently captured initialization mismatch" setup=[ShortProfileReplayFixtures] begin
    using TOML
    using .ShortProfileReplayFixtures: Replay, digest, artifact

    fixture_root = joinpath(pkgdir(AMAPSim), "test", "fixtures", "short_profile_replay")
    index_path = joinpath(fixture_root, "index.toml")
    @test digest(index_path) == "14bb81c16878bd52a88ea204730c4588a54280c34087a1b7791a4645fe9b41e3"
    index = TOML.parsefile(index_path)
    @test index["schema_version"] === 1
    @test index["kind"] == "short_profile_initialization_reference"
    @test index["expected_data_origin"] == "native_cpp_initialization_prefix_source"
    @test index["status"] == "observed_first_call_only"
    @test index["case_count"] == length(index["cases"]) == 2
    @test [row["id"] for row in index["cases"]] == ["rauh_initialization", "merisier_initialization"]
    @test index["profile_completed"] === false
    @test index["stage_reached"] == index["event_count"] == 0
    provenance = index["provenance"]
    @test provenance["source_tree_sha256"] == "30459faa11d88eef06a09fb5cda7530f0b6b1a405de7f0373791e4a0983de273"
    @test provenance["image_sha256"] == "sha256:7fdd5dc27e319623cb87a34be40eb4a6775933076fd1ae04e83966ddf02e7cf8"
    @test provenance["platform"] == "linux/arm64"
    for key in ("source_tree_sha256", "instrumented_source_tree_sha256", "build_manifest_sha256", "binary_sha256")
        @test occursin(r"^[0-9a-f]{64}$", provenance[key])
    end
    for role in ("producer", "replay_header", "helper_producer", "historical_producer", "historical_header")
        artifact(pkgdir(AMAPSim), provenance[role])
    end

    profiles = Dict(
        "rauh_initialization" => (profile="rauh", input_sha256="d6579b1543f80fe5be360996e776699c2397776dca85a3a574a3e0d7e903ff56"),
        "merisier_initialization" => (profile="merisier", input_sha256="cf316a3ecd559c69a8b8091b867386ad125c17818c4b3648d8314612d936742a"),
    )
    case_paths = Dict{String,Any}()
    for scenario in index["cases"]
        @testset "$(scenario["id"])" begin
            names = ("input", "tape", "raw", "capture_manifest", "expected",
                     "record_raw", "record_capture_manifest", "record_values")
            paths = Dict(name => artifact(fixture_root, scenario[name]) for name in names)
            case_paths[scenario["id"]] = paths
            @test scenario["profile"] == profiles[scenario["id"]].profile
            @test scenario["input"]["sha256"] == profiles[scenario["id"]].input_sha256
            @test scenario["requested_stage"] == scenario["seed"] == 1
            @test scenario["stage_reached"] == scenario["event_count"] == 0
            @test scenario["profile_completed"] === false
            # These are independently captured record and strict-replay
            # prefixes, not a regenerated Julia expectation or a full plant.
            @test read(paths["record_raw"]) == read(paths["raw"])
            @test length(readlines(paths["raw"])) == 7
            expected = TOML.parsefile(paths["expected"])
            @test expected["schema_version"] === 1
            @test expected["requested_stage"] == expected["seed"] == 1
            origin = expected["provenance"]
            @test origin["expected_data_origin"] == index["expected_data_origin"]
            for (name, field) in (("input","input_sha256"), ("tape","uniform_tape_sha256"),
                    ("raw","raw_sha256"), ("capture_manifest","capture_manifest_sha256"),
                    ("record_raw","record_raw_sha256"),
                    ("record_capture_manifest","record_capture_manifest_sha256"),
                    ("record_values","record_values_sha256"))
                @test origin[field] == scenario[name]["sha256"]
            end
            checkpoint = expected["checkpoint"]
            @test checkpoint["profile_completed"] === false
            @test checkpoint["stage_reached"] == checkpoint["event_count"] == 0
            @test checkpoint["result"] == 0
            @test checkpoint["uniform_count"] == 1
            @test checkpoint["uniform_value"] == 0.25
            row = Replay.read_tape(paths["tape"])
            for field in Replay.TAPE_FIELDS[1:12]
                @test getproperty(row, field) == checkpoint[string(field)]
            end
            @test row.value == checkpoint["uniform_value"]
            @test parse(Float64, strip(read(paths["record_values"], String))) == row.value

            report = Replay.audit_initialization(paths["input"], paths["tape"], expected;
                stage=scenario["requested_stage"], seed=scenario["seed"])
            @test report["status"] == "first_divergence"
            @test report["stop_kind"] == "rng_consumption_divergence"
            @test report["completed"] === false
            @test report["requested_stage"] == 1
            @test report["stage_reached"] == report["event_count"] == 0
            @test report["matched_draw_prefix"] == report["matched_event_prefix"] == 0
            @test report["comparison_scope"] == "initialization_before_first_event"
            @test report["no_plant_simulation_started"] === true
            @test report["law_call_count"] == 1
            @test report["shared_uniform"] == row.value
            @test report["provided_uniform_count"] == checkpoint["uniform_count"] == 1
            @test report["consumed_uniform_count"] == 0
            @test report["first_mismatch"] == Dict(
                "path"=>"initialization.nondifferentiation.uniform_count",
                "expected"=>checkpoint["uniform_count"], "observed"=>0,
                "event_index"=>checkpoint["event_index"], "draw_index"=>1,
            )
            actual = report["checkpoint_actual"]
            for field in ("phase", "event_index", "axis_id", "time", "reference_age", "n", "p", "d", "result")
                @test actual[field] == checkpoint[field]
            end
            @test actual["effective_p_float32"] == checkpoint["p"]
            @test actual["uniform_count"] == 0

            # An identical parameter value or endpoint result cannot stand in
            # for the exact captured input and tape bytes.
            mktempdir() do directory
                altered_input = joinpath(directory, "altered.fpa")
                write(altered_input, read(paths["input"], String) * "\n")
                @test_throws ArgumentError Replay.audit_initialization(altered_input, paths["tape"], expected)
                altered_tape = joinpath(directory, "altered.txt")
                write(altered_tape, replace(read(paths["tape"], String), "0.25"=>"0.75"))
                @test_throws ArgumentError Replay.audit_initialization(paths["input"], altered_tape, expected)
                unbound = deepcopy(expected)
                delete!(unbound["provenance"], "input_sha256")
                @test_throws ArgumentError Replay.audit_initialization(paths["input"], paths["tape"], unbound)
                @test_throws ArgumentError Replay.audit_initialization(
                    AMAPSim.read_parameters(paths["input"]), paths["tape"], expected)
                @test_throws ArgumentError Replay.audit_initialization(paths["input"], row, expected)
            end
        end
    end
    # Both profiles share this first law and uniform, so only the exact input
    # provenance prevents one profile's receipt being reused for the other.
    for (input_case, reference_case) in (("rauh_initialization", "merisier_initialization"),
                                        ("merisier_initialization", "rauh_initialization"))
        input = case_paths[input_case]["input"]
        reference = case_paths[reference_case]
        expected = TOML.parsefile(reference["expected"])
        @test_throws ArgumentError Replay.audit_initialization(input, reference["tape"], expected)
    end
end

@testitem "Short profile replay reads the exact pre-event shared uniform" setup=[ShortProfileReplayFixtures] begin
    using .ShortProfileReplayFixtures: Replay, unit_row

    text = "0 1 0 -1 -1 -1 4 3 -1 1 0 1 0.25\n"
    mktempdir() do directory
        tape = joinpath(directory, "uniforms.txt")
        write(tape, "# Independently observed initialization context\n\n" * text)
        @test Replay.read_tape(tape) == unit_row()
        for invalid in ("", "# No observation\n", text * text,
                        "0 1 0 -1 -1 -1 4 3 -1 1 0 1\n",
                        replace(text, "0.25"=>"NaN"),
                        replace(text, "0.25"=>"1.0"),
                        replace(text, "0.25"=>"-0.1"),
                        replace(text, "0.25"=>"0.25\0"),
                        "# é\n" * text,
                        "#" * repeat("x", 8192) * "\n" * text)
            write(tape, invalid)
            @test_throws ArgumentError Replay.read_tape(tape)
        end
        for (index, replacement) in ((1,"1"), (2,"2"), (3,"0.5"),
                (4,"0"), (5,"0"), (6,"0"), (7,"1"), (8,"1"),
                (9,"2"), (10,"0.5"), (11,"1"), (12,"2"))
            columns = String.(split(strip(text)))
            columns[index] = replacement
            write(tape, join(columns, ' ') * "\n")
            @test_throws ArgumentError Replay.read_tape(tape)
        end
    end
end

@testitem "Short profile replay preserves the original endpoint shortcut and stops first" setup=[ShortProfileReplayFixtures] begin
    using Random
    using .ShortProfileReplayFixtures: Replay, unit_reference, unit_row, caught

    rng = Replay.InitializationAuditRNG(unit_reference(), unit_row())
    rng.reference_age = 0.0
    error = caught(() -> AMAPSim.sample_shifted_count(rng, -1, 1.0, 0))
    @test error isa Replay.ReplayHalt
    @test error.kind == "rng_consumption_divergence"
    @test isempty(rng.draws)
    @test length(rng.law_calls) == 1
    call = only(rng.law_calls)
    @test (call.n, call.p, call.d, call.result, call.uniform_count) == (-1, 1.0, 0, 0, 0)
    report = rng.stop
    @test report["status"] == "first_divergence"
    @test report["stop_kind"] == "rng_consumption_divergence"
    @test report["completed"] === false
    @test report["stage_reached"] == report["event_count"] == 0
    @test report["matched_event_prefix"] == report["matched_draw_prefix"] == 0
    @test report["provided_uniform_count"] == 1
    @test report["consumed_uniform_count"] == 0
    @test report["shared_uniform"] == 0.25
    @test report["first_mismatch"] == Dict(
        "path"=>"initialization.nondifferentiation.uniform_count",
        "expected"=>1, "observed"=>0, "event_index"=>0, "draw_index"=>1,
    )
    @test report["checkpoint_actual"]["result"] == 0
    @test report["checkpoint_actual"]["uniform_count"] == 0

    # A stopped audit cannot silently start another law or replace its first
    # mismatch with a later unsupported request.
    first_stop = deepcopy(report)
    @test caught(() -> rand(rng)) isa Replay.ReplayHalt
    @test caught(() -> AMAPSim.sample_shifted_count(rng, -1, 1.0, 0)) isa Replay.ReplayHalt
    @test rng.stop == first_stop
    @test isempty(rng.draws)
    @test length(rng.law_calls) == 1
end

@testitem "Short profile replay rejects unsupported requests and invalid reference data" setup=[ShortProfileReplayFixtures] begin
    using Distributions
    using Random
    using .ShortProfileReplayFixtures: Replay, unit_reference, unit_row, caught

    outside = Replay.InitializationAuditRNG(unit_reference(), unit_row())
    error = caught(() -> AMAPSim.sample_shifted_count(outside, -1, 1.0, 0))
    @test error isa Replay.ReplayHalt
    @test outside.stop["stop_kind"] == "unsupported_callsite"
    @test isempty(outside.draws)
    @test isempty(outside.law_calls)

    for request in (rng -> rand(rng), rng -> rand(rng, Float64),
                    rng -> rand(rng, UInt64), rng -> rand(rng, Bernoulli(0.5)),
                    rng -> rand(rng, Binomial(2, 0.5)),
                    rng -> rand(rng, NegativeBinomial(1, 1.0)),
                    rng -> rand(rng, Categorical([0.5,0.5])),
                    rng -> rand(rng, Geometric(0.5)))
        rng = Replay.InitializationAuditRNG(unit_reference(), unit_row())
        @test caught(() -> request(rng)) isa Replay.ReplayHalt
        @test rng.stop["stop_kind"] == "unsupported_draw"
        @test isempty(rng.draws)
        @test isempty(rng.law_calls)
    end
    for (args, field) in (((-2,1.0,0),"n"), ((-1,0.5,0),"p"), ((-1,1.0,1),"d"))
        rng = Replay.InitializationAuditRNG(unit_reference(), unit_row())
        rng.reference_age = 0.0
        @test caught(() -> AMAPSim.sample_shifted_count(rng, args...)) isa Replay.ReplayHalt
        @test rng.stop["stop_kind"] == "law_argument_divergence"
        @test rng.stop["first_mismatch"]["path"] == "initialization.nondifferentiation.$field"
        @test isempty(rng.draws)
        @test isempty(rng.law_calls)
    end
    different_age = Replay.InitializationAuditRNG(unit_reference(), unit_row())
    different_age.reference_age = 1.0
    @test caught(() -> AMAPSim.sample_shifted_count(different_age, -1, 1.0, 0)) isa Replay.ReplayHalt
    @test different_age.stop["stop_kind"] == "law_argument_divergence"
    @test different_age.stop["first_mismatch"]["path"] == "initialization.nondifferentiation.reference_age"
    @test isempty(different_age.draws)
    @test isempty(different_age.law_calls)
    for change in (("uniform_count",0), ("result",1), ("n",-2), ("p",0.5),
                   ("event_index",1), ("profile_completed",true), ("uniform_value",0.75))
        reference = unit_reference()
        reference["checkpoint"][first(change)] = last(change)
        @test_throws ArgumentError Replay.InitializationAuditRNG(reference, unit_row())
    end
    missing = unit_reference()
    delete!(missing["checkpoint"], "reference_age")
    @test_throws ArgumentError Replay.InitializationAuditRNG(missing, unit_row())
    @test_throws ArgumentError Replay.InitializationAuditRNG(Dict(), unit_row())
    @test_throws ArgumentError Replay.InitializationAuditRNG(unit_reference(), unit_row(); initial_axis_id=2)
    @test_throws ArgumentError Replay.InitializationAuditRNG(unit_reference(), merge(unit_row(), (;axis_id=2)))
    @test_throws ArgumentError Replay.InitializationAuditRNG(unit_reference(), unit_row(value=NaN))
    @test_throws ArgumentError Replay.InitializationAuditRNG(unit_reference(), unit_row(value=true))
    @test_throws ArgumentError Replay.InitializationAuditRNG(unit_reference(), unit_row(value=0.75))
end
