@testitem "PlantGeom reconstruction preserves AMAPSim topology and placement" begin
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

@testitem "Planar and spatial sympodial reconstruction persist direction draws" setup=[BotanicalArchitectureFixtures] begin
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
