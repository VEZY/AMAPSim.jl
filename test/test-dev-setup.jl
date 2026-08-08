@testitem "Development setup provisions only missing pinned checkouts" begin
    module AMAPSimDevSetup
    import ..AMAPSim
    include(joinpath(pkgdir(AMAPSim), "dev", "setup.jl"))
    end

    @test "--app" in AMAPSimDevSetup.SETUP_FLAGS
    @test AMAPSimDevSetup.APP_ROOT == joinpath(pkgdir(AMAPSim), "app")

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
