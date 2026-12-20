@testmodule DistributionPreparationSupport begin
    using AMAPSim
    using TOML

    include(joinpath(pkgdir(AMAPSim), "dev", "prepare_distribution_validation.jl"))
    const Preparation = DistributionValidationPreparation
    const PROTOCOL = joinpath(
        pkgdir(AMAPSim), "reference", "legacy", "distributions", "proposed-v1", "protocol.toml",
    )

    proposal() = TOML.parsefile(SYNTHETIC.protocol)
    validate(value; kwargs...) = Preparation.validate_proposal(value; root=SYNTHETIC.root, kwargs...)
    write_toml(path, value) = open(io -> TOML.print(io, value; sorted=true), path, "w")

    function mutated(change)
        value = proposal()
        change(value)
        return value
    end

    function mirror_inputs(directory)
        package_root = pkgdir(AMAPSim)
        root = joinpath(directory, "input-mirror")
        mkpath(root)
        value = TOML.parsefile(PROTOCOL)
        projection = value["projection"]
        receipt = TOML.parsefile(joinpath(package_root, projection["validation_receipt_path"]))
        # Only the synthetic mirror follows the replacement of the topology
        # normalizer. The historical receipt must stay unchanged.
        pins = receipt["file_sha256"]
        pins["src/topology/validation.jl"] = pop!(pins, "src/topology/normalization.jl")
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
        # Synthetic parser/contract fixture only: no controls have been rerun.
        # Re-pin copies, never the historical protocol or validation receipt.
        value["protocol_id"] = "synthetic_test_fixture_not_scientific_evidence"
        projection["source_commit"] = repeat("0", 40)
        receipt["synthetic_test_fixture_not_scientific_evidence"] = true
        for path in keys(receipt["file_sha256"])
            path == "test/Manifest-v1.13.toml" && continue
            receipt["file_sha256"][path] = Preparation.file_sha256(joinpath(root, path))
        end
        # The synthetic mirror includes the current E comparator. Its original
        # digest belongs to the retired protocol, just like the source pins.
        for row in Iterators.flatten((value["prior_observations"]["files"], value["tool_pins"]))
            row["sha256"] = Preparation.file_sha256(joinpath(root, row["path"]))
        end
        for path in projection["source_paths"]
            projection["source_file_sha256"][path] = receipt["file_sha256"][path]
        end
        receipt_path = joinpath(root, projection["validation_receipt_path"])
        write_toml(receipt_path, receipt)
        projection["validation_receipt_sha256"] = Preparation.file_sha256(receipt_path)
        protocol = joinpath(root, relpath(PROTOCOL, package_root))
        write_toml(protocol, value)
        return (; root, protocol)
    end
    const SYNTHETIC = mirror_inputs(mktempdir())
end

@testitem "Retired distribution proposal contract emits only a synthetic blocked plan" setup=[DistributionPreparationSupport] begin
    using AMAPSim
    using TOML
    using .DistributionPreparationSupport: Preparation, SYNTHETIC, proposal

    plan = Preparation.prepare_plan(SYNTHETIC.protocol; root=SYNTHETIC.root)
    @test plan["protocol_id"] == "synthetic_test_fixture_not_scientific_evidence"
    @test plan["status"] == "valid_proposal_execution_blocked"
    @test plan["execution_allowed"] === false
    @test plan["freeze_allowed"] === false
    @test plan["results_evaluated"] === false
    @test length(plan["blockers"]) == count(g -> !g["resolved"], proposal()["freeze_gates"])
    @test plan["prior_metadata_files_verified"] >= 78
    # Arithmetic of the retired contract, not a current campaign proposal.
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
    using .DistributionPreparationSupport: Preparation, mirror_inputs, proposal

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
        for path in ("Project.toml", "test/Project.toml", "src/stochastic/sampling.jl",
                     "src/topology/validation.jl")
            destination = joinpath(mirror.root, path)
            rm(destination)
            @test_throws ArgumentError Preparation.prepare_plan(mirror.protocol; root=mirror.root)
            cp(joinpath(pkgdir(AMAPSim), path), destination)
        end
        @test Preparation.prepare_plan(mirror.protocol; root=mirror.root)["status"] == "valid_proposal_execution_blocked"
        # Re-pinning synthetic copies must not relax their integrity checks.
        for path in (first(proposal()["prior_observations"]["files"])["path"],
                     "reference/legacy/docker/compare_structures.py")
            copy_path = joinpath(mirror.root, path)
            original = read(copy_path)
            try
                open(copy_path, "a") do io
                    write(io, "\n# Deliberate synthetic fixture mutation.\n")
                end
                error = try
                    Preparation.prepare_plan(mirror.protocol; root=mirror.root)
                catch exception
                    exception
                end
                @test error isa ArgumentError
                @test error.msg == "SHA256 mismatch: $path"
            finally
                write(copy_path, original)
            end
        end
        # A new source mutation without re-pinning must still be rejected.
        open(joinpath(mirror.root, "src", "generation.jl"), "a") do io
            write(io, "\n# Deliberate synthetic fixture mutation.\n")
        end
        error = try
            Preparation.prepare_plan(mirror.protocol; root=mirror.root)
        catch exception
            exception
        end
        @test error isa ArgumentError
        @test error.msg == "SHA256 mismatch: src/generation.jl"
    end
end

@testitem "Historical distribution evidence stays pinned to its original sources" setup=[DistributionPreparationSupport] begin
    using AMAPSim
    using TOML
    using .DistributionPreparationSupport: Preparation, PROTOCOL, mirror_inputs

    original = TOML.parsefile(PROTOCOL)
    receipt_path = joinpath(pkgdir(AMAPSim), original["projection"]["validation_receipt_path"])
    original_hashes = Dict(path => Preparation.file_sha256(path) for path in (PROTOCOL, receipt_path))
    @test original_hashes[receipt_path] == original["projection"]["validation_receipt_sha256"]
    receipt = TOML.parsefile(receipt_path)
    historical_pins = copy(receipt["file_sha256"])
    pop!(historical_pins, "test/Manifest-v1.13.toml", nothing)
    merge!(historical_pins, original["projection"]["source_file_sha256"])
    for row in Iterators.flatten((original["prior_observations"]["files"], original["tool_pins"]))
        historical_pins[row["path"]] = row["sha256"]
    end
    removed = [path for path in keys(historical_pins) if !isfile(joinpath(pkgdir(AMAPSim), path))]
    @test removed == ["src/topology/normalization.jl"]
    changed = [path for (path, digest) in historical_pins if
        path ∉ removed && Preparation.file_sha256(joinpath(pkgdir(AMAPSim), path)) != digest]
    @test !isempty(changed)
    @test any(path -> startswith(path, "src/"), changed)
    error = try
        Preparation.prepare_plan(PROTOCOL)
    catch exception
        exception
    end
    @test error isa ArgumentError
    @test error.msg in ["SHA256 mismatch: $path" for path in changed] ||
          error.msg in ["missing pinned file: $path" for path in removed]
    mktempdir(mirror_inputs)
    @test all(Preparation.file_sha256(path) == digest for (path, digest) in original_hashes)
end

@testitem "Distribution preparation rejects contamination and implicit execution" setup=[DistributionPreparationSupport] begin
    using .DistributionPreparationSupport: Preparation, proposal, mutated, validate

    @test_throws ArgumentError validate(proposal(); mode=:execute)
    @test_throws ArgumentError validate(proposal(); mode=:freeze)
    @test_throws ArgumentError Preparation.main(["--execute"])
    @test_throws ArgumentError Preparation.main(["--mode", "freeze"])
    @test_throws ArgumentError Preparation.main(["--mode"])
    for key in ("execution_allowed", "freeze_allowed", "holdout_generated")
        @test_throws ArgumentError validate(mutated(p -> p[key] = true))
    end
    @test_throws ArgumentError validate(mutated(p -> p["status"] = "frozen"))
    @test_throws ArgumentError validate(mutated(p -> p["separation"]["holdout_cpp_seeds"][1] = 20001))
    @test_throws ArgumentError validate(mutated(p -> p["separation"]["holdout_julia_seeds"][1] = 30001))
    @test_throws ArgumentError validate(mutated(p -> p["separation"]["holdout_cpp_seeds"][1] = 1))
    @test_throws ArgumentError validate(mutated(p -> p["separation"]["holdout_cpp_seeds"][1] = true))
    @test_throws ArgumentError validate(mutated(p -> p["separation"]["holdout_cpp_seeds"][1] = 30002))
    @test_throws ArgumentError validate(mutated(p -> pop!(p["separation"]["holdout_cpp_seeds"])))
    @test_throws ArgumentError validate(mutated(p -> p["separation"]["cross_engine_seed_identity_required"] = true))
    @test_throws ArgumentError validate(mutated(p -> push!(p["prior_observations"]["reserved_seeds"], 30001)))
    @test_throws ArgumentError validate(mutated(p -> p["prior_observations"]["files"][1]["seeds"] = [12345]))
end

@testitem "Distribution preparation rejects changed identity and observation contracts" setup=[DistributionPreparationSupport] begin
    using .DistributionPreparationSupport: Preparation, mutated, validate

    @test_throws ArgumentError validate(mutated(p -> p["reference"]["binary_sha256"] = repeat("a", 64)))
    @test_throws ArgumentError validate(mutated(p -> p["reference"]["engine"] = "native_cpp_instrumented_source"))
    @test_throws ArgumentError validate(mutated(p -> p["reference"]["topology_simplification"] = false))
    @test_throws ArgumentError validate(mutated(p -> p["reference"]["geometry_simplification"] = 3))
    @test_throws ArgumentError validate(mutated(p -> p["reference"]["repeat_count"] = 1))
    @test_throws ArgumentError validate(mutated(p -> p["tool_pins"][1]["sha256"] = repeat("0", 64)))
    @test_throws ArgumentError validate(mutated(p -> pop!(p["tool_pins"])))
    @test_throws ArgumentError validate(mutated(p -> p["profiles"][1]["stage"] = 15))
    @test_throws ArgumentError validate(mutated(p -> p["profiles"][1]["bundle_sha256"] = repeat("b", 64)))
    @test_throws ArgumentError validate(mutated(p -> p["profiles"][1]["parameter_changes_allowed"] = true))
    @test_throws ArgumentError validate(mutated(p -> p["projection"]["scope"] = "simplified_topology"))
    @test_throws ArgumentError validate(mutated(p -> p["projection"]["source_commit"] = "pending"))
    @test_throws ArgumentError validate(mutated(p -> p["projection"]["validation_receipt_sha256"] = "pending"))
    @test_throws ArgumentError validate(mutated(p -> p["projection"]["source_file_sha256"]["src/outputs/tables.jl"] = repeat("f", 64)))
    @test_throws ArgumentError validate(mutated(p -> p["metrics"][3]["julia_summary_field"] = "legacy_mtg_growth_unit_count"))
    @test_throws ArgumentError validate(mutated(p -> p["metrics"][5]["role"] = "required"))
    @test_throws ArgumentError validate(mutated(p -> p["methods"]["max_population_cdf_distance"] = 0.3))
    @test_throws ArgumentError validate(mutated(p -> p["freeze_gates"][2]["resolved"] = true))
    @test_throws ArgumentError validate(mutated(p -> p["budget"]["planned_total_invocations"] = 1000))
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
