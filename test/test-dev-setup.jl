@testitem "Development setup provisions only missing pinned checkouts" begin
    using AMAPSim.Modeling
    using TOML
    module AMAPSimDevSetup
    import ..AMAPSim
    include(joinpath(pkgdir(AMAPSim), "dev", "setup.jl"))
    end

    @test "--app" in AMAPSimDevSetup.SETUP_FLAGS
    @test "--benchmark" in AMAPSimDevSetup.SETUP_FLAGS
    @test AMAPSimDevSetup.APP_ROOT == joinpath(pkgdir(AMAPSim), "app")
    @test AMAPSimDevSetup.BENCHMARK_ROOT == joinpath(pkgdir(AMAPSim), "benchmark")

    benchmark_project = TOML.parsefile(joinpath(
        AMAPSimDevSetup.BENCHMARK_ROOT,
        "Project.toml",
    ))
    @test benchmark_project["sources"]["AMAPSim"]["path"] == "."
    @test benchmark_project["sources"]["PlantGeom"]["path"] == "../../PlantGeom"
    @test benchmark_project["sources"]["PlantSimEngine"]["path"] ==
          "../../PlantSimEngine"

    mktempdir() do directory
        source = joinpath(directory, "FixturePackage-source")
        mkpath(source)
        write(
            joinpath(source, "Project.toml"),
            """
            name = "FixturePackage"
            uuid = "9efb75d2-a5fb-48bc-a8f2-d6cd80a05632"
            version = "0.1.0"
            """,
        )
        run(`git -C $source init -b main`)
        run(`git -C $source config user.name "AMAPSim tests"`)
        run(`git -C $source config user.email "tests@example.invalid"`)
        run(`git -C $source add Project.toml`)
        run(`git -C $source commit -m initial`)
        commit = AMAPSimDevSetup._readchomp_command(
            `git -C $source rev-parse HEAD`,
        )
        metadata = Dict{String,Any}(
            "uuid" => "9efb75d2-a5fb-48bc-a8f2-d6cd80a05632",
            "url" => source,
            "branch" => "main",
            "commit" => commit,
        )

        missing = joinpath(directory, "missing")
        @test_throws ErrorException AMAPSimDevSetup.provision_checkout(
            "FixturePackage",
            metadata,
            missing,
        )

        target = joinpath(directory, "FixturePackage")
        @test AMAPSimDevSetup.provision_checkout(
            "FixturePackage",
            metadata,
            target;
            clone_missing=true,
        ) == target
        @test AMAPSimDevSetup._readchomp_command(
            `git -C $target rev-parse HEAD`,
        ) == commit
        @test AMAPSimDevSetup._readchomp_command(
            `git -C $target rev-parse --abbrev-ref HEAD`,
        ) == "HEAD"

        @test_throws ErrorException AMAPSimDevSetup.clone_checkout(
            "FixturePackage",
            metadata,
            target,
        )
        @test_throws ErrorException AMAPSimDevSetup.main(["--unknown"])
    end
end

@testitem "Environment evidence records the complete active Julia graph" begin
    using AMAPSim.Modeling

    module AMAPSimEnvironmentEvidenceTest
    import ..AMAPSim
    include(joinpath(pkgdir(AMAPSim), "dev", "record_environment.jl"))
    end

    evidence = AMAPSimEnvironmentEvidenceTest.AMAPSimEnvironmentEvidence
    mktempdir() do directory
        path = joinpath(directory, "environment.txt")
        @test evidence.write_environment_report(path) == path
        report = read(path, String)
        @test occursin("AMAPSim environment evidence", report)
        @test occursin("format_version = 1", report)
        @test occursin("active_project = ", report)
        @test occursin("Julia Version $(VERSION)", report)
        @test occursin("Status `", report)
        @test occursin("AMAPSim", report)
    end
    @test_throws ErrorException evidence.main(String[])
end
