@testitem "Growth-unit timing preserves the legacy equations" begin
    curve(value) = ParameterCurve([0.0], [value])
    growth = ParameterGroup((;
        local_growth_rhythm=curve(2.0),
        maximum_test_count=curve(4.9),
    ))

    timing = growth_unit_timing(growth, 0.0; rhythm=0.5)
    @test timing.duration == 1.0
    @test timing.time_per_test == 0.25
    @test timing.test_count == 4

    @test_throws DomainError growth_unit_timing(growth, 0.0; rhythm=0.0)
    @test_throws ArgumentError growth_unit_timing(growth, 0.0; rhythm=Inf)
    @test_throws ArgumentError growth_unit_timing(growth, Inf)
    @test_throws DomainError growth_unit_timing(
        ParameterGroup((;
            local_growth_rhythm=curve(0.0),
            maximum_test_count=curve(4.0),
        )),
        0.0,
    )
    @test_throws DomainError growth_unit_timing(
        ParameterGroup((;
            local_growth_rhythm=curve(1.0),
            maximum_test_count=curve(0.9),
        )),
        0.0,
    )
end

@testitem "Polycyclism follows the two-state legacy automaton" begin
    using Random: rand
    using StableRNGs: StableRNG

    curve(value) = ParameterCurve([0.0], [value])
    function growth_group(;
        initial=1.0,
        remain_mono=1.0,
        remain_poly=1.0,
        two=0.0,
        three=1.0,
        four=0.0,
    )
        return ParameterGroup((;
            initial_polycyclism_probability=curve(initial),
            remaining_monocyclic_probability=curve(remain_mono),
            remaining_polycyclic_probability=curve(remain_poly),
            two_cycle_probability=curve(two),
            three_cycle_probability=curve(three),
            four_cycle_probability=curve(four),
        ))
    end

    monocyclic = sample_polycyclism(StableRNG(1), growth_group(), 0.0)
    @test monocyclic == PolycyclismResult(false, 1)

    polycyclic = sample_polycyclism(
        StableRNG(1),
        growth_group(initial=0.0),
        0.0,
    )
    @test polycyclic == PolycyclismResult(true, 3)
    @test sample_polycyclism(
        StableRNG(1),
        growth_group(remain_mono=1.0),
        0.0,
        false,
    ).polycyclic === false
    @test sample_polycyclism(
        StableRNG(1),
        growth_group(remain_poly=1.0),
        0.0,
        true,
    ).polycyclic === true

    rng = StableRNG(31)
    sample_polycyclism(rng, growth_group(initial=0.0), 0.0)
    @test rand(rng) == rand(StableRNG(31))

    @test_throws DomainError sample_polycyclism(
        StableRNG(1),
        growth_group(initial=0.0, two=0.5, three=0.4, four=0.2),
        0.0,
    )
end

@testitem "Shifted counts preserve binodec standard-sampling semantics" begin
    using Random: rand
    using StableRNGs: StableRNG

    @test sample_shifted_count(StableRNG(1), 2.5, 1.0, 2.9) == 5
    @test sample_shifted_count(StableRNG(1), 0.0, 0.5, 3.0) == 3
    @test sample_shifted_count(StableRNG(1), -2.5, 1.0, 2.0) == 2
    @test sample_shifted_count(StableRNG(2), -2.5, 0.5, 0.0) isa Int

    rng = StableRNG(31)
    sample_shifted_count(rng, -2.5, 1.0, 2.0)
    @test rand(rng) == rand(StableRNG(31))

    @test_throws DomainError sample_shifted_count(StableRNG(1), -2.0, 0.0, 0.0)
    @test_throws ArgumentError sample_shifted_count(StableRNG(1), NaN, 0.5, 0.0)
    @test_throws ArgumentError sample_shifted_count(StableRNG(1), 1.0, 0.5, Inf)
    @test_throws OverflowError sample_shifted_count(
        StableRNG(1),
        1.0,
        1.0,
        typemax(Int),
    )
end

@testitem "Vigor differentiation advances residence and signed jumps" begin
    using Random: rand
    using StableRNGs: StableRNG

    curve(value) = ParameterCurve([0.0], [value])
    function differentiation_group(;
        trials=0.0,
        probability=0.5,
        shift=0.0,
        state_count=1.0,
        frequency=1.0,
        physiological_age=2.0,
    )
        return ParameterGroup((;
            nondifferentiation_trial_count=curve(trials),
            nondifferentiation_probability=curve(probability),
            nondifferentiation_shift=curve(shift),
            differentiation_state_count=curve(state_count),
            differentiation_state_1_frequency=curve(frequency),
            differentiation_state_1_physiological_age=curve(physiological_age),
        ))
    end

    initial = initial_vigor_state(
        StableRNG(1),
        differentiation_group(),
        3,
    )
    @test initial == VigorState(2.0, 2.0, 1)
    @test initial_vigor_state(
        StableRNG(1),
        differentiation_group(shift=-1.0),
        1,
    ).remaining_growth_units == 999_999

    retained = advance_vigor(
        StableRNG(1),
        differentiation_group(),
        VigorState(0.0, 0.0, 2),
    )
    @test retained == VigorState(0.0, 0.0, 1)

    advanced = advance_vigor(
        StableRNG(1),
        differentiation_group(shift=3.0),
        VigorState(0.0, 0.0, 1),
    )
    @test advanced == VigorState(0.0, 2.0, 3)

    absolute_jump = advance_vigor(
        StableRNG(1),
        differentiation_group(shift=3.0, physiological_age=-3.0),
        VigorState(0.0, 0.0, 1),
    )
    @test absolute_jump.next_reference_age == 2.0

    clamped = advance_vigor(
        StableRNG(1),
        differentiation_group(shift=3.0, physiological_age=-1.0),
        VigorState(2.0, 2.0, 1),
    )
    @test clamped.next_reference_age == 2.0

    rng = StableRNG(31)
    advance_vigor(
        rng,
        differentiation_group(),
        VigorState(0.0, 0.0, 2),
    )
    @test rand(rng) == rand(StableRNG(31))

    @test_throws DomainError advance_vigor(
        StableRNG(1),
        differentiation_group(state_count=0.0),
        VigorState(0.0, 0.0, 1),
    )
    @test_throws DomainError advance_vigor(
        StableRNG(1),
        differentiation_group(state_count=6.0),
        VigorState(0.0, 0.0, 1),
    )
end
