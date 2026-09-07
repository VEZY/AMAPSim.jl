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
