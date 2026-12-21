@testitem "Growth-unit timing preserves the legacy equations" begin
    using AMAPSim.Modeling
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

@testitem "Ended-axis geometry horizon follows the legacy output clock" begin
    using AMAPSim.Modeling
    @test projected_axis_test_count(7, 3, 4.0, 4.0, 1.0) == 7
    @test projected_axis_test_count(7, 3, 4.0, 4.5, 1.0) == 10
    @test projected_axis_test_count(7, 3, 4.0, 6.0, 1.0) == 13
    @test projected_axis_test_count(7, 0, 4.0, 6.0, 1.0) == 7
    @test projected_axis_test_count(7, 3, 4.0, 5.0 + 1.0e-7, 1.0) == 10

    @test_throws DomainError projected_axis_test_count(-1, 3, 4.0, 5.0, 1.0)
    @test_throws DomainError projected_axis_test_count(1, -3, 4.0, 5.0, 1.0)
    @test_throws DomainError projected_axis_test_count(1, 3, 4.0, 5.0, 0.0)
    @test_throws DomainError projected_axis_test_count(
        1,
        3,
        4.0,
        5.0,
        1.0;
        epsilon=-1.0,
    )
    @test_throws ArgumentError projected_axis_test_count(1, 3, Inf, 5.0, 1.0)
end

@testitem "Polycyclism follows the two-state legacy automaton" begin
    using AMAPSim.Modeling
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
    using AMAPSim.Modeling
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

@testitem "Cycle initialization preserves legacy preformation and neoformation" begin
    using AMAPSim.Modeling
    using Random: rand
    using StableRNGs: StableRNG

    curve(value) = ParameterCurve([0.0], [value])
    function cycle_family(
        prefix;
        two_zone=0.0,
        preformed_count=3.0,
        preformed_probability=1.0,
        neoformed_lag=2.0,
        neoformed_maximum=4.0,
        neoformed_probability=0.5,
        neoformed_elongation=0.5,
        secondary_count=2.0,
        secondary_probability=1.0,
        preformed_shift=2.0,
        neoformed_shift=1.0,
    )
        pairs = [
            Symbol(prefix, :_two_zone_probability) => curve(two_zone),
            Symbol(prefix, :_preformed_test_count) => curve(preformed_count),
            Symbol(prefix, :_preformed_elongation_probability) =>
                curve(preformed_probability),
            Symbol(prefix, :_neoformed_test_lag) => curve(neoformed_lag),
            Symbol(prefix, :_neoformed_maximum_test_count) => curve(neoformed_maximum),
            Symbol(prefix, :_neoformed_test_probability) => curve(neoformed_probability),
            Symbol(prefix, :_neoformed_elongation_probability) =>
                curve(neoformed_elongation),
            Symbol(prefix, :_secondary_preformed_test_count) => curve(secondary_count),
            Symbol(prefix, :_secondary_preformed_elongation_probability) =>
                curve(secondary_probability),
            Symbol(prefix, :_preformed_distribution_shift) => curve(preformed_shift),
            Symbol(prefix, :_neoformed_distribution_shift) => curve(neoformed_shift),
        ]
        return (; pairs...)
    end
    function growth_group(; first=(;), second=(;), later=(;))
        return ParameterGroup(merge(
            cycle_family(:first_cycle; first...),
            cycle_family(:second_cycle; second...),
            cycle_family(:later_cycle; later...),
        ))
    end

    preformed = initialize_cycle(StableRNG(1), growth_group(), 0.0, 1, 10)
    @test preformed == CycleInitialization(false, 5, 5, 0, 0.0, 0.0, 0.0)

    neoformed = initialize_cycle(
        StableRNG(1),
        growth_group(first=(;
            two_zone=1.0,
            neoformed_lag=2.9,
            neoformed_maximum=4.5,
            neoformed_probability=0.25,
            neoformed_elongation=0.75,
        )),
        0.0,
        1,
        10,
    )
    @test neoformed == CycleInitialization(true, 3, 3, 2, 4.5, 0.25, 0.75)

    for (cycle_index, family) in enumerate((:first, :second, :later))
        group = growth_group(; family => (;
            two_zone=1.0, neoformed_maximum=-3.1, neoformed_probability=0.25,
        ))
        signed = initialize_cycle(StableRNG(1), group, 0.0, cycle_index, 10)
        @test signed.neoformed_maximum_test_count == -3.1
        @test sample_neoformed_test(StableRNG(1), signed).created_site
        @test AMAPSim._theoretical_cycle_test_count(signed) == 1
    end
    @test AMAPSim._theoretical_cycle_test_count(
        CycleInitialization(true, 0, 0, 0, -3.1, 0.25, 1.0),
    ) == 0
    @test_throws DomainError initialize_cycle(
        StableRNG(1), growth_group(first=(;
            two_zone=1.0, neoformed_maximum=-3.1, neoformed_probability=0.0,
        )), 0.0, 1, 10,
    )

    second = initialize_cycle(
        StableRNG(1),
        growth_group(second=(; preformed_count=4.0, preformed_shift=1.0)),
        0.0,
        2,
        10,
    )
    @test second.preformed_test_count == 5
    later = initialize_cycle(
        StableRNG(1),
        growth_group(later=(; preformed_count=5.0, preformed_shift=1.0)),
        0.0,
        7,
        10,
    )
    @test later.preformed_test_count == 6

    capped_count = initialize_cycle(
        StableRNG(1),
        growth_group(first=(; preformed_count=12.0, preformed_shift=2.0)),
        0.0,
        1,
        10,
    )
    @test capped_count.preformed_test_count == 12
    @test capped_count.preformed_internode_count == 12

    capped_shift = initialize_cycle(
        StableRNG(1),
        growth_group(first=(; preformed_count=8.0, preformed_shift=3.0)),
        0.0,
        1,
        10,
    )
    @test capped_shift.preformed_test_count == 10
    @test capped_shift.preformed_internode_count == 10

    remaining = initialize_cycle(
        StableRNG(1),
        growth_group(second=(; preformed_count=8.0, preformed_shift=0.0)),
        0.0,
        2,
        10;
        completed_test_count=4,
    )
    @test remaining.preformed_test_count == 6

    rng = StableRNG(31)
    initialize_cycle(rng, growth_group(), 0.0, 1, 10)
    @test rand(rng) == rand(StableRNG(31))

    @test_throws DomainError initialize_cycle(StableRNG(1), growth_group(), 0.0, 0, 10)
    @test_throws DomainError initialize_cycle(StableRNG(1), growth_group(), 0.0, 1, 0)
    @test_throws DomainError initialize_cycle(
        StableRNG(1),
        growth_group(),
        0.0,
        2,
        10;
        completed_test_count=11,
    )
    @test_throws DomainError initialize_cycle(
        StableRNG(1),
        growth_group(first=(; two_zone=1.0, neoformed_lag=-1.0)),
        0.0,
        1,
        10,
    )
end

@testitem "Vigor differentiation advances residence and signed jumps" begin
    using AMAPSim.Modeling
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


@testitem "Neoformed tests preserve entry and resampled stopping laws" begin
    using AMAPSim.Modeling
    using Random: rand
    using StableRNGs: StableRNG

    deterministic = CycleInitialization(true, 0, 0, 2, 0.0, 0.5, 0.5)
    first = sample_neoformed_test(StableRNG(1), deterministic)
    @test first == NeoformedTestResult(true, true, true, false, 1)
    second = sample_neoformed_test(
        StableRNG(1),
        deterministic;
        zone_started=true,
        completed_test_count=1,
    )
    @test second == NeoformedTestResult(false, true, true, true, 2)

    empty = CycleInitialization(true, 0, 0, 0, 0.0, 0.5, 0.5)
    @test sample_neoformed_test(StableRNG(1), empty) ==
          NeoformedTestResult(false, false, false, true, 0)

    unrealized = CycleInitialization(true, 0, 0, 1, 2.0, 1.0, 0.0)
    after_lag = sample_neoformed_test(
        StableRNG(1),
        unrealized;
        zone_started=true,
        completed_test_count=1,
    )
    @test after_lag.created_site === true
    @test after_lag.realized === false
    @test after_lag.ended_cycle === true

    rng = StableRNG(31)
    sample_neoformed_test(rng, deterministic)
    @test rand(rng) == rand(StableRNG(31))

    @test_throws ArgumentError sample_neoformed_test(
        StableRNG(1),
        CycleInitialization(false, 1, 1, 0, 0.0, 0.0, 0.0),
    )
    @test_throws DomainError sample_neoformed_test(
        StableRNG(1),
        deterministic;
        completed_test_count=-1,
    )
    @test_throws ArgumentError sample_neoformed_test(
        StableRNG(1),
        deterministic;
        completed_test_count=1,
    )
end


@testitem "Initial dormancy preserves the active legacy law branches" begin
    using AMAPSim.Modeling
    using Random: rand
    using StableRNGs: StableRNG

    curve(value) = ParameterCurve([0.0], [value])
    topology(maximum=5.0) = ParameterGroup((;
        maximum_growth_unit_count=curve(maximum),
    ))
    function growth(;
        growth_duration=2.0,
        growth_probability=1.0,
        trials=2.5,
        test_probability=1.0,
        lag=3.0,
        aging_mode=1.0,
    )
        return ParameterGroup((;
            growth_unit_dormancy_duration=curve(growth_duration),
            growth_unit_dormancy_probability=curve(growth_probability),
            test_dormancy_trial_count=curve(trials),
            test_dormancy_probability=curve(test_probability),
            test_dormancy_lag=curve(lag),
            dormancy_aging_mode=curve(aging_mode),
        ))
    end

    positive = sample_initial_dormancy(
        StableRNG(1),
        growth(),
        topology(),
        0.0,
    )
    @test positive == InitialDormancy(5, 6, false, true)

    no_wait = sample_initial_dormancy(
        StableRNG(1),
        growth(
            growth_duration=2.0,
            growth_probability=0.0,
            trials=0.0,
            test_probability=1.0,
        ),
        topology(),
        0.0,
    )
    @test no_wait == InitialDormancy(0, 0, false, true)

    lag_only = sample_initial_dormancy(
        StableRNG(1),
        growth(
            growth_duration=0.0,
            growth_probability=0.0,
            trials=0.0,
            test_probability=0.0,
            aging_mode=0.0,
        ),
        topology(),
        0.0,
    )
    @test lag_only == InitialDormancy(0, 3, false, false)

    geometric = sample_initial_dormancy(
        StableRNG(12),
        growth(
            growth_duration=0.0,
            growth_probability=0.0,
            trials=0.0,
            test_probability=0.5,
        ),
        topology(),
        0.0,
    )
    @test geometric.test_delay >= 3
    @test geometric.dead === false

    negative = sample_initial_dormancy(
        StableRNG(1),
        growth(
            growth_duration=0.0,
            growth_probability=0.0,
            trials=-2.5,
            test_probability=1.0,
        ),
        topology(),
        0.0,
    )
    @test negative.test_delay == 6
    @test negative.dead === false

    rng = StableRNG(31)
    sample_initial_dormancy(
        rng,
        growth(),
        topology(),
        0.0,
    )
    @test rand(rng) == rand(StableRNG(31))

    @test_throws DomainError sample_initial_dormancy(
        StableRNG(1),
        growth(trials=-2.0, test_probability=0.0),
        topology(),
        0.0,
    )
end

@testitem "Cycle-tail mortality fills tests after the first death" begin
    using AMAPSim.Modeling
    using Random: rand
    using StableRNGs: StableRNG

    curve(value) = ParameterCurve([0.0], [value])
    surface(value) = ParameterSurface(
        [0.0],
        AMAPSim.AbstractParameterCurve{Float64}[curve(value)],
    )
    topology(probability) = ParameterGroup((;
        survival_probability=surface(probability),
    ))

    surviving = sample_cycle_tail_mortality(
        StableRNG(1),
        topology(1.0),
        0.0,
        1,
        3,
    )
    @test surviving == CycleTailMortalityResult(3, 3, 4, true, nothing)

    dying = sample_cycle_tail_mortality(
        StableRNG(1),
        topology(0.0),
        0.0,
        -1,
        3,
    )
    @test dying.filled_test_count == 3
    @test dying.sampled_survival_count == 1
    @test dying.final_position == 2
    @test dying.survived === false
    @test dying.death_position == 0

    rng = StableRNG(17)
    empty_tail = sample_cycle_tail_mortality(rng, topology(0.0), 0.0, 2, 0)
    @test empty_tail == CycleTailMortalityResult(0, 0, 2, true, nothing)
    @test rand(rng) == rand(StableRNG(17))
    @test_throws DomainError sample_cycle_tail_mortality(
        StableRNG(1),
        topology(1.0),
        0.0,
        -2,
        1,
    )
    @test_throws DomainError sample_cycle_tail_mortality(
        StableRNG(1),
        topology(1.0),
        0.0,
        0,
        -1,
    )
end

@testitem "Progressive pruning uses the coefficient fractional part" begin
    using AMAPSim.Modeling
    using Random: rand
    using StableRNGs: StableRNG

    rng = StableRNG(43)
    deterministic = sample_progressive_pruning_step(rng, 2.0)
    @test deterministic.action == RemoveTerminalGrowthUnit
    @test deterministic.total_pruning_probability == 0.0
    @test rand(rng) == rand(StableRNG(43))

    rng = StableRNG(44)
    empty_axis = sample_progressive_pruning_step(
        rng,
        2.25;
        has_growth_units=false,
    )
    @test empty_axis.action == TotalAxisPruning
    @test empty_axis.total_pruning_probability == 0.25
    @test rand(rng) == rand(StableRNG(44))

    topology = ParameterGroup((;
        progressive_pruning_coefficient=ParameterCurve([0.0], [3.25]),
    ))
    draws = [
        sample_progressive_pruning_step(StableRNG(seed), topology, 0.0).action ==
        TotalAxisPruning for seed in 1:2_000
    ]
    @test sum(draws) / length(draws) ≈ 0.25 atol = 0.03
    @test_throws ArgumentError sample_progressive_pruning_step(
        StableRNG(1),
        Inf,
    )
    @test_throws DomainError sample_progressive_pruning_step(
        StableRNG(1),
        -0.1,
    )
end


@testitem "Mortality position and survival preserve topology counting modes" begin
    using AMAPSim.Modeling
    using Random: rand
    using StableRNGs: StableRNG

    curve(value) = ParameterCurve([0.0], [value])
    surface(value) = ParameterSurface(
        [0.0],
        AMAPSim.AbstractParameterCurve{Float64}[curve(value)],
    )
    function topology(base, unit; survival=1.0)
        return ParameterGroup((;
            topology_counting_base=curve(base),
            topology_counting_unit=curve(unit),
            survival_probability=surface(survival),
        ))
    end
    counts = (;
        test_count_within_growth_unit=2,
        test_count_within_cycle=3,
        test_count_on_axis=4,
        internode_count_within_growth_unit=5,
        internode_count_within_cycle=6,
        internode_count_on_axis=7,
    )

    @test mortality_position(topology(0, 0), 0.0; counts...) == 1
    @test mortality_position(topology(0, 1), 0.0; counts...) == 2
    @test mortality_position(topology(0, 2), 0.0; counts...) == 3
    @test mortality_position(topology(1, 0), 0.0; counts...) == 4
    @test mortality_position(topology(1, 1), 0.0; counts...) == 5
    @test mortality_position(topology(1, 2), 0.0; counts...) == 6

    empty_counts = map(_ -> 0, counts)
    @test mortality_position(topology(1, 2), 0.0; empty_counts...) == -1
    rng = StableRNG(31)
    @test sample_bud_survival(rng, topology(1, 2; survival=0.0), 0.0, -1)
    @test rand(rng) == rand(StableRNG(31))
    @test sample_bud_survival(
        StableRNG(1),
        topology(1, 2; survival=1.0),
        0.0,
        3,
    )
    @test !sample_bud_survival(
        StableRNG(1),
        topology(1, 2; survival=0.0),
        0.0,
        3,
    )
    @test_throws DomainError sample_bud_survival(
        StableRNG(1),
        topology(1, 2),
        0.0,
        -2,
    )
end
