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

@testitem "Mechanical bending is applied sequentially and persists as MTG angles" setup=[BotanicalArchitectureFixtures] begin
    using LinearAlgebra: cross, dot, norm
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

    function gravity_rotate(vector, angle)
        up = [0.0, 0.0, 1.0]
        axis = cross(vector, up)
        axis /= norm(axis)
        return cos(angle) * vector +
               sin(angle) * cross(axis, vector) +
               (1 - cos(angle)) * dot(axis, vector) * axis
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
    topology.internode[:YInsertionAngle] = pi / 2
    signature = topology_signature(topology.scene)

    build_geometry!(topology; parameters)
    @test topology_signature(topology.scene) == signature
    internodes = sort!(filter(traverse(topology.axis, identity)) do node
        symbol(node) == :Internode && owning_axis(node) === topology.axis
    end; by=node -> begin
        axis_index = get(node_attributes(parent(node)), :AxisInternodeIndex, nothing)
        axis_index isa Integer ? Int(axis_index) : 0
    end)
    @test length(internodes) == 4
    @test get(node_attributes(first(internodes)), :GravityBendingAngle, nothing) ===
          nothing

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
    for position in 1:3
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
            3 - position,
            valueat(geometry.straightening_angle, 0.0),
            valueat(geometry.straightening_zone, 0.0),
        )
        straightening[] = step.state
        angle = -step.bending_increment
        push!(expected_angles, angle)
        push!(expected_directions, gravity_rotate(previous_direction, angle))
    end

    for (position, internode) in enumerate(internodes)
        @test collect(direction(internode)) ≈ expected_directions[position] atol=1.0e-12
        if position > 1
            @test internode[:GravityBendingAngle] ≈ expected_angles[position - 1]
        end
    end

    persisted_directions = collect.(direction.(internodes))
    build_geometry!(topology)
    @test topology_signature(topology.scene) == signature
    @test collect.(direction.(internodes)) ≈ persisted_directions atol=1.0e-12
end

@testitem "Nature-two one-internode bending uses the signed shortcut" setup=[BotanicalArchitectureFixtures] begin
    using LinearAlgebra: cross, dot, norm

    direction(node) = let geometry = node[:geometry]
        base = geometry.transformation(first(geometry.path))
        tip = geometry.transformation(last(geometry.path))
        (tip - base) / norm(tip - base)
    end

    function gravity_rotate(vector, angle)
        up = [0.0, 0.0, 1.0]
        axis = cross(vector, up)
        axis /= norm(axis)
        return cos(angle) * vector +
               sin(angle) * cross(axis, vector) +
               (1 - cos(angle)) * dot(axis, vector) * axis
    end

    parameters = BotanicalArchitectureFixtures.parameters(
        organ_bending_angle=30.0,
    )
    topology = build_initial_topology(parameters)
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
          gravity_rotate(unbent_direction, angle) atol=1.0e-12

    persisted_direction = collect(direction(topology.internode))
    build_geometry!(topology)
    @test collect(direction(topology.internode)) ≈ persisted_direction atol=1.0e-12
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
