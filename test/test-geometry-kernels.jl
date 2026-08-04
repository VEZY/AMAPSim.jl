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
