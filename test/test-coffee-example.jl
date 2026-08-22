@testitem "Standalone coffee example preserves architecture and shared leaf geometry" begin
    using MultiScaleTreeGraph
    using PlantGeom
    using TOML

    example_dir = normpath(joinpath(@__DIR__, "..", "examples", "coffee"))
    include(joinpath(example_dir, "run.jl"))

    @test DEVELOPMENTAL_HORIZONS == (1, 2, 3)
    @test PLANTGEOM_COMPARISON_HORIZON == 5
    @test CONTINUATION_AUDIT_HORIZON == 8
    @test ENSEMBLE_SEEDS == collect(2026:2045)

    parameters = read_parameters(PARAMETER_PATH)
    @test length(parameters.lateral_productions) == 3
    @test parameters.lateral_productions[1].name == "Primary branch pairs"
    @test parameters.lateral_productions[2].name == "Secondary proleptic branches"
    @test parameters.lateral_productions[3].name == "Opposite leaf pairs"
    @test valueat(parameters.axis.growth.test_dormancy_trial_count, 1.0) == 0
    @test valueat(parameters.axis.growth.test_dormancy_trial_count, 2.0) == -2
    @test valueat(parameters.axis.growth.test_dormancy_probability, 2.0) == 0.65
    @test valueat(parameters.axis.topology.maximum_growth_unit_count, 0.0) == 1
    @test valueat(parameters.axis.topology.maximum_growth_unit_count, 1.0) == 64
    @test valueat(parameters.axis.topology.maximum_growth_unit_count, 2.0) == 64
    @test valueat(parameters.axis.growth.maximum_test_count, 0.0) == 160
    @test valueat(parameters.axis.growth.maximum_test_count, 1.0) == 3
    @test valueat(parameters.axis.growth.maximum_test_count, 2.0) == 3
    @test COFFEE_PIPE_MODEL.demand_attribute == :EstimatedLeafAreaCm2
    @test COFFEE_PIPE_MODEL.demand_scale == 1.0e-4
    @test COFFEE_PIPE_MODEL.area_coefficient ≈ 2.400041799384522
    @test COFFEE_PIPE_MODEL.demand_exponent ≈ 0.8250499944422907
    @test getfield.(coffee_leaf_trait_distributions(), :attribute) == [
        :MatureLengthScale,
        :MatureWidthScale,
        :LeafCurvatureScale,
        :LeafPitchOffset,
        :LeafRollOffset,
        :Lifespan,
    ]
    @test getfield.(coffee_axis_posture_distributions(), :attribute) == [
        :PostureInsertionAngle,
        :TropicUpturnAngle,
    ]
    @test only(coffee_primary_pair_distributions()).attributes == (
        :PairOppositionResidual,
        :PairCentrePhyllotaxy,
        :Phyllotaxy,
    )
    @test isapprox(
        valueat(parameters.axis.geometry.initial_organ_insertion_angle, 1.0),
        deg2rad(50.0);
        atol=1.0e-6,
    )
    @test isapprox(
        valueat(parameters.axis.geometry.initial_organ_insertion_angle, 2.0),
        deg2rad(60.0);
        atol=1.0e-6,
    )

    output = IOBuffer()
    AMAPSim._write_legacy_parameters(output, parameters)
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
    radial = secondary_growth_metrics(snapshot)
    posture = posture_metrics(snapshot)

    @test architecture.trunk_internode_count == 24
    @test architecture.primary_branch_count == 30
    @test architecture.primary_branch_metamer_count == 252
    @test architecture.primary_branch_pair_count == 12
    @test architecture.primary_metamer_curve_rmse ≈ 0.6403722875536286
    @test architecture.secondary_branch_count == 16
    @test architecture.initiated_secondary_axis_count == 23
    @test architecture.undeveloped_secondary_axis_count == 7
    @test architecture.pending_secondary_bud_count == 4
    @test architecture.dormant_secondary_bud_count == 3
    @test architecture.sampled_secondary_dormancy_count == 19
    @test architecture.mean_secondary_dormancy_test_delay ≈ 1.0
    @test architecture.maximum_secondary_dormancy_test_delay == 5
    @test architecture.secondary_branch_metamer_count == 55
    @test architecture.leaf_axis_count == 652
    @test architecture.active_leaf_axis_count == 652
    @test architecture.developed_leaf_count == 643
    @test architecture.abscised_leaf_axis_count == 0
    @test architecture.leaves_on_secondary_branches_count > 0
    @test architecture.estimated_leaf_area_m2 ≈ 1.4539297915681935
    @test architecture.basal_primary_branch_growth_unit_count == 6
    @test architecture.apical_primary_branch_growth_unit_count == 0
    @test architecture.basal_primary_branch_internode_count == 18
    @test architecture.apical_primary_branch_internode_count == 0
    @test architecture.maximum_primary_growth_unit_metamer_count == 3
    @test architecture.primary_birth_chronology_consistent
    @test architecture.primary_birth_matches_emission_event
    @test architecture.primary_shared_time_per_test
    @test radial.trunk_basal_diameter_cm ≈ 2.229654888863566
    @test radial.trunk_basal_area_cm2 ≈ 3.9044977388502775
    @test radial.trunk_supported_leaf_area_m2 ≈ architecture.estimated_leaf_area_m2
    @test radial.trunk_basal_diameter_cm > radial.trunk_apical_diameter_cm
    @test radial.allometry_applied
    @test radial.taper_consistent
    @test posture.posture_applied
    @test 45.0 <= posture.primary_insertion_angle_degrees_median <= 60.0
    @test 2.0 <= posture.primary_upturn_degrees_median <= 12.0
    @test 55.0 <= posture.secondary_insertion_angle_degrees_median <= 65.0
    @test 0.0 <= posture.secondary_upturn_degrees_median <= 4.0
    @test -20.0 <= posture.leaf_elevation_degrees_median <= 0.0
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

    reference = plantgeom_reference_metrics()
    @test reference.trunk_internode_count == 40
    @test reference.primary_branch_count == 66
    @test reference.primary_branch_metamer_count == 1182
    @test reference.secondary_branch_count == 91
    @test reference.secondary_branch_metamer_count == 631
    @test reference.woody_metamer_count == 1853
    @test reference.developed_leaf_count == 2179
    @test reference.trunk_basal_diameter_cm == 4.1765
    @test reference.trunk_apical_diameter_cm == 0.5
    @test reference.height_cm ≈ 160.4674272008375
    @test reference.primary_insertion_angle_degrees_median ≈ 50.00000201648625
    @test reference.primary_upturn_degrees_median ≈ 6.612363253194744
    @test reference.secondary_insertion_angle_degrees_median ≈ 60.000001483182665
    @test reference.secondary_upturn_degrees_median ≈ 1.0772166245796777
    @test reference.leaf_elevation_degrees_median ≈ -10.668429046521448

    comparison_snapshot = grow_coffee(
        PLANTGEOM_COMPARISON_HORIZON;
        reconstruct_geometry=false,
    )
    comparison = validate_plantgeom_comparison(comparison_snapshot)
    @test comparison.trunk_internode_count == 40
    @test comparison.primary_branch_count == 57
    @test comparison.primary_branch_metamer_count == 961
    @test comparison.secondary_branch_count == 63
    @test comparison.secondary_branch_metamer_count == 467
    @test comparison.woody_metamer_count == 1468
    @test comparison.developed_leaf_count == 2823
    comparison_radial = secondary_growth_metrics(comparison_snapshot)
    @test comparison_radial.trunk_basal_diameter_cm ≈ 4.36347911834884
    @test isapprox(
        comparison_radial.trunk_basal_diameter_cm,
        reference.trunk_basal_diameter_cm;
        rtol=0.05,
    )
    @test comparison_radial.taper_consistent

    continuation_snapshot = grow_coffee(
        CONTINUATION_AUDIT_HORIZON;
        reconstruct_geometry=false,
    )
    continuation = validate_continuing_architecture(
        continuation_snapshot,
        comparison_snapshot,
    )
    @test continuation.trunk_internode_count == 64
    @test continuation.primary_branch_count == 98
    @test continuation.primary_branch_metamer_count == 2900
    @test continuation.secondary_branch_count == 217
    @test continuation.secondary_branch_metamer_count == 2633
    @test continuation.woody_metamer_count == 5597
    @test continuation.basal_primary_branch_growth_unit_count == 20
    @test secondary_growth_metrics(continuation_snapshot).trunk_basal_diameter_cm >
          comparison_radial.trunk_basal_diameter_cm

    horizon_nine = architecture_metrics(grow_coffee(9; reconstruct_geometry=false))
    @test horizon_nine.trunk_internode_count > continuation.trunk_internode_count
    @test horizon_nine.primary_branch_metamer_count >
          continuation.primary_branch_metamer_count
    @test horizon_nine.secondary_branch_metamer_count >
          continuation.secondary_branch_metamer_count

    ensemble = ensemble_summary()
    @test length(ensemble) == length(ENSEMBLE_SEEDS)
    @test all(getfield.(ensemble, :passed))
    @test sum(getfield.(ensemble, :primary_branch_count)) / length(ensemble) ≈ 28.4
    @test sum(getfield.(ensemble, :developed_leaf_count)) / length(ensemble) ≈ 615.0

    replay = grow_coffee()
    @test architecture_metrics(replay) == architecture
    @test isequal(
        Tables.rowtable(event_table(replay.result)),
        Tables.rowtable(event_table(snapshot.result)),
    )
    @test Tables.rowtable(geometry_table(replay.result)) ==
          Tables.rowtable(geometry_table(snapshot.result))
end
