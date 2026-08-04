@testitem "Run manifests preserve deterministic model and output provenance" setup=[BotanicalArchitectureFixtures] begin
    using PlantSimEngine
    using SHA
    using TOML

    parameters = BotanicalArchitectureFixtures.parameters(
        maximum_test_count=1.0,
        preformed_count=1.0,
        maximum_growth_units=1.0,
    )
    topology = build_initial_topology(parameters; stage=2)
    model = build_model(
        topology;
        development_increment=1.0,
        parameters,
        seed=123,
    )
    run!(model; outputs=:none)

    mktempdir() do directory
        plant_path = write_plant(joinpath(directory, "plant.mtg"), topology)
        manifest = run_manifest(model; outputs=(plant_path,))
        @test manifest == run_manifest(model; outputs=(plant_path,))
        @test manifest["schema_version"] == 1
        @test manifest["generator"] == "AMAPSim.jl"
        @test length(manifest["plants"]) == 1
        plant = only(manifest["plants"])
        @test plant["plant_index"] == 1
        @test plant["random_seed"] == "123"
        @test plant["processed_events"] == 1
        @test plant["event_trace_count"] == 1
        @test plant["parameters"]["sha256"] == parameters.source.sha256
        @test plant["summary"]["stage"] == 2
        @test only(manifest["outputs"])["sha256"] ==
              bytes2hex(SHA.sha256(read(plant_path)))

        manifest_path = joinpath(directory, "run.toml")
        @test write_run_manifest(
            manifest_path,
            model;
            outputs=(plant_path,),
        ) == abspath(manifest_path)
        parsed = TOML.parsefile(manifest_path)
        @test parsed["schema_version"] == 1
        @test parsed["plants"][1]["parameters"]["sha256"] ==
              parameters.source.sha256
        @test parsed["outputs"][1]["path"] == abspath(plant_path)

        @test_throws ArgumentError write_run_manifest(manifest_path, model)
        @test write_run_manifest(
            manifest_path,
            model;
            outputs=(plant_path,),
            overwrite=true,
        ) == abspath(manifest_path)
        @test_throws ArgumentError run_manifest(
            model;
            outputs=(joinpath(directory, "missing.mtg"),),
        )
        @test_throws ArgumentError run_manifest(
            model;
            outputs=(plant_path, plant_path),
        )
    end
end
