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
        :Lifespan,
    ]
    @test only(coffee_primary_pair_distributions()).attributes == (
        :PairOppositionResidual,
        :PairCentrePhyllotaxy,
        :Phyllotaxy,
    )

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
    @test architecture.primary_branch_count == 29
    @test architecture.primary_branch_metamer_count == 251
    @test architecture.primary_branch_pair_count == 11
    @test architecture.primary_metamer_curve_rmse ≈ 0.6337137393557729
    @test architecture.secondary_branch_count == 15
    @test architecture.initiated_secondary_axis_count == 22
    @test architecture.undeveloped_secondary_axis_count == 7
    @test architecture.pending_secondary_bud_count == 4
    @test architecture.dormant_secondary_bud_count == 3
    @test architecture.sampled_secondary_dormancy_count == 18
    @test architecture.mean_secondary_dormancy_test_delay ≈ 20 / 18
    @test architecture.maximum_secondary_dormancy_test_delay == 5
    @test architecture.secondary_branch_metamer_count == 50
    @test architecture.leaf_axis_count == 641
    @test architecture.active_leaf_axis_count == 641
    @test architecture.developed_leaf_count == 633
    @test architecture.abscised_leaf_axis_count == 0
    @test architecture.leaves_on_secondary_branches_count > 0
    @test architecture.estimated_leaf_area_m2 ≈ 1.447367139716309
    @test architecture.basal_primary_branch_growth_unit_count == 6
    @test architecture.apical_primary_branch_growth_unit_count == 0
    @test architecture.basal_primary_branch_internode_count == 18
    @test architecture.apical_primary_branch_internode_count == 0
    @test architecture.maximum_primary_growth_unit_metamer_count == 3
    @test architecture.primary_birth_chronology_consistent
    @test architecture.primary_birth_matches_emission_event
    @test architecture.primary_shared_time_per_test
    @test 110.0 <= geometry.height_cm <= 160.0
    @test 80.0 <= geometry.crown_width_x_cm <= 120.0
    @test 80.0 <= geometry.crown_width_y_cm <= 125.0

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

    paired_primaries = filter(
        group -> length(group) == 2,
        collect(values(_group_axes_by_bearer(_primary_branch_axes(snapshot.result)))),
    )
    @test !isempty(paired_primaries)
    @test all(paired_primaries) do pair
        residuals = getindex.(pair, :PairOppositionResidual)
        centres = getindex.(pair, :PairCentrePhyllotaxy)
        isapprox(residuals[1], residuals[2]; atol=1.0e-12) &&
            abs(residuals[1]) <= deg2rad(5.0) + 1.0e-12 &&
            isapprox(_angle_distance(centres[1], centres[2]), 0.0; atol=1.0e-12)
    end

    late_snapshot = grow_coffee(LATE_VALIDATION_HORIZON; reconstruct_geometry=false)
    late = validate_late_architecture(late_snapshot)
    @test late.trunk_internode_count == 40
    @test late.primary_branch_count == 52
    @test late.primary_branch_metamer_count == 1248
    @test late.secondary_branch_count == 105
    @test late.secondary_branch_metamer_count == 615
    @test late.woody_metamer_count == 1903
    @test late.leaf_axis_count == 3732
    @test late.active_leaf_axis_count == 2139
    @test late.developed_leaf_count == 2139
    @test late.abscised_leaf_axis_count == 1593
    @test late.trunk_leaf_retention ≈ [0.0, 0.0, 0.0, 0.0625, 0.8125]
    @test late.primary_leaf_retention ≈ [
        0.24278846153846154,
        0.36730769230769234,
        0.47692307692307695,
        0.6403846153846153,
        0.7826923076923077,
    ]

    ensemble = ensemble_summary()
    @test length(ensemble) == length(ENSEMBLE_SEEDS)
    @test all(getfield.(ensemble, :passed))
    @test sum(getfield.(ensemble, :primary_branch_count)) / length(ensemble) ≈ 27.85
    @test sum(getfield.(ensemble, :developed_leaf_count)) / length(ensemble) ≈ 609.6

    replay = grow_coffee()
    @test architecture_metrics(replay) == architecture
    @test isequal(
        Tables.rowtable(event_table(replay.result)),
        Tables.rowtable(event_table(snapshot.result)),
    )
    @test Tables.rowtable(geometry_table(replay.result)) ==
          Tables.rowtable(geometry_table(snapshot.result))
end
