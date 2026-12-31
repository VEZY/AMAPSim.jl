@testitem "Primary modes one and six persist their randomized source insertion" setup=[BotanicalArchitectureFixtures] begin
    using AMAPSim, AMAPSim.Modeling, MultiScaleTreeGraph, PlantGeom
    using LinearAlgebra: I, det, norm
    using Random: Xoshiro
    using Serialization: serialize

    rng_bytes(rng) = (io = IOBuffer(); serialize(io, rng); take!(io))
    function mesh_record(node)
        geometry = node[:geometry]
        mesh = PlantGeom.refmesh_to_mesh(node)
        return (base=collect(geometry.transformation(first(geometry.path))),
            tip=collect(geometry.transformation(last(geometry.path))),
            vertices=collect(PlantGeom.GeometryBasics.coordinates(mesh)),
            faces=collect(PlantGeom.GeometryBasics.faces(mesh)))
    end

    for mode in (1, 6), (ratio, draw) in ((0.4, 0.25), (0.0, 0.25), (0.4, 0.5))
        parameters = BotanicalArchitectureFixtures.parameters(
            preformed_count=1.0, maximum_growth_units=1.0,
            insertion_type=Float64(mode), initial_organ_insertion_angle=30.0,
            geometric_randomness_ratio=ratio)
        topology = build_initial_topology(parameters; runtime_scaffold=false)
        topology.axis[:GeometryRandomDraw] = draw
        rng = Xoshiro(808)
        before_rng = rng_bytes(rng)
        signature = topology_signature(topology.scene)
        build_geometry!(topology; parameters, rng)

        # Independent source formulas; primary nominal phyllotaxy is zero.
        nominal = valueat(parameters.axis.geometry.initial_organ_insertion_angle, 0.0)
        expected_insertion = nominal * (1 + ratio * (0.5 - draw))
        expected_phyllotaxy = pi * ratio * (0.5 - draw)
        @test topology.internode[:GeometryInsertionMode] == mode
        @test topology.internode[:GeometryInsertionAngle] ≈ expected_insertion atol=1.0e-12
        @test topology.internode[:GeometryPhyllotaxy] ≈ expected_phyllotaxy atol=1.0e-12
        @test topology.axis[:GeometryRandomDraw] == draw
        @test rng_bytes(rng) == before_rng
        @test topology_signature(topology.scene) == signature
        realized = AMAPSim._geometry_frame_from_attributes(node_attributes(topology.internode))
        @test realized' * realized ≈ Matrix{Float64}(I, 3, 3) atol=1.0e-10
        @test det(realized) ≈ 1.0 atol=1.0e-10
        original = mesh_record(topology.internode)
        for supplied in (nothing, parameters, nothing)
            build_geometry!(topology; parameters=supplied, rng)
            @test isequal(mesh_record(topology.internode), original)
            @test rng_bytes(rng) == before_rng
            @test topology.axis[:GeometryRandomDraw] == draw
        end
    end

    # An absent primary effective value is resolved from a dedicated RNG copy.
    # It must not steal the four draws expected by the next lateral axis.
    parameters = BotanicalArchitectureFixtures.parameters(
        insertion_type=6.0, initial_organ_insertion_angle=30.0,
        geometric_randomness_ratio=0.4)
    topology = build_initial_topology(parameters; runtime_scaffold=false)
    rng = Xoshiro(809)
    expected_rng = copy(rng)
    expected_draw = last(rand(expected_rng, 4))
    before_rng = rng_bytes(rng)
    build_geometry!(topology; parameters, rng)
    @test topology.axis[:GeometryRandomDraw] == expected_draw
    @test rng_bytes(rng) == before_rng
    original = mesh_record(topology.internode)
    build_geometry!(topology; parameters, rng)
    @test isequal(mesh_record(topology.internode), original)
    @test rng_bytes(rng) == before_rng
end

@testitem "Legacy radial offset uses the projected child and bearer top diameter" begin
    using AMAPSim

    # Scaling the directions leaves the offset unchanged. Collinear
    # directions have no radial component, including on an oblique axis.
    for (bearer, child, diameter, expected) in (
        ([0.0, 0.0, 1.0], [1.0, 0.0, 0.0], 2.0, [0.8, 0.0, 0.0]),
        ([0.0, 0.0, 3.0], [2e-8, 0.0, 7.0], 2.0, [0.8, 0.0, 0.0]),
        ([2.0, 3.0, 4.0], [-4.0, -6.0, -8.0], 2.0, zeros(3)),
        ([0.6, 0.0, 0.8], [0.6, 0.0, 0.8], 2.0, zeros(3)),
        ([0.6, 0.0, 0.8], [-0.8, 0.0, 0.6], 2.0, [-0.64, 0.0, 0.48]),
        ([0.0, 0.0, 1.0], [0.6, 0.0, 0.8], 0.0, [0.0, 0.0, 0.0]),
    )
        actual = AMAPSim._radial_attachment_offset(bearer, child, diameter)
        @test collect(actual) ≈ expected atol=1.0e-14 rtol=0.0
    end
end

@testitem "Radial placement rebuilds from dimensions and current plant position" setup=[BotanicalArchitectureFixtures] begin
    using AMAPSim, AMAPSim.Modeling, MultiScaleTreeGraph, PlantGeom, PlantSimEngine
    using LinearAlgebra: dot, norm
    using Random: Xoshiro
    using Serialization: serialize

    rng_bytes(rng) = (io = IOBuffer(); serialize(io, rng); take!(io))
    function segment(node)
        geometry = node[:geometry]
        base = collect(geometry.transformation(first(geometry.path)))
        tip = collect(geometry.transformation(last(geometry.path)))
        return (; base, tip, direction=(tip - base) / norm(tip - base))
    end
    function mesh_record(node)
        mesh = PlantGeom.refmesh_to_mesh(node)
        return (vertices=collect(PlantGeom.GeometryBasics.coordinates(mesh)),
            faces=collect(PlantGeom.GeometryBasics.faces(mesh)))
    end
    parameters = BotanicalArchitectureFixtures.parameters(
        maximum_test_count=2.0, preformed_count=2.0, maximum_growth_units=2.0,
        lateral_nature=0.0, axillary_count=1.0, axillary_probability=1.0,
        immediate_branched_state_probability=0.0, maximum_branching_order=1.0,
        phyllotaxy_angle=30.0, initial_organ_insertion_angle=40.0,
        insertion_type=6.0, geometric_randomness_ratio=0.4,
        initial_organ_length=1.0, initial_organ_diameter=0.2)
    topology = build_initial_topology(parameters)
    model = build_model(topology; development_increment=0.5, parameters, seed=761)
    run!(model; outputs=:none)
    run!(model; outputs=:none)
    axes = filter(node -> symbol(node) == :Axis, traverse(topology.scene, identity))
    for axis in axes
        axis[:GeometryRandomDraw] = 0.25
    end
    branch = only(filter(axis -> axis !== topology.axis, axes))
    child = only(AMAPSim._axis_geometry_products(branch))
    bearer_index = branch[:BearerAxisInternodeIndex]
    bearer = only(filter(AMAPSim._axis_geometry_products(topology.axis)) do node
        parent(node)[:AxisInternodeIndex] == bearer_index
    end)
    signature = topology_signature(topology.scene)
    rng = Xoshiro(810)
    before_rng = rng_bytes(rng)
    build_geometry!(topology; parameters, rng)
    @test child[:GeometryRadialAttachment] === true
    @test get(node_attributes(first(AMAPSim._axis_geometry_products(topology.axis))), :GeometryRadialAttachment, false) !== true
    bearer_segment, child_segment = segment(bearer), segment(child)
    projection = child_segment.direction - dot(child_segment.direction, bearer_segment.direction) .* bearer_segment.direction
    expected_offset = 0.4 * bearer[:Width] .* projection / norm(projection)
    offset = child_segment.base - bearer_segment.tip
    @test offset ≈ expected_offset atol=2.0e-7 rtol=0.0
    @test norm(offset) ≈ 0.4 * bearer[:Width] atol=2.0e-7 rtol=0.0
    original = mesh_record(child)
    for supplied in (nothing, parameters, nothing)
        build_geometry!(topology; parameters=supplied, rng)
        @test isequal(mesh_record(child), original)
        @test rng_bytes(rng) == before_rng
        @test topology_signature(topology.scene) == signature
    end

    # Native gprev contributes its final geometry frame, including its own
    # Euler transforms; the child contributes its initial source frame after
    # bending and before its own Euler stage. This child has no own Euler angle,
    # so its realized main is an independent observation of that source main.
    bearer[:ZEuler] = 0.4
    build_geometry!(topology; rng)
    rotated_bearer, rotated_child = segment(bearer), segment(child)
    projection = rotated_child.direction -
                 dot(rotated_child.direction, rotated_bearer.direction) .* rotated_bearer.direction
    expected_rotated_offset = 0.4 * bearer[:Width] .* projection / norm(projection)
    rotated_offset = rotated_child.base - rotated_bearer.tip
    @test rotated_offset ≈ expected_rotated_offset atol=2.0e-7 rtol=0.0
    @test norm(rotated_offset) ≈ 0.4 * bearer[:Width] atol=2.0e-7 rtol=0.0
    @test norm(rotated_offset - offset) > 1.0e-5
    rotated_mesh = mesh_record(child)
    build_geometry!(topology; rng)
    @test isequal(mesh_record(child), rotated_mesh)
    @test rng_bytes(rng) == before_rng
    offset = rotated_offset

    # Stored-only reconstruction must use the changed bearer top diameter,
    # without retaining an old absolute attachment offset.
    bearer[:Width] *= 1.5
    build_geometry!(topology; rng)
    wider_bearer, wider_child = segment(bearer), segment(child)
    @test wider_child.base - wider_bearer.tip ≈ 1.5 .* offset atol=2.0e-7 rtol=0.0
    shift = [2.0, -3.0, 4.0]
    for (name, delta) in zip((:X, :Y, :Z), shift)
        topology.plant[name] = get(node_attributes(topology.plant), name, 0.0) + delta
    end
    build_geometry!(topology; rng)
    @test segment(child).base ≈ wider_child.base + shift atol=1.0e-12
    @test segment(child).tip ≈ wider_child.tip + shift atol=1.0e-12
    @test rng_bytes(rng) == before_rng

    # Radial enable is recomputed from the nominal insertion, and stale flags
    # must clear when an aware reconstruction sees a zero nominal angle.
    child[:YInsertionAngle] = 0.0
    build_geometry!(topology; parameters, rng)
    @test child[:GeometryRadialAttachment] === false
    @test segment(child).base ≈ segment(bearer).tip atol=1.0e-12
    centered = mesh_record(child)
    build_geometry!(topology; rng)
    @test isequal(mesh_record(child), centered)
    @test rng_bytes(rng) == before_rng
    @test topology_signature(topology.scene) == signature
end

@testitem "Primary insertion preserves azimuth and attachment stays in the radial plane" begin
    using AMAPSim, AMAPSim.Modeling
    using LinearAlgebra: I, det, dot, norm
    using SHA: sha256

    # Native source operations, two independently executed byte-identical captures.
    # Raw skew frames and Python-derived proper boundaries remain separate files.
    root = joinpath(pkgdir(AMAPSim), "test", "fixtures", "legacy_attachment_primary")
    @test bytes2hex(sha256(read(joinpath(root, "raw.jsonl")))) ==
        "4d1677b2690ad2a2d8633675cac3d0353f1086acaec91a737f059acc561389a5"
    @test bytes2hex(sha256(read(joinpath(root, "proper_boundaries.json")))) ==
        "64ee8b8e8d2c7b96be1479f6636e8f574b14cdb1effee97a2795aede6f05cb4a"
    harness = joinpath(pkgdir(AMAPSim), "reference", "legacy", "cpp", "attachment_and_primary.cpp")
    @test bytes2hex(sha256(read(harness))) ==
        "a4ef92109d44c05990af4cf2f4eecb782d0e9c5fccd5adadb22fc0c4dcafa488"
    initial = [0.0 1.0 0.0; 0.0 0.0 1.0; 1.0 0.0 0.0]
    # Authored nominal .3f0, ratio .4f0 and effective Alea .25 produce these
    # observed native realized angles. Coordinates are never supplied to a plant.
    insertion = 0.33000001311302185
    phyllotaxy = 0.31415927410125732
    # With a vertical bearer and zero initial roll, modes 1 and 6
    # coincide at a positive insertion angle. Compute their common
    # spherical basis without introducing the C++ X offset.
    si, ci = sincos(insertion)
    sp, cp = sincos(phyllotaxy)
    expected = [-si*cp ci*cp -sp; -si*sp ci*sp cp; ci si 0.0]
    for kernel in (normal_axis_insertion_frame, secondary_up_insertion_frame)
        actual = kernel(initial, insertion, phyllotaxy)
        @test actual ≈ expected atol=1.0e-14 rtol=0.0
        @test actual' * actual ≈ Matrix{Float64}(I, 3, 3) atol=1.0e-10
        @test det(actual) ≈ 1.0 atol=1.0e-10
    end
    # Native oblique child direction is observed AFTER its mode-eight bending.
    bearer = [0.29552021622657776, -0.37202554941177368, 0.87992316484451294]
    child = [0.4168708324432373, -3.7348613091126026e-9, 0.90896576642990112]
    offset = AMAPSim._radial_attachment_offset(bearer, child, 2.0)
    radial(v) = v - bearer * (dot(v, bearer) / dot(bearer, bearer))
    expected_offset = 0.8 * radial(child) / norm(radial(child))
    @test offset ≈ expected_offset atol=1e-14 rtol=0
    @test abs(dot(offset, bearer)) < 1e-14
    @test norm(offset) ≈ 0.8 atol=1e-14 rtol=0

    # C++ projects with a non-unit bearer, introducing an axial component.
    # Record that residual and compare the actual radial component at the
    # original tolerance.
    native = [0.29961332678794861, 0.71395891904830933, 0.2012326717376709]
    @test dot(native, bearer) ≈ 1.25385884e-7 atol=1e-14 rtol=0
    @test offset ≈ radial(native) atol=1e-7 rtol=0
end
