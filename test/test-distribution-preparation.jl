@testmodule DistributionPreparationSupport begin
    using AMAPSim
    using TOML

    include(joinpath(pkgdir(AMAPSim), "dev", "prepare_distribution_validation.jl"))
    const Preparation = DistributionValidationPreparation
    const PROTOCOL = joinpath(
        pkgdir(AMAPSim), "reference", "legacy", "distributions", "proposed-v1", "protocol.toml",
    )

    proposal() = TOML.parsefile(PROTOCOL)

    function mutated(change)
        value = proposal()
        change(value)
        return value
    end

    function mirror_inputs(directory)
        package_root = pkgdir(AMAPSim)
        root = joinpath(directory, "input-mirror")
        mkpath(root)
        value = proposal()
        projection = value["projection"]
        receipt = TOML.parsefile(joinpath(package_root, projection["validation_receipt_path"]))
        paths = Set([relpath(PROTOCOL, package_root), value["reference"]["contract_path"],
            projection["validation_receipt_path"]])
        union!(paths, (p["path"] for p in value["tool_pins"]))
        union!(paths, (p["path"] for p in value["prior_observations"]["files"]))
        union!(paths, (p["template_path"] for p in value["profiles"]))
        union!(paths, projection["source_paths"])
        union!(paths, (path for path in keys(receipt["file_sha256"]) if path != "test/Manifest-v1.13.toml"))
        for path in paths
            destination = joinpath(root, path)
            mkpath(dirname(destination))
            cp(joinpath(package_root, path), destination)
        end
        return (; root, protocol=joinpath(root, relpath(PROTOCOL, package_root)))
    end
end

@testitem "Distribution proposal checks pins and emits only a blocked plan" setup=[DistributionPreparationSupport] begin
    using AMAPSim
    using TOML
    using .DistributionPreparationSupport: Preparation, PROTOCOL, proposal

    plan = Preparation.prepare_plan(PROTOCOL)
    @test plan["status"] == "valid_proposal_execution_blocked"
    @test plan["execution_allowed"] === false
    @test plan["freeze_allowed"] === false
    @test plan["results_evaluated"] === false
    @test length(plan["blockers"]) == count(g -> !g["resolved"], proposal()["freeze_gates"])
    @test plan["prior_metadata_files_verified"] >= 78
    @test length(plan["cohorts"]) == 8
    @test sum(length(c["seeds"]) for c in plan["cohorts"]) == 2176
    @test all(c["execution_allowed"] === false for c in plan["cohorts"])
    @test length(plan["jobs"]) == 2176
    @test sum(j["repeat_count"] for j in plan["jobs"]) == 3272
    @test all(haskey(j, key) for j in plan["jobs"] for key in ("phase", "profile", "engine", "seed"))
    @test Set(c["engine"] for c in plan["cohorts"]) == Set(("cpp", "julia"))
    @test plan["budget"]["legacy_invocations"] == 2176
    @test plan["budget"]["julia_primary_invocations"] == 1088
    @test plan["budget"]["planned_total_invocations"] == 3272
    @test all(row["pin_status"] == "pinned_source_and_receipt" for row in plan["current_source_observations"])

    mktempdir() do directory
        path = joinpath(directory, "plan.toml")
        @test Preparation.write_plan(path, plan) == realpath(path)
        @test TOML.parsefile(path) == plan
        @test_throws ArgumentError Preparation.write_plan(path, plan)
        @test_throws ArgumentError Preparation.write_plan(joinpath(directory, "missing", "plan.toml"), plan)
        alias = joinpath(directory, "package-alias")
        symlink(pkgdir(AMAPSim), alias)
        @test_throws ArgumentError Preparation.write_plan(joinpath(alias, "forbidden-distribution-plan.toml"), plan)
        @test !ispath(joinpath(alias, "forbidden-distribution-plan.toml"))
        @test_throws ArgumentError Preparation.main(["--mode", "check", "--output", joinpath(directory, "check.toml")])
        @test !ispath(joinpath(directory, "check.toml"))
    end
end

@testitem "Distribution preparation is portable without the ignored historical manifest" setup=[DistributionPreparationSupport] begin
    using AMAPSim
    using SHA
    using .DistributionPreparationSupport: Preparation, mirror_inputs

    mktempdir() do directory
        mirror = mirror_inputs(directory)
        manifest = joinpath(mirror.root, "test", "Manifest-v1.13.toml")
        @test !ispath(manifest)
        plan = Preparation.prepare_plan(mirror.protocol; root=mirror.root)
        @test plan["status"] == "valid_proposal_execution_blocked"
        @test length(plan["historical_run_context"]) == 1
        context = only(plan["historical_run_context"])
        @test context["path"] == "test/Manifest-v1.13.toml"
        @test context["required_locally"] === false
        @test context["sha256"] == bytes2hex(SHA.sha256(UInt8[]))

        # A version-specific local environment is not the historical run's identity.
        write(manifest, "# Deliberately different local environment, not historical evidence.\n")
        @test Preparation.prepare_plan(mirror.protocol; root=mirror.root)["historical_run_context"] == plan["historical_run_context"]
        rm(manifest)

        # The single ignored context exception cannot conceal tracked inputs.
        for path in ("Project.toml", "test/Project.toml", "src/stochastic/sampling.jl")
            destination = joinpath(mirror.root, path)
            rm(destination)
            @test_throws ArgumentError Preparation.prepare_plan(mirror.protocol; root=mirror.root)
            cp(joinpath(pkgdir(AMAPSim), path), destination)
        end
        @test Preparation.prepare_plan(mirror.protocol; root=mirror.root)["status"] == "valid_proposal_execution_blocked"
    end
end

@testitem "Distribution preparation rejects contamination and implicit execution" setup=[DistributionPreparationSupport] begin
    using .DistributionPreparationSupport: Preparation, proposal, mutated

    @test_throws ArgumentError Preparation.validate_proposal(proposal(); mode=:execute)
    @test_throws ArgumentError Preparation.validate_proposal(proposal(); mode=:freeze)
    @test_throws ArgumentError Preparation.main(["--execute"])
    @test_throws ArgumentError Preparation.main(["--mode", "freeze"])
    @test_throws ArgumentError Preparation.main(["--mode"])
    for key in ("execution_allowed", "freeze_allowed", "holdout_generated")
        @test_throws ArgumentError Preparation.validate_proposal(mutated(p -> p[key] = true))
    end
    @test_throws ArgumentError Preparation.validate_proposal(mutated(p -> p["status"] = "frozen"))
    @test_throws ArgumentError Preparation.validate_proposal(mutated(p -> p["separation"]["holdout_cpp_seeds"][1] = 20001))
    @test_throws ArgumentError Preparation.validate_proposal(mutated(p -> p["separation"]["holdout_julia_seeds"][1] = 30001))
    @test_throws ArgumentError Preparation.validate_proposal(mutated(p -> p["separation"]["holdout_cpp_seeds"][1] = 1))
    @test_throws ArgumentError Preparation.validate_proposal(mutated(p -> p["separation"]["holdout_cpp_seeds"][1] = true))
    @test_throws ArgumentError Preparation.validate_proposal(mutated(p -> p["separation"]["holdout_cpp_seeds"][1] = 30002))
    @test_throws ArgumentError Preparation.validate_proposal(mutated(p -> pop!(p["separation"]["holdout_cpp_seeds"])))
    @test_throws ArgumentError Preparation.validate_proposal(mutated(p -> p["separation"]["cross_engine_seed_identity_required"] = true))
    @test_throws ArgumentError Preparation.validate_proposal(mutated(p -> push!(p["prior_observations"]["reserved_seeds"], 30001)))
    @test_throws ArgumentError Preparation.validate_proposal(mutated(p -> p["prior_observations"]["files"][1]["seeds"] = [12345]))
end

@testitem "Distribution preparation rejects changed identity and observation contracts" setup=[DistributionPreparationSupport] begin
    using .DistributionPreparationSupport: Preparation, mutated

    @test_throws ArgumentError Preparation.validate_proposal(mutated(p -> p["reference"]["binary_sha256"] = repeat("a", 64)))
    @test_throws ArgumentError Preparation.validate_proposal(mutated(p -> p["reference"]["engine"] = "native_cpp_instrumented_source"))
    @test_throws ArgumentError Preparation.validate_proposal(mutated(p -> p["reference"]["topology_simplification"] = false))
    @test_throws ArgumentError Preparation.validate_proposal(mutated(p -> p["reference"]["geometry_simplification"] = 3))
    @test_throws ArgumentError Preparation.validate_proposal(mutated(p -> p["reference"]["repeat_count"] = 1))
    @test_throws ArgumentError Preparation.validate_proposal(mutated(p -> p["tool_pins"][1]["sha256"] = repeat("0", 64)))
    @test_throws ArgumentError Preparation.validate_proposal(mutated(p -> pop!(p["tool_pins"])))
    @test_throws ArgumentError Preparation.validate_proposal(mutated(p -> p["profiles"][1]["stage"] = 15))
    @test_throws ArgumentError Preparation.validate_proposal(mutated(p -> p["profiles"][1]["bundle_sha256"] = repeat("b", 64)))
    @test_throws ArgumentError Preparation.validate_proposal(mutated(p -> p["profiles"][1]["parameter_changes_allowed"] = true))
    @test_throws ArgumentError Preparation.validate_proposal(mutated(p -> p["projection"]["scope"] = "simplified_topology"))
    @test_throws ArgumentError Preparation.validate_proposal(mutated(p -> p["projection"]["source_commit"] = "pending"))
    @test_throws ArgumentError Preparation.validate_proposal(mutated(p -> p["projection"]["validation_receipt_sha256"] = "pending"))
    @test_throws ArgumentError Preparation.validate_proposal(mutated(p -> p["projection"]["source_file_sha256"]["src/outputs/tables.jl"] = repeat("f", 64)))
    @test_throws ArgumentError Preparation.validate_proposal(mutated(p -> p["metrics"][3]["julia_summary_field"] = "legacy_mtg_growth_unit_count"))
    @test_throws ArgumentError Preparation.validate_proposal(mutated(p -> p["metrics"][5]["role"] = "required"))
    @test_throws ArgumentError Preparation.validate_proposal(mutated(p -> p["methods"]["max_population_cdf_distance"] = 0.3))
    @test_throws ArgumentError Preparation.validate_proposal(mutated(p -> p["freeze_gates"][2]["resolved"] = true))
    @test_throws ArgumentError Preparation.validate_proposal(mutated(p -> p["budget"]["planned_total_invocations"] = 1000))
end

@testitem "Distribution sample budget records uncertainty rather than claiming power" setup=[DistributionPreparationSupport] begin
    using .DistributionPreparationSupport: Preparation

    penalty = Preparation.dkw_penalty(512, 512)
    @test isapprox(penalty, 2sqrt(log(80) / 1024); atol=1e-14)
    @test Preparation.dkw_penalty(128, 128) > 0.2
    @test 0.13 < penalty < 0.14
    @test Preparation.dkw_penalty(1024, 1024) < penalty
    @test Preparation.dkw_penalty(256, 512) > penalty
    @test_throws ArgumentError Preparation.dkw_penalty(0, 512)
    @test_throws ArgumentError Preparation.dkw_penalty(true, 512)
    @test_throws ArgumentError Preparation.dkw_penalty(512, 512; alpha=0)
end
