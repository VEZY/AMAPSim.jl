@testitem "Benchmark reports include deterministic workload metadata" begin
    using AMAPSim.Modeling
    using TOML

    include(joinpath(pkgdir(AMAPSim), "benchmark", "benchmarks.jl"))
    mktempdir() do directory
        source_path = joinpath(directory, "source.jl")
        write(source_path, "value = 1\n")
        expected_hash = bytes2hex(AMAPSimBenchmarks.Pkg.GitTools.tree_hash(directory))
        source = AMAPSimBenchmarks._registry_tree_metadata(directory, expected_hash)
        @test source["revision_kind"] == "git-tree-sha1"
        @test source["revision"] == source["observed_tree_hash"] == expected_hash
        @test source["state"] == "clean"
        write(source_path, "value = 2\n")
        changed = AMAPSimBenchmarks._registry_tree_metadata(directory, expected_hash)
        @test changed["state"] == "dirty"
        @test changed["observed_tree_hash"] != expected_hash
        @test_throws ArgumentError AMAPSimBenchmarks._registry_tree_metadata(
            directory, "unknown",
        )
    end
    default_config = withenv(
        "AMAPSIM_BENCHMARK_COFFEE_LEAF" => nothing,
    ) do
        AMAPSimBenchmarks.benchmark_config()
    end
    @test !default_config.coffee_leaf
    @test !AMAPSimBenchmarks._COFFEE_LEAF_FIXTURE_LOADED[]
    @test withenv("AMAPSIM_BENCHMARK_COFFEE_LEAF" => "true") do
        AMAPSimBenchmarks.benchmark_config().coffee_leaf
    end
    @test_throws ArgumentError withenv(
        "AMAPSIM_BENCHMARK_COFFEE_LEAF" => "not-a-boolean",
    ) do
        AMAPSimBenchmarks.benchmark_config()
    end
    default_suite, default_parameter_metadata =
        AMAPSimBenchmarks.benchmark_suite(default_config)
    @test !haskey(default_suite, "coffee_leaf")
    @test !haskey(default_parameter_metadata, "task13_coffee_leaf")
    config = merge(
        default_config,
        (
            parameter_files=String[],
            seconds=0.01,
            samples=1,
            coffee_leaf=false,
        ),
    )
    suite, parameter_metadata = AMAPSimBenchmarks.benchmark_suite(config)
    results = AMAPSimBenchmarks.BenchmarkTools.run(
        suite;
        seconds=config.seconds,
        samples=config.samples,
        verbose=false,
    )
    workloads = AMAPSimBenchmarks.benchmark_workloads(config)
    report = AMAPSimBenchmarks.benchmark_report(
        results,
        config,
        parameter_metadata,
        workloads,
    )

    @test sort!(collect(keys(report))) == [
        "benchmarks",
        "metadata",
        "parameters",
        "schema_version",
        "sources",
        "workloads",
    ]
    @test report["schema_version"] == 1
    @test report["metadata"]["manifest_sha256"] isa String
    @test length(report["metadata"]["manifest_sha256"]) == 64
    @test !report["metadata"]["coffee_leaf_enabled"]
    @test report["metadata"]["coffee_leaf_benchmark_horizon"] == 3
    @test report["metadata"]["coffee_leaf_benchmark_seed"] == 2026
    @test report["metadata"]["coffee_leaf_profile_index"] == 3
    @test report["metadata"]["coffee_leaf_profile_name"] ==
          "Opposite leaf pairs"
    @test sort!(collect(keys(report["sources"]))) == [
        "AMAPSim",
        "MultiScaleTreeGraph",
        "PlantGeom",
        "PlantSimEngine",
    ]
    for source in values(report["sources"])
        @test source["revision_kind"] in ("git-commit", "git-tree-sha1")
        expected_keys = ["path", "revision", "revision_kind", "state", "version"]
        source["revision_kind"] == "git-tree-sha1" &&
            push!(expected_keys, "observed_tree_hash")
        @test sort!(collect(keys(source))) == sort!(expected_keys)
        @test source["state"] in ("clean", "dirty", "unavailable")
    end
    @test workloads["event_queue/schedule_and_drain"] == Dict(
        "scheduled_event_count" => config.queue_events,
        "processed_event_count" => config.queue_events,
        "node_count" => 0,
    )
    @test workloads["topology/minimal_initialization"] == Dict(
        "node_count" => 10,
        "plant_count" => 1,
        "axis_count" => 1,
        "internode_count" => 1,
        "processed_event_count" => 0,
    )
    small_compile = workloads["native_scene/compile_small"]
    small_run = workloads["native_scene/run_small"]
    branching_compile = workloads["native_scene/compile_branching"]
    branching_run = workloads["native_scene/run_branching"]
    @test small_compile["plant_count"] == 2
    @test small_compile["model_instance_count"] == 2
    @test small_run == small_compile
    @test branching_compile["plant_count"] == 1
    @test branching_compile["axis_count"] == 1
    @test branching_run["axis_count"] > branching_compile["axis_count"]
    @test branching_run["model_object_count"] > branching_compile["model_object_count"]
    @test branching_run["processed_event_count"] > 0
    @test isempty(parameter_metadata)
    @test !AMAPSimBenchmarks._COFFEE_LEAF_FIXTURE_LOADED[]
    @test haskey(report["benchmarks"], "event_queue/schedule_and_drain")
    @test haskey(report["benchmarks"], "topology/minimal_initialization")
    for name in (
        "native_scene/compile_small",
        "native_scene/run_small",
        "native_scene/compile_branching",
        "native_scene/run_branching",
    )
        @test haskey(report["benchmarks"], name)
    end
    @test !any(
        name -> startswith(name, "coffee_leaf/"),
        keys(report["benchmarks"]),
    )
    @test !any(
        name -> startswith(name, "coffee_leaf/"),
        keys(report["workloads"]),
    )

    serialized = sprint(io -> TOML.print(io, report; sorted=true))
    @test occursin("[workloads.\"event_queue/schedule_and_drain\"]", serialized)
    @test occursin("[workloads.\"topology/minimal_initialization\"]", serialized)
    @test !occursin("[workloads.\"coffee_leaf/finalization\"]", serialized)
end

@testitem "Opt-in coffee benchmarks declare direct native Leaf workloads lazily" begin
    using AMAPSim.Modeling

    include(joinpath(pkgdir(AMAPSim), "benchmark", "benchmarks.jl"))
    default_config = withenv(
        "AMAPSIM_BENCHMARK_COFFEE_LEAF" => nothing,
    ) do
        AMAPSimBenchmarks.benchmark_config()
    end
    config = merge(
        default_config,
        (
            parameter_files=String[],
            seconds=0.01,
            samples=1,
            coffee_leaf=true,
        ),
    )

    @test !AMAPSimBenchmarks._COFFEE_LEAF_FIXTURE_LOADED[]
    suite, parameter_metadata = AMAPSimBenchmarks.benchmark_suite(config)
    @test AMAPSimBenchmarks._COFFEE_LEAF_FIXTURE_LOADED[]
    @test sort!(String.(collect(keys(suite["coffee_leaf"])))) == [
        "finalization",
        "geometry_construction",
        "lifecycle_continuation",
        "topology_growth",
    ]
    @test AMAPSimBenchmarks.COFFEE_LEAF_BENCHMARK_KEYS == (
        "coffee_leaf/topology_growth",
        "coffee_leaf/finalization",
        "coffee_leaf/geometry_construction",
        "coffee_leaf/lifecycle_continuation",
    )

    metadata = parameter_metadata["task13_coffee_leaf"]
    @test metadata["path"] ==
          AMAPSimBenchmarks._coffee_leaf_parameter_path()
    @test metadata["sha256"] isa String
    @test length(metadata["sha256"]) == 64
    @test metadata["raw_program_count"] == 3
    @test metadata["effective_program_count"] == 3
    @test metadata["raw_organ_symbols"] == fill("Internode", 3)
    @test metadata["effective_organ_symbols"] == [
        "Internode",
        "Internode",
        "Leaf",
    ]
    @test metadata["mapped_profile_index"] == 3
    @test metadata["mapped_profile_name"] == "Opposite leaf pairs"

    @test AMAPSimBenchmarks._COFFEE_LEAF_DELTA_FIELDS == (
        "development_time",
        "leaf_program_axis_count",
        "realized_leaf_program_axis_count",
        "pending_leaf_program_axis_count",
        "native_leaf_count",
        "model_object_count",
        "model_revision",
        "registered_leaf_object_count",
        "registered_leaf_identity_count",
        "geometry_owner_count",
        "native_leaf_geometry_owner_count",
        "estimated_leaf_area_cm2",
        "estimated_leaf_area_m2",
        "pipe_supported_leaf_area_m2",
    )
end

@testitem "Benchmark comparison enforces reviewed budgets and comparability" begin
    using AMAPSim.Modeling
    using SHA
    using TOML

    include(joinpath(pkgdir(AMAPSim), "benchmark", "compare_reports.jl"))
    comparison_module = AMAPSimBenchmarkComparison

    function synthetic_report(
        ;
        time_ns=100.0,
        memory_bytes=200,
        allocations=3,
        parameter_path="/private/synthetic.fpa",
        manifest_sha256=repeat("a", 64),
        source_revisions=Dict{String,String}(),
    )
        source(name, version, revision) = Dict(
            "version" => version,
            "path" => "/checkout/$version",
            "revision" => get(source_revisions, name, revision),
            "state" => "clean",
        )
        return Dict(
            "schema_version" => 1,
            "metadata" => Dict(
                "julia_version" => "1.11.7",
                "kernel" => "Darwin",
                "architecture" => "aarch64",
                "cpu" => "test-cpu",
                "threads" => 1,
                "plantsimengine_version" => "0.15.0",
                "development_increment" => 1.0,
                "random_seed" => 1,
                "retained_outputs" => "none",
                "steps" => 1,
                "plants" => 2,
                "queue_events" => 1_000,
                "seconds" => 1.0,
                "samples" => 3,
                "coffee_leaf_enabled" => false,
                "manifest_sha256" => manifest_sha256,
            ),
            "sources" => Dict(
                "AMAPSim" => source("AMAPSim", "0.1.0", repeat("1", 40)),
                "MultiScaleTreeGraph" =>
                    source("MultiScaleTreeGraph", "0.15.5", repeat("4", 40)),
                "PlantGeom" => source("PlantGeom", "0.19.2", repeat("2", 40)),
                "PlantSimEngine" =>
                    source("PlantSimEngine", "0.15.0", repeat("3", 40)),
            ),
            "parameters" => Dict(
                "synthetic" => Dict(
                    "path" => parameter_path,
                    "sha256" => repeat("b", 64),
                    "raw_organ_symbols" => fill("Internode", 3),
                    "effective_organ_symbols" => [
                        "Internode",
                        "Internode",
                        "Leaf",
                    ],
                    "mapped_profile_index" => 3,
                    "mapped_profile_name" => "Opposite leaf pairs",
                ),
            ),
            "workloads" => Dict(
                "single_plant/synthetic" => Dict(
                    "node_count" => 10,
                    "processed_event_count" => 2,
                ),
            ),
            "benchmarks" => Dict(
                "single_plant/synthetic" => Dict(
                    "time_ns" => time_ns,
                    "memory_bytes" => memory_bytes,
                    "allocations" => allocations,
                ),
            ),
        )
    end

    source_transition(baseline_revision, candidate_revision) = Dict(
        "baseline_revision" => baseline_revision,
        "candidate_revision" => candidate_revision,
    )

    function argument_error_message(f)
        caught = try
            f()
            nothing
        catch error
            error
        end
        @test caught isa ArgumentError
        return caught isa ArgumentError ? caught.msg : ""
    end

    mktempdir() do directory
        baseline_path = joinpath(directory, "baseline.toml")
        candidate_path = joinpath(directory, "candidate.toml")
        budget_path = joinpath(directory, "budget.toml")
        output_path = joinpath(directory, "comparison.toml")
        snapshot_path = joinpath(directory, "snapshot.toml")

        function current_comparison_error_message()
            return argument_error_message() do
                comparison_module.compare_report_files(
                    baseline_path,
                    candidate_path,
                    budget_path,
                )
            end
        end

        open(snapshot_path, "w") do io
            TOML.print(io, Dict("marker" => "before"); sorted=true)
        end
        snapshot_bytes = read(snapshot_path)
        snapshot_sha256 = bytes2hex(SHA.sha256(snapshot_bytes))
        open(snapshot_path, "w") do io
            TOML.print(io, Dict("marker" => "after"); sorted=true)
        end
        snapshot = comparison_module._parse_toml_snapshot(
            snapshot_bytes,
            "synthetic snapshot",
        )
        @test snapshot.document == Dict("marker" => "before")
        @test snapshot.sha256 == snapshot_sha256
        @test snapshot.sha256 != bytes2hex(SHA.sha256(read(snapshot_path)))

        open(baseline_path, "w") do io
            TOML.print(io, synthetic_report(); sorted=true)
        end
        open(candidate_path, "w") do io
            TOML.print(
                io,
                synthetic_report(
                    time_ns=109,
                    memory_bytes=210,
                    allocations=3,
                    parameter_path="/another/checkout/synthetic.fpa",
                );
                sorted=true,
            )
        end
        baseline_sha256 = bytes2hex(open(SHA.sha256, baseline_path))
        budget = Dict(
            "schema_version" => 2,
            "baseline_report_sha256" => baseline_sha256,
            "review_reference" => "reviewed-performance-budget-1",
            "comparability" => Dict(
                "require_clean_sources" => true,
                "source_transitions" => Dict{String,Any}(),
            ),
            "benchmarks" => Dict(
                "single_plant/synthetic" => Dict(
                    "max_time_ratio" => 1.10,
                    "max_memory_ratio" => 1.10,
                    "max_allocations" => 3,
                ),
            ),
        )
        open(budget_path, "w") do io
            TOML.print(io, budget; sorted=true)
        end
        budget_sha256 = bytes2hex(open(SHA.sha256, budget_path))

        comparison = comparison_module.compare_report_files(
            baseline_path,
            candidate_path,
            budget_path,
        )
        @test comparison["passed"]
        @test comparison["schema_version"] == 2
        @test comparison["baseline_report_sha256"] == baseline_sha256
        @test comparison["candidate_report_sha256"] ==
              bytes2hex(open(SHA.sha256, candidate_path))
        @test comparison["budget_sha256"] == budget_sha256
        @test isempty(comparison["source_transitions"])
        checks = comparison["benchmarks"]["single_plant/synthetic"]["checks"]
        @test checks["max_time_ratio"]["maximum_allowed"] ≈ 110.0
        @test checks["max_time_ratio"]["observed_ratio"] == 1.09
        @test all(check["passed"] for check in values(checks))
        @test comparison_module.main(
            [baseline_path, candidate_path, budget_path, output_path],
        ) == 0
        @test TOML.parsefile(output_path) == comparison

        amapsim_candidate_revision = repeat("8", 40)
        plantsimengine_candidate_revision = repeat("9", 40)
        transitioned_candidate = synthetic_report(
            source_revisions=Dict(
                "AMAPSim" => amapsim_candidate_revision,
                "PlantSimEngine" => plantsimengine_candidate_revision,
            ),
        )
        transitioned_budget = deepcopy(budget)
        transitioned_budget["comparability"]["source_transitions"] = Dict(
            "AMAPSim" => source_transition(
                repeat("1", 40),
                amapsim_candidate_revision,
            ),
            "PlantSimEngine" => source_transition(
                repeat("3", 40),
                plantsimengine_candidate_revision,
            ),
        )
        open(candidate_path, "w") do io
            TOML.print(io, transitioned_candidate; sorted=true)
        end
        open(budget_path, "w") do io
            TOML.print(io, transitioned_budget; sorted=true)
        end
        transitioned = comparison_module.compare_report_files(
            baseline_path,
            candidate_path,
            budget_path,
        )
        @test transitioned["passed"]
        @test transitioned["budget_sha256"] ==
              bytes2hex(open(SHA.sha256, budget_path))
        @test Set(keys(transitioned["source_transitions"])) ==
              Set(["AMAPSim", "PlantSimEngine"])
        @test transitioned["source_transitions"]["AMAPSim"]["baseline"]["revision"] ==
              repeat("1", 40)
        @test transitioned["source_transitions"]["AMAPSim"]["candidate"]["revision"] ==
              amapsim_candidate_revision
        @test transitioned["source_transitions"]["PlantSimEngine"]["baseline"]["state"] ==
              "clean"
        @test transitioned["source_transitions"]["PlantSimEngine"]["candidate"]["revision"] ==
              plantsimengine_candidate_revision
        for transition in values(transitioned["source_transitions"])
            for endpoint in ("baseline", "candidate")
                @test Set(keys(transition[endpoint])) ==
                      Set(["revision", "state", "version"])
                @test !haskey(transition[endpoint], "path")
            end
        end
        @test comparison_module.main(
            [baseline_path, candidate_path, budget_path, output_path],
        ) == 0
        @test TOML.parsefile(output_path) == transitioned

        wrong_endpoint_budget = deepcopy(budget)
        wrong_endpoint_budget["comparability"]["source_transitions"] = Dict(
            "PlantSimEngine" => source_transition(repeat("3", 40), repeat("8", 40)),
        )
        no_op_budget = deepcopy(budget)
        no_op_budget["comparability"]["source_transitions"] = Dict(
            "PlantSimEngine" => source_transition(repeat("3", 40), repeat("3", 40)),
        )
        unknown_source_budget = deepcopy(budget)
        unknown_source_budget["comparability"]["source_transitions"] = Dict(
            "PlantMeteo" => source_transition(repeat("5", 40), repeat("6", 40)),
        )
        dirty_transition_budget = deepcopy(transitioned_budget)
        dirty_transition_budget["comparability"]["require_clean_sources"] = false
        dirty_transition_candidate = deepcopy(transitioned_candidate)
        dirty_transition_candidate["sources"]["PlantSimEngine"]["state"] = "dirty"
        unavailable_transition_candidate = deepcopy(transitioned_candidate)
        unavailable_transition_candidate["sources"]["PlantSimEngine"]["state"] =
            "unavailable"
        unavailable_transition_candidate["sources"]["PlantSimEngine"]["revision"] =
            "unavailable"
        changed_version_candidate = deepcopy(transitioned_candidate)
        changed_version_candidate["sources"]["PlantSimEngine"]["version"] = "0.16.0"
        changed_manifest_candidate = synthetic_report(
            manifest_sha256=repeat("c", 64),
            source_revisions=Dict(
                "AMAPSim" => amapsim_candidate_revision,
                "PlantSimEngine" => plantsimengine_candidate_revision,
            ),
        )
        manifest_mismatch_message =
            "reports are not comparable: metadata.manifest_sha256 differs " *
            "($(repr(repeat("a", 64))) != $(repr(repeat("c", 64))))"

        rejected_comparisons = (
            (
                name="undeclared AMAPSim revision",
                candidate=synthetic_report(
                    source_revisions=Dict("AMAPSim" => amapsim_candidate_revision),
                ),
                budget=budget,
                expected=
                    "reports are not comparable: undeclared AMAPSim source transition",
            ),
            (
                name="incorrect candidate endpoint",
                candidate=synthetic_report(
                    source_revisions=Dict(
                        "PlantSimEngine" => plantsimengine_candidate_revision,
                    ),
                ),
                budget=wrong_endpoint_budget,
                expected=
                    "candidate.sources.PlantSimEngine.revision does not match " *
                    "the reviewed transition",
            ),
            (
                name="no-op transition",
                candidate=transitioned_candidate,
                budget=no_op_budget,
                expected=
                    "budget.comparability.source_transitions.PlantSimEngine " *
                    "must declare two different revisions",
            ),
            (
                name="unknown source",
                candidate=transitioned_candidate,
                budget=unknown_source_budget,
                expected=
                    "budget.comparability.source_transitions has unknown sources: PlantMeteo",
            ),
            (
                name="dirty transition endpoint",
                candidate=dirty_transition_candidate,
                budget=dirty_transition_budget,
                expected=
                    "reports are not comparable: declared PlantSimEngine " *
                    "source transition requires clean baseline and candidate sources",
            ),
            (
                name="unavailable transition endpoint",
                candidate=unavailable_transition_candidate,
                budget=dirty_transition_budget,
                expected=
                    "reports are not comparable: declared PlantSimEngine " *
                    "source transition requires clean baseline and candidate sources",
            ),
            (
                name="changed package version",
                candidate=changed_version_candidate,
                budget=transitioned_budget,
                expected=
                    "reports are not comparable: declared PlantSimEngine " *
                    "source transition changes package version",
            ),
            (
                name="changed manifest",
                candidate=changed_manifest_candidate,
                budget=transitioned_budget,
                expected=manifest_mismatch_message,
            ),
        )
        for rejected in rejected_comparisons
            @testset "$(rejected.name)" begin
                open(candidate_path, "w") do io
                    TOML.print(io, rejected.candidate; sorted=true)
                end
                open(budget_path, "w") do io
                    TOML.print(io, rejected.budget; sorted=true)
                end
                @test current_comparison_error_message() == rejected.expected
            end
        end

        open(candidate_path, "w") do io
            TOML.print(io, synthetic_report(time_ns=111); sorted=true)
        end
        open(budget_path, "w") do io
            TOML.print(io, budget; sorted=true)
        end
        failed = comparison_module.compare_report_files(
            baseline_path,
            candidate_path,
            budget_path,
        )
        @test !failed["passed"]
        @test !failed["benchmarks"]["single_plant/synthetic"]["passed"]

        mismatched = synthetic_report()
        mismatched["workloads"]["single_plant/synthetic"]["node_count"] = 11
        open(candidate_path, "w") do io
            TOML.print(io, mismatched; sorted=true)
        end
        @test current_comparison_error_message() ==
              "reports are not comparable: deterministic workloads differ"

        mismatched_effective_provenance = synthetic_report()
        mismatched_effective_provenance["parameters"]["synthetic"]["effective_organ_symbols"][3] =
            "Flower"
        open(candidate_path, "w") do io
            TOML.print(io, mismatched_effective_provenance; sorted=true)
        end
        @test current_comparison_error_message() ==
              "reports are not comparable: parameter names, SHA-256 digests, " *
              "or effective provenance differ"

        mismatched_dependency = synthetic_report()
        mismatched_dependency["sources"]["MultiScaleTreeGraph"]["revision"] =
            repeat("9", 40)
        open(candidate_path, "w") do io
            TOML.print(io, mismatched_dependency; sorted=true)
        end
        @test current_comparison_error_message() ==
              "reports are not comparable: undeclared MultiScaleTreeGraph source transition"

        dirty = synthetic_report()
        dirty["sources"]["AMAPSim"]["state"] = "dirty"
        open(candidate_path, "w") do io
            TOML.print(io, dirty; sorted=true)
        end
        @test current_comparison_error_message() ==
              "reports are not comparable: undeclared AMAPSim source transition"

        diagnostic_budget = deepcopy(budget)
        diagnostic_budget["comparability"]["require_clean_sources"] = false
        open(budget_path, "w") do io
            TOML.print(io, diagnostic_budget; sorted=true)
        end
        @test current_comparison_error_message() ==
              "reports are not comparable: undeclared AMAPSim source transition"

        open(baseline_path, "w") do io
            TOML.print(io, dirty; sorted=true)
        end
        open(candidate_path, "w") do io
            TOML.print(io, dirty; sorted=true)
        end
        diagnostic_budget["baseline_report_sha256"] =
            bytes2hex(open(SHA.sha256, baseline_path))
        open(budget_path, "w") do io
            TOML.print(io, diagnostic_budget; sorted=true)
        end
        @test comparison_module.compare_report_files(
            baseline_path,
            candidate_path,
            budget_path,
        )["passed"]

        open(baseline_path, "w") do io
            TOML.print(io, synthetic_report(); sorted=true)
        end
        open(candidate_path, "w") do io
            TOML.print(io, synthetic_report(); sorted=true)
        end
        @test bytes2hex(open(SHA.sha256, baseline_path)) == baseline_sha256

        wrong_baseline = deepcopy(budget)
        wrong_baseline["baseline_report_sha256"] = repeat("c", 64)
        open(budget_path, "w") do io
            TOML.print(io, wrong_baseline; sorted=true)
        end
        @test current_comparison_error_message() ==
              "baseline report SHA-256 does not match the reviewed budget: $baseline_sha256"

        bad_budget = deepcopy(budget)
        bad_budget["benchmarks"]["single_plant/synthetic"]["max_time_rato"] = 1.1
        open(budget_path, "w") do io
            TOML.print(io, bad_budget; sorted=true)
        end
        @test current_comparison_error_message() ==
              "budget.benchmarks.single_plant/synthetic has unknown limits: max_time_rato"

        future_report = synthetic_report()
        future_report["schema_version"] = 2
        open(candidate_path, "w") do io
            TOML.print(io, future_report; sorted=true)
        end
        open(budget_path, "w") do io
            TOML.print(io, budget; sorted=true)
        end
        @test current_comparison_error_message() ==
              "candidate schema_version must be 1, got 2"

        open(candidate_path, "w") do io
            TOML.print(io, synthetic_report(); sorted=true)
        end
        future_budget = deepcopy(budget)
        future_budget["schema_version"] = 3
        open(budget_path, "w") do io
            TOML.print(io, future_budget; sorted=true)
        end
        @test current_comparison_error_message() ==
              "budget schema_version must be 2, got 3"

        legacy_budget = deepcopy(budget)
        legacy_budget["schema_version"] = 1
        open(budget_path, "w") do io
            TOML.print(io, legacy_budget; sorted=true)
        end
        @test current_comparison_error_message() ==
              "budget schema_version must be 2, got 1"
    end
end
