@testitem "Standalone coffee example preserves architecture and shared leaf geometry" begin
    using MultiScaleTreeGraph
    using PlantGeom
    using TOML

    example_dir = normpath(joinpath(@__DIR__, "..", "examples", "coffee"))
    include(joinpath(example_dir, "run.jl"))

    @test DEVELOPMENTAL_HORIZONS == (1, 2, 3)
    @test ENSEMBLE_SEEDS == collect(2026:2045)

    parameters = read_parameters(PARAMETER_PATH)
    @test length(parameters.lateral_productions) == 3
    @test parameters.lateral_productions[1].name == "Primary branch pairs"
    @test parameters.lateral_productions[2].name == "Secondary proleptic branches"
    @test parameters.lateral_productions[3].name == "Opposite leaf pairs"
    @test valueat(parameters.axis.growth.test_dormancy_trial_count, 1.0) == 0
    @test valueat(parameters.axis.growth.test_dormancy_trial_count, 2.0) == -2
    @test valueat(parameters.axis.growth.test_dormancy_probability, 2.0) == 0.65
    @test getfield.(coffee_leaf_trait_distributions(), :attribute) == [
        :MatureLengthScale,
        :MatureWidthScale,
        :LeafCurvatureScale,
        :LeafPitchOffset,
        :LeafRollOffset,
    ]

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
    "thesis-backed S3 structural target; not a calibrated phenology or crop model"
    @test provenance["rubi_irrigated_s3_targets"]["sample_size"] == 10
    @test RUBI_S3_TARGETS.primary_metamers == (mean=242.4, se=10.1)
    @test RUBI_S3_95_CI_MULTIPLIER ≈ 2.2621571628540993
    @test length(provenance["parameters"]) >= 25
    @test all(
        entry -> lowercase(entry["evidence_class"]) != "calibrated",
        provenance["parameters"],
    )

    snapshot = grow_coffee()
    architecture = validate_architecture(snapshot)
    geometry = validate_geometry(snapshot; check_idempotence=true)

    @test architecture.trunk_internode_count == 24
    @test architecture.primary_branch_count == 26
    @test architecture.primary_branch_metamer_count == 227
    @test architecture.primary_branch_pair_count == 10
    @test architecture.primary_metamer_curve_rmse ≈ 0.8126807491260015
    @test architecture.secondary_branch_count == 18
    @test architecture.initiated_secondary_axis_count == 23
    @test architecture.undeveloped_secondary_axis_count == 5
    @test architecture.pending_secondary_bud_count == 2
    @test architecture.dormant_secondary_bud_count == 3
    @test architecture.sampled_secondary_dormancy_count == 21
    @test architecture.mean_secondary_dormancy_test_delay ≈ 20 / 21
    @test architecture.maximum_secondary_dormancy_test_delay == 4
    @test architecture.secondary_branch_metamer_count == 58
    @test architecture.developed_leaf_count == 606
    @test architecture.leaves_on_secondary_branches_count > 0
    @test architecture.estimated_leaf_area_m2 ≈ 1.549548538717235
    @test architecture.basal_primary_branch_growth_unit_count == 6
    @test architecture.apical_primary_branch_growth_unit_count == 1
    @test architecture.basal_primary_branch_internode_count == 16
    @test architecture.apical_primary_branch_internode_count == 1
    @test architecture.maximum_primary_growth_unit_metamer_count == 3
    @test architecture.primary_birth_chronology_consistent
    @test architecture.primary_birth_matches_emission_event
    @test architecture.primary_shared_time_per_test
    @test 110.0 <= geometry.height_cm <= 160.0
    @test 80.0 <= geometry.crown_width_x_cm <= 120.0
    @test 80.0 <= geometry.crown_width_y_cm <= 120.0

    leaf_nodes = reduce(vcat, _axis_internodes.(_leaf_axes(snapshot.result)); init=Any[])
    @test length(leaf_nodes) == architecture.developed_leaf_count
    @test all(
        leaf -> leaf[:geometry].ref_mesh === COFFEE_LEAF_PROTOTYPE.ref_mesh,
        leaf_nodes,
    )
    @test all(leaf -> leaf[:DorsiventralRollApplied], leaf_nodes)
    @test all(leaf -> leaf[:EstimatedLeafAreaCm2] > 0, leaf_nodes)
    secondary_axes = _secondary_branch_axes(snapshot.result)
    @test count(axis -> !isempty(_axis_internodes(axis)), secondary_axes) ==
          architecture.secondary_branch_count
    @test all(axis -> axis[:BranchingType] == "delayed_type_1", secondary_axes)
    @test all(axis -> axis[:PhysiologicalAge] == 3, secondary_axes)
    secondary_states = _axis_apical_bud_state.(Ref(snapshot.result), secondary_axes)
    sampled_dormancies = filter(
        !isnothing,
        getfield.(secondary_states, :initial_dormancy),
    )
    @test any(dormancy -> dormancy.test_delay > 0, sampled_dormancies)
    @test all(dormancy -> !dormancy.dead, sampled_dormancies)
    @test length(PlantGeom.GeometryBasics.coordinates(
        COFFEE_LEAF_PROTOTYPE.ref_mesh.mesh,
    )) == 319
    @test length(PlantGeom.GeometryBasics.faces(
        COFFEE_LEAF_PROTOTYPE.ref_mesh.mesh,
    )) == 560

    replay = grow_coffee()
    @test architecture_metrics(replay) == architecture
    @test isequal(
        Tables.rowtable(event_table(replay.result)),
        Tables.rowtable(event_table(snapshot.result)),
    )
    @test Tables.rowtable(geometry_table(replay.result)) ==
          Tables.rowtable(geometry_table(snapshot.result))
end
