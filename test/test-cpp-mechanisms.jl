@testitem "Mechanism observations preserve semantic identity and unavailable data" begin
    using SHA
    using TOML

    include(joinpath(pkgdir(AMAPSim), "dev", "compare_legacy_mechanisms.jl"))
    observer = AMAPSimMechanismObservations
    fixture = joinpath(
        pkgdir(AMAPSim), "test", "fixtures", "reference",
        "synthetic_unbranched_stage1", "input", "synthetic.fpa",
    )
    before = bytes2hex(sha256(read(fixture)))
    observation = observer.capture_observation(fixture; stage=1, seed=1)
    @test observer.capture_observation(fixture; stage=1.0, seed=1) == observation
    @test observation["case"]["stage"] === 1.0
    @test_throws ArgumentError observer.capture_observation(fixture; stage=1.5, seed=1)
    @test_throws ArgumentError observer.capture_observation(fixture; stage=Inf, seed=1)
    @test_throws ArgumentError observer.capture_observation(fixture; stage=floatmax(Float64), seed=1)
    @test observation["case"]["parameter_sha256"] == before
    @test all(row -> row["axis_id"] == 1 && row["parent_axis_id"] == 0, observation["events"])
    @test getindex.(observation["events"], "event_index") == collect(1:length(observation["events"]))
    @test issorted(getindex.(observation["events"], "time"))
    @test all(row -> "priority" in row["unavailable_fields"], observation["events"])
    @test all(row -> "mortality_death_position" in row["not_applicable_fields"], observation["events"])
    @test all(row -> !haskey(row, "bud_id") && !haskey(row, "node_id"), observation["events"])
    plant = only(observation["manifest"]["plants"])
    @test !haskey(plant, "plant_id") && !haskey(plant, "last_event_id")
    @test !haskey(plant["summary"], "plant_id")
    @test !haskey(plant["parameters"], "path")
    @test isempty(observation["branches"])
    @test bytes2hex(sha256(read(fixture))) == before
    pruned_fixture = joinpath(
        pkgdir(AMAPSim), "test", "fixtures", "reference",
        "synthetic_death_total_pruning_stage1", "input", "synthetic.fpa",
    )
    pruned = observer.capture_observation(pruned_fixture; stage=1, seed=1, geometry=true)
    pruned_plant = only(pruned["manifest"]["plants"])
    @test pruned_plant["summary"]["axis_count"] == 0
    @test pruned_plant["geometry"]["complete_internode_rows"] == 0
    @test isempty(pruned_plant["geometry"]["primary_axis_internodes"])
    @test isempty(pruned_plant["geometry"]["axis_internodes"])
    mktempdir() do directory
        relocated = joinpath(directory, "relocated.fpa")
        cp(fixture, relocated)
        @test observer.capture_observation(relocated; stage=1, seed=1) == observation
        destination = joinpath(directory, "observation.toml")
        observer.write_observation(destination, observation)
        @test TOML.parsefile(destination) == observation
        @test !occursin(directory, read(destination, String))
        @test_throws ArgumentError observer.write_observation(destination, observation)
    end
end

@testitem "Independent C++ mechanism fixtures retain exact semantic comparisons" begin
    using TOML

    include(joinpath(pkgdir(AMAPSim), "test", "cpp_fixture_integrity.jl"))
    include(joinpath(pkgdir(AMAPSim), "dev", "compare_legacy_mechanisms.jl"))
    integrity = CppFixtureIntegrity
    observer = AMAPSimMechanismObservations
    ledger = integrity.validate_ledger()
    fixture_root = integrity.FIXTURE_ROOT
    index = TOML.parsefile(joinpath(fixture_root, "index.toml"))
    @test ledger.fixture_count == length(index["fixtures"])
    @test ledger.fixture_count > 0

    # Each authored segment has length 0.1. A sympodial turn, when present,
    # inclines the remaining segments by 0.5 degrees in the XZ plane.
    # Check Julia against these dimensions independently of the C++ drift.
    upright_segments = Dict(
        "cycle-delayed-forced" => 2,
        "cycle-delayed-forced-cap" => 2,
        "synthetic_delayed_stage1" => 1,
        "synthetic_dormancy_stage3" => 2,
        "synthetic_unbranched_stage1" => 2,
    )
    for entry in index["fixtures"]
        case_name = entry["case_name"]
        @testset "$case_name" begin
            manifest_path = joinpath(fixture_root, entry["manifest"])
            fixture = TOML.parsefile(manifest_path)
            case_root = dirname(manifest_path)
            expected = TOML.parsefile(joinpath(case_root, fixture["expected"]["path"]))
            scenario = expected["case"]
            actual = observer.capture_observation(
                joinpath(case_root, fixture["input"]["path"]);
                stage=scenario["stage"], seed=scenario["seed"], geometry=true,
            )
            comparison = observer.compare_observation(actual, expected)
            # This rejects every discrete/event/count mismatch. Known source
            # geometry residuals must reproduce the exact reviewed path set
            # and bounded magnitudes with the fixed native-unit tolerances.
            validated = integrity.validate_comparison(comparison, fixture, expected)
            known = get(get(fixture, "comparison", Dict()), "known_geometry_differences", [])
            @test validated.known_difference_count == length(known)
            @test comparison["all_equal"] == isempty(known)

            profile = replace(case_name, r"-second-seed$" => "")
            @test haskey(upright_segments, profile) == !isempty(known)
            if haskey(upright_segments, profile)
                upright = upright_segments[profile]
                geometry = only(actual["manifest"]["plants"])["geometry"]
                primary = geometry["primary_axis_internodes"]
                recursive = only(geometry["axis_internodes"])["internodes"]
                for rows in (primary, recursive), (rank, row) in enumerate(rows)
                    vertical = 0.1 * min(rank, upright)
                    inclined = 0.1 * max(0, rank - upright)
                    @test row["XX"] ≈ inclined * sind(0.5) atol=1e-14 rtol=0
                    @test row["YY"] ≈ 0.0 atol=1e-14 rtol=0
                    @test row["ZZ"] ≈ vertical + inclined * cosd(0.5) atol=1e-14 rtol=0
                end
            end
        end
    end
end

@testitem "Mechanism comparator never tolerates missing events or exact timing changes" begin
    include(joinpath(pkgdir(AMAPSim), "dev", "compare_legacy_mechanisms.jl"))
    observer = AMAPSimMechanismObservations
    # These hand-authored protocol examples test comparison behavior only;
    # they are not mechanism fixtures or independent scientific evidence.
    expected = Dict{String,Any}(
        "schema_version" => 1,
        "case" => Dict("parameter_sha256" => repeat("a", 64), "stage" => 1, "seed" => 1),
        "events" => [Dict{String,Any}(
            "record_kind" => "bud_event", "event_index" => 1, "time" => 1.0,
            "axis_id" => 1, "realized" => true,
            "unavailable_fields" => String[], "not_applicable_fields" => String[],
        )],
        "branches" => Dict{String,Any}[],
        "manifest" => Dict("plants" => [Dict("geometry" => Dict("XX" => 0.0))]),
        "provenance" => Dict("expected_data_origin" => "independent_cpp_observation"),
    )
    actual = deepcopy(expected)
    @test observer.compare_observation(actual, expected)["all_equal"]
    actual["events"][1]["time"] += 1.0e-9
    comparison = observer.compare_observation(actual, expected)
    @test !comparison["all_equal"]
    @test only(comparison["mismatches"])["path"] == "events[1].time"
    actual = deepcopy(expected)
    empty!(actual["events"])
    @test !observer.compare_observation(actual, expected)["all_equal"]
    actual = deepcopy(expected)
    delete!(actual["events"][1], "realized")
    push!(actual["events"][1]["unavailable_fields"], "realized")
    @test only(observer.compare_observation(actual, expected)["mismatches"])["path"] ==
          "events[1].realized"
    actual = deepcopy(expected)
    actual["events"][1]["realized"] = 1
    @test !observer.compare_observation(actual, expected)["all_equal"]
    actual = deepcopy(expected)
    actual["manifest"]["plants"][1]["geometry"]["XX"] = 1.0e-8
    @test observer.compare_observation(actual, expected)["all_equal"]
    actual["manifest"]["plants"][1]["geometry"]["XX"] = 1.0e-5
    comparison = observer.compare_observation(actual, expected)
    @test !comparison["all_equal"]
    @test only(comparison["mismatches"])["path"] == "manifest.plants[1].geometry.XX"
    integer_geometry = deepcopy(expected)
    integer_geometry["manifest"]["plants"][1]["geometry"] = Dict{String,Any}("XX" => 0, "axis_internode_index" => 1)
    actual = deepcopy(integer_geometry)
    actual["manifest"]["plants"][1]["geometry"]["XX"] = 1.0e-8
    @test observer.compare_observation(actual, integer_geometry)["all_equal"]
    actual["manifest"]["plants"][1]["geometry"]["axis_internode_index"] = 1.000000001
    @test !observer.compare_observation(actual, integer_geometry)["all_equal"]
    wrong_origin = deepcopy(expected)
    wrong_origin["provenance"]["expected_data_origin"] = "Julia_observation_not_a_legacy_oracle"
    @test_throws ArgumentError observer.compare_observation(actual, wrong_origin)
    @test_throws ArgumentError observer.compare_observation(actual, expected; geometry_atol=-1.0)
end
