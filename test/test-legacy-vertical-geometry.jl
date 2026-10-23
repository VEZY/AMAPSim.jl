@testitem "Legacy near-vertical bending matches independent native frames" begin
    using AMAPSim.Modeling
    using LinearAlgebra: I, cross, det, dot, norm

    # Tiny C++ observer uses the original Vector3, Matrix4 and projection_plan;
    # it has no RNG or plant simulation. Expected proper frames below are a
    # separately computed Gram-Schmidt boundary of its raw Float32 observations,
    # not outputs of Julia's bending implementation.
    # Harness SHA256: 27c2ddadf146deec75e1fbb9fc71f4d8d9ca46cd7737eab4e6e5ff7002543c08
    # Raw output SHA256: d79f02f23a8e7888e6febbfe297f961b8d0229c9e3904ba85a7d55a221d3c8e4
    # Boundary SHA256: 1f673941aa1ef545a8dc028c2c8236f497d10d5b1bb455578cec4d522b3e7df2
    # GeomBrancAMAP.cpp SHA256: c21be806be48963645c4c317181a9de99fc6492c62b18e5d29bf41776587cb66
    # projection_plan uses a squared 1e-4 threshold; the pre-bend target is
    # (0, 0, 100), and final releveling uses (0, 0, 1).
    function authored_frame(main, roll=0.7)
        main = main / norm(main)
        secondary = [1.0, 0.0, 0.0] - main[1] .* main
        secondary /= norm(secondary)
        normal = cross(main, secondary)
        secondary = cos(roll) .* secondary + sin(roll) .* normal
        return hcat(main, secondary, cross(main, secondary))
    end

    cases = (
        (name="aliased_bending_vertical_angle_zero",
            input=[0.0, 0.0, 1.0], angle=0.0,
            expected=hcat([9.999999697378756e-05, 0.0, 0.9999999950000003],
                [0.9999999950000004, 0.0, -9.999999697378756e-05],
                [-0.0, 1.0, 0.0])),
        (name="aliased_bending_vertical_angle_point1",
            input=[0.0, 0.0, 1.0], angle=Float64(0.1f0),
            expected=hcat([0.09993291925013677, 5.039461022042564e-07, 0.9949941766914475],
                [-0.9949941766787962, -5.017600180973299e-06, 0.09993291925140745],
                [5.042843766173025e-06, -0.9999999999872848, 3.3385363158895676e-15])),
        (name="aliased_bending_nearvertical_angle_zero",
            input=[-6.0e-7, 1.0e-8, 1.0], angle=0.0,
            expected=hcat([9.999999697378756e-05, 9.999999889225293e-09, 0.9999999950000003],
                [0.9999999950000004, -9.99999963660405e-13, -9.999999697378756e-05],
                [0.0, 1.0, -9.99999993922529e-09])),
        (name="aliased_bending_tinytilt_angle_zero",
            input=[Float64(sin(0.001f0)), 0.0, Float64(cos(0.001f0))], angle=0.0,
            expected=hcat([0.0009999999079192453, 0.0, 0.9999994999999671],
                [0.9999994999999671, 0.0, -0.0009999999079192453],
                [-0.0, 1.0, 0.0])),
        (name="aliased_bending_tinytilt_angle_point01",
            input=[Float64(sin(0.001f0)), 0.0, Float64(cos(0.001f0))], angle=Float64(0.01f0),
            expected=hcat([-0.008999878287090146, 1.8795573456587056e-09, 0.9999595002752949],
                [0.9999595002752949, 1.6916472457012064e-11, 0.008999878287090146],
                [0.0, 1.0, -1.8796334702967986e-09])),
        (name="aliased_bending_toward_vertical",
            input=[Float64(0.06f0), 0.0, Float64(sqrt(1.0f0 - 0.06f0^2))], angle=Float64(asin(0.06f0)),
            expected=hcat([3.725290298461914e-09, -2.6698789845625015e-09, 1.0],
                [1.0, 9.946074279258033e-18, -3.725290298461914e-09],
                [0.0, 1.0, 2.6698789845625015e-09])),
    )
    identity3 = Matrix{Float64}(I, 3, 3)
    for case in cases
        @testset "$(case.name)" begin
            input = authored_frame(case.input)
            preserved = copy(input)
            actual = AMAPSim._legacy_gravity_bending_frame(input, case.angle)
            # Native arithmetic is Float32; this checks its direction and phase
            # at an absolute 1e-7, while retaining the strict proper PG boundary.
            @test actual ≈ case.expected atol=1.0e-7 rtol=0.0
            @test actual' * actual ≈ identity3 atol=1.0e-10
            @test det(actual) ≈ 1.0 atol=1.0e-10
            @test input == preserved
        end
    end

    # Zero angle still invokes both the aliased main guard and final releveling.
    epsilon = Float64(Float32(1.0e-4))
    zero_main = [epsilon, 0.0, 1.0]
    zero_main /= norm(zero_main)
    parent_a = AMAPSim._legacy_gravity_bending_frame(authored_frame([0.0, 0.0, 1.0], 0.7), 0.0)
    parent_b = AMAPSim._legacy_gravity_bending_frame(authored_frame([0.0, 0.0, 1.0], -1.2), 0.0)
    @test parent_a[:, 1] ≈ zero_main atol=1.0e-12
    @test parent_a ≈ parent_b atol=1.0e-12
    @test parent_a[1, 2] > 0.999
    # Near-vertical bearers 10/11 in the native Merisier stage-two fixture feed
    # nature-two LP2 children 64/59. This independent authored phase regression
    # checks that identical child insertion inputs no longer inherit old roll.
    child_a = secondary_up_insertion_frame(parent_a, 0.5, 0.4)
    child_b = secondary_up_insertion_frame(parent_b, 0.5, 0.4)
    @test child_a ≈ child_b atol=1.0e-12
    unbent_a = secondary_up_insertion_frame(authored_frame([0.0, 0.0, 1.0], 0.7), 0.5, 0.4)
    unbent_b = secondary_up_insertion_frame(authored_frame([0.0, 0.0, 1.0], -1.2), 0.5, 0.4)
    @test norm(unbent_a[:, 1] - unbent_b[:, 1]) > 0.5

    # Guard is componentwise and strict, distinct from projection's squared-norm
    # fallback. The neighbouring representable Float32 values straddle 0.0001.
    below = Float64(prevfloat(Float32(1.0e-4)))
    above = Float64(nextfloat(Float32(1.0e-4)))
    guarded = AMAPSim._legacy_gravity_bending_frame(authored_frame([below, 0.0, sqrt(1 - below^2)]), 0.0)
    unguarded = AMAPSim._legacy_gravity_bending_frame(authored_frame([above, 0.0, sqrt(1 - above^2)]), 0.0)
    @test guarded[1, 1] ≈ zero_main[1] atol=1.0e-14 rtol=0.0
    @test unguarded[1, 1] > guarded[1, 1] + 5.0e-12
    no_x_guard = AMAPSim._legacy_gravity_bending_frame(authored_frame([0.0, 2.0e-4, sqrt(1 - (2.0e-4)^2)]), 0.0)
    @test no_x_guard[1, 1] == 0.0

    tiny = Float32[0.001, 0.0, sqrt(1 - 0.001^2)]
    @test AMAPSim._legacy_bending_secondary(tiny, 100.0f0)[1] < -0.99
    @test AMAPSim._legacy_bending_secondary(tiny, 1.0f0) == Float32[1, 0, 0]
    for (horizontal, expected_sign) in ((0.0099, 1), (0.0101, -1))
        main = Float32[horizontal, 0.0, sqrt(1 - horizontal^2)]
        secondary = AMAPSim._legacy_bending_secondary(main, 1.0f0)
        @test expected_sign * secondary[1] > 0.99
    end
    @test_throws ArgumentError AMAPSim._legacy_gravity_bending_frame(identity3, Inf)
    @test_throws ArgumentError AMAPSim._legacy_gravity_bending_frame(zeros(3, 3), 0.0)
end
