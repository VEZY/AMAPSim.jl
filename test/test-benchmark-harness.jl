@testitem "Benchmark reports include deterministic workload metadata" begin
    using AMAPSim.Modeling
    using TOML

    include(joinpath(pkgdir(AMAPSim), "benchmark", "benchmarks.jl"))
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
        @test sort!(collect(keys(source))) == ["path", "revision", "state", "version"]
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
    )
        source(version, revision) = Dict(
            "version" => version,
            "path" => "/checkout/$version",
            "revision" => revision,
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
                "manifest_sha256" => repeat("a", 64),
            ),
            "sources" => Dict(
                "AMAPSim" => source("0.1.0", repeat("1", 40)),
                "MultiScaleTreeGraph" => source("0.15.5", repeat("4", 40)),
                "PlantGeom" => source("0.19.2", repeat("2", 40)),
                "PlantSimEngine" => source("0.15.0", repeat("3", 40)),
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

    mktempdir() do directory
        baseline_path = joinpath(directory, "baseline.toml")
        candidate_path = joinpath(directory, "candidate.toml")
        budget_path = joinpath(directory, "budget.toml")
        output_path = joinpath(directory, "comparison.toml")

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
            "schema_version" => 1,
            "baseline_report_sha256" => baseline_sha256,
            "review_reference" => "reviewed-performance-budget-1",
            "comparability" => Dict("require_clean_sources" => true),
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

        comparison = comparison_module.compare_report_files(
            baseline_path,
            candidate_path,
            budget_path,
        )
        @test comparison["passed"]
        @test comparison["baseline_report_sha256"] == baseline_sha256
        @test comparison["candidate_report_sha256"] ==
              bytes2hex(open(SHA.sha256, candidate_path))
        checks = comparison["benchmarks"]["single_plant/synthetic"]["checks"]
        @test checks["max_time_ratio"]["maximum_allowed"] ≈ 110.0
        @test checks["max_time_ratio"]["observed_ratio"] == 1.09
        @test all(check["passed"] for check in values(checks))
        @test comparison_module.main(
            [baseline_path, candidate_path, budget_path, output_path],
        ) == 0
        @test TOML.parsefile(output_path) == comparison

        open(candidate_path, "w") do io
            TOML.print(io, synthetic_report(time_ns=111); sorted=true)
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
        @test_throws ArgumentError comparison_module.compare_report_files(
            baseline_path,
            candidate_path,
            budget_path,
        )

        mismatched_effective_provenance = synthetic_report()
        mismatched_effective_provenance["parameters"]["synthetic"]["effective_organ_symbols"][3] =
            "Flower"
        open(candidate_path, "w") do io
            TOML.print(io, mismatched_effective_provenance; sorted=true)
        end
        provenance_error = try
            comparison_module.compare_report_files(
                baseline_path,
                candidate_path,
                budget_path,
            )
            nothing
        catch error
            error
        end
        @test provenance_error isa ArgumentError
        if provenance_error isa ArgumentError
            @test provenance_error.msg ==
                  "reports are not comparable: parameter names, SHA-256 digests, " *
                  "or effective provenance differ"
        end

        mismatched_dependency = synthetic_report()
        mismatched_dependency["sources"]["MultiScaleTreeGraph"]["revision"] =
            repeat("9", 40)
        open(candidate_path, "w") do io
            TOML.print(io, mismatched_dependency; sorted=true)
        end
        @test_throws ArgumentError comparison_module.compare_report_files(
            baseline_path,
            candidate_path,
            budget_path,
        )

        dirty = synthetic_report()
        dirty["sources"]["AMAPSim"]["state"] = "dirty"
        open(candidate_path, "w") do io
            TOML.print(io, dirty; sorted=true)
        end
        @test_throws ArgumentError comparison_module.compare_report_files(
            baseline_path,
            candidate_path,
            budget_path,
        )

        diagnostic_budget = deepcopy(budget)
        diagnostic_budget["comparability"]["require_clean_sources"] = false
        open(budget_path, "w") do io
            TOML.print(io, diagnostic_budget; sorted=true)
        end
        @test comparison_module.compare_report_files(
            baseline_path,
            candidate_path,
            budget_path,
        )["passed"]

        wrong_baseline = deepcopy(budget)
        wrong_baseline["baseline_report_sha256"] = repeat("c", 64)
        open(budget_path, "w") do io
            TOML.print(io, wrong_baseline; sorted=true)
        end
        @test_throws ArgumentError comparison_module.compare_report_files(
            baseline_path,
            candidate_path,
            budget_path,
        )

        bad_budget = deepcopy(budget)
        bad_budget["benchmarks"]["single_plant/synthetic"]["max_time_rato"] = 1.1
        open(budget_path, "w") do io
            TOML.print(io, bad_budget; sorted=true)
        end
        @test_throws ArgumentError comparison_module.compare_report_files(
            baseline_path,
            candidate_path,
            budget_path,
        )

        future_report = synthetic_report()
        future_report["schema_version"] = 2
        open(candidate_path, "w") do io
            TOML.print(io, future_report; sorted=true)
        end
        open(budget_path, "w") do io
            TOML.print(io, budget; sorted=true)
        end
        @test_throws ArgumentError comparison_module.compare_report_files(
            baseline_path,
            candidate_path,
            budget_path,
        )

        open(candidate_path, "w") do io
            TOML.print(io, synthetic_report(); sorted=true)
        end
        future_budget = deepcopy(budget)
        future_budget["schema_version"] = 2
        open(budget_path, "w") do io
            TOML.print(io, future_budget; sorted=true)
        end
        @test_throws ArgumentError comparison_module.compare_report_files(
            baseline_path,
            candidate_path,
            budget_path,
        )
    end
end
