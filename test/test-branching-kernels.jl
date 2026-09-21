@testitem "Immediate Markov branching preserves state probabilities" begin
    using AMAPSim.Modeling
    using Random: rand
    using StableRNGs: StableRNG

    curve(value) = ParameterCurve([0.0], [value])
    surface(value) = ParameterSurface(
        [0.0],
        AMAPSim.AbstractParameterCurve{Float64}[curve(value)],
    )
    branching(; initial, unbranched_stay, branched_stay) = ParameterGroup((;
        immediate_initial_probability=surface(initial),
        immediate_unbranched_state_probability=surface(unbranched_stay),
        immediate_branched_state_probability=surface(branched_stay),
    ))

    rng = StableRNG(51)
    initial = sample_immediate_markov_state(
        rng,
        branching(initial=1.0, unbranched_stay=0.5, branched_stay=0.5),
        0.0,
        0,
    )
    @test initial.previous_branched === nothing
    @test initial.initial_probability == 1.0
    @test initial.state_reset === false
    @test initial.branch_probability == 1.0
    @test initial.branched === true
    @test rand(rng) == rand(StableRNG(51))

    unbranched = sample_immediate_markov_state(
        StableRNG(1),
        branching(initial=0.5, unbranched_stay=1.0, branched_stay=0.5),
        0.0,
        0,
        false,
    )
    @test unbranched.branch_probability == 0.0
    @test unbranched.branched === false

    branched = sample_immediate_markov_state(
        StableRNG(1),
        branching(initial=0.5, unbranched_stay=0.5, branched_stay=1.0),
        0.0,
        0,
        true,
    )
    @test branched.branch_probability == 1.0
    @test branched.branched === true

    position_curve = ParameterCurve([0.0, 1.0], [0.0, 1.0])
    reset_branching = ParameterGroup((;
        immediate_initial_probability=ParameterSurface(
            [0.0],
            AMAPSim.AbstractParameterCurve{Float64}[position_curve],
        ),
        immediate_unbranched_state_probability=surface(1.0),
        immediate_branched_state_probability=surface(0.0),
    ))
    reset = sample_immediate_markov_state(
        StableRNG(1),
        reset_branching,
        0.0,
        1,
        false;
        previous_branching=reset_branching,
        previous_position=0,
    )
    @test reset.state_reset === true
    @test reset.previous_branched === nothing
    @test reset.initial_probability == 1.0
    @test reset.branch_probability == 1.0
    @test reset.branched === true

    compatibility_reset = sample_immediate_markov_state(
        StableRNG(1),
        branching(initial=1.0, unbranched_stay=1.0, branched_stay=0.0),
        0.0,
        0,
        false;
        previous_initial_probability=0.0,
    )
    @test compatibility_reset.state_reset === true
    @test compatibility_reset.previous_branched === nothing
    @test compatibility_reset.branched === true
    @test_throws ArgumentError sample_immediate_markov_state(
        StableRNG(1),
        reset_branching,
        0.0,
        1,
        false;
        previous_branching=reset_branching,
        previous_position=0,
        previous_initial_probability=0.0,
    )

    age_surface = ParameterSurface(
        [0.0, 1.0],
        AMAPSim.AbstractParameterCurve{Float64}[
            ParameterCurve([0.0], [0.0]),
            ParameterCurve([0.0], [1.0]),
        ];
        interpolation=PreviousStep,
    )
    age_branching = ParameterGroup((;
        immediate_initial_probability=age_surface,
        immediate_unbranched_state_probability=surface(1.0),
        immediate_branched_state_probability=surface(0.0),
    ))
    preserved_across_age_change = sample_immediate_markov_state(
        StableRNG(1),
        age_branching,
        1.0,
        1,
        false;
        previous_branching=age_branching,
        previous_position=0,
    )
    @test preserved_across_age_change.initial_probability == 1.0
    @test preserved_across_age_change.state_reset === false
    @test preserved_across_age_change.previous_branched === false
    @test preserved_across_age_change.branch_probability == 0.0
    @test preserved_across_age_change.branched === false

    @test_throws ArgumentError sample_immediate_markov_state(
        StableRNG(1),
        age_branching,
        1.0,
        1,
        false;
        previous_position=0,
    )
end

@testitem "Immediate semi-Markov branching tracks and caps residence" begin
    using AMAPSim.Modeling
    using Random: rand
    using StableRNGs: StableRNG

    curve(value) = ParameterCurve([0.0], [value])
    surface(value) = ParameterSurface(
        [0.0],
        AMAPSim.AbstractParameterCurve{Float64}[curve(value)],
    )
    function branching(; initial, branched_minimum=1.0, unbranched_minimum=0.0)
        return ParameterGroup((;
            immediate_initial_probability=surface(initial),
            immediate_unbranched_residence_trial_count=surface(0.0),
            immediate_unbranched_state_probability=surface(1.0),
            immediate_unbranched_minimum_residence=surface(branched_minimum),
            immediate_branched_residence_trial_count=surface(0.0),
            immediate_branched_state_probability=surface(1.0),
            immediate_branched_minimum_residence=surface(unbranched_minimum),
        ))
    end

    rng = StableRNG(63)
    first_state = advance_immediate_semimarkov_state(
        rng,
        branching(initial=1.0),
        0.0,
        0,
    )
    @test first_state.branched === true
    @test first_state.remaining_positions == 1
    @test rand(rng) == rand(StableRNG(63))

    second_state = advance_immediate_semimarkov_state(
        StableRNG(1),
        branching(initial=1.0),
        0.0,
        1,
        first_state,
    )
    @test second_state.branched === true
    @test second_state.remaining_positions == 0

    third_state = advance_immediate_semimarkov_state(
        StableRNG(1),
        branching(initial=1.0),
        0.0,
        2,
        second_state,
    )
    @test third_state.branched === false
    @test third_state.remaining_positions == 0

    initially_unbranched = advance_immediate_semimarkov_state(
        StableRNG(1),
        branching(initial=0.0),
        0.0,
        0,
    )
    @test initially_unbranched.branched === false

    control_curve = ParameterCurve([0.0, 2.0], [1.0, 1.0])
    capped_branching = ParameterGroup((;
        immediate_initial_probability=surface(1.0),
        immediate_unbranched_residence_trial_count=surface(0.0),
        immediate_unbranched_state_probability=ParameterSurface(
            [0.0],
            AMAPSim.AbstractParameterCurve{Float64}[control_curve],
        ),
        immediate_unbranched_minimum_residence=surface(10.0),
        immediate_branched_residence_trial_count=surface(0.0),
        immediate_branched_state_probability=surface(1.0),
        immediate_branched_minimum_residence=surface(0.0),
    ))
    capped = advance_immediate_semimarkov_state(
        StableRNG(1),
        capped_branching,
        0.0,
        0,
    )
    @test capped.branched === true
    @test capped.remaining_positions == 1

    single_control_curve = ParameterCurve([4.0], [1.0])
    single_control_branching = ParameterGroup(merge(
        branching(initial=1.0, branched_minimum=10.0).values,
        (
            immediate_unbranched_state_probability=ParameterSurface(
                [0.0],
                AMAPSim.AbstractParameterCurve{Float64}[single_control_curve],
            ),
        ),
    ))
    single_control = advance_immediate_semimarkov_state(
        StableRNG(1),
        single_control_branching,
        0.0,
        0,
    )
    @test single_control.branched === true
    @test single_control.remaining_positions == 10

    lower_control_curve = ParameterCurve([0.0, 1.0], [1.0, 1.0])
    upper_control_curve = ParameterCurve([0.0, 10.0], [1.0, 1.0])
    ragged_linear_stay = ParameterSurface(
        [0.0, 2.0],
        AMAPSim.AbstractParameterCurve{Float64}[
            lower_control_curve,
            upper_control_curve,
        ];
        interpolation=LinearInterpolation,
    )
    ragged_linear_branching = ParameterGroup(merge(
        branching(initial=1.0, branched_minimum=5.0).values,
        (immediate_unbranched_state_probability=ragged_linear_stay,),
    ))
    ragged_linear = advance_immediate_semimarkov_state(
        StableRNG(1),
        ragged_linear_branching,
        1.0,
        0,
    )
    @test ragged_linear.branched === true
    @test ragged_linear.remaining_positions == 5

    ragged_previous_stay = ParameterSurface(
        [0.0, 2.0],
        AMAPSim.AbstractParameterCurve{Float64}[
            lower_control_curve,
            upper_control_curve,
        ];
        interpolation=PreviousStep,
    )
    @test AMAPSim._next_surface_control_position(
        ragged_previous_stay,
        1.0,
        0.0,
    ) == 1.0

    @test_throws ArgumentError ImmediateSemiMarkovState(nothing, 1)
    @test_throws DomainError ImmediateSemiMarkovState(false, -1)
end

@testitem "Delayed Markov branching preserves three-state transition rows" begin
    using AMAPSim.Modeling
    using Random: rand
    using StableRNGs: StableRNG

    curve(value) = ParameterCurve([0.0], [value])
    surface(value) = ParameterSurface(
        [0.0],
        AMAPSim.AbstractParameterCurve{Float64}[curve(value)],
    )
    function branching(;
        initial_0=1.0,
        initial_1=0.0,
        stay_0=1.0,
        zero_to_1=0.0,
        stay_1=1.0,
        one_to_0=0.0,
        stay_2=1.0,
        two_to_0=0.0,
    )
        return ParameterGroup((;
            delayed_initial_state_0_probability=surface(initial_0),
            delayed_initial_state_1_probability=surface(initial_1),
            delayed_state_0_stay_probability=surface(stay_0),
            delayed_state_0_to_1_probability=surface(zero_to_1),
            delayed_state_1_stay_probability=surface(stay_1),
            delayed_state_1_to_0_probability=surface(one_to_0),
            delayed_state_2_stay_probability=surface(stay_2),
            delayed_state_2_to_0_probability=surface(two_to_0),
        ))
    end

    rng = StableRNG(77)
    initial = sample_delayed_markov_state(rng, branching(), 0.0, 0)
    @test initial.previous_state === nothing
    @test initial.state_probabilities == (1.0, 0.0, 0.0)
    @test initial.state == DelayedUnbranched
    @test rand(rng) == rand(StableRNG(77))

    overlap_rng = StableRNG(78)
    initial_overlap = sample_delayed_markov_state(
        overlap_rng,
        branching(initial_0=1.0, initial_1=1.0),
        0.0,
        0,
    )
    @test initial_overlap.state_probabilities == (1.0, 0.0, 0.0)
    @test initial_overlap.state == DelayedUnbranched
    @test rand(overlap_rng) == rand(StableRNG(78))

    unbranched_overlap = sample_delayed_markov_state(
        StableRNG(1),
        branching(stay_0=1.0, zero_to_1=1.0),
        0.0,
        0,
        DelayedUnbranched,
    )
    @test unbranched_overlap.state_probabilities == (1.0, 0.0, 0.0)
    @test unbranched_overlap.state == DelayedUnbranched

    type_1_overlap = sample_delayed_markov_state(
        StableRNG(1),
        branching(stay_1=1.0, one_to_0=1.0),
        0.0,
        0,
        DelayedType1,
    )
    @test type_1_overlap.state_probabilities == (0.0, 1.0, 0.0)
    @test type_1_overlap.state == DelayedType1

    type_2_overlap = sample_delayed_markov_state(
        StableRNG(1),
        branching(stay_2=1.0, two_to_0=1.0),
        0.0,
        0,
        DelayedType2,
    )
    @test type_2_overlap.state_probabilities == (0.0, 0.0, 1.0)
    @test type_2_overlap.state == DelayedType2

    partial_overlap = sample_delayed_markov_state(
        StableRNG(1),
        branching(initial_0=0.2, initial_1=1.0),
        0.0,
        0,
    )
    @test all(isapprox.(partial_overlap.state_probabilities, (0.2, 0.8, 0.0)))

    to_type_1 = sample_delayed_markov_state(
        StableRNG(1),
        branching(stay_0=0.0, zero_to_1=1.0),
        0.0,
        0,
        DelayedUnbranched,
    )
    @test to_type_1.state_probabilities == (0.0, 1.0, 0.0)
    @test to_type_1.state == DelayedType1

    to_zero = sample_delayed_markov_state(
        StableRNG(1),
        branching(stay_1=0.0, one_to_0=1.0),
        0.0,
        0,
        DelayedType1,
    )
    @test to_zero.state_probabilities == (1.0, 0.0, 0.0)
    @test to_zero.state == DelayedUnbranched

    type_2_to_type_1 = sample_delayed_markov_state(
        StableRNG(1),
        branching(stay_2=0.0, two_to_0=0.0),
        0.0,
        0,
        DelayedType2,
    )
    @test type_2_to_type_1.state_probabilities == (0.0, 1.0, 0.0)
    @test type_2_to_type_1.state == DelayedType1

    truncated = sample_delayed_markov_state(
        StableRNG(1),
        branching(initial_0=0.8, initial_1=0.3),
        0.0,
        0,
    )
    @test all(isapprox.(truncated.state_probabilities, (0.8, 0.2, 0.0)))
end

@testitem "Cycle-delayed Markov branching uses its dedicated surfaces" begin
    using AMAPSim.Modeling
    using Random: rand
    using StableRNGs: StableRNG

    curve(value) = ParameterCurve([0.0], [value])
    surface(value) = ParameterSurface(
        [0.0],
        AMAPSim.AbstractParameterCurve{Float64}[curve(value)],
    )
    branching(; initial, unbranched_stay, branched_stay) = ParameterGroup((;
        cycle_delayed_initial_probability=surface(initial),
        cycle_delayed_unbranched_state_probability=surface(unbranched_stay),
        cycle_delayed_branched_state_probability=surface(branched_stay),
    ))

    rng = StableRNG(85)
    initial = sample_cycle_delayed_markov_state(
        rng,
        branching(initial=1.0, unbranched_stay=0.5, branched_stay=0.5),
        0.0,
        0,
    )
    @test initial.previous_branched === nothing
    @test initial.initial_probability == 1.0
    @test initial.state_reset === false
    @test initial.branched === true
    @test rand(rng) == rand(StableRNG(85))

    stays_unbranched = sample_cycle_delayed_markov_state(
        StableRNG(1),
        branching(initial=0.5, unbranched_stay=1.0, branched_stay=0.5),
        0.0,
        0,
        false,
    )
    @test stays_unbranched.branch_probability == 0.0
    @test stays_unbranched.branched === false

    remains_branched = sample_cycle_delayed_markov_state(
        StableRNG(1),
        branching(initial=0.5, unbranched_stay=0.5, branched_stay=1.0),
        0.0,
        0,
        true,
    )
    @test remains_branched.branch_probability == 1.0
    @test remains_branched.branched === true

    reset = sample_cycle_delayed_markov_state(
        StableRNG(1),
        branching(initial=1.0, unbranched_stay=1.0, branched_stay=0.0),
        0.0,
        0,
        false;
        previous_initial_probability=0.0,
    )
    @test reset.state_reset === true
    @test reset.previous_branched === nothing
    @test reset.branched === true
end

@testitem "Traumatic Markov branching uses its dedicated surfaces" begin
    using AMAPSim.Modeling
    using Random: rand
    using StableRNGs: StableRNG

    curve(value) = ParameterCurve([0.0], [value])
    surface(value) = ParameterSurface(
        [0.0],
        AMAPSim.AbstractParameterCurve{Float64}[curve(value)],
    )
    branching(; initial, unbranched_stay, branched_stay) = ParameterGroup((;
        traumatic_initial_probability=surface(initial),
        traumatic_unbranched_state_probability=surface(unbranched_stay),
        traumatic_branched_state_probability=surface(branched_stay),
    ))

    rng = StableRNG(103)
    initial = sample_traumatic_markov_state(
        rng,
        branching(initial=1.0, unbranched_stay=0.5, branched_stay=0.5),
        0.0,
        0,
    )
    @test initial.previous_branched === nothing
    @test initial.initial_probability == 1.0
    @test initial.state_reset === false
    @test initial.branched === true
    @test rand(rng) == rand(StableRNG(103))

    stays_unbranched = sample_traumatic_markov_state(
        StableRNG(1),
        branching(initial=0.5, unbranched_stay=1.0, branched_stay=0.5),
        0.0,
        0,
        false,
    )
    @test stays_unbranched.branch_probability == 0.0
    @test stays_unbranched.branched === false

    remains_branched = sample_traumatic_markov_state(
        StableRNG(1),
        branching(initial=0.5, unbranched_stay=0.5, branched_stay=1.0),
        0.0,
        0,
        true,
    )
    @test remains_branched.branch_probability == 1.0
    @test remains_branched.branched === true

    reset = sample_traumatic_markov_state(
        StableRNG(1),
        branching(initial=1.0, unbranched_stay=1.0, branched_stay=0.0),
        0.0,
        0,
        false;
        previous_initial_probability=0.0,
    )
    @test reset.state_reset === true
    @test reset.previous_branched === nothing
    @test reset.branched === true
end

@testitem "Traumatic semi-Markov branching preserves the source stock behavior" begin
    using AMAPSim.Modeling
    using Random: rand
    using StableRNGs: StableRNG

    curve(positions, values) = ParameterCurve(positions, values)
    surface(positions, values) = ParameterSurface(
        [0.0],
        AMAPSim.AbstractParameterCurve{Float64}[curve(positions, values)],
    )
    constant(value) = surface([0.0], [value])
    branching(; unbranched_stay=0.5, branched_stay=0.5, unbranched_minimum=8.0,
        branched_minimum=2.0) = ParameterGroup((;
        traumatic_unbranched_state_probability=constant(unbranched_stay),
        traumatic_branched_state_probability=constant(branched_stay),
        traumatic_unbranched_residence_trial_count=constant(5.0),
        traumatic_unbranched_minimum_residence=constant(unbranched_minimum),
        traumatic_branched_residence_trial_count=constant(0.0),
        traumatic_branched_minimum_residence=constant(branched_minimum),
    ))

    rng = StableRNG(107)
    initial = advance_traumatic_semimarkov_state(
        rng,
        branching(),
        0.0,
        0,
    )
    @test initial.previous_state == TraumaticSemiMarkovState()
    @test initial.current_branched === true
    @test initial.emitted_branch === true
    @test initial.next_state == TraumaticSemiMarkovState(true, 0)
    @test rand(rng) == rand(StableRNG(107))

    unbranched = advance_traumatic_semimarkov_state(
        StableRNG(1),
        branching(branched_minimum=2.0),
        0.0,
        0,
        initial.next_state,
    )
    @test unbranched.current_branched === false
    @test unbranched.emitted_branch === false
    @test unbranched.next_state == TraumaticSemiMarkovState(false, 2)

    continuing = advance_traumatic_semimarkov_state(
        StableRNG(2),
        branching(),
        0.0,
        0,
        unbranched.next_state,
    )
    @test continuing.current_branched === false
    @test continuing.next_state == TraumaticSemiMarkovState(false, 1)

    capped_branching = ParameterGroup((;
        traumatic_unbranched_state_probability=surface([0.0, 1.0], [0.5, 0.5]),
        traumatic_branched_state_probability=constant(0.5),
        traumatic_unbranched_residence_trial_count=constant(5.0),
        traumatic_unbranched_minimum_residence=constant(8.0),
        traumatic_branched_residence_trial_count=constant(0.0),
        traumatic_branched_minimum_residence=constant(2.0),
    ))
    capped = advance_traumatic_semimarkov_state(
        StableRNG(3),
        capped_branching,
        0.0,
        0,
    )
    @test capped.current_branched === true
    @test capped.next_state.remaining_positions == 0

    @test_throws ArgumentError TraumaticSemiMarkovState(nothing, 1)
    @test_throws DomainError TraumaticSemiMarkovState(true, -1)
end

@testitem "Cycle-delayed branch initialization uses its dedicated vigor law" begin
    using AMAPSim.Modeling
    using StableRNGs: StableRNG

    curve(value) = ParameterCurve([0.0], [value])
    surface(value) = ParameterSurface(
        [0.0],
        AMAPSim.AbstractParameterCurve{Float64}[curve(value)],
    )
    branching(; jump, rhythm=0.75) = ParameterGroup((;
        cycle_delayed_minimum_jump=surface(jump),
        cycle_delayed_jump_variation_count=surface(0.0),
        cycle_delayed_jump_variation_probability=surface(0.0),
        cycle_delayed_initial_rhythm=surface(rhythm),
    ))

    absolute = sample_cycle_delayed_branch_initialization(
        StableRNG(1),
        branching(jump=-3.0),
        5.0,
        0;
        current_reference_age=7.0,
    )
    @test absolute.physiological_age == 3.0
    @test absolute.reference_age == 2.0
    @test absolute.rhythm == 0.75
    @test absolute.absolute_jump === true

    relative_fallback = sample_cycle_delayed_branch_initialization(
        StableRNG(1),
        branching(jump=2.0),
        4.0,
        0;
        current_reference_age=6.0,
    )
    @test relative_fallback.physiological_age == 7.0
    @test relative_fallback.reference_age == 6.0
    @test relative_fallback.absolute_jump === false

    zero_jump = sample_cycle_delayed_branch_initialization(
        StableRNG(1),
        branching(jump=0.0),
        5.0,
        0;
        current_reference_age=3.0,
    )
    @test zero_jump.physiological_age == 6.0

    source_boundary = sample_cycle_delayed_branch_initialization(
        StableRNG(1),
        branching(jump=-1.0),
        5.0,
        0,
    )
    @test source_boundary.physiological_age == 1.0
    @test source_boundary.reference_age == 0.0

    @test_throws DomainError sample_cycle_delayed_branch_initialization(
        StableRNG(1),
        branching(jump=-3.0, rhythm=-1.0),
        5.0,
        0,
    )
end

@testitem "Traumatic branch initialization uses its dedicated vigor law" begin
    using AMAPSim.Modeling
    using StableRNGs: StableRNG

    curve(value) = ParameterCurve([0.0], [value])
    surface(value) = ParameterSurface(
        [0.0],
        AMAPSim.AbstractParameterCurve{Float64}[curve(value)],
    )
    branching(; jump, rhythm=0.75) = ParameterGroup((;
        traumatic_minimum_jump=surface(jump),
        traumatic_jump_variation_count=surface(0.0),
        traumatic_jump_variation_probability=surface(0.0),
        traumatic_initial_rhythm=surface(rhythm),
    ))
    growth(progression) = ParameterGroup((;
        reference_axis_progression_probability=curve(progression),
    ))

    absolute = sample_traumatic_branch_initialization(
        StableRNG(1),
        branching(jump=-3.0),
        growth(0.0),
        5.0,
        0;
        current_reference_age=7.0,
    )
    @test absolute.physiological_age == 3.0
    @test absolute.reference_age == 2.0
    @test absolute.rhythm == 0.75
    @test absolute.absolute_jump === true

    relative_fallback = sample_traumatic_branch_initialization(
        StableRNG(1),
        branching(jump=2.0),
        growth(0.0),
        4.0,
        0;
        current_reference_age=6.0,
    )
    @test relative_fallback.physiological_age == 7.0
    @test relative_fallback.reference_age == 6.0
    @test relative_fallback.absolute_jump === false

    progressed_zero_jump = sample_traumatic_branch_initialization(
        StableRNG(1),
        branching(jump=0.0),
        growth(1.0),
        2.0,
        0;
        current_reference_age=5.0,
    )
    @test progressed_zero_jump.physiological_age == 4.0

    inhibited = sample_traumatic_branch_initialization(
        StableRNG(1),
        branching(jump=-1.0),
        growth(0.0),
        5.0,
        0,
    )
    @test inhibited.physiological_age == 99_999.0
    @test inhibited.reference_age == 99_998.0

    @test_throws DomainError sample_traumatic_branch_initialization(
        StableRNG(1),
        branching(jump=-3.0, rhythm=-1.0),
        growth(0.0),
        5.0,
        0,
    )
end

@testitem "Reiteration classification uses child vigor and parent order" begin
    using AMAPSim.Modeling
    curve(value) = ParameterCurve([0.0], [value])
    topology(maximum) = ParameterGroup((;
        maximum_reiteration_order=curve(maximum),
    ))

    @test reiteration_order(ParameterGroup((;)), 0.0, 0.0, 3.0, 0) == 0
    @test reiteration_order(topology(2.0), 0.0, 0.0, 2.0, 0) == 1
    @test reiteration_order(topology(2.0), 0.0, 0.0, 2.0, 1) == 2
    @test reiteration_order(topology(2.0), 0.0, 0.0, 2.0, 2) === nothing
    @test_throws DomainError reiteration_order(topology(2.0), -1.0, 0.0, 2.0, 0)
    @test_throws DomainError reiteration_order(topology(2.0), 0.0, 0.0, 2.0, -1)
end

@testitem "Delayed branch initialization preserves type-specific vigor laws" begin
    using AMAPSim.Modeling
    using StableRNGs: StableRNG

    curve(value) = ParameterCurve([0.0], [value])
    surface(value) = ParameterSurface(
        [0.0],
        AMAPSim.AbstractParameterCurve{Float64}[curve(value)],
    )
    function branching(; type_1_jump=-3.0, type_2_jump=-4.0)
        return ParameterGroup((;
            delayed_type_1_minimum_jump=surface(type_1_jump),
            delayed_type_1_jump_variation_count=surface(0.0),
            delayed_type_1_jump_variation_probability=surface(0.0),
            delayed_type_1_initial_rhythm=surface(0.75),
            delayed_type_2_minimum_jump=surface(type_2_jump),
            delayed_type_2_jump_variation_count=surface(0.0),
            delayed_type_2_jump_variation_probability=surface(0.0),
            delayed_type_2_initial_rhythm=surface(1.25),
        ))
    end
    growth(progression) = ParameterGroup((;
        reference_axis_progression_probability=curve(progression),
    ))

    absolute_type_1 = sample_delayed_branch_initialization(
        StableRNG(1),
        branching(),
        growth(0.0),
        5.0,
        0,
        DelayedType1;
        current_reference_age=7.0,
    )
    @test absolute_type_1.branch_type == DelayedType1
    @test absolute_type_1.physiological_age == 3.0
    @test absolute_type_1.reference_age == 2.0
    @test absolute_type_1.rhythm == 0.75
    @test absolute_type_1.absolute_jump === true

    absolute_type_2 = sample_delayed_branch_initialization(
        StableRNG(1),
        branching(),
        growth(0.0),
        5.0,
        0,
        DelayedType2,
    )
    @test absolute_type_2.physiological_age == 4.0
    @test absolute_type_2.rhythm == 1.25

    relative_fallback = sample_delayed_branch_initialization(
        StableRNG(1),
        branching(type_1_jump=1.0),
        growth(0.0),
        4.0,
        0,
        DelayedType1;
        current_reference_age=6.0,
    )
    @test relative_fallback.physiological_age == 7.0
    @test relative_fallback.reference_age == 6.0
    @test relative_fallback.absolute_jump === false

    progressed_zero_jump = sample_delayed_branch_initialization(
        StableRNG(1),
        branching(type_1_jump=0.0),
        growth(1.0),
        2.0,
        0,
        DelayedType1;
        current_reference_age=5.0,
    )
    @test progressed_zero_jump.physiological_age == 4.0

    inhibited = sample_delayed_branch_initialization(
        StableRNG(1),
        branching(type_1_jump=-1.0),
        growth(0.0),
        2.0,
        0,
        DelayedType1,
    )
    @test inhibited.physiological_age == 99_999.0
    @test inhibited.reference_age == 99_998.0

    @test_throws ArgumentError sample_delayed_branch_initialization(
        StableRNG(1),
        branching(),
        growth(0.0),
        2.0,
        0,
        DelayedUnbranched,
    )
end

@testitem "Delayed semi-Markov branching tracks three-state residence" begin
    using AMAPSim.Modeling
    using Random: rand
    using StableRNGs: StableRNG

    curve(value) = ParameterCurve([0.0], [value])
    surface(value) = ParameterSurface(
        [0.0],
        AMAPSim.AbstractParameterCurve{Float64}[curve(value)],
    )
    function branching(;
        initial_0=0.0,
        initial_1=1.0,
        type_1_to_0=1.0,
        type_1_minimum=1.0,
    )
        return ParameterGroup((;
            delayed_initial_state_0_probability=surface(initial_0),
            delayed_initial_state_1_probability=surface(initial_1),
            delayed_state_0_to_1_probability=surface(1.0),
            delayed_state_1_to_0_probability=surface(type_1_to_0),
            delayed_state_2_to_0_probability=surface(1.0),
            delayed_state_0_residence_trial_count=surface(0.0),
            delayed_state_0_stay_probability=surface(1.0),
            delayed_state_0_minimum_residence=surface(0.0),
            delayed_state_1_residence_trial_count=surface(0.0),
            delayed_state_1_stay_probability=surface(1.0),
            delayed_state_1_minimum_residence=surface(type_1_minimum),
            delayed_state_2_residence_trial_count=surface(0.0),
            delayed_state_2_stay_probability=surface(1.0),
            delayed_state_2_minimum_residence=surface(0.0),
        ))
    end

    rng = StableRNG(81)
    first_state = advance_delayed_semimarkov_state(
        rng,
        branching(),
        0.0,
        0,
    )
    @test first_state.state_probabilities == (0.0, 1.0, 0.0)
    @test first_state.current_state == DelayedType1
    @test first_state.emitted_branch === true
    @test first_state.next_state == DelayedSemiMarkovState(DelayedType1, 1)
    @test rand(rng) == rand(StableRNG(81))

    second_state = advance_delayed_semimarkov_state(
        StableRNG(1),
        branching(),
        0.0,
        1,
        first_state.next_state,
    )
    @test second_state.current_state == DelayedType1
    @test second_state.emitted_branch === true
    @test second_state.next_state.remaining_positions == 0

    third_state = advance_delayed_semimarkov_state(
        StableRNG(1),
        branching(),
        0.0,
        2,
        second_state.next_state,
    )
    @test third_state.state_probabilities == (1.0, 0.0, 0.0)
    @test third_state.current_state == DelayedUnbranched
    @test third_state.emitted_branch === false

    capped_curve = ParameterCurve([0.0, 2.0], [1.0, 1.0])
    capped_branching = ParameterGroup(merge(
        branching(type_1_minimum=10.0).values,
        (delayed_state_1_stay_probability=ParameterSurface(
            [0.0],
            AMAPSim.AbstractParameterCurve{Float64}[capped_curve],
        ),),
    ))
    capped = advance_delayed_semimarkov_state(
        StableRNG(1),
        capped_branching,
        0.0,
        0,
    )
    @test capped.current_state == DelayedType1
    @test capped.next_state.remaining_positions == 1

    @test_throws ArgumentError DelayedSemiMarkovState(nothing, 1)
    @test_throws DomainError DelayedSemiMarkovState(DelayedType1, -1)
end

@testitem "Immediate production windows retain legacy position offsets" begin
    using AMAPSim.Modeling
    curve(value) = ParameterCurve([0.0], [value])
    global_parameters(direction) = ParameterGroup((;
        delayed_branch_counting_direction=curve(direction),
        production_start=curve(3.0),
        production_end=curve(5.0),
    ))

    basal = global_parameters(0.0)
    @test !is_immediate_production_position(basal, 0.0, 1)
    @test is_immediate_production_position(basal, 0.0, 2)
    @test is_immediate_production_position(basal, 0.0, 4)
    @test !is_immediate_production_position(basal, 0.0, 5)

    apical = global_parameters(1.0)
    @test is_immediate_production_position(apical, 0.0, -10)
    @test is_immediate_production_position(apical, 0.0, 100)
    @test_throws ArgumentError is_immediate_production_position(
        basal,
        0.0,
        Inf,
    )
end

@testitem "Immediate branching state resets on the configured topology unit" begin
    using AMAPSim.Modeling
    curve(value) = ParameterCurve([0.0], [value])
    topology(unit) = ParameterGroup((; topology_counting_unit=curve(unit)))

    @test is_immediate_state_reset_position(
        topology(0),
        0.0;
        test_index_within_growth_unit=1,
        test_index_within_cycle=2,
        test_index_on_axis=3,
    )
    @test !is_immediate_state_reset_position(
        topology(0),
        0.0;
        test_index_within_growth_unit=2,
        test_index_within_cycle=2,
        test_index_on_axis=3,
    )
    @test is_immediate_state_reset_position(
        topology(1),
        0.0;
        test_index_within_growth_unit=3,
        test_index_within_cycle=1,
        test_index_on_axis=4,
    )
    @test is_immediate_state_reset_position(
        topology(2),
        0.0;
        test_index_within_growth_unit=1,
        test_index_within_cycle=1,
        test_index_on_axis=1,
    )
    @test !is_immediate_state_reset_position(
        topology(2),
        0.0;
        test_index_within_growth_unit=1,
        test_index_within_cycle=2,
        test_index_on_axis=3,
    )
    @test_throws DomainError is_immediate_state_reset_position(
        topology(0),
        0.0;
        test_index_within_growth_unit=0,
        test_index_within_cycle=1,
        test_index_on_axis=1,
    )
end

@testitem "Floating apical windows expire only current-scope branches" begin
    using AMAPSim.Modeling
    @test is_outside_apical_production_window(3, 3, 2, 1)
    @test is_outside_apical_production_window(3, 3, 1, 1)
    @test !is_outside_apical_production_window(6, 2, 3, 1)
    @test !is_outside_apical_production_window(6, 3, 3, 1)
    @test is_outside_apical_production_window(6, 4, 3, 1)
    @test is_outside_apical_production_window(2, 2, 2, -1)
    @test_throws DomainError is_outside_apical_production_window(2, 2, 0, 1)
    @test_throws DomainError is_outside_apical_production_window(2, 2, 3, 1)
    @test_throws ArgumentError is_outside_apical_production_window(2, 2, 1, Inf)
end

@testitem "Axillary whorls retain independently sampled slot identities" begin
    using AMAPSim.Modeling
    using Random: rand
    using StableRNGs: StableRNG

    curve(value) = ParameterCurve([0.0], [value])
    global_parameters(count, probability) = ParameterGroup((;
        axillary_count=curve(count),
        axillary_probability=curve(probability),
    ))

    rng = StableRNG(53)
    full = sample_axillary_whorl(rng, global_parameters(3.9, 1.0), 0.0)
    @test full.requested_slot_count == 3
    @test full.occurrence_probability == 1.0
    @test full.emitted_slots == [1, 2, 3]
    @test rand(rng) == rand(StableRNG(53))

    empty = sample_axillary_whorl(
        StableRNG(1),
        global_parameters(3.0, 0.0),
        0.0,
    )
    @test isempty(empty.emitted_slots)
    @test_throws DomainError sample_axillary_whorl(
        StableRNG(1),
        global_parameters(-1.0, 0.5),
        0.0,
    )
end

@testitem "Immediate child initialization preserves signed vigor jumps" begin
    using AMAPSim.Modeling
    using Random: rand
    using StableRNGs: StableRNG

    curve(value) = ParameterCurve([0.0], [value])
    surface(value) = ParameterSurface(
        [0.0],
        AMAPSim.AbstractParameterCurve{Float64}[curve(value)],
    )
    branching(; jump, variation_count=0.0, variation_probability=0.0, rhythm=1.0) =
        ParameterGroup((;
            immediate_minimum_jump=surface(jump),
            immediate_jump_variation_count=surface(variation_count),
            immediate_jump_variation_probability=surface(variation_probability),
            immediate_initial_rhythm=surface(rhythm),
        ))

    rng = StableRNG(57)
    absolute = sample_immediate_branch_initialization(
        rng,
        branching(jump=-3.0, rhythm=0.75),
        4.0,
        0,
    )
    @test absolute.absolute_jump === true
    @test absolute.physiological_age == 3.0
    @test absolute.reference_age == 2.0
    @test absolute.rhythm == 0.75
    @test rand(rng) == rand(StableRNG(57))

    relative = sample_immediate_branch_initialization(
        StableRNG(1),
        branching(jump=2.0),
        4.0,
        0,
    )
    @test relative.absolute_jump === false
    @test relative.physiological_age == 5.0
    @test relative.reference_age == 4.0

    boundary = sample_immediate_branch_initialization(
        StableRNG(1),
        branching(jump=0.0),
        4.0,
        0;
        current_reference_age=6.0,
        growth_unit_ended=true,
    )
    @test boundary.physiological_age == 7.0
    @test boundary.reference_age == 6.0

    varied = sample_immediate_branch_initialization(
        StableRNG(1),
        branching(jump=-3.0, variation_count=2.0, variation_probability=1.0),
        4.0,
        0,
    )
    @test varied.physiological_age == 5.0
    @test varied.reference_age == 4.0

    @test_throws DomainError sample_immediate_branch_initialization(
        StableRNG(1),
        branching(jump=1.0, rhythm=-1.0),
        0.0,
        0,
    )
end
