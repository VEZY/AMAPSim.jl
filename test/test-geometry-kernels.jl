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
