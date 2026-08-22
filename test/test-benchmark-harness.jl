@testitem "Benchmark reports include deterministic workload metadata" begin
    using AMAPSim.Modeling
    using TOML

    include(joinpath(pkgdir(AMAPSim), "benchmark", "benchmarks.jl"))
    config = merge(
        AMAPSimBenchmarks.benchmark_config(),
        (parameter_files=String[], seconds=0.01, samples=1),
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
    @test sort!(collect(keys(report["sources"]))) == [
        "AMAPSim",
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

    serialized = sprint(io -> TOML.print(io, report; sorted=true))
    @test occursin("[workloads.\"event_queue/schedule_and_drain\"]", serialized)
    @test occursin("[workloads.\"topology/minimal_initialization\"]", serialized)
end

@testitem "Benchmark comparison enforces reviewed budgets and comparability" begin
    using AMAPSim.Modeling
    using SHA
    using TOML

    include(joinpath(pkgdir(AMAPSim), "benchmark", "compare_reports.jl"))
    comparison_module = AMAPSimBenchmarkComparison

    function synthetic_report(; time_ns=100.0, memory_bytes=200, allocations=3)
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
                "manifest_sha256" => repeat("a", 64),
            ),
            "sources" => Dict(
                "AMAPSim" => source("0.1.0", repeat("1", 40)),
                "PlantGeom" => source("0.19.2", repeat("2", 40)),
                "PlantSimEngine" => source("0.15.0", repeat("3", 40)),
            ),
            "parameters" => Dict(
                "synthetic" => Dict(
                    "path" => "/private/synthetic.fpa",
                    "sha256" => repeat("b", 64),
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
                synthetic_report(time_ns=109, memory_bytes=210, allocations=3);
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
