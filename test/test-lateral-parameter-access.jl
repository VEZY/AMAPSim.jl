@testmodule LateralParameterAccessFixtures begin
    using AMAPSim
    using AMAPSim.Modeling

    const INPUTS = (
        ("rauh_stage2_extended_profile_replay", "rauh_stage2", "input.fpa"),
        ("categorical_profile_replay", "merisier_stage2", "input.fpa"),
    )

    profile(path) = read_parameters(joinpath(pkgdir(AMAPSim), "test", "fixtures", path...))

    function parameter_buffers(parameters)
        buffers = Any[]
        for lateral in parameters.lateral_productions, zone in lateral.zones
            for parameter in values(zone.branching.values)
                push!(buffers, parameter.physiological_ages, parameter.curves,
                    parameter.source_physiological_ages, parameter.source_dummy_values)
                for curve in parameter.curves
                    push!(buffers, curve.positions, curve.values,
                        curve.source_positions, curve.source_values)
                end
            end
        end
        return buffers
    end
end

@testitem "Lateral zone access preserves authentic parameter values and references" setup=[LateralParameterAccessFixtures] begin
    using AMAPSim
    using AMAPSim.Modeling
    using .LateralParameterAccessFixtures: INPUTS, profile

    for input in INPUTS
        parameters = profile(input)
        for lateral in parameters.lateral_productions, index in eachindex(lateral.zones)
            expected = lateral.zones[index]
            actual = AMAPSim._lateral_production_zone(lateral, index)
            @test actual === expected
            @test actual.index == expected.index
            @test actual.branching === expected.branching
            @test propertynames(actual.branching) == propertynames(expected.branching)
            for name in propertynames(expected.branching)
                actual_parameter = getproperty(actual.branching, name)
                expected_parameter = getproperty(expected.branching, name)
                @test actual_parameter === expected_parameter
                @test actual_parameter.curves === expected_parameter.curves
                @test valueat(actual_parameter, 0.5, 1.25) ==
                    valueat(expected_parameter, 0.5, 1.25)
            end
        end
    end
end

@testitem "Previous lateral-zone branching access selects the requested zone" setup=[LateralParameterAccessFixtures] begin
    using AMAPSim
    using AMAPSim.Modeling
    using .LateralParameterAccessFixtures: INPUTS, profile

    for input in INPUTS
        parameters = profile(input)
        for lateral in parameters.lateral_productions
            @test length(lateral.zones) == 2
            for current_index in eachindex(lateral.zones)
                previous_index = 3 - current_index
                expected = lateral.zones[previous_index].branching
                actual = AMAPSim._lateral_production_zone_branching(lateral, previous_index)
                @test actual === expected
                @test actual.values === expected.values
                for name in propertynames(expected)
                    @test getproperty(actual, name) === getproperty(expected, name)
                end
            end
        end
    end
end

@testitem "Lateral parameter access preserves tuple bounds and does not mutate parameters" setup=[LateralParameterAccessFixtures] begin
    using AMAPSim
    using .LateralParameterAccessFixtures: INPUTS, profile, parameter_buffers

    for input in INPUTS
        parameters = profile(input)
        buffers = parameter_buffers(parameters)
        before = copy.(buffers)
        for lateral in parameters.lateral_productions
            for index in eachindex(lateral.zones)
                AMAPSim._lateral_production_zone(lateral, index)
                AMAPSim._lateral_production_zone_branching(lateral, index)
            end
            for index in (0, -1, length(lateral.zones) + 1)
                @test_throws BoundsError AMAPSim._lateral_production_zone(lateral, index)
                @test_throws BoundsError AMAPSim._lateral_production_zone_branching(lateral, index)
            end
            @test AMAPSim._lateral_production_zone(lateral, Int8(1)) === first(lateral.zones)
            @test AMAPSim._lateral_production_zone_branching(lateral, UInt(2)) ===
                lateral.zones[2].branching

            # The accessor must expose the original parameter buffers. A caller
            # editing an explicitly owned parameter set sees the same storage.
            branching = AMAPSim._lateral_production_zone_branching(lateral, 1)
            accessed = first(values(branching.values)).curves[1].values
            original = first(values(lateral.zones[1].branching.values)).curves[1].values
            @test accessed === original
            saved = first(original)
            try
                accessed[1] = saved + 0.125
                @test original[1] == saved + 0.125
            finally
                original[1] = saved
            end
        end
        @test all(isequal(actual, expected) for (actual, expected) in zip(buffers, before))
    end
end
