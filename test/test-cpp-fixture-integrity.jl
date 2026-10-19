@testmodule CppFixtureIntegritySupport begin
    using AMAPSim
    using TOML

    include(joinpath(pkgdir(AMAPSim), "test", "cpp_fixture_integrity.jl"))

    function write_toml(path, value)
        mkpath(dirname(path))
        open(path, "w") do io
            TOML.print(io, value; sorted=true)
        end
        return path
    end

    function refresh!(state)
        write_toml(state.expected_path, state.expected)
        digest = CppFixtureIntegrity.file_sha256(state.expected_path)
        state.fixture["expected"]["sha256"] = digest
        for capture in state.fixture["captures"]
            capture["normalized_sha256"] = digest
        end
        write_toml(state.manifest_path, state.fixture)
        index = Dict(
            "schema_version" => 1,
            "fixtures" => [Dict(
                "case_name" => "test_case",
                "manifest" => "test_case/fixture.toml",
                "manifest_sha256" => CppFixtureIntegrity.file_sha256(state.manifest_path),
            )],
        )
        write_toml(joinpath(state.root, "index.toml"), index)
        return state
    end

    function make_fixture(directory)
        repository_root = joinpath(directory, "repository")
        root = joinpath(repository_root, "test", "fixtures", "cpp_mechanisms")
        case_root = joinpath(root, "test_case")
        mkpath(case_root)
        input_path = joinpath(case_root, "input.fpa")
        cp(joinpath(
            pkgdir(AMAPSim), "test", "fixtures", "reference",
            "synthetic_unbranched_stage1", "input", "synthetic.fpa",
        ), input_path)
        producer_path = joinpath(repository_root, "dev", "producer.py")
        extractor_path = joinpath(repository_root, "dev", "extractor.py")
        mkpath(dirname(producer_path))
        write(producer_path, "# Mock producer for integrity-validator tests only.\n")
        write(extractor_path, "# Mock independent extractor for integrity-validator tests only.\n")
        raw = "{\"record_kind\":\"bud_event\",\"event_index\":1,\"time\":0.5,\"axis_id\":1}\n"
        raw_paths = [joinpath(case_root, "run-$run.jsonl") for run in 1:2]
        foreach(path -> write(path, raw), raw_paths)
        producer_capture_path = joinpath(case_root, "capture-manifest.json")
        write(producer_capture_path, "{\"schema_version\":1,\"purpose\":\"mock validator metadata only\"}\n")
        digest = CppFixtureIntegrity.file_sha256
        expected = Dict{String,Any}(
            "schema_version" => 1,
            "case" => Dict("parameter_sha256" => digest(input_path), "stage" => 1, "seed" => 7),
            "events" => [Dict{String,Any}(
                "record_kind" => "bud_event", "event_index" => 1,
                "time" => 0.5, "axis_id" => 1, "realized" => true,
                "unavailable_fields" => ["cycle_index"],
                "not_applicable_fields" => ["parent_axis_id"],
            )],
            "branches" => Dict{String,Any}[],
            "manifest" => Dict("plants" => [Dict("summary" => Dict("legacy_mtg_axis_count" => 1))]),
            "provenance" => Dict(
                "expected_data_origin" => "independent_cpp_observation",
                "capture_manifest_sha256" => digest(producer_capture_path),
                "raw_capture_sha256" => digest(raw_paths[1]),
            ),
        )
        fixture = Dict{String,Any}(
            "schema_version" => 1,
            "case_name" => "test_case",
            "input_kind" => "authored_synthetic",
            "oracle_kind" => "native_cpp_instrumented_source",
            "scope" => "Mock metadata exercises validator behavior, not an accepted C++ reference.",
            "input" => Dict("path" => "input.fpa", "sha256" => digest(input_path), "format_version" => 2),
            "expected" => Dict("path" => "expected.toml", "sha256" => repeat("a", 64), "schema_version" => 1),
            "producer" => Dict("path" => "dev/producer.py", "sha256" => digest(producer_path), "version" => "1"),
            "extractor" => Dict("path" => "dev/extractor.py", "sha256" => digest(extractor_path), "version" => "1"),
            "producer_capture" => Dict("path" => "capture-manifest.json", "sha256" => digest(producer_capture_path)),
            "provenance" => Dict{String,Any}(
                "source_tree_sha256" => repeat("a", 64),
                "instrumented_source_tree_sha256" => repeat("b", 64),
                "build_manifest_sha256" => repeat("c", 64),
                "binary_sha256" => repeat("d", 64),
                "instrumentation_sha256" => repeat("e", 64),
                "compiler" => "mock compiler; not a source capture",
                "platform" => "mock-platform",
                "source_revision" => "unknown",
                "image_sha256" => "not_used",
            ),
            "captures" => [Dict{String,Any}(
                "run_id" => run, "path" => "run-$run.jsonl", "sha256" => digest(raw_paths[run]),
                "normalized_sha256" => repeat("a", 64), "gaspp_exit_status" => 1,
                "harness_exit_status" => 0, "classification" => "success_with_validated_status_1",
                "sanitizer_status" => "not_run",
            ) for run in 1:2],
            "observables" => Dict(
                "event_fields" => ["record_kind", "event_index", "time", "axis_id", "realized"],
                "branch_fields" => String[],
                "manifest_fields" => ["plants[1].summary.legacy_mtg_axis_count"],
            ),
        )
        state = (;
            repository_root, root, case_root, input_path, producer_path, extractor_path, producer_capture_path,
            expected_path=joinpath(case_root, "expected.toml"),
            manifest_path=joinpath(case_root, "fixture.toml"), fixture, expected,
        )
        return refresh!(state)
    end

    validate(state) = CppFixtureIntegrity.validate_ledger(state.root; repository_root=state.repository_root)
end

@testitem "Independent C++ fixture ledger preserves provenance and observability" setup=[CppFixtureIntegritySupport] begin
    using SHA
    using TOML
    support = CppFixtureIntegritySupport
    mktempdir() do directory
        state = support.make_fixture(directory)
        before = Dict(path => bytes2hex(sha256(read(path))) for path in (
            state.input_path, state.expected_path, state.manifest_path, state.producer_capture_path,
            joinpath(state.root, "index.toml"),
        ))
        result = support.validate(state)
        @test result.fixture_count == 1
        @test result.file_count == 7
        @test all(path -> bytes2hex(sha256(read(path))) == before[path], keys(before))
        @test TOML.parsefile(state.manifest_path)["captures"][1]["gaspp_exit_status"] == 1
        @test TOML.parsefile(state.manifest_path)["captures"][1]["harness_exit_status"] == 0
    end
end

@testitem "Independent C++ fixture ledger rejects changed bytes and incomplete evidence" setup=[CppFixtureIntegritySupport] begin
    support = CppFixtureIntegritySupport
    for field in (:input_path, :expected_path, :producer_path, :extractor_path, :producer_capture_path)
        mktempdir() do directory
            state = support.make_fixture(directory)
            open(getproperty(state, field), "a") do io
                write(io, "\n# changed after capture\n")
            end
            @test_throws ArgumentError support.validate(state)
        end
    end
    for mutation in (
        state -> pop!(state.fixture, "producer_capture"),
        state -> pop!(state.fixture["captures"]),
        state -> (state.fixture["captures"][2]["run_id"] = 1),
        state -> (state.fixture["captures"][2]["path"] = "run-1.jsonl"),
        state -> (state.fixture["captures"][1]["normalized_sha256"] = repeat("f", 64)),
        state -> (state.fixture["captures"][1]["classification"] = "success"),
        state -> (state.fixture["captures"][1]["sanitizer_status"] = "passed"),
        state -> (state.fixture["input_kind"] = "captured_legacy"),
        state -> (state.fixture["oracle_kind"] = "Julia_observation"),
        state -> (state.fixture["provenance"]["binary_sha256"] = "unknown"),
        state -> (state.fixture["provenance"]["unreviewed_flag"] = true),
    )
        mktempdir() do directory
            state = support.make_fixture(directory)
            mutation(state)
            support.write_toml(state.manifest_path, state.fixture)
            index_path = joinpath(state.root, "index.toml")
            index = support.TOML.parsefile(index_path)
            index["fixtures"][1]["manifest_sha256"] = support.CppFixtureIntegrity.file_sha256(state.manifest_path)
            support.write_toml(index_path, index)
            @test_throws ArgumentError support.validate(state)
        end
    end
    mktempdir() do directory
        state = support.make_fixture(directory)
        rm(joinpath(state.case_root, "run-2.jsonl"))
        @test_throws ArgumentError support.validate(state)
    end
    mktempdir() do directory
        state = support.make_fixture(directory)
        write(joinpath(state.case_root, "run-1.jsonl"), "altered trace\n")
        @test_throws ArgumentError support.validate(state)
    end
    mktempdir() do directory
        state = support.make_fixture(directory)
        raw_path = joinpath(state.case_root, "run-2.jsonl")
        write(raw_path, "different but individually hash-verified trace\n")
        state.fixture["captures"][2]["sha256"] = support.CppFixtureIntegrity.file_sha256(raw_path)
        support.refresh!(state)
        @test_throws ArgumentError support.validate(state)
    end
end

@testitem "Independent C++ fixture ledger rejects circular or undeclared expectations" setup=[CppFixtureIntegritySupport] begin
    support = CppFixtureIntegritySupport
    for mutation in (
        state -> (state.expected["provenance"]["expected_data_origin"] = "Julia_observation_not_a_legacy_oracle"),
        state -> (state.expected["case"]["parameter_sha256"] = repeat("f", 64)),
        state -> (state.expected["provenance"]["capture_manifest_sha256"] = repeat("f", 64)),
        state -> (state.expected["provenance"]["raw_capture_sha256"] = repeat("f", 64)),
        state -> (state.expected["events"][1]["undeclared_observable"] = 42),
        state -> push!(state.expected["events"][1]["unavailable_fields"], "realized"),
        state -> push!(state.expected["events"][1]["not_applicable_fields"], "cycle_index"),
        state -> (state.expected["events"][1]["event_index"] = 2),
        state -> (state.expected["manifest"]["plants"][1]["summary"]["undeclared_count"] = 1),
    )
        mktempdir() do directory
            state = support.make_fixture(directory)
            mutation(state)
            support.refresh!(state) # Refresh hashes so the semantic guard itself is exercised.
            @test_throws ArgumentError support.validate(state)
        end
    end
end

@testitem "Independent C++ fixture ledger confines fixture and tool paths" setup=[CppFixtureIntegritySupport] begin
    support = CppFixtureIntegritySupport
    for field in ("producer", "extractor", "producer_capture")
        mktempdir() do directory
            state = support.make_fixture(directory)
            state.fixture[field]["path"] = "../outside.py"
            support.refresh!(state)
            @test_throws ArgumentError support.validate(state)
        end
    end
    mktempdir() do directory
        state = support.make_fixture(directory)
        write(joinpath(state.case_root, "unregistered.txt"), "not declared by the ledger")
        @test_throws ArgumentError support.validate(state)
    end
    if !Sys.iswindows()
        mktempdir() do directory
            state = support.make_fixture(directory)
            raw = joinpath(state.case_root, "run-2.jsonl")
            rm(raw)
            symlink(joinpath(state.case_root, "run-1.jsonl"), raw)
            @test_throws ArgumentError support.validate(state)
        end
    end
end

@testitem "Known C++ geometry residuals remain bounded and cannot waive event differences" setup=[CppFixtureIntegritySupport] begin
    support = CppFixtureIntegritySupport
    integrity = support.CppFixtureIntegrity
    mktempdir() do directory
        state = support.make_fixture(directory)
        state.expected["manifest"] = Dict("plants" => [Dict("geometry" => Dict("XX" => 0.0))])
        state.fixture["observables"]["manifest_fields"] = ["plants[1].geometry.XX"]
        state.fixture["comparison"] = Dict("known_geometry_differences" => [Dict{String,Any}(
            "path" => "manifest.plants[1].geometry.XX",
            "min_absolute_difference" => 0.0001,
            "max_absolute_difference" => 0.0002,
            "source_cause" => "Mock source-specific shear; this test is not scientific evidence.",
            "tracking" => "PAR-4",
        )])
        support.refresh!(state)
        @test support.validate(state).fixture_count == 1
        comparison = Dict{String,Any}(
            "geometry_absolute_tolerance_cm" => 1.0e-7,
            "geometry_relative_tolerance" => 1.0e-12,
            "all_equal" => false,
            "mismatches" => [Dict{String,Any}(
                "path" => "manifest.plants[1].geometry.XX", "expected" => 0.0, "actual" => 0.00015,
            )],
        )
        @test integrity.validate_comparison(comparison, state.fixture, state.expected).known_difference_count == 1
        for actual in (0.00001, 0.5, "<unavailable>")
            changed = deepcopy(comparison)
            changed["mismatches"][1]["actual"] = actual
            @test_throws ArgumentError integrity.validate_comparison(changed, state.fixture, state.expected)
        end
        changed = deepcopy(comparison)
        changed["geometry_absolute_tolerance_cm"] = 0.01
        @test_throws ArgumentError integrity.validate_comparison(changed, state.fixture, state.expected)
        changed = deepcopy(comparison)
        changed["mismatches"][1]["path"] = "events[1].time"
        @test_throws ArgumentError integrity.validate_comparison(changed, state.fixture, state.expected)
        for path in ("events[1].time", "manifest.plants[1].geometry.missing_count")
            changed = deepcopy(state.fixture)
            changed["comparison"]["known_geometry_differences"][1]["path"] = path
            @test_throws ArgumentError integrity.known_geometry_differences(changed, state.expected)
        end
        changed = deepcopy(state.fixture)
        changed["comparison"]["known_geometry_differences"][1]["min_absolute_difference"] = 1.0e-8
        @test_throws ArgumentError integrity.known_geometry_differences(changed, state.expected)
        changed = deepcopy(comparison)
        empty!(changed["mismatches"])
        changed["all_equal"] = true
        @test_throws ArgumentError integrity.validate_comparison(changed, state.fixture, state.expected)
    end
end
