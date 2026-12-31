@testitem "Lateral mode six uses secondary-up insertion and preserves exact stored meshes" setup=[BotanicalArchitectureFixtures] begin
    using AMAPSim, AMAPSim.Modeling, MultiScaleTreeGraph, PlantGeom, PlantSimEngine
    using LinearAlgebra: I, cross, det, norm
    using Random: Xoshiro
    using Serialization: serialize

    rng_bytes(rng) = (io = IOBuffer(); serialize(io, rng); take!(io))
    function frame(node)
        transform = node[:geometry].transformation
        origin = collect(transform([0.0, 0.0, 0.0]))
        vectors = map(([1.0, 0.0, 0.0], [0.0, 1.0, 0.0], [0.0, 0.0, 1.0])) do basis
            vector = collect(transform(basis)) - origin
            vector / norm(vector)
        end
        return hcat(vectors...)
    end
    function mesh_record(node)
        mesh = PlantGeom.refmesh_to_mesh(node)
        return (vertices=collect(PlantGeom.GeometryBasics.coordinates(mesh)),
            faces=collect(PlantGeom.GeometryBasics.faces(mesh)))
    end

    for mode in (1, 6)
        parameters = BotanicalArchitectureFixtures.parameters(
            maximum_test_count=2.0, preformed_count=2.0, maximum_growth_units=2.0,
            lateral_nature=0.0, axillary_count=1.0, axillary_probability=1.0,
            immediate_branched_state_probability=0.0, maximum_branching_order=1.0,
            initial_organ_insertion_angle=0.0, insertion_type=Float64(mode),
            geometric_randomness_ratio=0.0)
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
        child[:YInsertionAngle] = Float64(0.7f0)
        child[:Phyllotaxy] = Float64(2.3f0)
        bearer_index = branch[:BearerAxisInternodeIndex]
        bearer = only(filter(AMAPSim._axis_geometry_products(topology.axis)) do node
            parent(node)[:AxisInternodeIndex] == bearer_index
        end)
        signature = topology_signature(topology.scene)
        rng = Xoshiro(912)
        before_rng = rng_bytes(rng)
        build_geometry!(topology; parameters, rng)
        measured = frame(child)
        bearer_frame = AMAPSim._condition_bearer_frame(frame(bearer))
        insertion = child[:GeometryInsertionAngle]
        phase = child[:GeometryPhyllotaxy]
        expected = mode == 6 ? secondary_up_insertion_frame(
            bearer_frame, insertion, phase) :
            normal_axis_insertion_frame(bearer_frame, insertion, phase)
        @test measured ≈ expected atol=1.0e-10 rtol=0.0
        @test measured' * measured ≈ Matrix{Float64}(I, 3, 3) atol=1.0e-10
        @test det(measured) ≈ 1.0 atol=1.0e-10
        @test child[:GeometryInsertionMode] == mode
        @test rng_bytes(rng) == before_rng
        @test topology_signature(topology.scene) == signature
        original = mesh_record(child)
        for supplied in (nothing, parameters, nothing)
            build_geometry!(topology; parameters=supplied, rng)
            @test isequal(mesh_record(child), original)
            @test rng_bytes(rng) == before_rng
            @test topology_signature(topology.scene) == signature
            @test branch[:GeometryRandomDraw] == 0.25
        end
    end

    # A rotation about the bearer does not tilt a zero-angle child.
    vertical = [0.0 1.0 0.0; 0.0 0.0 1.0; 1.0 0.0 0.0]
    @test secondary_up_insertion_frame(vertical, 0.0, 2.3) == vertical
    @test vertical == [0.0 1.0 0.0; 0.0 0.0 1.0; 1.0 0.0 0.0]
end

@testitem "Virtual bearer-deviation children use the same insertion kernels" setup=[BotanicalArchitectureFixtures] begin
    using AMAPSim, AMAPSim.Modeling
    using LinearAlgebra: I, det, norm
    using Serialization: serialize

    vertical = [0.0 1.0 0.0; 0.0 0.0 1.0; 1.0 0.0 0.0]
    insertion, phase = Float64(0.7f0), Float64(2.3f0)
    for mode in (1, 6)
        parameters = BotanicalArchitectureFixtures.parameters(
            insertion_type=Float64(mode),
            initial_organ_insertion_angle=rad2deg(insertion),
            geometric_randomness_ratio=0.0)
        resolved_insertion = branch_insertion_angle(parameters.axis.geometry, 0.0, 0)
        @test resolved_insertion ≈ insertion atol=1.0e-12 rtol=0.0
        record = AMAPSim._BearerDeviationRecord(1.0, 1, 1, 1, nothing, 0.5, nothing)
        before = IOBuffer(); serialize(before, record); before_bytes = take!(before)
        actual = AMAPSim._bearing_deviation_child_frame(
            vertical, record, parameters, phase, 0, nothing)
        expected = mode == 6 ? secondary_up_insertion_frame(
            vertical, resolved_insertion, phase) :
            normal_axis_insertion_frame(vertical, resolved_insertion, phase)
        @test actual ≈ expected atol=1.0e-12 rtol=0.0
        @test actual' * actual ≈ Matrix{Float64}(I, 3, 3) atol=1.0e-10
        @test det(actual) ≈ 1.0 atol=1.0e-10
        after = IOBuffer(); serialize(after, record)
        @test take!(after) == before_bytes
        if mode == 6
            @test actual[:, 1] ≈ [-sin(resolved_insertion) * cos(phase),
                -sin(resolved_insertion) * sin(phase), cos(resolved_insertion)] atol=1e-14
        end
    end
end

@testitem "Lateral mode-six frames resolve all native guard-boundary directions" begin
    using AMAPSim, AMAPSim.Modeling
    using LinearAlgebra: I, det, norm
    using SHA: sha256
    using TOML

    root = joinpath(pkgdir(AMAPSim), "test", "fixtures", "legacy_attachment_primary")
    case_file = joinpath(root, "lateral_six_cases.toml")
    @test bytes2hex(sha256(read(case_file))) ==
        "a31ad5e646b5b68f040038182206e812c0acc750874d3c18d056e6aa16a57701"
    document = TOML.parsefile(case_file)
    @test document["schema_version"] == 1
    @test bytes2hex(sha256(read(joinpath(root, "lateral_six_raw.jsonl")))) ==
        document["raw_sha256"] == "70ee8cb0ce52f0f6caf78f87ce7ffec195274440ca72855d9d5ff2156a1418a2"
    @test bytes2hex(sha256(read(joinpath(root, "lateral_six_proper_boundaries.json")))) ==
        document["proper_boundaries_sha256"] == "854e7c26b6471e76356bce81beb0fb74b728a777816368176775c88c651d11b3"
    harness = joinpath(pkgdir(AMAPSim), "reference", "legacy", "cpp", "lateral_six_insertion.cpp")
    @test bytes2hex(sha256(read(harness))) ==
        "8e67ad98e64b548888b2c18e5642cd99c96d02e41858529d221800f8d58840e0"
    @test length(document["cases"]) == 8
    @test count(row -> row["guard_applied"], document["cases"]) == 5

    # Preserve the measured inputs and compare against an independent
    # closed form. The C++ oracle remains a check for unperturbed cases.
    for row in document["cases"]
        @testset "$(row["name"])" begin
            input = hcat(row["input_main"], row["input_secondary"], row["input_normal"])
            preserved = copy(input)
            si, ci = sincos(row["insertion"])
            sp, cp = sincos(row["phyllotaxy"])
            expected = input * [ci, -si * cp, -si * sp]
            actual = secondary_up_insertion_frame(input, row["insertion"], row["phyllotaxy"])
            @test actual[:, 1] ≈ expected atol=1e-14 rtol=0.0
            @test actual' * actual ≈ I atol=1e-12
            @test det(actual) ≈ 1.0 atol=1e-12
            @test input == preserved
            if !row["guard_applied"]
                native = hcat(row["expected_main"], row["expected_secondary"], row["expected_normal"])
                @test actual ≈ native atol=2eps(Float32) rtol=0.0
            elseif row["name"] == "zero_insertion_separate_reference"
                @test actual[:, 1] ≈ input[:, 1] atol=1e-14 rtol=0.0
            end
        end
    end
end
