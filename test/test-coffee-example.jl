@testitem "Standalone coffee example preserves architecture and shared leaf geometry" begin
    using MultiScaleTreeGraph
    using PlantGeom
    using TOML

    example_dir = normpath(joinpath(@__DIR__, "..", "examples", "coffee"))
    include(joinpath(example_dir, "run.jl"))

    @test DEVELOPMENTAL_HORIZONS == (1, 2, 3)
    @test ENSEMBLE_SEEDS == collect(2026:2045)

    parameters = read_parameters(PARAMETER_PATH)
    @test length(parameters.lateral_productions) == 2
    @test parameters.lateral_productions[1].name == "Primary branch pairs"
    @test parameters.lateral_productions[2].name == "Opposite leaf pairs"

    output = IOBuffer()
    write_parameters(output, parameters)
    round_tripped = read_parameters(
        IOBuffer(String(take!(output)));
        source="coffee-roundtrip.fpa",
    )
    @test round_tripped.initialization == parameters.initialization
    @test getfield.(round_tripped.lateral_productions, :name) ==
          getfield.(parameters.lateral_productions, :name)

    provenance = TOML.parsefile(PROVENANCE_PATH)
    @test provenance["calibration_status"] ==
          "authored pedagogical parameterization; not calibrated"
    @test length(provenance["parameters"]) >= 25
    @test all(
        entry -> lowercase(entry["evidence_class"]) != "calibrated",
        provenance["parameters"],
    )

    snapshot = grow_coffee()
    architecture = validate_architecture(snapshot)
    geometry = validate_geometry(snapshot; check_idempotence=true)

    @test architecture.trunk_internode_count == 24
    @test architecture.primary_branch_count == 28
    @test architecture.primary_branch_pair_count == 13
    @test architecture.developed_leaf_count == 389
    @test architecture.basal_primary_branch_growth_unit_count == 3
    @test architecture.apical_primary_branch_growth_unit_count == 2
    @test architecture.basal_primary_branch_internode_count == 12
    @test architecture.apical_primary_branch_internode_count == 5
    @test 110.0 <= geometry.height_cm <= 160.0
    @test 60.0 <= geometry.crown_width_x_cm <= 100.0
    @test 60.0 <= geometry.crown_width_y_cm <= 100.0

    leaf_nodes = reduce(vcat, _axis_internodes.(_leaf_axes(snapshot.result)); init=Any[])
    @test length(leaf_nodes) == architecture.developed_leaf_count
    @test all(
        leaf -> leaf[:geometry].ref_mesh === COFFEE_LEAF_PROTOTYPE.ref_mesh,
        leaf_nodes,
    )
    @test all(leaf -> leaf[:DorsiventralRollApplied], leaf_nodes)
    @test length(PlantGeom.GeometryBasics.coordinates(
        COFFEE_LEAF_PROTOTYPE.ref_mesh.mesh,
    )) == 319
    @test length(PlantGeom.GeometryBasics.faces(
        COFFEE_LEAF_PROTOTYPE.ref_mesh.mesh,
    )) == 560

    replay = grow_coffee()
    @test architecture_metrics(replay) == architecture
    @test Tables.rowtable(event_table(replay.result)) ==
          Tables.rowtable(event_table(snapshot.result))
    @test Tables.rowtable(geometry_table(replay.result)) ==
          Tables.rowtable(geometry_table(snapshot.result))
end
