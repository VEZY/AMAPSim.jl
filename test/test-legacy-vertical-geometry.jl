@testitem "Gravity bending preserves poles and resolves small inclinations" begin
    using AMAPSim.Modeling
    using LinearAlgebra: I, cross, det, dot, norm
    using SHA: sha256

    # Keep the original C++ measurements as historical evidence. They include
    # an artificial X tilt even for zero bending.
    root = joinpath(pkgdir(AMAPSim), "test", "fixtures", "legacy_vertical_geometry")
    @test bytes2hex(sha256(read(joinpath(root, "raw.jsonl")))) ==
          "d79f02f23a8e7888e6febbfe297f961b8d0229c9e3904ba85a7d55a221d3c8e4"
    @test bytes2hex(sha256(read(joinpath(root, "expectations.json")))) ==
          "1f673941aa1ef545a8dc028c2c8236f497d10d5b1bb455578cec4d522b3e7df2"

    function authored_frame(tilt, roll, sign_z=1)
        s, c = sincos(tilt)
        main = [s, 0.0, sign_z * c]
        transverse = [c, 0.0, -sign_z * s]
        secondary = cos(roll) * transverse + sin(roll) * cross(main, transverse)
        return hcat(main, secondary, cross(main, secondary))
    end

    # Tilts on both sides of each former guard retain their sign. A positive
    # bend rotates toward world up until it crosses the pole.
    for tilt in (0.0, -1.0e-12, 1.0e-12, -6.0e-7, 9.99e-5, 1.001e-4, 0.0099, 0.0101),
        angle in (0.0, 0.1, -0.02), roll in (0.7, -1.2)
        input = authored_frame(tilt, roll)
        preserved = copy(input)
        actual = AMAPSim._gravity_bending_frame(input, angle)
        expected = tilt + (tilt > 0 ? -angle : angle)
        @test actual[:, 1] ≈ [sin(expected), 0.0, cos(expected)] atol=1e-14 rtol=0
        @test actual[:, 2] ≈ (expected > 0 ? -1 : 1) .* [cos(expected), 0.0, -sin(expected)] atol=1e-14 rtol=0
        @test actual' * actual ≈ I atol=1e-14
        @test det(actual) ≈ 1.0 atol=1e-14
        @test input == preserved
    end
    for z in (-1, 1)
        pole = AMAPSim._gravity_bending_frame(authored_frame(0.0, 0.7, z), 0.0)
        @test pole[:, 1] == [0.0, 0.0, z]
        @test pole[:, 2] == [1.0, 0.0, 0.0]
        @test det(pole) == 1
    end
    for tilt in (cos(π / 2), -cos(π / 2))
        @test AMAPSim._gravity_bending_frame(authored_frame(tilt, 0.7), 0.0) ≈
              authored_frame(0.0, 0.0) atol=1e-14
    end
    @test AMAPSim._gravity_bending_frame(authored_frame(0.06, 0.7), 0.06) ≈
          authored_frame(0.0, 0.0) atol=1e-14

    # Artificially restricting the projection to X changes the azimuth.
    # Rotate the same small, resolvable tilt around both poles.
    for azimuth in (π / 2, -π / 4, π), z in (-1, 1)
        s, c = sincos(azimuth)
        turn = [c -s 0.0; s c 0.0; 0.0 0.0 1.0]
        tilted = turn * authored_frame(1e-12, 0.4, z)
        actual = AMAPSim._gravity_bending_frame(tilted, 0.0)
        @test actual[:, 1] ≈ tilted[:, 1] atol=1e-14 rtol=0
        @test actual[:, 2] ≈ [-z * c, -z * s, 1e-12] atol=1e-14 rtol=0
        @test det(actual) ≈ 1.0 atol=1e-14
    end

    # The first bend establishes a repeatable level frame even at zero
    # angle, so subsequent insertions are independent of the old roll.
    a, b = authored_frame(0.0, 0.7), authored_frame(0.0, -1.2)
    child(frame) = secondary_up_insertion_frame(frame, 0.5, 0.4)
    @test norm(child(a)[:, 1] - child(b)[:, 1]) > 0.5
    @test child(AMAPSim._gravity_bending_frame(a, 0.0)) ≈
          child(AMAPSim._gravity_bending_frame(b, 0.0)) atol=1e-12
    @test_throws ArgumentError AMAPSim._gravity_bending_frame(a, Inf)
    @test_throws ArgumentError AMAPSim._gravity_bending_frame(zeros(3, 3), 0.0)

    # A collinear virtual child still gives a transverse deviation axis.
    frame = [0.0 0.0 1.0; 1.0 0.0 0.0; 0.0 1.0 0.0]
    axis = collect(AMAPSim._bearing_deviation_rotation_axis(frame, frame))
    @test axis == frame[:, 3]
    @test dot(axis, frame[:, 1]) == 0
end
