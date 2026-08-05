@testitem "Internode dimensions preserve legacy maturation and position factors" begin
    curve(values) = ParameterCurve([0.0, 2.0], values; interpolation=:linear)
    surface(values) = ParameterSurface(
        [0.0, 2.0],
        [
            ParameterCurve([0.0, 2.0], values[1]; interpolation=:linear),
            ParameterCurve([0.0, 2.0], values[2]; interpolation=:linear),
        ];
        interpolation=:linear,
    )
    geometry = ParameterGroup((;
        initial_organ_length=curve([10.0, 20.0]),
        length_variation_ratio=curve([2.0, 3.0]),
        length_variation_zone=curve([4.0, 4.0]),
        length_variation_lag=curve([1.0, 1.0]),
        initial_organ_diameter=curve([2.0, 4.0]),
        diameter_variation_ratio=curve([2.0, 4.0]),
        diameter_variation_zone=curve([4.0, 8.0]),
        diameter_variation_lag=curve([1.0, 3.0]),
        initial_length_ratio_along_growth_unit=surface((
            [1.0, 0.5],
            [2.0, 1.0],
        )),
        initial_diameter_ratio_along_growth_unit=surface((
            [1.0, 0.5],
            [1.5, 1.0],
        )),
    ))

    young = internode_dimensions(geometry, 0.0, 2.0, 1.0, 0.5)
    @test young.length == 15.0
    @test young.diameter == 2.5

    growing = internode_dimensions(geometry, 0.0, 2.0, 1.0, 3.0)
    @test growing.length == 30.0
    @test growing.diameter == 3.75

    mature = internode_dimensions(geometry, 0.0, 2.0, 1.0, 5.0)
    @test mature.length == 45.0
    @test mature.diameter == 5.0
end

@testitem "Insertion-mode-one randomness shares one centered axis draw" begin
    randomized = randomized_insertion_angles(pi / 3, pi / 4, 0.4, 0.25)
    @test randomized.insertion_angle ≈ 1.1 * pi / 3
    @test randomized.phyllotaxy ≈ pi / 4 + 0.1pi
    @test randomized_insertion_angles(1.0, 2.0, 0.0, 0.75) == (
        insertion_angle=1.0,
        phyllotaxy=2.0,
    )
    @test_throws DomainError randomized_insertion_angles(1.0, 2.0, 0.4, -0.1)
    @test_throws DomainError randomized_insertion_angles(1.0, 2.0, 0.4, 1.1)
    @test_throws ArgumentError randomized_insertion_angles(Inf, 2.0, 0.4, 0.5)
end

@testitem "Remaining insertion scalar laws preserve source angle formulas" begin
    @test random_absolute_insertion_angles(0.0) == (
        insertion_angle=π / 2,
        phyllotaxy=Float64(π),
    )
    @test random_absolute_insertion_angles(0.5) == (
        insertion_angle=0.0,
        phyllotaxy=0.0,
    )
    @test random_absolute_insertion_angles(1.0) == (
        insertion_angle=-π / 2,
        phyllotaxy=-Float64(π),
    )
    @test_throws DomainError random_absolute_insertion_angles(-eps())
    @test_throws DomainError random_absolute_insertion_angles(1.0 + eps())
    @test_throws ArgumentError random_absolute_insertion_angles(NaN)

    @test plagiotropic_phyllotaxy(0.7, 1, 9, 0.4, 0.25) ≈
          0.7 + π * 0.4 * 0.25
    @test plagiotropic_phyllotaxy(0.7, 2, 3, 0.4, 0.25) ≈
          π * (3 + 0.4 * 0.25)
    @test plagiotropic_phyllotaxy(0.7, 3, 3, 0.0, 0.25) ≈ 3π
    @test_throws DomainError plagiotropic_phyllotaxy(0.7, -1, 3, 0.4, 0.25)
    @test_throws DomainError plagiotropic_phyllotaxy(0.7, 2, -1, 0.4, 0.25)
    @test_throws DomainError plagiotropic_phyllotaxy(0.7, 2, 3, 0.4, 1.1)
    @test_throws ArgumentError plagiotropic_phyllotaxy(Inf, 2, 3, 0.4, 0.25)

    @test pseudo_plagiotropic_phyllotaxy(3π / 4, 1.0) ≈ 3π / 4
    @test pseudo_plagiotropic_phyllotaxy(π / 4, 0.0) == 0.0
    @test pseudo_plagiotropic_phyllotaxy(3π / 4, 0.0) ≈ π
    @test iszero(pseudo_plagiotropic_phyllotaxy(7π / 4, 0.0))
    @test pseudo_plagiotropic_phyllotaxy(π / 4, 0.1) ≈ π / 40
    @test pseudo_plagiotropic_phyllotaxy(5π / 4, -0.1) ≈ π + π / 40
    @test pseudo_plagiotropic_phyllotaxy(π / 4, 0.01) ≈ π / 40000
    @test pseudo_plagiotropic_phyllotaxy(-π / 4, 0.5) ≈ -π / 8
    @test_throws DomainError pseudo_plagiotropic_phyllotaxy(0.0, 1.01)
    @test_throws ArgumentError pseudo_plagiotropic_phyllotaxy(NaN, 0.0)
end

@testitem "Light-directed insertion returns a proper source-mode-eight frame" begin
    using LinearAlgebra: det, I, norm

    insertion = π / 6
    frame = light_directed_insertion_frame(
        [0.0, 0.0, 1.0],
        insertion,
        (0.0, 0.0, 100.0),
    )
    expected_direction = [sin(insertion), 0.0, cos(insertion)]
    expected_secondary = [-cos(insertion), 0.0, sin(insertion)]
    expected_normal = [0.0, -1.0, 0.0]

    @test frame[:, 1] ≈ expected_direction atol=1.0e-12
    @test frame[:, 2] ≈ expected_secondary atol=1.0e-12
    @test frame[:, 3] ≈ expected_normal atol=1.0e-12
    @test frame' * frame ≈ Matrix{Float64}(I, 3, 3) atol=1.0e-12
    @test det(frame) ≈ 1.0 atol=1.0e-12

    side_lit = light_directed_insertion_frame(
        (0.0, 0.0, 2.0),
        insertion,
        [0.0, 5.0, 0.0],
    )
    @test side_lit[:, 1] ≈ [0.0, sin(insertion), cos(insertion)] atol=1.0e-12
    @test norm(side_lit[:, 2]) ≈ 1.0
    @test det(side_lit) ≈ 1.0 atol=1.0e-12

    @test_throws ArgumentError light_directed_insertion_frame(
        (0.0, 1.0),
        insertion,
        (0.0, 0.0, 1.0),
    )
    @test_throws DomainError light_directed_insertion_frame(
        (0.0, 0.0, 1.0),
        insertion,
        (0.0, 0.0, 0.0),
    )
    @test_throws ArgumentError light_directed_insertion_frame(
        (0.0, 0.0, 1.0),
        Inf,
        (0.0, 0.0, 1.0),
    )
end

@testitem "Negative diameter evolution uses current growth-unit controls" begin
    curve(ages, values) = ParameterCurve(ages, values; interpolation=:linear)
    constant_surface(value) = ParameterSurface(
        [0.0],
        [ParameterCurve([0.0], [value])],
    )
    geometry = ParameterGroup((;
        initial_organ_length=curve([0.0], [10.0]),
        length_variation_ratio=curve([0.0], [1.0]),
        length_variation_zone=curve([0.0], [0.0]),
        length_variation_lag=curve([0.0], [0.0]),
        initial_organ_diameter=curve([0.0], [2.0]),
        diameter_variation_ratio=curve([0.0, 2.0], [3.0, -2.0]),
        diameter_variation_zone=curve([0.0, 2.0], [10.0, 2.0]),
        diameter_variation_lag=curve([0.0, 2.0], [10.0, 1.0]),
        initial_length_ratio_along_growth_unit=constant_surface(1.0),
        initial_diameter_ratio_along_growth_unit=constant_surface(1.0),
    ))

    dimensions = internode_dimensions(geometry, 0.0, 2.0, 0.0, 2.0)
    @test dimensions.length == 10.0
    @test dimensions.diameter == 3.0
end

@testitem "Internode dimension inputs reject invalid geometry coordinates" begin
    curve(value) = ParameterCurve([0.0], [value])
    surface(value) = ParameterSurface([0.0], [curve(value)])
    geometry = ParameterGroup((;
        initial_organ_length=curve(1.0),
        length_variation_ratio=curve(1.0),
        length_variation_zone=curve(1.0),
        length_variation_lag=curve(0.0),
        initial_organ_diameter=curve(1.0),
        diameter_variation_ratio=curve(1.0),
        diameter_variation_zone=curve(1.0),
        diameter_variation_lag=curve(0.0),
        initial_length_ratio_along_growth_unit=surface(1.0),
        initial_diameter_ratio_along_growth_unit=surface(1.0),
    ))

    @test_throws DomainError internode_dimensions(geometry, -1.0, 0.0, 0.0, 0.0)
    @test_throws ArgumentError internode_dimensions(geometry, 0.0, Inf, 0.0, 0.0)
    @test_throws DomainError internode_dimensions(geometry, 0.0, 0.0, -1.0, 0.0)
    @test_throws DomainError internode_dimensions(geometry, 0.0, 0.0, 0.0, -1.0)
end

@testitem "Phyllotaxy accumulates before phase and whorl rotation" begin
    curve(value) = ParameterCurve([0.0], [value])
    lateral = LateralProductionParameters(
        "synthetic",
        ParameterGroup((;
            phyllotaxy_angle=curve(π / 3),
            axillary_phase_angle=curve(π / 6),
        )),
        (MarkovModel, MarkovModel, MarkovModel, MarkovModel),
        (),
    )

    current = advance_phyllotaxy(0.0, lateral, 1.0)
    current = advance_phyllotaxy(current, lateral, 2.0)
    @test current ≈ 2π / 3
    @test branch_azimuth(current, lateral, 1.0, 1, 2) ≈ 5π / 6
    @test branch_azimuth(current, lateral, 1.0, 2, 2) ≈ 11π / 6
    @test branch_azimuth(3π, lateral, 1.0, 1, 1; initial_angle=π) ≈ π / 6

    @test_throws ArgumentError advance_phyllotaxy(Inf, lateral, 1.0)
    @test_throws DomainError branch_azimuth(0.0, lateral, 0.0, 0, 1)
    @test_throws DomainError branch_azimuth(0.0, lateral, 0.0, 2, 1)
    @test_throws DomainError branch_azimuth(0.0, lateral, 0.0, 1, 0)
end

@testitem "Branch insertion angle matures with legacy clamping" begin
    curve(value) = ParameterCurve([0.0], [value])
    geometry = ParameterGroup((;
        initial_organ_insertion_angle=curve(1.0),
        insertion_angle_variation_ratio=curve(0.5),
        insertion_angle_variation_zone=curve(3.0),
        insertion_angle_variation_lag=curve(1.0),
    ))

    @test branch_insertion_angle(geometry, 0.0, -1) == 1.0
    @test branch_insertion_angle(geometry, 0.0, 1) == 1.0
    @test branch_insertion_angle(geometry, 0.0, 2) == 0.75
    @test branch_insertion_angle(geometry, 0.0, 3) == 0.5
    @test branch_insertion_angle(geometry, 0.0, 8) == 0.5
    @test_throws DomainError branch_insertion_angle(geometry, -1.0, 0)
    @test_throws ArgumentError branch_insertion_angle(geometry, 0.0, Inf)
end

@testitem "Sympodial transitions retain sign mode and angle maturation" begin
    using Random: rand
    using StableRNGs: StableRNG

    rng = StableRNG(91)
    @test sample_sympodial_transition(rng, 0.0) ==
          SympodialTransition(false, false)
    @test rand(rng) == rand(StableRNG(91))

    rng = StableRNG(92)
    @test sample_sympodial_transition(rng, -1.0) ==
          SympodialTransition(true, true)
    @test rand(rng) == rand(StableRNG(92))
    @test sample_sympodial_transition(StableRNG(93), -0.5).planar === true
    @test_throws DomainError sample_sympodial_transition(StableRNG(94), 1.01)
    @test_throws ArgumentError sample_sympodial_transition(StableRNG(95), NaN)
    @test sample_sympodial_direction_sign(StableRNG(96)) in (-1, 1)
    @test sample_sympodial_direction_sign(StableRNG(96)) ==
          sample_sympodial_direction_sign(StableRNG(96))

    curve(value) = ParameterCurve([0.0], [value])
    geometry = ParameterGroup((;
        initial_sympodial_angle=curve(1.0),
        final_sympodial_angle=curve(0.2),
        sympodial_angle_variation_zone=curve(4.0),
    ))
    @test sympodial_angle(geometry, 0.0, 0) == 1.0
    @test sympodial_angle(geometry, 0.0, 2) == 0.6
    @test sympodial_angle(geometry, 0.0, 4) == 0.2
    @test sympodial_angle(geometry, 0.0, 20) == 0.2
    @test_throws DomainError sympodial_angle(geometry, 0.0, -1)
end

@testitem "Mechanical bending preserves the legacy target and reversal laws" begin
    using PlantGeom: final_angle

    weak_young = 1.0e8
    weak_direction_z = 0.5
    weak_count = 4
    weak_conicity_ratio = 0.2
    weak = initialize_axis_bending(
        weak_young,
        weak_direction_z,
        weak_count,
        weak_conicity_ratio,
    )
    weak_compliance = inv(sqrt(weak_young))
    weak_theta = acos(weak_direction_z)
    weak_length = weak_count / (1 - weak_conicity_ratio)
    weak_coefficient = weak_compliance * weak_length * sqrt(weak_direction_z)
    weak_deflection = sin(weak_theta) * (1 - cos(weak_coefficient)) /
                      cos(weak_coefficient) / weak_direction_z
    @test weak.target_direction_z ≈ cos(weak_theta + weak_deflection) atol=1e-15
    @test weak.conicity_per_internode == 0.05

    strong_young = 0.01
    strong_direction_z = 0.5
    strong_count = 10
    strong_conicity_ratio = 0.2
    strong = initialize_axis_bending(
        strong_young,
        strong_direction_z,
        strong_count,
        strong_conicity_ratio,
    )
    reference_angle = final_angle(
        strong_young,
        acos(strong_direction_z),
        strong_count,
        1 - strong_conicity_ratio;
        length_scale=1.0,
        threshold=0.5 * 0.0174533,
    )
    @test strong.target_direction_z ≈ cos(reference_angle) atol=1e-15

    profile = AxisBendingInitialization(0.2, 0.1)
    before_reversal = axis_bending_increment(profile, 0.8, 4.0, 1, 2, 4, 0.75)
    after_reversal = axis_bending_increment(profile, 0.8, 4.0, 3, 2, 4, 0.75)
    expected_before = sqrt(1.2) / (sqrt(4.0) * 0.9^2) / 2
    expected_after = -sqrt(1.2) / (sqrt(4.0) * 0.7^2) / 2
    @test before_reversal ≈ expected_before
    @test after_reversal ≈ expected_after
    @test axis_bending_increment(profile, 0.8, 4.0, 0, 2, 4, 0.75) == 0.0
    @test axis_bending_increment(profile, 0.1, 4.0, 1, 2, 4, 0.75) == 0.0

    @test_throws DomainError initialize_axis_bending(0.0, 0.5, 4, 0.2)
    @test_throws DomainError initialize_axis_bending(1.0, 1.1, 4, 0.2)
    @test_throws DomainError initialize_axis_bending(1.0, 0.5, 0, 0.2)
    @test_throws DomainError initialize_axis_bending(1.0, 0.5, 4, 1.0)
    @test_throws DomainError axis_bending_increment(profile, 0.8, 4.0, -1, 2, 4, 0.75)
    @test_throws DomainError axis_bending_increment(profile, 0.8, 4.0, 1, 0, 4, 0.75)
end

@testitem "Single-internode bending preserves the signed legacy shortcut" begin
    @test single_internode_bending_angle(-0.4, 0.25) ≈ 0.3
    @test single_internode_bending_angle(0.4, 0.25) == -0.5
    @test single_internode_bending_angle(-0.4, 1.0) == 0.0
    @test single_internode_bending_angle(0.4, -1.0) == 0.0
    @test iszero(single_internode_bending_angle(0.0, 0.25))

    @test_throws DomainError single_internode_bending_angle(0.4, 1.1)
    @test_throws ArgumentError single_internode_bending_angle(NaN, 0.5)
end

@testitem "Terminal straightening preserves initialization and boundary state" begin
    direction_z = 0.5
    straightening_angle = 0.1
    expected_full = (asin(direction_z) - straightening_angle) / 4
    full = initialize_terminal_straightening(
        direction_z,
        10,
        straightening_angle,
        4,
    )
    @test full.increment == expected_full

    shortened = initialize_terminal_straightening(
        direction_z,
        2,
        straightening_angle,
        4,
    )
    @test shortened.increment == (asin(direction_z) - straightening_angle) / 2
    zero_zone = initialize_terminal_straightening(
        direction_z,
        10,
        straightening_angle,
        0,
    )
    @test zero_zone.increment == asin(direction_z) - straightening_angle

    ordinary_increment = -0.25
    outside = apply_terminal_straightening(
        full,
        ordinary_increment,
        0.4,
        5,
        straightening_angle,
        3,
    )
    @test outside.bending_increment == ordinary_increment
    @test outside.state.increment == full.increment

    boundary_direction_z = 0.2
    boundary = apply_terminal_straightening(
        outside.state,
        ordinary_increment,
        boundary_direction_z,
        3,
        straightening_angle,
        3,
    )
    expected_boundary = (asin(boundary_direction_z) - straightening_angle) / 3
    @test boundary.bending_increment == ordinary_increment
    @test boundary.state.increment == expected_boundary

    inside = apply_terminal_straightening(
        boundary.state,
        ordinary_increment,
        -0.8,
        2,
        straightening_angle,
        3,
    )
    @test inside.bending_increment == expected_boundary
    @test inside.state.increment == expected_boundary

    disabled = apply_terminal_straightening(
        full,
        ordinary_increment,
        direction_z,
        0,
        straightening_angle,
        0,
    )
    @test disabled.bending_increment == ordinary_increment
    @test disabled.state.increment == full.increment

    @test_throws DomainError initialize_terminal_straightening(
        direction_z,
        -1,
        straightening_angle,
        4,
    )
    @test_throws DomainError initialize_terminal_straightening(
        direction_z,
        3,
        straightening_angle,
        -1,
    )
    @test_throws DomainError apply_terminal_straightening(
        full,
        ordinary_increment,
        direction_z,
        -1,
        straightening_angle,
        4,
    )
    @test_throws ArgumentError apply_terminal_straightening(
        TerminalStraighteningState(NaN),
        ordinary_increment,
        direction_z,
        1,
        straightening_angle,
        4,
    )
end
