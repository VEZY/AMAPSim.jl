# Fast offline-comparator contracts. Include/run through Kaimon only.
if !isdefined(@__MODULE__, :AMAPSimGeometryParity)
    include(joinpath(@__DIR__, "..", "geometry_parity.jl"))
end

module AMAPSimGeometryParityTests
using Test, SHA, TOML, LinearAlgebra
const Parity = getfield(parentmodule(@__MODULE__), :AMAPSimGeometryParity)

function organ(axis=1, index=0; x=0.0)
    return Dict{String,Any}("axis_id" => axis,
        "axis_internode_index_zero_based" => index,
        "base" => [x, 0.0, 0.0], "tip" => [x, 0.0, 1.0],
        "frame_main" => [0.0, 0.0, 1.0], "frame_secondary" => [0.0, 1.0, 0.0],
        "frame_normal" => [-1.0, 0.0, 0.0], "length" => 1.0,
        "diameter_bottom" => 0.2, "diameter_top" => 0.1)
end

function run_tests()
    return @testset "Native geometry comparison contracts" begin
        reference = [organ(), organ(2)]
        exact = Parity.compare_rows(deepcopy(reference), reference)
        @test exact["coverage"]["complete"]
        @test exact["coordinates"]["exact_observations"] == 4
        @test exact["frames"]["exact_observations"] == 6
        @test exact["dimensions"]["exact_observations"] == 6
        @test exact["coordinates"]["outside_threshold_count"] == 0
        @test !exact["global_parity_claim"]
        @test exact["tessellation"]["status"] == "not_compared_native_mesh_not_exported"

        # A tolerance cannot make an absent organ or absent geometry disappear.
        missing_organ = Parity.compare_rows(reference[1:1], reference;
            coordinate_atol=1e10, coordinate_rtol=1e10)
        @test !missing_organ["coverage"]["complete"]
        @test missing_organ["coverage"]["missing_organs"] == ["axis[2]/internode[0]"]
        no_geometry = deepcopy(reference)
        delete!(no_geometry[2], "base"); delete!(no_geometry[2], "tip")
        missing_geometry = Parity.compare_rows(no_geometry, reference)
        @test !missing_geometry["coverage"]["complete"]
        @test missing_geometry["coverage"]["missing_organs"] == String[]
        @test missing_geometry["coverage"]["organs_with_unavailable_geometry"] == ["axis[2]/internode[0]"]

        # Matching never fits a translation or reorders a duplicate identity.
        translated = deepcopy(reference)
        translated[2]["base"][1] += 0.1
        translated[2]["tip"][1] += 0.1
        different = Parity.compare_rows(translated, reference)
        @test different["coordinates"]["outside_threshold_count"] == 2
        @test different["coordinates"]["maximum_absolute_error"] == 0.1
        @test different["coordinate_observations"][3]["path"] == "axis[2]/internode[0].base"
        @test different["centerline_envelope"]["maximum_residual"] == [0.1, 0.0, 0.0]
        @test_throws ArgumentError Parity.compare_rows([organ(), organ()], reference)
        @test_throws ArgumentError Parity.compare_rows([organ(0)], reference)
        @test_throws ArgumentError Parity.compare_rows(reference, reference; coordinate_atol=-1.0)
        invalid = organ(); invalid["base"][1] = NaN
        @test_throws ArgumentError Parity.compare_rows([invalid], reference)

        near = deepcopy(reference)
        near[1]["tip"][1] += 1e-8
        close = Parity.compare_rows(near, reference)
        @test close["coordinates"]["exact_observations"] == 3
        @test close["coordinates"]["outside_threshold_count"] == 0
        @test close["coordinates"]["maximum_absolute_error"] == 1e-8
        @test close["coordinate_observations"][2]["actual"][1] == 1e-8

        dimensions = deepcopy(reference)
        dimensions[1]["diameter_top"] = 0.5
        dimension_difference = Parity.compare_rows(dimensions, reference)
        @test dimension_difference["coordinates"]["outside_threshold_count"] == 0
        @test dimension_difference["dimensions"]["outside_threshold_count"] == 1
        @test !Parity.compare_rows(Dict{String,Any}[], Dict{String,Any}[])["tessellation"]["native_counts_available"]

        # A proper nontrivial rotation from unit quaternion (1,2,2,0)/3,
        # followed by unequal dimensions and translation. Named expected axes
        # are independent of insertion attributes or the extraction routine.
        rotation = [1.0 8.0 4.0; 8.0 1.0 -4.0; -4.0 4.0 -7.0] ./ 9
        transform = p -> [7.0, -9.0, 4.0] + rotation * ([2.0, 3.0, 5.0] .* p)
        frame = Parity._world_frame_from_transform(transform)
        @test frame["frame_main"] ≈ [1.0, 8.0, -4.0] ./ 9 atol=1e-14
        @test frame["frame_secondary"] ≈ [8.0, 1.0, 4.0] ./ 9 atol=1e-14
        @test frame["frame_normal"] ≈ [4.0, -4.0, -7.0] ./ 9 atol=1e-14
        @test cross(frame["frame_main"], frame["frame_secondary"]) ≈ frame["frame_normal"] atol=1e-14
        segment = transform([1.0, 0.0, 0.0]) - transform([0.0, 0.0, 0.0])
        @test segment / norm(segment) ≈ frame["frame_main"] atol=1e-14
        flat_transform = p -> rotation * ([0.0, 3.0, 5.0] .* p)
        @test !haskey(Parity._world_frame_from_transform(flat_transform), "frame_main")

        mktempdir() do root
            write(joinpath(root, "raw.jsonl"), "independent native fixture receipt\n")
            document = Dict("schema_version" => 1, "profile" => "rauh",
                "expected_data_origin" => "native_cpp_geometry_profile_source",
                "organs" => reference,
                "artifacts" => [Dict("path" => "raw.jsonl",
                    "sha256" => bytes2hex(sha256(read(joinpath(root, "raw.jsonl")))))])
            file = joinpath(root, "reference.toml")
            open(io -> TOML.print(io, document; sorted=true), file, "w")
            @test Parity.load_reference(file)["organs"] == reference
            write(joinpath(root, "raw.jsonl"), "modified\n")
            @test_throws ArgumentError Parity.load_reference(file)
        end
    end
end
end
