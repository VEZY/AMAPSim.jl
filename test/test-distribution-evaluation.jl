@testmodule DistributionEvaluationFixtures begin
    using AMAPSim
    using SHA
    using TOML

    include(joinpath(pkgdir(AMAPSim), "dev", "evaluate_distribution_validation.jl"))
    const Evaluation = DistributionValidationEvaluation

    sha(text) = bytes2hex(SHA.sha256(text))
    digest(path) = bytes2hex(open(SHA.sha256, path))
    record(path) = Dict("path" => basename(path), "sha256" => digest(path))
    function save(path, data)
        open(path, "w") do io
            TOML.print(io, data; sorted=true)
        end
        return path
    end

    function fixture(directory; ncpp=3, njulia=5, assumptions=false, pending_extractor=false, overlap=false)
        extractor = joinpath(directory, "synthetic-extractor.txt")
        binary = joinpath(directory, "synthetic-engine.txt")
        write(extractor, "Synthetic test extractor identity; never executed.")
        write(binary, "Synthetic test engine identity; not an executable.")
        files = Dict("Project.toml" => sha("synthetic project"), "src/Fake.jl" => sha("synthetic source"))
        source_identity = sha(join(name * "\t" * files[name] * "\n" for name in sort!(collect(keys(files)))))
        inventory = joinpath(directory, "julia-source-inventory.toml")
        save(inventory, Dict("schema_version" => 1, "kind" => "julia_source_identity",
                             "engine_identity_sha256" => source_identity, "file_sha256" => files))
        cpp_seeds = collect(20001:(20000 + ncpp))
        julia_seeds = collect(40001:(40000 + njulia))
        overlap && (julia_seeds[1] = cpp_seeds[1])
        protocol = Dict{String,Any}(
            "schema_version" => 1, "status" => "final_proposal_pending_review",
            "execution_allowed" => false, "freeze_allowed" => false, "holdout_generated" => false,
            "profiles" => [Dict("id" => "synthetic", "stage" => 10, "fpa_sha256" => sha("synthetic FPA"),
                                "bundle_sha256" => sha("synthetic bundle"))],
            "separation" => Dict("cross_engine_seed_identity_required" => false,
                "calibration_cpp_seeds" => cpp_seeds, "calibration_julia_seeds" => julia_seeds,
                "holdout_cpp_seeds" => [30001, 30002], "holdout_julia_seeds" => [50001, 50002]),
            "prior_observations" => Dict("reserved_seeds" => [1, 2]),
            "projection" => Dict("rule" => Evaluation.PROJECTION_RULE, "scope" => Evaluation.PROJECTION_SCOPE),
            "reference" => Dict("binary_sha256" => digest(binary), "repeat_count" => 2),
            "observation_sources" => Dict(
                "cpp" => Dict("engine_identity_sha256" => digest(binary),
                              "extractor_sha256" => pending_extractor ? "pending" : digest(extractor)),
                "julia" => Dict("engine_identity_sha256" => source_identity,
                                "source_inventory_sha256" => digest(inventory),
                                "extractor_sha256" => pending_extractor ? "pending" : digest(extractor))),
            "assumptions" => Dict("iid_samples" => assumptions, "independent_streams" => assumptions),
            "methods" => Dict("alpha_per_equivalence_test" => 0.05,
                "mean_ratio_lower" => 0.95, "mean_ratio_upper" => 1.05,
                "max_population_cdf_distance" => 0.6,
                "quantile_ratio_lower" => 0.9, "quantile_ratio_upper" => 1.1,
                "quantile_probabilities" => [0.5]),
            "metrics" => [Dict("name" => name, "symbol" => spec[1], "julia_summary_field" => spec[2], "role" => spec[3])
                          for (name, spec) in Evaluation.METRIC_SPEC],
        )
        protocol_path = save(joinpath(directory, "protocol.toml"), protocol)
        protocol_sha = digest(protocol_path)
        cohorts = Dict{String,String}()
        index = Dict{String,Any}("schema_version" => 1, "kind" => "distribution_observation_index",
                                "protocol_sha256" => protocol_sha, "cohorts" => Dict{String,Any}[])
        for (engine, seeds) in (("cpp", cpp_seeds), ("julia", julia_seeds))
            role = engine == "cpp" ? "engine_binary" : "julia_source_inventory"
            engine_path = engine == "cpp" ? binary : inventory
            source_path = save(joinpath(directory, "$engine-source.toml"), Dict(
                "schema_version" => 1, "kind" => "distribution_source_receipt", "status" => "validated",
                "engine" => engine, "engine_identity_sha256" => protocol["observation_sources"][engine]["engine_identity_sha256"],
                "extractor_sha256" => digest(extractor),
                "artifacts" => [merge(record(engine_path), Dict("role" => role)),
                                merge(record(extractor), Dict("role" => "extractor"))]))
            profile = only(protocol["profiles"])
            common = Dict{String,Any}("profile_id" => "synthetic", "phase" => "calibration", "engine" => engine,
                "stage" => 10, "protocol_sha256" => protocol_sha,
                "fpa_sha256" => profile["fpa_sha256"], "bundle_sha256" => profile["bundle_sha256"],
                "axis_state_contract" => "raw_only", "export_level_projection" => Evaluation.PROJECTION_RULE,
                "export_projection_scope" => Evaluation.PROJECTION_SCOPE)
            observations = Dict{String,Any}[]
            for (rank, seed) in enumerate(seeds)
                base = 100 + mod(rank, 3)
                metrics = Dict("axis_count" => base, "element_count" => 3base,
                               "growth_unit_count" => 2base, "zone_count" => 4base, "growth_cycle_count" => 0)
                levels = Dict("U" => true, "C" => false, "Z" => true)
                normalized = joinpath(directory, "$engine-$seed-normalized.txt")
                write(normalized, "Synthetic normalized observation $engine/$seed: $base")
                repeats = engine == "cpp" || rank in (1, length(seeds)) ? 2 : 1
                captures = Dict{String,Any}[]
                for attempt in 1:repeats
                    raw = joinpath(directory, "$engine-$seed-raw-$attempt.txt")
                    write(raw, "Synthetic raw test capture $engine/$seed/$attempt")
                    push!(captures, Dict("capture_id" => "$engine-$seed-$attempt", "raw" => record(raw),
                        "normalized" => record(normalized), "process_exitcode" => (engine == "cpp" ? 1 : 0),
                        "termsignal" => 0, "harness_exitcode" => 0))
                end
                preflight = merge(common, Dict("schema_version" => 1, "kind" => "distribution_preflight_receipt",
                    "status" => "validated", "seed" => seed, "source_receipt_sha256" => digest(source_path),
                    "metrics" => metrics, "exported_levels" => levels, "captures" => captures))
                if engine == "cpp"
                    preflight["topology_simplification"] = 0
                    preflight["geometry_simplification"] = 0
                end
                preflight_path = save(joinpath(directory, "$engine-$seed-preflight.toml"), preflight)
                push!(observations, Dict("seed" => seed, "metrics" => copy(metrics), "exported_levels" => copy(levels),
                                         "preflight_receipt" => record(preflight_path)))
            end
            cohort = merge(common, Dict("schema_version" => 1, "kind" => "distribution_observations",
                "source_receipt" => record(source_path), "observations" => observations))
            path = save(joinpath(directory, "$engine-calibration.toml"), cohort)
            cohorts[engine] = path
            push!(index["cohorts"], merge(record(path), Dict("profile_id" => "synthetic", "phase" => "calibration", "engine" => engine)))
            # Deliberately nonexistent. Calibration must never open, stat or
            # hash these observation paths, even when listed in the index.
            push!(index["cohorts"], Dict("profile_id" => "synthetic", "phase" => "holdout", "engine" => engine,
                "path" => "$engine-HOLDOUT-MUST-NOT-BE-OPENED.toml", "sha256" => repeat("f", 64)))
        end
        index_path = save(joinpath(directory, "index.toml"), index)
        return (; directory, protocol, protocol_path, index, index_path, cohorts)
    end

    function change_cohort(fixture, engine, change)
        path = fixture.cohorts[engine]
        data = TOML.parsefile(path)
        change(data)
        save(path, data)
        index = TOML.parsefile(fixture.index_path)
        only(row for row in index["cohorts"] if row["engine"] == engine && row["phase"] == "calibration")["sha256"] = digest(path)
        save(fixture.index_path, index)
    end

    function change_preflight(fixture, engine, rank, change)
        change_cohort(fixture, engine, data -> begin
            row = data["observations"][rank]
            path = joinpath(fixture.directory, row["preflight_receipt"]["path"])
            receipt = TOML.parsefile(path)
            change(receipt)
            save(path, receipt)
            row["preflight_receipt"]["sha256"] = digest(path)
        end)
    end
end

@testitem "Distribution cohort adapter reads unpaired plants and excludes technical repeats from N" setup=[DistributionEvaluationFixtures] begin
    using .DistributionEvaluationFixtures: Evaluation, fixture
    using TOML

    mktempdir() do directory
        f = fixture(directory)
        result = Evaluation.evaluate_cohorts(f.protocol_path, f.index_path)
        row = only(result["results"])
        @test row["n_cpp"] == 3
        @test row["n_julia"] == 5
        @test row["metrics"]["axis_count"]["mean"]["n_cpp"] == 3
        @test row["metrics"]["axis_count"]["mean"]["n_julia"] == 5
        @test result["scientific_acceptance"] === false
        @test result["criteria_satisfied"] === false
        @test result["simulation_started"] === false
        @test result["phase"] == "calibration"
        @test !isfile(joinpath(directory, "cpp-HOLDOUT-MUST-NOT-BE-OPENED.toml"))
        @test !isfile(joinpath(directory, "julia-HOLDOUT-MUST-NOT-BE-OPENED.toml"))
        observations = Evaluation.load_observations(f.cohorts["cpp"], f.protocol_path)
        @test Set(keys(observations["samples"])) == Set((20001, 20002, 20003))
        @test sum(row["technical_captures"] for row in values(observations["samples"])) == 6
        output = joinpath(directory, "report.toml")
        @test Evaluation.write_report(output, result) == realpath(output)
        @test TOML.parsefile(output) == result
        @test_throws ArgumentError Evaluation.write_report(output, result)
        @test_throws ArgumentError Evaluation.evaluate_cohorts(f.protocol_path, f.index_path; phase=:holdout)
    end
end

@testitem "Numerical distribution criteria never confer scientific acceptance on a proposal" setup=[DistributionEvaluationFixtures] begin
    using .DistributionEvaluationFixtures: Evaluation, fixture

    mktempdir() do directory
        f = fixture(directory; ncpp=32, njulia=32, assumptions=true)
        result = Evaluation.evaluate_cohorts(f.protocol_path, f.index_path)
        @test result["criteria_satisfied"] === true
        @test result["scientific_acceptance"] === false
        @test result["protocol_status"] == "final_proposal_pending_review"
        @test only(result["results"])["metrics"]["growth_cycle_count"]["equivalent"] === false
        @test only(result["results"])["optional_metric"] == "growth_cycle_count"
    end
end

@testitem "Pending distribution proposals block holdout before opening downstream evidence" setup=[DistributionEvaluationFixtures] begin
    using .DistributionEvaluationFixtures: Evaluation, fixture, save
    using TOML

    mktempdir() do directory
        f = fixture(directory)
        missing_index = joinpath(directory, "INDEX-MUST-NOT-BE-OPENED.toml")
        caught = try
            Evaluation.evaluate_cohorts(f.protocol_path, missing_index; phase=:holdout)
            nothing
        catch error
            error
        end
        @test caught isa ArgumentError
        @test occursin("pending proposal cannot open holdout", sprint(showerror, caught))
        @test !ispath(missing_index)

        data = TOML.parsefile(f.cohorts["cpp"])
        data["phase"] = "holdout"
        # A real cohort TOML exists, but its artifact target must remain unread.
        # The specific guard message distinguishes this from a missing-file
        # failure after attempting to resolve the source/preflight evidence.
        data["source_receipt"] = Dict("path" => "SOURCE-MUST-NOT-BE-OPENED.toml", "sha256" => repeat("f", 64))
        path = save(joinpath(directory, "holdout-sentinel.toml"), data)
        caught = try
            Evaluation.load_observations(path, f.protocol_path)
            nothing
        catch error
            error
        end
        @test caught isa ArgumentError
        @test occursin("pending proposal cannot open holdout", sprint(showerror, caught))
        @test !ispath(joinpath(directory, "SOURCE-MUST-NOT-BE-OPENED.toml"))
    end
end

@testitem "Distribution observations reject missing duplicate and incompatible identities" setup=[DistributionEvaluationFixtures] begin
    using .DistributionEvaluationFixtures: Evaluation, fixture, change_cohort
    for change in (
        data -> pop!(data["observations"]),
        data -> push!(data["observations"], deepcopy(first(data["observations"]))),
        data -> data["observations"][1]["seed"] = 1,
        data -> data["profile_id"] = "other",
        data -> data["stage"] = 11,
        data -> data["fpa_sha256"] = repeat("a", 64),
        data -> data["axis_state_contract"] = "historical_012",
        data -> data["export_projection_scope"] = "simplified_topology",
        data -> data["export_level_projection"] = "candidate_containers",
        data -> data["observations"][1]["metrics"]["axis_count"] = true,
        data -> pop!(data["observations"][1]["metrics"], "zone_count"),
        data -> data["observations"][1]["exported_levels"]["U"] = false,
    )
        mktempdir() do directory
            f = fixture(directory)
            change_cohort(f, "cpp", change)
            @test_throws ArgumentError Evaluation.evaluate_cohorts(f.protocol_path, f.index_path)
        end
    end
end

@testitem "Distribution preflight binds retained artifacts counts status and repeat identity" setup=[DistributionEvaluationFixtures] begin
    using .DistributionEvaluationFixtures: Evaluation, fixture, change_preflight
    for change in (
        data -> data["status"] = "failed",
        data -> data["seed"] = 20002,
        data -> data["stage"] = 11,
        data -> data["topology_simplification"] = 3,
        data -> data["metrics"]["axis_count"] += 1,
        data -> data["source_receipt_sha256"] = repeat("a", 64),
        data -> pop!(data["captures"]),
        data -> data["captures"][1]["termsignal"] = 15,
        data -> data["captures"][1]["harness_exitcode"] = 1,
        data -> data["captures"][1]["process_exitcode"] = 9,
        data -> data["captures"][2]["capture_id"] = data["captures"][1]["capture_id"],
        data -> data["captures"][2]["raw"] = deepcopy(data["captures"][1]["raw"]),
        data -> data["captures"][1]["raw"]["sha256"] = repeat("0", 64),
    )
        mktempdir() do directory
            f = fixture(directory)
            change_preflight(f, "cpp", 1, change)
            @test_throws ArgumentError Evaluation.evaluate_cohorts(f.protocol_path, f.index_path)
        end
    end
    mktempdir() do directory
        f = fixture(directory)
        write(joinpath(directory, "synthetic-engine.txt"), "tampered retained engine")
        @test_throws ArgumentError Evaluation.evaluate_cohorts(f.protocol_path, f.index_path)
    end
end

@testitem "Distribution adapter refuses contaminated or unpinned proposals and execution options" setup=[DistributionEvaluationFixtures] begin
    using .DistributionEvaluationFixtures: Evaluation, fixture
    for options in ((; overlap=true), (; pending_extractor=true))
        mktempdir() do directory
            f = fixture(directory; options...)
            @test_throws ArgumentError Evaluation.evaluate_cohorts(f.protocol_path, f.index_path)
        end
    end
    @test_throws ArgumentError Evaluation.main(["--execute", "true"])
    @test_throws ArgumentError Evaluation.main(["--phase", "calibration"])
    @test_throws ArgumentError Evaluation.main(["--index"])
end
