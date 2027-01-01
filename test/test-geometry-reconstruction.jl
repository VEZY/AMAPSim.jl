@testitem "PlantGeom reconstruction preserves AMAPSim topology and placement" setup=[
    BotanicalArchitectureFixtures,
] begin
    using AMAPSim.Modeling
    using LinearAlgebra: norm
    using MultiScaleTreeGraph
    using PlantGeom

    topology = build_initial_topology(
        position=(1.0, 2.0, 3.0),
        internode_length=2.0,
        internode_width=0.4,
    )
    signature = topology_signature(topology.scene)

    @test build_geometry!(topology; internode_sides=6, cap_ends=true) === topology
    @test topology_signature(topology.scene) == signature
    geometry = topology.internode[:geometry]
    @test geometry isa PlantGeom.ExtrudedTubeGeometry
    @test geometry.n_sides == 6
    @test geometry.cap_ends === true
    @test geometry.radii == [1.0, 1.0]
    @test topology.internode[:BaseDiameterRatio] == 1.0

    base = geometry.transformation(first(geometry.path))
    tip = geometry.transformation(last(geometry.path))
    @test collect(base) ≈ [1.0, 2.0, 3.0] atol=1.0e-12
    @test norm(tip - base) ≈ 2.0 atol=1.0e-12
    @test collect(tip - base) ≈ [0.0, 0.0, 2.0] atol=1.0e-12

    parameterized =
        build_initial_topology(BotanicalArchitectureFixtures.parameters())
    @test parameterized.internode[:RuntimeScaffold] === true
    @test build_geometry!(parameterized) === parameterized
    @test !haskey(node_attributes(parameterized.internode), :geometry)
    @test isempty(geometry_table(parameterized))

    # Columnar MTGs materialize an optional projection column as `nothing` on
    # active axes when another axis in the same scene has projection metadata.
    topology.axis[:ProjectedTheoreticalTestCount] = nothing
    @test build_geometry!(topology) === topology

    mesh = PlantGeom.refmesh_to_mesh(topology.internode)
    @test PlantGeom.nvertices(mesh) > 0
    @test PlantGeom.nelements(mesh) > 0
    @test_throws DomainError build_geometry!(topology; internode_sides=2)

    invalid = build_initial_topology(internode_length=1.0, internode_width=0.2)
    invalid.internode[:SympodialTransition] = true
    invalid.internode[:SympodialPlanar] = true
    invalid.internode[:SympodialAngle] = 0.2
    invalid.internode[:Width] = -0.1
    @test_throws DomainError build_geometry!(invalid)
    @test get(
        MultiScaleTreeGraph.node_attributes(invalid.internode),
        :SympodialDirectionSign,
        nothing,
    ) === nothing
end

@testitem "Borne branches deviate the next bearer internode after pruning" setup=[BotanicalArchitectureFixtures] begin
    using AMAPSim
    using AMAPSim.Modeling
    using LinearAlgebra: I, norm
    using MultiScaleTreeGraph
    using PlantSimEngine
    using StableRNGs: StableRNG

    function owning_axis(node)
        current = parent(node)
        while current !== nothing && symbol(current) != :Axis
            current = parent(current)
        end
        return current
    end

    function segment(node)
        geometry = node[:geometry]
        base = collect(geometry.transformation(first(geometry.path)))
        tip = collect(geometry.transformation(last(geometry.path)))
        return (; base, tip, direction=(tip - base) / norm(tip - base))
    end

    function primary_axis(root)
        return only(filter(traverse(root, identity)) do node
            symbol(node) == :Axis || return false
            bearer_id = get(node_attributes(node), :BearerAxisID, nothing)
            return bearer_id === nothing || ismissing(bearer_id)
        end)
    end

    function main_internodes(root, axis)
        return sort!(filter(traverse(root, identity)) do node
            symbol(node) == :Internode || return false
            owning_axis(node) === axis || return false
            get(node_attributes(node), :RuntimeScaffold, false) !== true
        end; by=node -> begin
            rank = get(
                node_attributes(parent(node)),
                :AxisInternodeIndex,
                nothing,
            )
            rank isa Integer ? Int(rank) : 0
        end)
    end

    function fixture(
        deviation_degrees;
        axillary_count=1.0,
        insertion_type=1.0,
        insertion_angle_variation_ratio=1.0,
        insertion_angle_variation_zone=1.0,
        insertion_angle_variation_lag=0.0,
        geometric_randomness_ratio=0.0,
        lp1_probability=1.0,
        lp1_phase_angle=0.0,
        lp1_phyllotaxy_angle=0.0,
        second_lateral=nothing,
        bearer_order=0,
    )
        parameters = BotanicalArchitectureFixtures.parameters(
            preformed_count=2.0,
            maximum_growth_units=1.0,
            topology_counting_unit=0.0,
            lateral_nature=0.0,
            axillary_count=axillary_count,
            axillary_probability=lp1_probability,
            production_end=0.0,
            branching_direction=1.0,
            maximum_branching_order=Float64(max(1, bearer_order + 1)),
            initial_organ_length=1.0,
            initial_organ_insertion_angle=60.0,
            insertion_type=insertion_type,
            insertion_angle_variation_ratio=
                insertion_angle_variation_ratio,
            insertion_angle_variation_zone=insertion_angle_variation_zone,
            insertion_angle_variation_lag=insertion_angle_variation_lag,
            geometric_randomness_ratio=geometric_randomness_ratio,
            axillary_phase_angle=lp1_phase_angle,
            phyllotaxy_angle=lp1_phyllotaxy_angle,
            bearing_axis_deviation_angle=deviation_degrees,
        )
        if second_lateral !== nothing
            second_parameters = BotanicalArchitectureFixtures.parameters(
                lateral_nature=0.0,
                axillary_count=axillary_count,
                axillary_probability=second_lateral.probability,
                production_end=0.0,
                branching_direction=1.0,
                axillary_phase_angle=second_lateral.phase_angle,
                phyllotaxy_angle=second_lateral.phyllotaxy_angle,
            )
            push!(
                parameters.lateral_productions,
                only(second_parameters.lateral_productions),
            )
        end
        topology = build_initial_topology(parameters)
        topology.axis[:Order] = bearer_order
        model = build_model(
            topology;
            development_increment=1.0,
            parameters,
            seed=75,
        )
        plant = only(model_objects(model; scale=:Plant))
        run!(model; outputs=:none)
        parent_trace = filter(
            row -> row.bud_id == UInt64(node_id(topology.bud)),
            plant.status.event_trace,
        )
        @test length(parent_trace) == 2
        @test parent_trace[2].floating_cancelled_event_count == Int(axillary_count)
        removed_axis_ids = Set(parent_trace[2].floating_branch_axis_ids)
        @test length(removed_axis_ids) == Int(axillary_count)

        nodes = traverse(topology.scene, identity)
        @test all(node -> node_id(node) ∉ removed_axis_ids, nodes)
        surviving_branches = filter(nodes) do node
            symbol(node) == :Axis || return false
            get(node_attributes(node), :BearerAxisID, nothing) ==
                node_id(topology.axis)
        end
        @test length(surviving_branches) == Int(axillary_count)
        @test all(
            axis -> axis[:BearerAxisInternodeIndex] == 2,
            surviving_branches,
        )

        internodes = main_internodes(topology.scene, topology.axis)
        @test length(internodes) == 2
        @test all(surviving_branches) do axis
            axis[:BearerInternodeID] == node_id(last(internodes))
        end
        return (;
            topology,
            parameters,
            internodes,
            removed_axis_ids,
            surviving_branches,
        )
    end

    zero = fixture(0.0)
    @test isempty(AMAPSim._bearer_deviation_records(first(zero.internodes)))
    build_geometry!(zero.topology; parameters=zero.parameters, rng=StableRNG(1741))
    zero_segments = segment.(zero.internodes)

    single = fixture(30.0)
    single_records = AMAPSim._bearer_deviation_records(first(single.internodes))
    @test length(single_records) == 1
    single_record = only(single_records)
    @test single_record.whorl_slot == 1
    @test single_record.whorl_size == 1
    @test single_record.lateral_production_index == 1
    @test single_record.child_initial_physiological_age >= 1.0
    @test single_record.angle === nothing
    @test !any(traverse(single.topology.scene, identity)) do node
        symbol(node) == :Axis || return false
        get(node_attributes(node), :BearerInternodeID, nothing) ==
            node_id(first(single.internodes))
    end
    @test_throws ArgumentError build_geometry!(single.topology)
    build_geometry!(
        single.topology;
        parameters=single.parameters,
        rng=StableRNG(1741),
    )
    single_segments = segment.(single.internodes)
    @test single_segments[1].tip ≈ zero_segments[1].tip atol=1.0e-12
    @test single_segments[2].base ≈ zero_segments[2].base atol=1.0e-12
    @test !isapprox(
        single_segments[2].tip,
        zero_segments[2].tip;
        atol=1.0e-8,
    )
    single_record = only(AMAPSim._bearer_deviation_records(
        first(single.internodes),
    ))
    @test single_record.rotation_axis !== nothing

    persisted_tip = single_segments[2].tip
    build_geometry!(single.topology)
    @test segment(last(single.internodes)).tip ≈ persisted_tip atol=1.0e-12

    deferred_angle = fixture(30.0)
    @test only(AMAPSim._bearer_deviation_records(
        first(deferred_angle.internodes),
    )).angle === nothing
    function reconstruction_parameters(deviation_degrees)
        return BotanicalArchitectureFixtures.parameters(
            preformed_count=2.0,
            maximum_growth_units=1.0,
            topology_counting_unit=0.0,
            lateral_nature=0.0,
            axillary_count=1.0,
            axillary_probability=1.0,
            production_end=0.0,
            branching_direction=1.0,
            maximum_branching_order=1.0,
            initial_organ_length=1.0,
            initial_organ_insertion_angle=60.0,
            insertion_type=1.0,
            geometric_randomness_ratio=0.0,
            bearing_axis_deviation_angle=deviation_degrees,
        )
    end
    first_geometry_parameters = reconstruction_parameters(10.0)
    build_geometry!(
        deferred_angle.topology;
        parameters=first_geometry_parameters,
        rng=StableRNG(1741),
    )
    resolved_record = only(AMAPSim._bearer_deviation_records(
        first(deferred_angle.internodes),
    ))
    resolved_angle = resolved_record.angle
    @test resolved_angle !== nothing
    child_reference_age = Float64(
        Int(trunc(resolved_record.child_initial_physiological_age)) - 1,
    )
    @test resolved_angle ≈ valueat(
        first_geometry_parameters.axis.geometry.bearing_axis_deviation_angle,
        child_reference_age,
    ) atol=1.0e-12
    @test !isapprox(
        resolved_angle,
        valueat(
            deferred_angle.parameters.axis.geometry.bearing_axis_deviation_angle,
            child_reference_age,
        );
        atol=1.0e-12,
    )
    first_resolved_tip = segment(last(deferred_angle.internodes)).tip
    build_geometry!(
        deferred_angle.topology;
        parameters=reconstruction_parameters(70.0),
        rng=StableRNG(1741),
    )
    @test only(AMAPSim._bearer_deviation_records(
        first(deferred_angle.internodes),
    )).angle == resolved_angle
    @test segment(last(deferred_angle.internodes)).tip ≈
          first_resolved_tip atol=1.0e-12

    multiple = fixture(30.0; axillary_count=2.0)
    records_before = AMAPSim._bearer_deviation_records(first(multiple.internodes))
    @test length(records_before) == 2
    @test getfield.(records_before, :whorl_slot) == [1, 2]
    @test getfield.(records_before, :whorl_size) == [2, 2]
    build_geometry!(
        multiple.topology;
        parameters=multiple.parameters,
        rng=StableRNG(1741),
    )
    multiple_segments = segment.(multiple.internodes)
    records = AMAPSim._bearer_deviation_records(first(multiple.internodes))
    @test all(record -> record.rotation_axis !== nothing, records)
    @test records[1].rotation_axis != records[2].rotation_axis
    expected_second_direction = reduce(
        (direction, record) -> AMAPSim._rotate_around_axis(
            direction,
            collect(record.rotation_axis),
            record.angle,
        ),
        records;
        init=zero_segments[2].direction,
    )
    @test multiple_segments[2].direction ≈ expected_second_direction atol=1.0e-12

    # C++ visits every branching mode for one lateral production before moving
    # to the next production. Records emitted on an older bearer by later
    # events stay after its earlier records, so the two bearer sites have
    # deliberately different natural orders here.
    mixed_parameters = BotanicalArchitectureFixtures.parameters(
        preformed_count=2.0,
        maximum_growth_units=1.0,
        topology_counting_unit=0.0,
        lateral_nature=0.0,
        axillary_count=1.0,
        axillary_probability=1.0,
        immediate_initial_probability=0.0,
        delayed_initial_state_0_probability=0.0,
        delayed_initial_state_1_probability=1.0,
        delayed_state_1_stay_probability=1.0,
        delayed_state_1_to_0_probability=0.0,
        maximum_branching_order=1.0,
        bearing_axis_deviation_angle=30.0,
    )
    mixed_immediate_parameters = BotanicalArchitectureFixtures.parameters(
        preformed_count=2.0,
        maximum_growth_units=1.0,
        lateral_nature=2.0,
        axillary_count=3.0,
        axillary_probability=1.0,
        immediate_initial_probability=1.0,
        immediate_branched_state_probability=1.0,
        immediate_initial_rhythm=100.0,
        delayed_initial_state_0_probability=1.0,
        delayed_initial_state_1_probability=0.0,
    )
    push!(
        mixed_parameters.lateral_productions,
        only(mixed_immediate_parameters.lateral_productions),
    )
    mixed_topology = build_initial_topology(mixed_parameters)
    mixed_model = build_model(
        mixed_topology;
        development_increment=1.0,
        parameters=mixed_parameters,
        seed=81,
    )
    run!(mixed_model; outputs=:none)
    mixed_internodes = main_internodes(
        mixed_topology.scene,
        mixed_topology.axis,
    )
    @test length(mixed_internodes) == 2
    older_records = AMAPSim._bearer_deviation_records(first(mixed_internodes))
    current_records = AMAPSim._bearer_deviation_records(last(mixed_internodes))
    @test getfield.(older_records, :lateral_production_index) == [2, 2, 2, 1]
    @test getfield.(older_records, :whorl_slot) == [1, 2, 3, 1]
    @test getfield.(older_records, :whorl_size) == [3, 3, 3, 1]
    @test getfield.(current_records, :lateral_production_index) == [1, 2, 2, 2]
    @test getfield.(current_records, :whorl_slot) == [1, 1, 2, 3]
    @test getfield.(current_records, :whorl_size) == [1, 3, 3, 3]

    immature = fixture(
        30.0;
        insertion_angle_variation_ratio=0.2,
        insertion_angle_variation_zone=4.0,
        insertion_angle_variation_lag=0.0,
    )
    mature = fixture(
        30.0;
        insertion_angle_variation_ratio=0.2,
        insertion_angle_variation_zone=4.0,
        insertion_angle_variation_lag=0.0,
    )
    unit_test_count = mature.topology.axis[:TheoreticalGrowthUnitTestCount]
    mature.topology.axis[:ProjectedTheoreticalTestCount] =
        mature.topology.axis[:DevelopmentSiteCount] + 3 * unit_test_count
    position_from_tip = AMAPSim._bearer_deviation_position_from_tip(
        mature.topology.axis,
        last(mature.internodes),
    )
    @test position_from_tip == 2
    build_geometry!(
        immature.topology;
        parameters=immature.parameters,
        rng=StableRNG(1741),
    )
    build_geometry!(
        mature.topology;
        parameters=mature.parameters,
        rng=StableRNG(1741),
    )
    immature_record = only(AMAPSim._bearer_deviation_records(
        first(immature.internodes),
    ))
    mature_record = only(AMAPSim._bearer_deviation_records(
        first(mature.internodes),
    ))
    child_reference_age =
        Float64(Int(trunc(mature_record.child_initial_physiological_age)) - 1)
    matured_angle = branch_insertion_angle(
        mature.parameters,
        child_reference_age,
        position_from_tip,
    )
    initial_angle = valueat(
        mature.parameters.axis.geometry.initial_organ_insertion_angle,
        child_reference_age,
    )
    @test !isapprox(matured_angle, initial_angle; atol=1.0e-12)
    virtual_phyllotaxy = AMAPSim._bearer_deviation_virtual_phyllotaxy(
        mature.parameters,
        mature.topology.axis,
        last(mature.internodes),
        mature_record,
    )
    identity_frame = Matrix{Float64}(I, 3, 3)
    matured_frame = AMAPSim._bearing_deviation_child_frame(
        identity_frame,
        mature_record,
        mature.parameters,
        virtual_phyllotaxy,
        position_from_tip,
        nothing,
    )
    expected_matured_frame = normal_axis_insertion_frame(
        identity_frame,
        matured_angle,
        virtual_phyllotaxy,
    )
    @test matured_frame ≈ expected_matured_frame atol=1.0e-12
    initial_frame = normal_axis_insertion_frame(
        identity_frame,
        initial_angle,
        virtual_phyllotaxy,
    )
    @test !isapprox(matured_frame, initial_frame; atol=1.0e-12)

    mode_two = fixture(
        30.0;
        insertion_type=2.0,
        geometric_randomness_ratio=0.4,
        lp1_probability=0.0,
        lp1_phase_angle=15.0,
        lp1_phyllotaxy_angle=35.0,
        second_lateral=(;
            probability=1.0,
            phase_angle=145.0,
            phyllotaxy_angle=110.0,
        ),
        bearer_order=2,
    )
    @test only(mode_two.surviving_branches)[:Order] == 3
    mode_two_record = only(AMAPSim._bearer_deviation_records(
        first(mode_two.internodes),
    ))
    @test mode_two_record.lateral_production_index == 2
    @test !hasfield(typeof(mode_two_record), :branching_order)
    build_geometry!(
        mode_two.topology;
        parameters=mode_two.parameters,
        rng=StableRNG(1741),
    )
    mode_two_record = only(AMAPSim._bearer_deviation_records(
        first(mode_two.internodes),
    ))
    virtual_lp1_phyllotaxy = AMAPSim._bearer_deviation_virtual_phyllotaxy(
        mode_two.parameters,
        mode_two.topology.axis,
        last(mode_two.internodes),
        mode_two_record,
    )
    emitted_lp2_phyllotaxy = AMAPSim._branch_phyllotaxy(
        mode_two.parameters,
        mode_two.topology.axis,
        parent(last(mode_two.internodes)),
        2,
        mode_two_record.whorl_slot,
        mode_two_record.whorl_size,
    )
    @test !isapprox(
        virtual_lp1_phyllotaxy,
        emitted_lp2_phyllotaxy;
        atol=1.0e-12,
    )
    mode_two_position = AMAPSim._bearer_deviation_position_from_tip(
        mode_two.topology.axis,
        last(mode_two.internodes),
    )
    mode_two_angle = branch_insertion_angle(
        mode_two.parameters,
        Float64(Int(trunc(mode_two_record.child_initial_physiological_age)) - 1),
        mode_two_position,
    )
    mode_two_randomness = valueat(
        mode_two.parameters.axis.geometry.geometric_randomness_ratio,
        Float64(Int(trunc(mode_two_record.child_initial_physiological_age)) - 1),
    )
    ordinary_angles = randomized_insertion_angles(
        mode_two_angle,
        virtual_lp1_phyllotaxy,
        mode_two_randomness,
        mode_two_record.random_draw,
    )
    mode_two_frame = AMAPSim._bearing_deviation_child_frame(
        identity_frame,
        mode_two_record,
        mode_two.parameters,
        virtual_lp1_phyllotaxy,
        mode_two_position,
        nothing,
    )
    @test mode_two_frame ≈ plagiotropic_insertion_frame(
        identity_frame,
        ordinary_angles.insertion_angle,
        ordinary_angles.phyllotaxy,
    ) atol=1.0e-12
    wrong_lp_angles = randomized_insertion_angles(
        mode_two_angle,
        emitted_lp2_phyllotaxy,
        mode_two_randomness,
        mode_two_record.random_draw,
    )
    @test !isapprox(
        mode_two_frame,
        plagiotropic_insertion_frame(
            identity_frame,
            wrong_lp_angles.insertion_angle,
            wrong_lp_angles.phyllotaxy,
        );
        atol=1.0e-8,
    )
    wrong_order_phyllotaxy = plagiotropic_phyllotaxy(
        virtual_lp1_phyllotaxy,
        3,
        1,
        mode_two_randomness,
        mode_two_record.random_draw,
    )
    @test !isapprox(
        mode_two_frame,
        plagiotropic_insertion_frame(
            identity_frame,
            ordinary_angles.insertion_angle,
            wrong_order_phyllotaxy,
        );
        atol=1.0e-8,
    )

    mktempdir() do directory
        before_geometry = fixture(30.0; axillary_count=2.0)
        path = joinpath(directory, "bearer-deviation-before-geometry.mtg")
        write_plant(path, before_geometry.topology)
        restored = read_plant(path)
        restored_axis = primary_axis(restored)
        restored_internodes = main_internodes(restored, restored_axis)
        @test length(AMAPSim._bearer_deviation_records(
            first(restored_internodes),
        )) == 2
        build_geometry!(
            before_geometry.topology;
            parameters=before_geometry.parameters,
            rng=StableRNG(1741),
        )
        build_geometry!(
            restored;
            parameters=before_geometry.parameters,
            rng=StableRNG(1741),
        )
        @test segment(last(restored_internodes)).tip ≈
              segment(last(before_geometry.internodes)).tip atol=1.0e-12

        cached = fixture(30.0)
        build_geometry!(
            cached.topology;
            parameters=cached.parameters,
            rng=StableRNG(1741),
        )
        cached_tip = segment(last(cached.internodes)).tip
        cached_path = joinpath(directory, "bearer-deviation-cached.mtg")
        write_plant(cached_path, cached.topology)
        restored_cached = read_plant(cached_path)
        restored_cached_axis = primary_axis(restored_cached)
        restored_cached_internodes = main_internodes(
            restored_cached,
            restored_cached_axis,
        )
        restored_cached_record = only(AMAPSim._bearer_deviation_records(
            first(restored_cached_internodes),
        ))
        @test restored_cached_record.angle !== nothing
        @test restored_cached_record.rotation_axis !== nothing
        build_geometry!(restored_cached)
        @test segment(last(restored_cached_internodes)).tip ≈ cached_tip atol=1.0e-12

        opf_path = joinpath(directory, "bearer-deviation-cached.opf")
        write_plant(opf_path, cached.topology)
        restored_opf = read_plant(opf_path)
        restored_opf_axis = primary_axis(restored_opf)
        restored_opf_internodes = main_internodes(
            restored_opf,
            restored_opf_axis,
        )
        restored_opf_record = only(AMAPSim._bearer_deviation_records(
            first(restored_opf_internodes),
        ))
        @test restored_opf_record.angle !== nothing
        @test restored_opf_record.rotation_axis !== nothing
        build_geometry!(restored_opf)
        @test segment(last(restored_opf_internodes)).tip ≈ cached_tip atol=1.0e-12
    end

    @test !AMAPSim._skip_native_mtg_attribute(:BearerDeviationRecordsV1)
end

@testitem "Parameterized geometry supports omitted modular containers" setup=[BotanicalArchitectureFixtures] begin
    using AMAPSim
    using AMAPSim.Modeling
    using MultiScaleTreeGraph
    using PlantGeom
    using PlantSimEngine
    using StableRNGs

    function direct_axis_fixture(counting_base, counting_unit)
        parameters = BotanicalArchitectureFixtures.parameters(
            topology_counting_base=counting_base,
            topology_counting_unit=counting_unit,
            initial_organ_length=2.0,
            initial_organ_diameter=0.2,
        )
        topology = build_initial_topology()
        reparent!(topology.phytomer, topology.axis)
        for empty_scope in (
            topology.growth_unit,
            topology.growth_cycle,
            topology.zone,
        )
            empty_scope[:DevelopmentSiteCount] = 0
            empty_scope[:PhytomerCount] = 0
        end
        topology.axis[:DevelopmentSiteCount] = 4
        topology.axis[:PhytomerCount] = 1
        topology.axis[:State] = "ended"
        topology.phytomer[:LegacyAxisTestIndex] = 3
        topology.phytomer[:LegacyGrowthUnitTestIndex] = 1
        topology.phytomer[:LegacyCycleTestIndex] = 1
        topology.phytomer[:AxisInternodeIndex] = 1
        topology.phytomer[:GrowthUnitInternodeIndex] = 4
        topology.phytomer[:CycleInternodeIndex] = 4
        return (; topology, parameters)
    end

    ordinary = build_initial_topology()
    ordinary_parameters = BotanicalArchitectureFixtures.parameters(
        topology_counting_base=1.0,
        topology_counting_unit=0.0,
    )
    @test build_geometry!(
        ordinary;
        parameters=ordinary_parameters,
        rng=StableRNG(1699),
    ) === ordinary
    @test PlantGeom.has_geometry(ordinary.internode)

    for (case_index, counting_base, counting_unit) in (
        (1, 0.0, 0.0),
        (2, 0.0, 1.0),
        (3, 1.0, 0.0),
        (4, 1.0, 1.0),
    )
        fixture = direct_axis_fixture(counting_base, counting_unit)
        topology = fixture.topology
        parameters = fixture.parameters
        @test synthesize_projection_metadata!(
            topology.axis,
            parameters;
            growth_unit_test_count=4,
            growth_unit_end_time=1.0,
            growth_unit_duration=1.0,
            output_time=1.0,
        ) === topology.axis
        @test topology.internode[:GeometryPosition] ==
              (iszero(counting_base) ? 2 : 0)
        @test build_geometry!(
            topology;
            parameters,
            rng=StableRNG(1700 + case_index),
        ) === topology
        @test PlantGeom.has_geometry(topology.internode)
        summary = only(summary_table(topology))
        @test summary.phytomer_count == 1
        @test summary.developed_phytomer_count == 0
        strata = AMAPSim._legacy_mtg_axis_strata_summary(topology.plant)
        @test isempty(strata.physiological_ages)
        @test isempty(strata.branch_types)
        @test isempty(strata.bearer_ranks)
        @test isempty(AMAPSim._manifest_axis_internodes(
            topology.plant,
            geometry_table(topology),
        ))
    end

    branch_parameters = BotanicalArchitectureFixtures.parameters(
        maximum_test_count=2.0,
        preformed_count=2.0,
        maximum_growth_units=1.0,
        lateral_nature=0.0,
        axillary_count=1.0,
        axillary_probability=1.0,
        immediate_branched_state_probability=0.0,
        maximum_branching_order=1.0,
        insertion_type=2.0,
        topology_counting_base=1.0,
        topology_counting_unit=0.0,
    )
    branched = build_initial_topology(branch_parameters)
    branch_model = build_model(
        branched;
        development_increment=0.5,
        parameters=branch_parameters,
        seed=1710,
    )
    run!(branch_model; outputs=:none)
    run!(branch_model; outputs=:none)
    branch_axis = only(filter(traverse(branched.scene, identity)) do node
        symbol(node) == :Axis && node !== branched.axis
    end)
    bearer_phytomer = parent(branch_axis)
    reparent!(bearer_phytomer, branched.axis)
    @test isfinite(AMAPSim._branch_phyllotaxy(
        branch_parameters,
        branched.axis,
        bearer_phytomer,
        1,
        1,
        1,
    ))
    @test synthesize_projection_metadata!(
        branched.axis,
        branch_parameters;
        growth_unit_test_count=2,
        growth_unit_end_time=1.0,
        growth_unit_duration=1.0,
        output_time=1.0,
    ) === branched.axis
    @test branch_axis[:InsertionPositionFromTip] == 0
    @test build_geometry!(
        branched;
        parameters=branch_parameters,
        rng=StableRNG(1711),
    ) === branched
end

@testitem "Geometry rejects inconsistent lateral bearer identities" setup=[BotanicalArchitectureFixtures] begin
    using AMAPSim
    using AMAPSim.Modeling
    using MultiScaleTreeGraph
    using PlantSimEngine
    using StableRNGs

    parameters = BotanicalArchitectureFixtures.parameters(
        maximum_test_count=2.0,
        preformed_count=2.0,
        maximum_growth_units=1.0,
        lateral_nature=0.0,
        axillary_count=1.0,
        axillary_probability=1.0,
        immediate_branched_state_probability=0.0,
        maximum_branching_order=1.0,
        insertion_type=2.0,
    )
    topology = build_initial_topology(parameters)
    model = build_model(
        topology;
        development_increment=0.5,
        parameters,
        seed=991,
    )
    run!(model; outputs=:none)
    run!(model; outputs=:none)
    branch_axis = only(filter(traverse(topology.scene, identity)) do node
        symbol(node) == :Axis && node !== topology.axis
    end)

    bearer_axis_id = branch_axis[:BearerAxisID]
    branch_axis[:BearerAxisID] = node_id(branch_axis)
    @test_throws ArgumentError build_geometry!(
        topology;
        parameters,
        rng=StableRNG(992),
    )
    branch_axis[:BearerAxisID] = bearer_axis_id

    bearer_phytomer_index = branch_axis[:BearerAxisPhytomerIndex]
    branch_axis[:BearerAxisPhytomerIndex] = bearer_phytomer_index + 1
    @test_throws ArgumentError build_geometry!(
        topology;
        parameters,
        rng=StableRNG(993),
    )
    branch_axis[:BearerAxisPhytomerIndex] = bearer_phytomer_index

    delete!(node_attributes(branch_axis), :BearerAxisID)
    @test_throws ArgumentError build_geometry!(
        topology;
        parameters,
        rng=StableRNG(994),
    )
    branch_axis[:BearerAxisID] = bearer_axis_id

    build_geometry!(topology; parameters, rng=StableRNG(995))
end

@testitem "Insertion modes two and five use and persist source plagiotropic frames" setup=[BotanicalArchitectureFixtures] begin
    using AMAPSim.Modeling
    using LinearAlgebra: norm
    using MultiScaleTreeGraph
    using PlantSimEngine
    using StableRNGs: StableRNG

    direction(node) = let geometry = node[:geometry]
        base = geometry.transformation(first(geometry.path))
        tip = geometry.transformation(last(geometry.path))
        (tip - base) / norm(tip - base)
    end

    secondary_direction(node) = let geometry = node[:geometry]
        local_base = first(geometry.path)
        local_secondary = typeof(local_base)(
            local_base[1],
            local_base[2] + 1,
            local_base[3],
        )
        base = geometry.transformation(local_base)
        secondary = geometry.transformation(local_secondary) - base
        secondary / norm(secondary)
    end
    normal_direction(node) = let geometry = node[:geometry]
        local_base = first(geometry.path)
        local_normal = typeof(local_base)(
            local_base[1],
            local_base[2],
            local_base[3] + 1,
        )
        base = geometry.transformation(local_base)
        normal = geometry.transformation(local_normal) - base
        normal / norm(normal)
    end
    frame(node) = hcat(
        collect(direction(node)),
        collect(secondary_direction(node)),
        collect(normal_direction(node)),
    )
    function owning_axis(node)
        current = parent(node)
        while current !== nothing && symbol(current) != :Axis
            current = parent(current)
        end
        return current
    end
    function plagiotropic_case(mode, model_seed)
        parameters = BotanicalArchitectureFixtures.parameters(
            maximum_test_count=2.0,
            preformed_count=2.0,
            maximum_growth_units=2.0,
            lateral_nature=0.0,
            axillary_count=1.0,
            axillary_probability=1.0,
            immediate_branched_state_probability=0.0,
            maximum_branching_order=1.0,
            phyllotaxy_angle=0.6,
            initial_organ_insertion_angle=0.8,
            insertion_type=Float64(mode),
            geometric_randomness_ratio=0.4,
        )
        topology = build_initial_topology(parameters)
        model = build_model(
            topology;
            development_increment=0.5,
            parameters,
            seed=model_seed,
        )
        run!(model; outputs=:none)
        run!(model; outputs=:none)
        branch_axis = only(filter(traverse(topology.scene, identity)) do node
            symbol(node) == :Axis && node !== topology.axis
        end)
        branch_internode = only(filter(traverse(branch_axis, identity)) do node
            symbol(node) == :Internode
        end)
        bearer_index = branch_axis[:BearerAxisInternodeIndex]
        bearer_internode = only(filter(traverse(topology.axis, identity)) do node
            symbol(node) == :Internode || return false
            owning_axis(node) === topology.axis || return false
            get(node_attributes(parent(node)), :AxisInternodeIndex, nothing) ==
                bearer_index
        end)
        return (;
            parameters,
            topology,
            branch_axis,
            branch_internode,
            bearer_internode,
            bearer_index,
        )
    end

    mode2 = plagiotropic_case(2, 766)
    mode2_insertion = mode2.branch_internode[:YInsertionAngle]
    mode2_phyllotaxy = mode2.branch_internode[:Phyllotaxy]
    mode2_seed = 816
    mode2_rng = StableRNG(mode2_seed)
    mode2_draw = last(rand(mode2_rng, 4))
    mode2_randomized = randomized_insertion_angles(
        mode2_insertion,
        mode2_phyllotaxy,
        0.4,
        mode2_draw,
    )
    mode2_realized_phyllotaxy = plagiotropic_phyllotaxy(
        mode2_phyllotaxy,
        1,
        mode2.bearer_index - 1,
        0.4,
        mode2_draw,
    )
    build_geometry!(
        mode2.topology;
        parameters=mode2.parameters,
        rng=StableRNG(mode2_seed),
    )
    expected_mode2_frame = plagiotropic_insertion_frame(
        frame(mode2.bearer_internode),
        mode2_randomized.insertion_angle,
        mode2_realized_phyllotaxy,
    )
    realized_mode2_frame = frame(mode2.branch_internode)

    @test mode2.branch_axis[:GeometryRandomDraw] ≈ mode2_draw
    @test mode2.branch_internode[:GeometryInsertionAngle] ≈
          mode2_randomized.insertion_angle
    @test mode2.branch_internode[:GeometryPhyllotaxy] ≈
          mode2_realized_phyllotaxy
    @test mode2.branch_internode[:GeometryInsertionMode] == 2
    @test mode2.branch_internode[:GeometryPlagiotropy] === true
    @test realized_mode2_frame ≈ expected_mode2_frame atol=1.0e-12
    build_geometry!(mode2.topology)
    @test frame(mode2.branch_internode) ≈ realized_mode2_frame atol=1.0e-12

    nested_parameters = BotanicalArchitectureFixtures.parameters(
        maximum_test_count=2.0,
        preformed_count=2.0,
        maximum_growth_units=2.0,
        lateral_nature=0.0,
        axillary_count=1.0,
        axillary_probability=1.0,
        immediate_branched_state_probability=0.0,
        maximum_branching_order=2.0,
        phyllotaxy_angle=0.6,
        initial_organ_insertion_angle=0.8,
        insertion_type=2.0,
        geometric_randomness_ratio=0.4,
    )
    nested_topology = build_initial_topology(nested_parameters)
    nested_model = build_model(
        nested_topology;
        development_increment=0.5,
        parameters=nested_parameters,
        seed=768,
    )
    for _ in 1:3
        run!(nested_model; outputs=:none)
    end
    nested_axes = sort!(filter(traverse(nested_topology.scene, identity)) do node
        symbol(node) == :Axis || return false
        get(node_attributes(node), :Order, nothing) == 2
    end; by=node_id)
    @test !isempty(nested_axes)
    nested_axis = first(nested_axes)
    nested_internode = first(sort!(filter(traverse(nested_axis, identity)) do node
        symbol(node) == :Internode && owning_axis(node) === nested_axis
    end; by=node_id))
    nested_base_insertion = nested_internode[:YInsertionAngle]
    nested_base_phyllotaxy = nested_internode[:Phyllotaxy]
    nested_bearer_axis = only(filter(traverse(nested_topology.scene, identity)) do node
        symbol(node) == :Axis && node_id(node) == nested_axis[:BearerAxisID]
    end)
    nested_bearer_index = nested_axis[:BearerAxisInternodeIndex]
    nested_bearer_internode = only(filter(traverse(nested_bearer_axis, identity)) do node
        symbol(node) == :Internode || return false
        owning_axis(node) === nested_bearer_axis || return false
        get(node_attributes(parent(node)), :AxisInternodeIndex, nothing) ==
            nested_bearer_index
    end)
    build_geometry!(
        nested_topology;
        parameters=nested_parameters,
        rng=StableRNG(818),
    )
    nested_draw = nested_axis[:GeometryRandomDraw]
    nested_randomized = randomized_insertion_angles(
        nested_base_insertion,
        nested_base_phyllotaxy,
        0.4,
        nested_draw,
    )
    nested_phyllotaxy = plagiotropic_phyllotaxy(
        nested_base_phyllotaxy,
        2,
        nested_bearer_index - 1,
        0.4,
        nested_draw,
    )
    @test nested_internode[:GeometryInsertionAngle] ≈
          nested_randomized.insertion_angle
    @test nested_internode[:GeometryPhyllotaxy] ≈ nested_phyllotaxy
    @test frame(nested_internode) ≈ plagiotropic_insertion_frame(
        frame(nested_bearer_internode),
        nested_randomized.insertion_angle,
        nested_phyllotaxy,
    ) atol=1.0e-12

    mode5 = plagiotropic_case(5, 767)
    # Tilt the root frame so mode 5's nonlinear phyllotaxy compression is
    # observable rather than the vertical-bearer identity case.
    mode5_root_internode = first(filter(traverse(mode5.topology.axis, identity)) do node
        symbol(node) == :Internode || return false
        owning_axis(node) === mode5.topology.axis || return false
        get(node_attributes(node), :RuntimeScaffold, false) !== true
    end)
    mode5_root_internode[:YInsertionAngle] = π / 3
    mode5_insertion = mode5.branch_internode[:YInsertionAngle]
    mode5_phyllotaxy = mode5.branch_internode[:Phyllotaxy]
    mode5_seed = 817
    mode5_rng = StableRNG(mode5_seed)
    mode5_draw = last(rand(mode5_rng, 4))
    mode5_randomized = randomized_insertion_angles(
        mode5_insertion,
        mode5_phyllotaxy,
        0.4,
        mode5_draw,
    )
    build_geometry!(
        mode5.topology;
        parameters=mode5.parameters,
        rng=StableRNG(mode5_seed),
    )
    mode5_bearer_frame = frame(mode5.bearer_internode)
    @test abs(mode5_bearer_frame[3, 1]) < 0.999
    mode5_realized_phyllotaxy = pseudo_plagiotropic_phyllotaxy(
        mode5_randomized.phyllotaxy,
        mode5_bearer_frame[3, 1],
    )
    expected_mode5_frame = pseudo_plagiotropic_insertion_frame(
        mode5_bearer_frame,
        mode5_randomized.insertion_angle,
        mode5_realized_phyllotaxy,
    )
    realized_mode5_frame = frame(mode5.branch_internode)

    @test mode5.branch_axis[:GeometryRandomDraw] ≈ mode5_draw
    @test mode5.branch_internode[:GeometryInsertionAngle] ≈
          mode5_randomized.insertion_angle
    @test mode5.branch_internode[:GeometryPhyllotaxy] ≈
          mode5_realized_phyllotaxy
    @test mode5.branch_internode[:GeometryPhyllotaxy] !=
          mode5_randomized.phyllotaxy
    @test mode5.branch_internode[:GeometryInsertionMode] == 5
    @test mode5.branch_internode[:GeometryPlagiotropy] === false
    @test realized_mode5_frame ≈ expected_mode5_frame atol=1.0e-12
    build_geometry!(mode5.topology)
    @test frame(mode5.branch_internode) ≈ realized_mode5_frame atol=1.0e-12
    @test mode5.branch_internode[:GeometryPhyllotaxy] ≈
          mode5_realized_phyllotaxy
end

@testitem "Imported ended axes synthesize explicit projection metadata" setup=[BotanicalArchitectureFixtures] begin
    using AMAPSim.Modeling
    using MultiScaleTreeGraph
    using PlantGeom
    using PlantSimEngine

    parameters = BotanicalArchitectureFixtures.parameters(
        preformed_count=2.0,
        maximum_growth_units=1.0,
        initial_organ_length=10.0,
        length_variation_ratio=2.0,
        length_variation_zone=1.0,
        length_variation_lag=0.0,
        initial_organ_diameter=2.0,
        diameter_variation_ratio=1.0,
        diameter_variation_zone=1.0,
        diameter_variation_lag=0.0,
    )
    topology = build_initial_topology(parameters)
    model = build_model(
        topology;
        development_increment=1.0,
        parameters,
        seed=731,
    )
    run!(model; outputs=:none)
    @test topology.axis[:State] == "ended"

    mktempdir() do directory
        path = joinpath(directory, "imported.mtg")
        write_plant(path, topology)
        imported = read_plant(path)
        imported_plant = only(filter(traverse(imported, identity)) do node
            symbol(node) == :Plant
        end)
        @test !haskey(node_attributes(imported_plant), :plantsimengine_status)
        imported_axis = only(filter(traverse(imported, identity)) do node
            symbol(node) == :Axis
        end)
        @test imported_axis[:InitialPhysiologicalAge] isa Real
        @test imported_axis[:InitialPhysiologicalAge] ==
              topology.axis[:InitialPhysiologicalAge]
        @test get(node_attributes(imported_axis), :PhysiologicalAge, nothing) === nothing
        signature = topology_signature(imported)
        for name in (
            :TheoreticalGrowthUnitTestCount,
            :TheoreticalGrowthUnitEndTime,
            :TheoreticalGrowthUnitDuration,
            :ProjectedTheoreticalTestCount,
        )
            pop!(node_attributes(imported_axis), name, nothing)
        end
        simulated_internodes = sort!(filter(traverse(imported_axis, identity)) do node
            symbol(node) == :Internode || return false
            get(
                node_attributes(parent(node)),
                :LegacyAxisTestIndex,
                nothing,
            ) isa Integer
        end; by=node -> parent(node)[:LegacyAxisTestIndex])

        @test getindex.(simulated_internodes, :IndexFromTheoreticalEnd) == [1, 0]
        @test synthesize_projection_metadata!(
            imported_axis,
            parameters;
            growth_unit_test_count=2,
            growth_unit_end_time=1.0,
            growth_unit_duration=1.0,
            output_time=2.0,
        ) === imported_axis
        @test topology_signature(imported) == signature
        @test imported_axis[:TheoreticalGrowthUnitTestCount] == 2
        @test imported_axis[:TheoreticalGrowthUnitEndTime] == 1.0
        @test imported_axis[:TheoreticalGrowthUnitDuration] == 1.0
        @test imported_axis[:ProjectedTheoreticalTestCount] == 4
        @test getindex.(simulated_internodes, :IndexFromTheoreticalEnd) == [3, 2]
        @test getindex.(simulated_internodes, :Length) == [20.0, 20.0]

        @test build_geometry!(imported; parameters) === imported
        @test all(PlantGeom.has_geometry, simulated_internodes)

        first_phytomer = parent(first(simulated_internodes))
        first_test_index = first_phytomer[:LegacyAxisTestIndex]
        first_phytomer[:LegacyAxisTestIndex] = 2
        @test_throws ArgumentError synthesize_projection_metadata!(
            imported_axis,
            parameters;
            growth_unit_test_count=2,
            growth_unit_end_time=1.0,
            growth_unit_duration=1.0,
            output_time=2.0,
        )
        first_phytomer[:LegacyAxisTestIndex] = first_test_index
    end

    active = build_initial_topology(parameters)
    @test_throws ArgumentError synthesize_projection_metadata!(
        active.axis,
        parameters;
        growth_unit_test_count=2,
        growth_unit_end_time=1.0,
        growth_unit_duration=1.0,
        output_time=2.0,
    )
    @test !haskey(node_attributes(active.axis), :ProjectedTheoreticalTestCount)
    @test_throws ArgumentError synthesize_projection_metadata!(
        active.plant,
        parameters;
        growth_unit_test_count=2,
        growth_unit_end_time=1.0,
        growth_unit_duration=1.0,
        output_time=2.0,
    )
end

@testitem "Primary modes 2, 4, 5, 7 and 8 reproduce oblique frames and replay" setup=[BotanicalArchitectureFixtures] begin
    using AMAPSim.Modeling
    using LinearAlgebra: I, det
    using MultiScaleTreeGraph
    using StableRNGs: StableRNG

    # For a vertical primary, modes 2 and 5 share one direction but differ
    # in roll. Derive their frames from the authored FPA conversion,
    # insertion of 30 degrees, randomness ratio 0.4 and draw 0.25.
    si, ci = sincosd(33)
    sp, cp = sincosd(18)
    k = sqrt(0.5)  # Mode 7 gives angles π/4 and π/2.
    x, y = 1 / sqrt(5), 2 / sqrt(5)  # Horizontal projection of (1, 2, 3).
    c = cosd(30)
    frames = (
        2 => [-si*sp ci*sp cp; si*cp -ci*cp sp; ci si 0.0],
        4 => [si*cp sp ci*cp; si*sp -cp ci*sp; ci 0.0 -si],
        5 => [-si*sp cp -ci*sp; si*cp sp ci*cp; ci 0.0 -si],
        7 => [0.0 k k; 1.0 0.0 0.0; 0.0 k -k],
        8 => [0.5x -c*x y; 0.5y -c*y -x; c 0.5 0.0],
    )
    tip(node) = node[:geometry].transformation(last(node[:geometry].path))
    for (mode, expected) in frames
        parameters = BotanicalArchitectureFixtures.parameters(
            insertion_type=Float64(mode), initial_organ_insertion_angle=30.0,
            geometric_randomness_ratio=0.4,
        )
        topology = build_initial_topology(parameters; runtime_scaffold=false)
        node = topology.internode
        topology.axis[:GeometryRandomDraw] = 0.25
        light_direction = mode == 8 ? (1.0, 2.0, 3.0) : nothing
        if mode == 8
            @test_throws ArgumentError build_geometry!(topology; parameters)
        end
        build_geometry!(topology; parameters, light_direction)
        frame = AMAPSim._geometry_frame_from_attributes(node_attributes(node))
        @test frame ≈ expected atol=1e-12 rtol=0
        @test frame' * frame ≈ I atol=1e-12
        @test det(frame) ≈ 1.0 atol=1e-12
        @test node[:GeometryInsertionMode] == mode
        @test node[:GeometryPlagiotropy] == (mode == 2)
        original_tip = tip(node)
        @test original_tip ≈ expected[:, 1] .* node[:Length] atol=1e-12 rtol=0
        build_geometry!(topology)
        @test tip(node) == original_tip
        build_geometry!(topology; parameters, light_direction, rng=StableRNG(222))
        @test tip(node) == original_tip
        if mode == 8
            @test node[:GeometryLightDirectionY] == 2.0
            build_geometry!(topology; parameters, light_direction=(-1.0, -2.0, 3.0))
            @test tip(node)[1:2] ≈ -original_tip[1:2]
            @test tip(node)[3] ≈ original_tip[3]
        end
    end

    # A primary random insertion is still stochastic at zero geometric
    # randomness. Its draw must leave the caller's lateral RNG untouched.
    parameters = BotanicalArchitectureFixtures.parameters(
        insertion_type=7.0, geometric_randomness_ratio=0.0,
    )
    topology = build_initial_topology(parameters; runtime_scaffold=false)
    rng = StableRNG(734)
    build_geometry!(topology; parameters, rng)
    @test topology.axis[:GeometryRandomDraw] == last(rand(StableRNG(734), 4))
    @test rand(rng) == rand(StableRNG(734))

    # Mode 4 preserves zero insertion. Switching from mode 8 must also
    # clear the previous light vector before the new geometry is persisted.
    vertical = BotanicalArchitectureFixtures.parameters(
        insertion_type=8.0, initial_organ_insertion_angle=0.0,
    )
    build_geometry!(topology; parameters=vertical, light_direction=(-1.0, 0.0, 1.0))
    @test topology.internode[:GeometryLightDirectionX] == -1.0
    @test tip(topology.internode)[1:2] ≈ [0.0, 0.0] atol=1e-12
    gravity = BotanicalArchitectureFixtures.parameters(
        insertion_type=4.0, initial_organ_insertion_angle=0.0,
    )
    build_geometry!(topology; parameters=gravity)
    @test topology.internode[:GeometryInsertionAngle] == 0.0
    @test tip(topology.internode)[1:2] ≈ [0.0, 0.0] atol=1e-14
    @test isnothing(get(node_attributes(topology.internode), :GeometryLightDirectionX, nothing))
end

@testitem "Insertion mode eight uses and persists an explicit light direction" setup=[BotanicalArchitectureFixtures] begin
    using AMAPSim.Modeling
    using LinearAlgebra: norm
    using MultiScaleTreeGraph
    using PlantSimEngine
    using StableRNGs: StableRNG

    direction(node) = let geometry = node[:geometry]
        base = geometry.transformation(first(geometry.path))
        tip = geometry.transformation(last(geometry.path))
        (tip - base) / norm(tip - base)
    end
    secondary_direction(node) = let geometry = node[:geometry]
        local_base = first(geometry.path)
        local_secondary = typeof(local_base)(
            local_base[1],
            local_base[2] + 1,
            local_base[3],
        )
        base = geometry.transformation(local_base)
        secondary = geometry.transformation(local_secondary) - base
        secondary / norm(secondary)
    end
    normal_direction(node) = let geometry = node[:geometry]
        local_base = first(geometry.path)
        local_normal = typeof(local_base)(
            local_base[1],
            local_base[2],
            local_base[3] + 1,
        )
        base = geometry.transformation(local_base)
        normal = geometry.transformation(local_normal) - base
        normal / norm(normal)
    end
    frame(node) = hcat(
        collect(direction(node)),
        collect(secondary_direction(node)),
        collect(normal_direction(node)),
    )
    function owning_axis(node)
        current = parent(node)
        while current !== nothing && symbol(current) != :Axis
            current = parent(current)
        end
        return current
    end

    parameters = BotanicalArchitectureFixtures.parameters(
        maximum_test_count=2.0,
        preformed_count=2.0,
        maximum_growth_units=2.0,
        lateral_nature=0.0,
        axillary_count=1.0,
        axillary_probability=1.0,
        immediate_branched_state_probability=0.0,
        maximum_branching_order=1.0,
        phyllotaxy_angle=0.6,
        initial_organ_insertion_angle=0.8,
        insertion_type=8.0,
        geometric_randomness_ratio=0.0,
    )
    topology = build_initial_topology(parameters)
    model = build_model(
        topology;
        development_increment=0.5,
        parameters,
        seed=765,
    )
    run!(model; outputs=:none)
    run!(model; outputs=:none)

    branch_axis = only(filter(traverse(topology.scene, identity)) do node
        symbol(node) == :Axis && node !== topology.axis
    end)
    branch_internode = only(filter(traverse(branch_axis, identity)) do node
        symbol(node) == :Internode
    end)
    bearer_index = branch_axis[:BearerAxisInternodeIndex]
    bearer_internode = only(filter(traverse(topology.axis, identity)) do node
        symbol(node) == :Internode || return false
        owning_axis(node) === topology.axis || return false
        get(node_attributes(parent(node)), :AxisInternodeIndex, nothing) == bearer_index
    end)
    insertion = branch_internode[:YInsertionAngle]

    @test_throws ArgumentError build_geometry!(
        topology;
        parameters,
        rng=StableRNG(815),
    )
    @test_throws DomainError build_geometry!(
        topology;
        parameters,
        light_direction=(0.0, 0.0, 0.0),
    )

    legacy_default_light = (0.0, 0.0, 100.0)
    build_geometry!(
        topology;
        parameters,
        rng=StableRNG(815),
        light_direction=legacy_default_light,
    )
    realized_frame = frame(branch_internode)
    expected_frame = light_directed_insertion_frame(
        collect(direction(bearer_internode)),
        insertion,
        legacy_default_light,
    )

    @test realized_frame ≈ expected_frame atol=1.0e-12
    @test branch_internode[:GeometryInsertionAngle] ≈ insertion
    @test branch_internode[:GeometryPhyllotaxy] == 0.0
    @test branch_internode[:GeometryInsertionMode] == 8
    @test branch_internode[:GeometryPlagiotropy] === false
    @test branch_internode[:GeometryLightDirectionX] == 0.0
    @test branch_internode[:GeometryLightDirectionY] == 0.0
    @test branch_internode[:GeometryLightDirectionZ] == 100.0

    build_geometry!(topology)
    @test frame(branch_internode) ≈ realized_frame atol=1.0e-12
    @test branch_internode[:GeometryLightDirectionZ] == 100.0
end

@testitem "Mechanical bending relevels frames sequentially and persists as MTG angles" setup=[BotanicalArchitectureFixtures] begin
    using AMAPSim.Modeling
    using LinearAlgebra: I, cross, dot, norm
    using MultiScaleTreeGraph
    using PlantSimEngine

    function owning_axis(node)
        current = parent(node)
        while current !== nothing && symbol(current) != :Axis
            current = parent(current)
        end
        return current
    end

    direction(node) = let geometry = node[:geometry]
        base = geometry.transformation(first(geometry.path))
        tip = geometry.transformation(last(geometry.path))
        (tip - base) / norm(tip - base)
    end

    secondary_direction(node) = let geometry = node[:geometry]
        local_base = first(geometry.path)
        local_secondary = typeof(local_base)(
            local_base[1],
            local_base[2] + 1,
            local_base[3],
        )
        base = geometry.transformation(local_base)
        secondary = geometry.transformation(local_secondary) - base
        secondary / norm(secondary)
    end

    normal_direction(node) = let geometry = node[:geometry]
        local_base = first(geometry.path)
        local_normal = typeof(local_base)(
            local_base[1],
            local_base[2],
            local_base[3] + 1,
        )
        base = geometry.transformation(local_base)
        normal = geometry.transformation(local_normal) - base
        normal / norm(normal)
    end

    frame(node) = hcat(
        collect(direction(node)),
        collect(secondary_direction(node)),
        collect(normal_direction(node)),
    )

    # Independent Rodrigues rotation about the horizontal hinge.
    function gravity_rotate(main, angle)
        axis = cross(main, [0.0, 0.0, 1.0])
        axis = iszero(norm(axis)) ? [0.0, sign(main[3]), 0.0] : axis / norm(axis)
        return cos(angle) * main + sin(angle) * cross(axis, main)
    end

    parameters = BotanicalArchitectureFixtures.parameters(
        maximum_test_count=3.0,
        preformed_count=3.0,
        maximum_growth_units=1.0,
        young_modulus=4.0,
        bending_force_location_ratio=1.0,
        conicity=0.0,
        straightening_angle=20.0,
        straightening_zone=2.0,
    )
    topology = build_initial_topology(parameters)
    model = build_model(
        topology;
        development_increment=3.0,
        parameters,
        seed=730,
    )
    run!(model; outputs=:none)
    signature = topology_signature(topology.scene)
    internodes = sort!(filter(traverse(topology.axis, identity)) do node
        symbol(node) == :Internode &&
            owning_axis(node) === topology.axis &&
            get(node_attributes(node), :RuntimeScaffold, false) !== true
    end; by=node -> begin
        axis_index = get(node_attributes(parent(node)), :AxisInternodeIndex, nothing)
        axis_index isa Integer ? Int(axis_index) : 0
    end)
    @test length(internodes) == 3
    first(internodes)[:YInsertionAngle] = pi / 2

    build_geometry!(topology; parameters)
    @test topology_signature(topology.scene) == signature
    scaffold_geometry = get(node_attributes(topology.internode), :geometry, nothing)
    @test scaffold_geometry === nothing || ismissing(scaffold_geometry)
    @test get(node_attributes(first(internodes)), :GravityBendingAngle, nothing) === nothing

    geometry = parameters.axis.geometry
    expected_directions = [collect(direction(first(internodes)))]
    profile = initialize_axis_bending(
        valueat(geometry.young_modulus, 0.0),
        expected_directions[1][3],
        length(internodes),
        valueat(geometry.conicity, 0.0),
    )
    straightening = Ref(initialize_terminal_straightening(
        expected_directions[1][3],
        topology.axis[:ProjectedTheoreticalTestCount] - 1,
        valueat(geometry.straightening_angle, 0.0),
        valueat(geometry.straightening_zone, 0.0),
    ))
    expected_angles = Float64[]
    for position in 1:2
        previous_direction = last(expected_directions)
        ordinary = axis_bending_increment(
            profile,
            previous_direction[3],
            valueat(geometry.young_modulus, 0.0),
            position,
            3,
            length(internodes),
            valueat(geometry.bending_force_location_ratio, 1.0),
        )
        step = apply_terminal_straightening(
            straightening[],
            ordinary,
            previous_direction[3],
            2 - position,
            valueat(geometry.straightening_angle, 0.0),
            valueat(geometry.straightening_zone, 0.0),
        )
        straightening[] = step.state
        angle = -step.bending_increment
        push!(expected_angles, angle)
        push!(expected_directions, gravity_rotate(previous_direction, angle))
    end

    expected_primary_secondary = AMAPSim._projected_secondary(
        expected_directions[1],
        [0.0, 0.0, 1.0],
    )
    @test frame(first(internodes))[:, 2] ≈ expected_primary_secondary atol=1.0e-12

    for (position, internode) in enumerate(internodes)
        realized = frame(internode)
        @test collect(direction(internode)) ≈ expected_directions[position] atol=1.0e-6
        @test realized' * realized ≈ Matrix{Float64}(I, 3, 3) atol=1.0e-10
        if position > 1
            main = realized[:, 1]
            projection = [0.0, 0.0, 1.0] - main[3] .* main
            expected_secondary = iszero(norm(projection)) ? [1.0, 0.0, 0.0] : projection
            expected_secondary -= dot(expected_secondary, main) .* main
            expected_secondary /= norm(expected_secondary)
            @test realized[:, 2] ≈ expected_secondary atol=1.0e-6
            @test internode[:GravityBendingAngle] ≈ expected_angles[position - 1] atol=1.0e-7
        end
    end

    persisted_directions = collect.(direction.(internodes))
    persisted_frames = frame.(internodes)
    build_geometry!(topology)
    @test topology_signature(topology.scene) == signature
    @test collect.(direction.(internodes)) ≈ persisted_directions atol=1.0e-12
    @test frame.(internodes) ≈ persisted_frames atol=1.0e-12
end

@testitem "Nature-two one-internode bending uses the signed shortcut" setup=[BotanicalArchitectureFixtures] begin
    using AMAPSim.Modeling
    using LinearAlgebra: cross, dot, norm

    direction(node) = let geometry = node[:geometry]
        base = geometry.transformation(first(geometry.path))
        tip = geometry.transformation(last(geometry.path))
        (tip - base) / norm(tip - base)
    end

    # Independent Rodrigues rotation about the horizontal hinge.
    function gravity_rotate(main, angle)
        axis = cross(main, [0.0, 0.0, 1.0])
        axis = iszero(norm(axis)) ? [0.0, sign(main[3]), 0.0] : axis / norm(axis)
        return cos(angle) * main + sin(angle) * cross(axis, main)
    end

    parameters = BotanicalArchitectureFixtures.parameters(
        organ_bending_angle=30.0,
    )
    topology = build_initial_topology(parameters; runtime_scaffold=false)
    topology.axis[:Nature] = 2
    topology.internode[:YInsertionAngle] = pi / 2
    build_geometry!(topology)
    unbent_direction = collect(direction(topology.internode))

    build_geometry!(topology; parameters)
    angle = single_internode_bending_angle(
        valueat(parameters.axis.geometry.organ_bending_angle, 0.0),
        unbent_direction[3],
    )
    @test topology.internode[:GravityBendingAngle] ≈ angle
    @test collect(direction(topology.internode)) ≈
          gravity_rotate(unbent_direction, angle) atol=1.0e-6

    persisted_direction = collect(direction(topology.internode))
    build_geometry!(topology)
    @test collect(direction(topology.internode)) ≈ persisted_direction atol=1.0e-12
end

@testitem "Planar and spatial sympodial reconstruction persist direction draws" setup=[BotanicalArchitectureFixtures] begin
    using AMAPSim.Modeling
    using LinearAlgebra: cross, dot, norm
    using MultiScaleTreeGraph
    using PlantSimEngine
    using StableRNGs: StableRNG

    function owning_axis(node)
        current = parent(node)
        while current !== nothing && symbol(current) != :Axis
            current = parent(current)
        end
        return current
    end

    direction(node) = let geometry = node[:geometry]
        base = geometry.transformation(first(geometry.path))
        tip = geometry.transformation(last(geometry.path))
        (tip - base) / norm(tip - base)
    end

    cases = (
        (probability=-1.0, planar=true, initial_angle=30.0, world_axis=false),
        (probability=1.0, planar=false, initial_angle=30.0, world_axis=false),
        (probability=1.0, planar=false, initial_angle=-30.0, world_axis=true),
    )
    for (case_index, case) in enumerate(cases)
        parameters = BotanicalArchitectureFixtures.parameters(
            maximum_test_count=1.0,
            preformed_count=1.0,
            maximum_growth_units=3.0,
            sympodial_probability_between_growth_units=case.probability,
            initial_sympodial_angle=case.initial_angle,
            final_sympodial_angle=case.initial_angle,
            sympodial_angle_variation_zone=0.0,
        )
        topology = build_initial_topology(parameters)
        model = build_model(
            topology;
            development_increment=3.0,
            parameters,
            seed=86 + case_index,
        )
        run!(model; outputs=:none)
        signature = topology_signature(topology.scene)

        build_geometry!(topology; rng=StableRNG(700 + case_index))
        @test topology_signature(topology.scene) == signature

        internodes = sort!(filter(traverse(topology.axis, identity)) do node
            symbol(node) == :Internode && owning_axis(node) === topology.axis
        end; by=node -> begin
            axis_index = get(node_attributes(parent(node)), :AxisInternodeIndex, nothing)
            axis_index isa Integer ? Int(axis_index) : 0
        end)
        boundary_index = findfirst(internodes) do node
            get(node_attributes(node), :SympodialBoundary, nothing) == "growth_unit"
        end
        @test boundary_index isa Int
        @test boundary_index > 1
        predecessor = internodes[boundary_index - 1]
        boundary = internodes[boundary_index]
        @test boundary[:SympodialPlanar] === case.planar
        @test sign(boundary[:SympodialInitialAngle]) == sign(case.initial_angle)

        predecessor_direction = direction(predecessor)
        boundary_direction = direction(boundary)
        measured_deviation = acos(clamp(
            dot(predecessor_direction, boundary_direction),
            -1.0,
            1.0,
        ))
        @test boundary[:SympodialDirectionSign] in (-1, 1)
        if case.world_axis
            axis = [0.05, 0.05, 0.9]
            axis /= norm(axis)
            rotation_angle = boundary[:SympodialDirectionSign] *
                             boundary[:SympodialAngle]
            expected_direction = cos(rotation_angle) * predecessor_direction +
                                 sin(rotation_angle) * cross(axis, predecessor_direction) +
                                 (1 - cos(rotation_angle)) *
                                 dot(axis, predecessor_direction) * axis
            @test boundary_direction ≈ expected_direction atol=1.0e-12
            @test measured_deviation < abs(boundary[:SympodialAngle])
        else
            @test measured_deviation ≈ abs(boundary[:SympodialAngle]) atol=1.0e-12
        end

        persisted_sign = boundary[:SympodialDirectionSign]
        persisted_direction = collect(boundary_direction)
        build_geometry!(topology; rng=StableRNG(999))
        @test boundary[:SympodialDirectionSign] == persisted_sign
        @test collect(direction(boundary)) ≈ persisted_direction atol=1.0e-12
    end
end

@testitem "Insertion modes one, three, four, six, seven, and nine persist reconstructable frames" setup=[BotanicalArchitectureFixtures] begin
    using AMAPSim.Modeling
    using LinearAlgebra: dot, norm
    using MultiScaleTreeGraph
    using PlantSimEngine
    using StableRNGs: StableRNG

    direction(node) = let geometry = node[:geometry]
        base = geometry.transformation(first(geometry.path))
        tip = geometry.transformation(last(geometry.path))
        (tip - base) / norm(tip - base)
    end
    secondary_direction(node) = let geometry = node[:geometry]
        local_base = first(geometry.path)
        local_secondary = typeof(local_base)(
            local_base[1],
            local_base[2] + 1,
            local_base[3],
        )
        base = geometry.transformation(local_base)
        secondary = geometry.transformation(local_secondary) - base
        secondary / norm(secondary)
    end
    normal_direction(node) = let geometry = node[:geometry]
        local_base = first(geometry.path)
        local_normal = typeof(local_base)(
            local_base[1],
            local_base[2],
            local_base[3] + 1,
        )
        base = geometry.transformation(local_base)
        normal = geometry.transformation(local_normal) - base
        normal / norm(normal)
    end
    frame(node) = hcat(
        collect(direction(node)),
        collect(secondary_direction(node)),
        collect(normal_direction(node)),
    )
    function absolute_frame(insertion_angle, phyllotaxy)
        ci, si = cos(insertion_angle), sin(insertion_angle)
        ca, sa = cos(phyllotaxy), sin(phyllotaxy)
        gravity = [0.0 0.0 -1.0; 0.0 1.0 0.0; 1.0 0.0 0.0]
        around_length = [1.0 0.0 0.0; 0.0 ca -sa; 0.0 sa ca]
        around_secondary = [ci 0.0 si; 0.0 1.0 0.0; -si 0.0 ci]
        gravity * around_length * around_secondary
    end
    function owning_axis(node)
        current = parent(node)
        while current !== nothing && symbol(current) != :Axis
            current = parent(current)
        end
        return current
    end

    ordinary_options = (
        maximum_test_count=2.0,
        preformed_count=2.0,
        maximum_growth_units=2.0,
        lateral_nature=0.0,
        axillary_count=1.0,
        axillary_probability=1.0,
        immediate_branched_state_probability=0.0,
        maximum_branching_order=1.0,
        phyllotaxy_angle=0.6,
        initial_organ_insertion_angle=0.8,
        geometric_randomness_ratio=0.4,
    )
    parameters = BotanicalArchitectureFixtures.parameters(; ordinary_options..., insertion_type=1.0)
    topology = build_initial_topology(parameters)
    model = build_model(
        topology;
        development_increment=0.5,
        parameters,
        seed=761,
    )
    run!(model; outputs=:none)
    run!(model; outputs=:none)

    branch_axis = only(filter(traverse(topology.scene, identity)) do node
        symbol(node) == :Axis && node !== topology.axis
    end)
    branch_internode = only(filter(traverse(branch_axis, identity)) do node
        symbol(node) == :Internode
    end)
    bearer_index = branch_axis[:BearerAxisInternodeIndex]
    bearer_internode = only(filter(traverse(topology.axis, identity)) do node
        symbol(node) == :Internode || return false
        owning_axis(node) === topology.axis || return false
        get(node_attributes(parent(node)), :AxisInternodeIndex, nothing) == bearer_index
    end)
    base_insertion = branch_internode[:YInsertionAngle]
    base_phyllotaxy = branch_internode[:Phyllotaxy]
    signature = topology_signature(topology.scene)

    seed = 811
    expected_rng = StableRNG(seed)
    expected_draw = last(rand(expected_rng, 4))
    expected = randomized_insertion_angles(
        base_insertion,
        base_phyllotaxy,
        0.4,
        expected_draw,
    )
    build_geometry!(topology; parameters, rng=StableRNG(seed))

    @test topology_signature(topology.scene) == signature
    @test branch_axis[:GeometryRandomDraw] ≈ expected_draw
    @test branch_internode[:GeometryInsertionAngle] ≈ expected.insertion_angle
    @test branch_internode[:GeometryPhyllotaxy] ≈ expected.phyllotaxy
    @test branch_internode[:GeometryInsertionMode] == 1
    @test branch_internode[:GeometryPlagiotropy] === false
    randomized_frame = frame(branch_internode)
    expected_bearer_frame = AMAPSim._condition_bearer_frame(frame(bearer_internode))
    @test randomized_frame ≈ normal_axis_insertion_frame(
        expected_bearer_frame,
        expected.insertion_angle,
        expected.phyllotaxy,
    ) atol=1.0e-12

    build_geometry!(topology)
    @test frame(branch_internode) ≈ randomized_frame atol=1.0e-12
    @test branch_internode[:GeometryInsertionAngle] ≈ expected.insertion_angle
    @test branch_internode[:GeometryPhyllotaxy] ≈ expected.phyllotaxy
    build_geometry!(topology; parameters, rng=StableRNG(seed + 1))
    @test branch_axis[:GeometryRandomDraw] ≈ expected_draw
    @test branch_internode[:GeometryInsertionAngle] ≈ expected.insertion_angle
    @test branch_internode[:GeometryPhyllotaxy] ≈ expected.phyllotaxy
    @test frame(branch_internode) ≈ randomized_frame atol=1.0e-12

    primary = first(AMAPSim._axis_geometry_products(topology.axis))
    primary_frame = frame(primary)
    base(node) = node[:geometry].transformation(first(node[:geometry].path))
    tip(node) = node[:geometry].transformation(last(node[:geometry].path))
    @test base(branch_internode) ≈ tip(bearer_internode) atol=1e-12
    radial_parameters = BotanicalArchitectureFixtures.parameters(; ordinary_options..., insertion_type=9.0)
    build_geometry!(topology; parameters=radial_parameters, rng=StableRNG(seed))
    @test primary[:GeometryInsertionMode] == branch_internode[:GeometryInsertionMode] == 9
    @test frame(primary) ≈ primary_frame atol=1e-12
    @test frame(branch_internode) ≈ randomized_frame atol=1e-12
    @test branch_internode[:GeometryRadialAttachment] === true
    offset = base(branch_internode) - tip(bearer_internode)
    @test norm(offset) ≈ 0.4 * bearer_internode[:Width] atol=2e-7
    @test dot(offset, direction(bearer_internode)) ≈ 0.0 atol=2e-7
    @test dot(offset, direction(branch_internode)) > 0
    for supplied in (nothing, radial_parameters, nothing)
        build_geometry!(topology; parameters=supplied, rng=StableRNG(seed + 2))
        @test base(branch_internode) - tip(bearer_internode) ≈ offset atol=1e-12
        @test frame(primary) ≈ primary_frame atol=1e-12
        @test frame(branch_internode) ≈ randomized_frame atol=1e-12
        @test branch_internode[:GeometryInsertionMode] == 9
    end
    branch_internode[:YInsertionAngle] = 0.0
    build_geometry!(topology; parameters=radial_parameters)
    @test branch_internode[:GeometryRadialAttachment] === false
    @test base(branch_internode) ≈ tip(bearer_internode) atol=1e-12
    branch_internode[:YInsertionAngle] = base_insertion

    # A branch on a branch inherits its bearer's displacement and adds its
    # own radial offset. Compare the same MTG and random draws in both modes.
    nested_options = (; ordinary_options..., maximum_branching_order=2.0)
    centered = BotanicalArchitectureFixtures.parameters(; nested_options..., insertion_type=1.0)
    radial = BotanicalArchitectureFixtures.parameters(; nested_options..., insertion_type=9.0)
    nested = build_initial_topology(centered)
    development = build_model(nested; development_increment=0.5, parameters=centered, seed=768)
    for _ in 1:3
        run!(development; outputs=:none)
    end
    axes = filter(node -> symbol(node) == :Axis, traverse(nested.scene, identity))
    grandchild = first(filter(a -> a[:Order] == 2, axes))
    parent_axis = only(filter(a -> node_id(a) == grandchild[:BearerAxisID], axes))
    child_organ = first(AMAPSim._axis_geometry_products(grandchild))
    parent_organ = only(filter(AMAPSim._axis_geometry_products(parent_axis)) do organ
        parent(organ)[:AxisInternodeIndex] == grandchild[:BearerAxisInternodeIndex]
    end)
    build_geometry!(nested; parameters=centered, rng=StableRNG(seed))
    original_child, original_bearer = base(child_organ), tip(parent_organ)
    build_geometry!(nested; parameters=radial, rng=StableRNG(seed))
    inherited = tip(parent_organ) - original_bearer
    local_offset = base(child_organ) - tip(parent_organ)
    @test norm(inherited) > 0
    @test norm(local_offset) ≈ 0.4 * parent_organ[:Width] atol=2e-7
    @test base(child_organ) - original_child ≈ inherited + local_offset atol=1e-12
    build_geometry!(nested)
    @test base(child_organ) - original_child ≈ inherited + local_offset atol=1e-12

    straight_parameters = BotanicalArchitectureFixtures.parameters(
        maximum_test_count=2.0,
        preformed_count=2.0,
        maximum_growth_units=2.0,
        lateral_nature=0.0,
        axillary_count=1.0,
        axillary_probability=1.0,
        immediate_branched_state_probability=0.0,
        maximum_branching_order=1.0,
        phyllotaxy_angle=0.6,
        initial_organ_insertion_angle=0.8,
        insertion_type=3.0,
        geometric_randomness_ratio=0.4,
    )
    straight_topology = build_initial_topology(straight_parameters)
    straight_model = build_model(
        straight_topology;
        development_increment=0.5,
        parameters=straight_parameters,
        seed=762,
    )
    run!(straight_model; outputs=:none)
    run!(straight_model; outputs=:none)
    straight_axis = only(filter(traverse(straight_topology.scene, identity)) do node
        symbol(node) == :Axis && node !== straight_topology.axis
    end)
    straight_internode = only(filter(traverse(straight_axis, identity)) do node
        symbol(node) == :Internode
    end)
    bearer_index = straight_axis[:BearerAxisInternodeIndex]
    bearer_internode = only(filter(traverse(straight_topology.axis, identity)) do node
        symbol(node) == :Internode || return false
        owning_axis(node) === straight_topology.axis || return false
        get(node_attributes(parent(node)), :AxisInternodeIndex, nothing) == bearer_index
    end)
    straight_seed = 812
    straight_expected_rng = StableRNG(straight_seed)
    straight_expected_draw = last(rand(straight_expected_rng, 4))
    build_geometry!(
        straight_topology;
        parameters=straight_parameters,
        rng=StableRNG(straight_seed),
    )
    @test straight_axis[:GeometryRandomDraw] ≈ straight_expected_draw
    @test straight_internode[:GeometryInsertionAngle] == 0.0
    @test straight_internode[:GeometryPhyllotaxy] == 0.0
    @test straight_internode[:GeometryInsertionMode] == 3
    @test straight_internode[:GeometryPlagiotropy] === false
    straight_direction = collect(direction(straight_internode))
    @test straight_direction ≈ collect(direction(bearer_internode)) atol=1.0e-12
    build_geometry!(straight_topology)
    @test collect(direction(straight_internode)) ≈ straight_direction atol=1.0e-12
    @test straight_internode[:GeometryInsertionAngle] == 0.0
    @test straight_internode[:GeometryPhyllotaxy] == 0.0

    plagiotropic_parameters = BotanicalArchitectureFixtures.parameters(
        maximum_test_count=2.0,
        preformed_count=2.0,
        maximum_growth_units=2.0,
        lateral_nature=0.0,
        axillary_count=1.0,
        axillary_probability=1.0,
        immediate_branched_state_probability=0.0,
        maximum_branching_order=1.0,
        phyllotaxy_angle=0.6,
        initial_organ_insertion_angle=0.8,
        insertion_type=6.0,
        geometric_randomness_ratio=0.4,
    )
    plagiotropic_topology = build_initial_topology(plagiotropic_parameters)
    plagiotropic_model = build_model(
        plagiotropic_topology;
        development_increment=0.5,
        parameters=plagiotropic_parameters,
        seed=761,
    )
    run!(plagiotropic_model; outputs=:none)
    run!(plagiotropic_model; outputs=:none)
    plagiotropic_axis = only(filter(traverse(plagiotropic_topology.scene, identity)) do node
        symbol(node) == :Axis && node !== plagiotropic_topology.axis
    end)
    plagiotropic_internode = only(filter(traverse(plagiotropic_axis, identity)) do node
        symbol(node) == :Internode
    end)
    plagiotropic_bearer_index = plagiotropic_axis[:BearerAxisInternodeIndex]
    plagiotropic_bearer = only(filter(traverse(plagiotropic_topology.axis, identity)) do node
        symbol(node) == :Internode || return false
        owning_axis(node) === plagiotropic_topology.axis || return false
        get(node_attributes(parent(node)), :AxisInternodeIndex, nothing) ==
            plagiotropic_bearer_index
    end)
    build_geometry!(
        plagiotropic_topology;
        parameters=plagiotropic_parameters,
        rng=StableRNG(seed),
    )
    plagiotropic_direction = collect(direction(plagiotropic_internode))
    plagiotropic_secondary = collect(secondary_direction(plagiotropic_internode))
    plagiotropic_frame = frame(plagiotropic_internode)
    up = [0.0, 0.0, 1.0]
    expected_secondary = up - dot(up, plagiotropic_direction) * plagiotropic_direction
    if iszero(norm(expected_secondary))
        expected_secondary = [1.0, 0.0, 0.0]
    end
    expected_secondary -= dot(expected_secondary, plagiotropic_direction) .* plagiotropic_direction
    expected_secondary /= norm(expected_secondary)

    @test plagiotropic_axis[:GeometryRandomDraw] ≈ expected_draw
    @test plagiotropic_internode[:GeometryInsertionAngle] ≈ expected.insertion_angle
    @test plagiotropic_internode[:GeometryPhyllotaxy] ≈ expected.phyllotaxy
    @test plagiotropic_internode[:GeometryInsertionMode] == 6
    @test plagiotropic_internode[:GeometryPlagiotropy] === true
    expected_plagiotropic_bearer =
        AMAPSim._condition_bearer_frame(frame(plagiotropic_bearer))
    @test frame(plagiotropic_internode) ≈ secondary_up_insertion_frame(
        expected_plagiotropic_bearer,
        expected.insertion_angle,
        expected.phyllotaxy,
    ) atol=1.0e-12
    # Check the measured direction independently in the bearer basis.
    si, ci = sincos(expected.insertion_angle)
    sp, cp = sincos(expected.phyllotaxy)
    expected_plagiotropic_direction = expected_plagiotropic_bearer * [ci, -si * cp, -si * sp]
    @test norm(plagiotropic_direction - expected_plagiotropic_direction) <= 1e-12
    @test dot(plagiotropic_secondary, expected_secondary) > 1 - 1.0e-10

    build_geometry!(plagiotropic_topology)
    @test frame(plagiotropic_internode) ≈ plagiotropic_frame atol=1.0e-12

    absolute_parameters = BotanicalArchitectureFixtures.parameters(
        maximum_test_count=2.0,
        preformed_count=2.0,
        maximum_growth_units=2.0,
        lateral_nature=0.0,
        axillary_count=1.0,
        axillary_probability=1.0,
        immediate_branched_state_probability=0.0,
        maximum_branching_order=1.0,
        phyllotaxy_angle=0.6,
        initial_organ_insertion_angle=0.8,
        insertion_type=4.0,
        geometric_randomness_ratio=0.4,
    )
    absolute_topology = build_initial_topology(absolute_parameters)
    absolute_model = build_model(
        absolute_topology;
        development_increment=0.5,
        parameters=absolute_parameters,
        seed=763,
    )
    run!(absolute_model; outputs=:none)
    run!(absolute_model; outputs=:none)
    absolute_axis = only(filter(traverse(absolute_topology.scene, identity)) do node
        symbol(node) == :Axis && node !== absolute_topology.axis
    end)
    absolute_internode = only(filter(traverse(absolute_axis, identity)) do node
        symbol(node) == :Internode
    end)
    absolute_base_insertion = absolute_internode[:YInsertionAngle]
    absolute_base_phyllotaxy = absolute_internode[:Phyllotaxy]
    absolute_seed = 813
    absolute_rng = StableRNG(absolute_seed)
    absolute_draw = last(rand(absolute_rng, 4))
    absolute_angles = randomized_insertion_angles(
        absolute_base_insertion,
        absolute_base_phyllotaxy,
        0.4,
        absolute_draw,
    )
    build_geometry!(
        absolute_topology;
        parameters=absolute_parameters,
        rng=StableRNG(absolute_seed),
    )
    absolute_realized_frame = frame(absolute_internode)
    @test absolute_axis[:GeometryRandomDraw] ≈ absolute_draw
    @test absolute_internode[:GeometryInsertionAngle] ≈
          absolute_angles.insertion_angle
    @test absolute_internode[:GeometryPhyllotaxy] ≈ absolute_angles.phyllotaxy
    @test absolute_internode[:GeometryInsertionMode] == 4
    @test absolute_realized_frame ≈ absolute_frame(
        absolute_angles.insertion_angle,
        absolute_angles.phyllotaxy,
    ) atol=1.0e-12
    build_geometry!(absolute_topology)
    @test frame(absolute_internode) ≈ absolute_realized_frame atol=1.0e-12

    random_parameters = BotanicalArchitectureFixtures.parameters(
        maximum_test_count=2.0,
        preformed_count=2.0,
        maximum_growth_units=2.0,
        lateral_nature=0.0,
        axillary_count=1.0,
        axillary_probability=1.0,
        immediate_branched_state_probability=0.0,
        maximum_branching_order=1.0,
        phyllotaxy_angle=0.6,
        initial_organ_insertion_angle=0.8,
        insertion_type=7.0,
        geometric_randomness_ratio=0.0,
    )
    random_topology = build_initial_topology(random_parameters)
    random_model = build_model(
        random_topology;
        development_increment=0.5,
        parameters=random_parameters,
        seed=764,
    )
    run!(random_model; outputs=:none)
    run!(random_model; outputs=:none)
    random_axis = only(filter(traverse(random_topology.scene, identity)) do node
        symbol(node) == :Axis && node !== random_topology.axis
    end)
    random_internode = only(filter(traverse(random_axis, identity)) do node
        symbol(node) == :Internode
    end)
    random_seed = 814
    random_rng = StableRNG(random_seed)
    random_draw = last(rand(random_rng, 4))
    random_centered = 0.5 - random_draw
    random_insertion = π * random_centered
    random_phyllotaxy = 2π * random_centered
    build_geometry!(
        random_topology;
        parameters=random_parameters,
        rng=StableRNG(random_seed),
    )
    random_realized_frame = frame(random_internode)
    @test random_axis[:GeometryRandomDraw] ≈ random_draw
    @test random_internode[:GeometryInsertionAngle] ≈ random_insertion
    @test random_internode[:GeometryPhyllotaxy] ≈ random_phyllotaxy
    @test random_internode[:GeometryInsertionMode] == 7
    @test random_realized_frame ≈
          absolute_frame(random_insertion, random_phyllotaxy) atol=1.0e-12
    build_geometry!(random_topology)
    @test frame(random_internode) ≈ random_realized_frame atol=1.0e-12

    unsupported_parameters = BotanicalArchitectureFixtures.parameters(
        maximum_test_count=2.0,
        preformed_count=2.0,
        maximum_growth_units=1.0,
        lateral_nature=0.0,
        axillary_count=1.0,
        axillary_probability=1.0,
        immediate_branched_state_probability=0.0,
        maximum_branching_order=1.0,
        insertion_type=10.0,
        geometric_randomness_ratio=0.4,
    )
    @test_throws ArgumentError build_geometry!(
        topology;
        parameters=unsupported_parameters,
        rng=StableRNG(900),
    )
end

@testitem "Previewing Merisier does not change subsequent growth or geometry" begin
    using Random: Xoshiro
    using MultiScaleTreeGraph
    fpa = joinpath(pkgdir(AMAPSim), "test", "fixtures", "native_originals", "merisier.fpa")
    roles = joinpath(pkgdir(AMAPSim), "examples", "organs", "merisier.toml")
    plant(stage) = generate_plant(fpa; stage, seed=1, product_symbols=roles)
    direct, staged = plant(6), plant(1)
    build_geometry!(direct)
    for t in (1, 2, 6)
        t == 1 || advance_to!(staged.simulation, t)
        build_geometry!(staged)
    end
    @test isequal(event_table(direct), event_table(staged))
    @test isequal(snapshot_table(direct; attributes=()), snapshot_table(staged; attributes=()))
    @test isequal(geometry_table(direct), geometry_table(staged))

    # Drawing a detached expansion must use the same choices as the live tree.
    fresh = plant(2)
    laws = (Leaf=(length=AMAPSim.ExpansionLaw(duration=1, initial=0.1),),)
    rng = Xoshiro(210)
    expanded = AMAPSim.expanded_geometry(fresh; laws, rng)
    build_geometry!(fresh; rng)
    @test rng == Xoshiro(210)
    @test isequal(geometry_table(expanded),
                  geometry_table(AMAPSim.expanded_geometry(fresh; laws, rng)))

    # Remove a lateral from a detached MTG before its first reconstruction.
    # Surviving axes keep their draws even when their traversal ranks change.
    original = plant(2)
    top = deepcopy(original.topology)
    laterals(t) = sort!([n for n in traverse(t.plant, identity)
                         if symbol(n) == :Axis && n !== t.axis]; by=node_id)
    build_geometry!(original; rng)
    draws(t) = Dict(node_id(a) => get(node_attributes(a), :GeometryRandomDraw, nothing)
                    for a in laterals(t))
    expected = draws(original.topology)
    first_sampled = first(a for a in laterals(top) if !isnothing(expected[node_id(a)]))
    MultiScaleTreeGraph.prune!(first_sampled)
    build_geometry!(top; parameters=original.parameters, rng)
    remaining = draws(top)
    @test length(remaining) < length(expected)
    @test count(!isnothing, values(remaining)) > 1
    @test all(isequal(draw, expected[id]) for (id, draw) in remaining)
    changed = plant(2)
    build_geometry!(changed; rng=Xoshiro(211))
    @test !isequal(draws(changed.topology), expected)
end

@testitem "Sympodial signs are independent of earlier reconstructions" setup=[BotanicalArchitectureFixtures] begin
    using MultiScaleTreeGraph
    using Random: Xoshiro
    growth = (
        maximum_test_count=1.0, preformed_count=1.0, maximum_growth_units=6.0,
        sympodial_probability_between_growth_units=1.0,
        initial_sympodial_angle=30.0, final_sympodial_angle=30.0,
        sympodial_angle_variation_zone=0.0,
    )
    parameters = BotanicalArchitectureFixtures.parameters(; growth...)
    plant(t) = generate_plant(parameters; stage=t, seed=87)
    direct, staged = plant(6), plant(3)
    rng = Xoshiro(749)
    build_geometry!(direct; rng)
    build_geometry!(staged; rng)
    advance_to!(staged.simulation, 6)
    build_geometry!(staged; rng)
    signs(tree) = Dict(node_id(n) => n[:SympodialDirectionSign]
        for n in traverse(tree.topology.axis, identity)
        if symbol(n) == :Internode && get(node_attributes(n), :SympodialTransition, false) === true)
    @test length(signs(direct)) >= 2
    @test all(s -> s in (-1, 1), values(signs(direct)))
    @test signs(direct) == signs(staged)
    @test isequal(geometry_table(direct), geometry_table(staged))
    @test rng == Xoshiro(749)

    # Losing a leaf before the first preview must leave the following
    # organs in the same frame as losing it after a preview.
    branched = BotanicalArchitectureFixtures.parameters(;
        growth..., lateral_nature=0.0, axillary_probability=1.0,
        immediate_branched_state_probability=0.0, maximum_branching_order=1.0,
    )
    leafy = BotanicalArchitectureFixtures.with_organ_symbol(branched, :Leaf)
    topology = generate_plant(leafy; stage=6, seed=87).topology
    function after_drop(seed, preview)
        t = deepcopy(topology)
        leaf = first(n for n in traverse(t.axis, identity)
            if symbol(n) == :Leaf && get(node_attributes(n), :SympodialTransition, false) === true)
        preview && build_geometry!(t; parameters=leafy, rng=Xoshiro(seed))
        site = parent(leaf)
        site[:AbscisedLeafGeometry] = AMAPSim._leaf_abscission_geometry(leaf)
        MultiScaleTreeGraph.prune!(leaf)
        site[:AbscisedOrganSymbol] = :Leaf
        build_geometry!(t; parameters=leafy, rng=Xoshiro(seed))
        return geometry_table(t)
    end
    for seed in 1:4
        @test isequal(after_drop(seed, false), after_drop(seed, true))
    end
end
