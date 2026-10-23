@testitem "Primary ordinary insertion preserves zero angle and source 45-degree geometry" setup=[BotanicalArchitectureFixtures] begin
    using AMAPSim
    using AMAPSim.Modeling
    using LinearAlgebra: I, det
    using MultiScaleTreeGraph
    using PlantSimEngine

    function segment(node)
        geometry = node[:geometry]
        return (
            base=collect(geometry.transformation(first(geometry.path))),
            tip=collect(geometry.transformation(last(geometry.path))),
        )
    end

    for insertion_degrees in (0.0, 45.0)
        parameters = BotanicalArchitectureFixtures.parameters(
            preformed_count=1.0,
            maximum_growth_units=1.0,
            lateral_nature=0.0,
            axillary_count=2.0,
            axillary_probability=1.0,
            maximum_branching_order=1.0,
            initial_organ_insertion_angle=insertion_degrees,
        )
        topology = build_initial_topology(parameters)
        model = build_model(
            topology;
            development_increment=2.0,
            parameters,
            seed=61,
        )
        run!(model; outputs=:none)
        axes = sort!(filter(traverse(topology.scene, identity)) do node
            symbol(node) == :Axis
        end; by=node_id)
        @test length(axes) == 3
        internodes = [only(AMAPSim._axis_geometry_products(axis)) for axis in axes]

        build_geometry!(topology)
        prior_tips = getproperty.(segment.(internodes), :tip)
        build_geometry!(topology; parameters)
        realized = segment.(internodes)
        primary_frame = AMAPSim._geometry_frame_from_attributes(
            node_attributes(first(internodes)),
        )
        @test primary_frame' * primary_frame ≈ Matrix{Float64}(I, 3, 3) atol=1.0e-12
        @test det(primary_frame) ≈ 1.0 atol=1.0e-12

        if iszero(insertion_degrees)
            @test getproperty.(realized, :tip) ≈ prior_tips atol=1.0e-12
            @test first(realized).tip ≈ [0.0, 0.0, 0.1] atol=1.0e-12
            @test primary_frame[:, 1] ≈ [0.0, 0.0, 1.0] atol=1.0e-12
        else
            # Independent instrumented C++ v5, geometry-lateral45, seed61,
            # original input SHA e7798bff9712e434e4b335a94852e0c777bdde35d278e3230b4ae326b2db9791.
            # These are raw source tip coordinates, without fitting or the
            # historical near-vertical epsilon deformation being reproduced.
            source_tips = [
                [-0.070710711181163788, 0.0, 0.070710659027099609],
                [-0.17071071267127991, 0.0, 0.070710591971874237],
                [-0.070710733532905579, 6.1817253538265504e-9, 0.17071065306663513],
            ]
            for (actual, expected) in zip(realized, source_tips)
                @test actual.tip ≈ expected atol=1.0e-7 rtol=1.0e-12
            end
            @test realized[2].base ≈ first(realized).tip atol=1.0e-12
            @test realized[3].base ≈ first(realized).tip atol=1.0e-12
            @test !isapprox(first(realized).tip, first(prior_tips); atol=1.0e-7)
        end

        @test first(internodes)[:GeometryInsertionAngle] ≈ valueat(
            parameters.axis.geometry.initial_organ_insertion_angle,
            0.0,
        )
        build_geometry!(topology)
        @test getproperty.(segment.(internodes), :tip) ≈
              getproperty.(realized, :tip) atol=1.0e-12
        build_geometry!(topology; parameters)
        @test getproperty.(segment.(internodes), :tip) ≈
              getproperty.(realized, :tip) atol=1.0e-12
    end
end

@testitem "Primary insertion maturation counts empty and projected growth units" setup=[BotanicalArchitectureFixtures] begin
    using AMAPSim
    using AMAPSim.Modeling
    using MultiScaleTreeGraph

    parameters = BotanicalArchitectureFixtures.parameters(
        initial_organ_insertion_angle=30.0,
        insertion_angle_variation_ratio=0.2,
        insertion_angle_variation_zone=4.0,
        insertion_angle_variation_lag=0.0,
    )
    topology = build_initial_topology(parameters; runtime_scaffold=false)
    for growth_unit_index in 2:3
        Node(
            topology.annual_shoot,
            NodeMTG(:/, :GrowthUnit, growth_unit_index, AMAPSim.AMAPSIM_MTG_SCALES.growth_unit),
            Dict{Symbol,Any}(
                :GrowthUnitIndex => growth_unit_index,
                :DevelopmentSiteCount => 0,
                :PhytomerCount => 0,
            ),
        )
    end
    # Three actual GUs, including two empty trailing GUs, and two projected
    # post-end GUs. Source computeBranc counts all five; computeInsertAngle
    # subtracts the first realized organ's GU index zero and then two.
    topology.axis[:DevelopmentSiteCount] = 1
    topology.axis[:TheoreticalGrowthUnitTestCount] = 4
    topology.axis[:ProjectedTheoreticalTestCount] = 9
    @test AMAPSim._bearer_deviation_position_from_tip(
        topology.axis,
        topology.internode,
    ) == 3
    initial_angle = valueat(parameters.axis.geometry.initial_organ_insertion_angle, 0.0)
    # At position three in the four-GU variation zone, linear interpolation
    # from initial at zero to 0.2*initial at four gives 0.4*initial.
    expected_angle = 0.4 * initial_angle
    build_geometry!(topology; parameters)
    @test topology.internode[:GeometryInsertionAngle] ≈ expected_angle atol=1.0e-12
    frame = AMAPSim._geometry_frame_from_attributes(node_attributes(topology.internode))
    # Native insertion stores Float32 trigonometric components before the
    # proper-frame boundary. Retain a strict comparison to that arithmetic.
    native_angle = Float64(Float32(expected_angle))
    expected_direction = Float64[Float32(-sin(native_angle)), 0.0, Float32(cos(native_angle))]
    expected_direction /= sqrt(sum(abs2, expected_direction))
    @test frame[:, 1] ≈ expected_direction atol=1.0e-12
    geometry = topology.internode[:geometry]
    tip = collect(geometry.transformation(last(geometry.path)))
    build_geometry!(topology)
    rebuilt = topology.internode[:geometry]
    @test collect(rebuilt.transformation(last(rebuilt.path))) ≈ tip atol=1.0e-12
end
