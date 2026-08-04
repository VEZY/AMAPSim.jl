@testitem "Immediate Markov branching preserves state probabilities" begin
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
end

@testitem "Immediate production windows retain legacy position offsets" begin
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

@testitem "Axillary whorls retain independently sampled slot identities" begin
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
