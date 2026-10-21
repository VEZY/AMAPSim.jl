@testitem "Fixture ledger snapshots prove evidence is immutable" begin
    using AMAPSim.Modeling
    using TOML

    include(joinpath(pkgdir(AMAPSim), "test", "fixture_integrity.jl"))

    ledger = FixtureIntegrity.validate_ledger()
    @test ledger.fixture_count == 12
    @test ledger.file_count == 38
    @test length(ledger.index_sha256) == 64
    @test_throws ErrorException FixtureIntegrity.write_snapshot(
        joinpath(FixtureIntegrity.FIXTURE_ROOT, "snapshot.toml"),
    )

    mktempdir() do directory
        snapshot_path = joinpath(directory, "fixture-snapshot.toml")
        @test FixtureIntegrity.write_snapshot(snapshot_path) == snapshot_path
        recorded = TOML.parsefile(snapshot_path)
        @test recorded["fixture_count"] == 12
        @test recorded["fixture_index_sha256"] == ledger.index_sha256
        @test length(recorded["files"]) == ledger.file_count
        @test FixtureIntegrity.verify_snapshot(snapshot_path)["files"] ==
              recorded["files"]

        future = deepcopy(recorded)
        future["schema_version"] = 2
        open(snapshot_path, "w") do io
            TOML.print(io, future; sorted=true)
        end
        @test_throws ErrorException FixtureIntegrity.verify_snapshot(snapshot_path)

        recorded["files"][1]["sha256"] = repeat("0", 64)
        open(snapshot_path, "w") do io
            TOML.print(io, recorded; sorted=true)
        end
        @test_throws ErrorException FixtureIntegrity.verify_snapshot(snapshot_path)
    end
end


@testitem "Historical fixture snapshots ignore independently owned sibling corpora" begin
    using AMAPSim.Modeling
    using TOML

    include(joinpath(pkgdir(AMAPSim), "test", "fixture_integrity.jl"))

    mktempdir() do directory
        root = joinpath(directory, "fixtures")
        mkpath(root)
        for name in ("README.md", "index.toml", "reference")
            cp(joinpath(FixtureIntegrity.FIXTURE_ROOT, name), joinpath(root, name))
        end
        original = FixtureIntegrity.snapshot(root)
        @test original["fixture_count"] == 12
        @test length(original["files"]) == 38

        independent = joinpath(root, "independent_new_cohort")
        mkpath(independent)
        # This deliberately is not a historical schema-1 index. Its own owner
        # validates it; the historical ledger must never try to absorb it.
        write(joinpath(independent, "index.toml"), "schema_version = 999\n")
        write(joinpath(independent, "raw.jsonl"), "independent evidence\n")
        @test FixtureIntegrity.validate_ledger(root).file_count == 38
        @test FixtureIntegrity.snapshot(root)["files"] == original["files"]

        snapshot_path = joinpath(directory, "snapshot.toml")
        FixtureIntegrity.write_snapshot(snapshot_path; root)
        write(joinpath(independent, "raw.jsonl"), "changed independent evidence\n")
        @test FixtureIntegrity.verify_snapshot(snapshot_path; root)["files"] ==
              original["files"]
    end
end

@testitem "Historical fixture ledger still rejects missing extra and changed owned evidence" begin
    using AMAPSim.Modeling
    using TOML

    include(joinpath(pkgdir(AMAPSim), "test", "fixture_integrity.jl"))

    mktempdir() do directory
        root = joinpath(directory, "fixtures")
        mkpath(root)
        for name in ("README.md", "index.toml", "reference")
            cp(joinpath(FixtureIntegrity.FIXTURE_ROOT, name), joinpath(root, name))
        end
        index = TOML.parsefile(joinpath(root, "index.toml"))
        manifest_path = joinpath(root, first(index["fixtures"])["manifest"])
        manifest = TOML.parsefile(manifest_path)
        parameter_path = joinpath(dirname(manifest_path), manifest["parameter_file"])
        parameter_bytes = read(parameter_path)
        @test FixtureIntegrity.validate_ledger(root).file_count == 38

        write(parameter_path, vcat(parameter_bytes, UInt8[0x0a]))
        @test_throws ErrorException FixtureIntegrity.validate_ledger(root)
        write(parameter_path, parameter_bytes)
        @test FixtureIntegrity.validate_ledger(root).file_count == 38

        expected_path = joinpath(dirname(manifest_path), manifest["expected_file"])
        expected_bytes = read(expected_path)
        rm(expected_path)
        @test_throws ErrorException FixtureIntegrity.validate_ledger(root)
        write(expected_path, expected_bytes)

        extra_reference = joinpath(root, "reference", "unregistered", "extra.toml")
        mkpath(dirname(extra_reference))
        write(extra_reference, "unregistered = true\n")
        @test_throws ErrorException FixtureIntegrity.validate_ledger(root)
        rm(dirname(extra_reference); recursive=true)

        extra_root = joinpath(root, "unregistered.toml")
        write(extra_root, "unregistered = true\n")
        @test_throws ErrorException FixtureIntegrity.validate_ledger(root)
        rm(extra_root)

        readme_path = joinpath(root, "README.md")
        readme_bytes = read(readme_path)
        snapshot_path = joinpath(directory, "snapshot.toml")
        FixtureIntegrity.write_snapshot(snapshot_path; root)
        write(readme_path, vcat(readme_bytes, UInt8[0x0a]))
        @test_throws ErrorException FixtureIntegrity.verify_snapshot(snapshot_path; root)
        write(readme_path, readme_bytes)
        rm(readme_path)
        @test_throws ErrorException FixtureIntegrity.validate_ledger(root)
        write(readme_path, readme_bytes)
        @test length(FixtureIntegrity.verify_snapshot(snapshot_path; root)["files"]) == 38
    end
end
