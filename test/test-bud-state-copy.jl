@testmodule BudStateCopyFixtures begin
    using AMAPSim, Random, Distributions
    import MultiScaleTreeGraph as MTG
    import PlantSimEngine as PSE

    const MICROPLANT = joinpath(pkgdir(AMAPSim), "reference", "legacy", "cases",
                               "replay_microplant_survival.fpa")
    const VECTOR_FIELDS = (
        :legacy_branching_states,
        :immediate_markov_states,
        :immediate_markov_initial_probabilities,
        :immediate_markov_previous_positions,
        :immediate_markov_previous_zone_indices,
        :immediate_semimarkov_states,
        :delayed_markov_states,
    )

    function initial_state(::Type{T}=Float64) where {T<:Real}
        parameters = AMAPSim.read_parameters(MICROPLANT)
        state = AMAPSim._build_apical_bud_state(parameters, UInt64(91), T,
            AMAPSim.VigorState(0.0, 1.0, 4), 1.0)
        return (; parameters, state)
    end

    # Authored storage checkpoint: distinct values exercise every scalar field
    # as well as all mutable histories. It is not a simulated trajectory.
    function populated_state(::Type{T}=Float64) where {T<:Real}
        state = initial_state(T).state
        state.vigor = AMAPSim.VigorState(0.25, 1.5, 7)
        state.rhythm = 2.5
        state.previous_polycyclic = true
        state.growth_unit_index = 3
        state.maximum_growth_unit_count = 11
        state.maximum_reference_age = 12.5
        state.ended = true
        state.initial_dormancy = AMAPSim.InitialDormancy(2, 5, false, true)
        state.dormancy_growth_unit_delay_remaining = 2
        state.dormancy_test_delay_remaining = 5
        state.dormancy_test_index_within_growth_unit = 6
        state.dormancy_incremental_test_delay = true
        state.dormancy_complete = false
        state.pruning_reference_age = 1.25
        state.growth_unit_test_count = 13
        state.time_per_test = convert(T, 3//2)
        state.planned_cycle_count = 4
        state.cycle_index = 2
        state.test_index_within_growth_unit = 8
        state.test_index_within_cycle = 3
        state.test_count_on_axis = 19
        state.internode_count_within_growth_unit = 7
        state.internode_count_within_cycle = 2
        state.internode_count_on_axis = 17
        state.phytomer_count_within_zone = 4
        state.immediate_branching_order = 2
        state.legacy_branching_states = [AMAPSim.BranchingSiteUndefined,
            AMAPSim.BranchingSiteImmediate, AMAPSim.BranchingSiteDelayedType2]
        state.immediate_markov_states = Union{Nothing,Bool}[nothing, false, true]
        state.immediate_markov_initial_probabilities = Union{Nothing,Float64}[nothing, .25, .75]
        state.immediate_markov_previous_positions = Union{Nothing,Float64}[nothing, 1.0, 2.0]
        state.immediate_markov_previous_zone_indices = Union{Nothing,Int}[nothing, 1, 2]
        state.immediate_semimarkov_states = [AMAPSim.ImmediateSemiMarkovState(),
            AMAPSim.ImmediateSemiMarkovState(false, 2), AMAPSim.ImmediateSemiMarkovState(true, 3)]
        state.delayed_markov_states = Union{Nothing,AMAPSim.DelayedBranchState}[
            nothing, AMAPSim.DelayedUnbranched, AMAPSim.DelayedType2]
        state.neoformed_zone_started = true
        state.neoformed_test_count = 5
        state.growth_unit_node_id = UInt64(101)
        state.cycle_node_id = UInt64(103)
        state.zone_node_id = UInt64(107)
        state.cycle = AMAPSim.CycleInitialization(true, 4, 3, 2, 5.0, .3, .7)
        state.organ_symbol = :Leaf
        return state
    end

    field_values(state) = (; (name => getfield(state, name)
        for name in fieldnames(typeof(state)))...)
    scalar_words(rng) = begin
        probe = copy(rng)
        [rand(probe, UInt64) for _ in 1:8]
    end
    function caught(f)
        try
            f()
            return nothing
        catch error
            return error
        end
    end

    mutable struct PreformationStopRNG <: Random.AbstractRNG
        inner::Xoshiro
        attempted_binomials::Int
    end
    Base.copy(rng::PreformationStopRNG) =
        PreformationStopRNG(copy(rng.inner), rng.attempted_binomials)
    function Random.rand(rng::PreformationStopRNG, law::Binomial)
        rng.attempted_binomials += 1
        rand(rng.inner, law)
        throw(ArgumentError("authored preformation stop after candidate draw"))
    end
    Random.rand(::PreformationStopRNG) =
        throw(ArgumentError("unexpected raw draw before authored preformation stop"))

    function stochastic_preformation_parameters()
        parameters = AMAPSim.read_parameters(MICROPLANT)
        probability = parameters.axis.growth.first_cycle_preformed_elongation_probability
        lines = split(read(MICROPLANT, String), '\n'; keepempty=true)
        # The retained FPA is unchanged; only an authored in-memory probability
        # makes its first real cycle preparation request a nondegenerate draw.
        lines[probability.provenance.line] = "0 1 1 0.5"
        return AMAPSim.read_parameters(IOBuffer(join(lines, "\n"));
            source="<bud-state-copy-preformation-failure>")
    end
end

@testitem "Targeted bud copies retain every field and generic inline clock type" setup=[BudStateCopyFixtures] begin
    using .BudStateCopyFixtures: VECTOR_FIELDS, initial_state, populated_state, field_values

    for T in (Float64, Float32, Rational{Int})
        for original in (initial_state(T).state, populated_state(T))
            local reference = deepcopy(original)
            local candidate = AMAPSim._copy_apical_bud_state(original)
            @test candidate !== original
            @test typeof(candidate) === typeof(reference) === typeof(original)
            @test fieldnames(typeof(candidate)) == fieldnames(typeof(reference))
            for name in fieldnames(typeof(original))
                @test isequal(getfield(candidate, name), getfield(reference, name))
            end
            @test typeof(candidate.time_per_test) === T
            for name in VECTOR_FIELDS
                @test getfield(candidate, name) !== getfield(original, name)
            end
            @test candidate.vigor === original.vigor
            @test candidate.initial_dormancy === original.initial_dormancy
            @test candidate.cycle === original.cycle
        end
    end
end

@testitem "Bud candidate histories isolate mutations and preserve deliberate internal aliases" setup=[BudStateCopyFixtures] begin
    using .BudStateCopyFixtures: VECTOR_FIELDS, populated_state, field_values

    original = populated_state()
    before = deepcopy(original)
    candidate = AMAPSim._copy_apical_bud_state(original)
    replacements = (
        AMAPSim.BranchingSiteTraumatic,
        true,
        .875,
        9.0,
        3,
        AMAPSim.ImmediateSemiMarkovState(true, 11),
        AMAPSim.DelayedType1,
    )
    for (name, value) in zip(VECTOR_FIELDS, replacements)
        getfield(candidate, name)[1] = value
        @test !isequal(getfield(candidate, name), getfield(original, name))
        @test isequal(getfield(original, name), getfield(before, name))
    end
    candidate.vigor = AMAPSim.VigorState(4.0, 5.0, 0)
    candidate.initial_dormancy = nothing
    candidate.cycle = nothing
    candidate.growth_unit_index += 1
    @test isequal(field_values(original), field_values(before))

    # The public state constructor can receive the same Float64 history in
    # these two same-typed fields. deepcopy preserves that graph relationship.
    original.immediate_markov_previous_positions = original.immediate_markov_initial_probabilities
    aliased_reference = deepcopy(original)
    aliased_candidate = AMAPSim._copy_apical_bud_state(original)
    @test aliased_candidate.immediate_markov_initial_probabilities ===
          aliased_candidate.immediate_markov_previous_positions
    @test aliased_candidate.immediate_markov_initial_probabilities !==
          original.immediate_markov_initial_probabilities
    @test isequal(field_values(aliased_candidate), field_values(aliased_reference))
    aliased_candidate.immediate_markov_initial_probabilities[2] = .625
    @test aliased_candidate.immediate_markov_previous_positions[2] === .625
    @test original.immediate_markov_initial_probabilities[2] === .25
    @test original.immediate_markov_previous_positions[2] === .25
end

@testitem "Non-inline bud clock storage keeps the complete deepcopy fallback" setup=[BudStateCopyFixtures] begin
    using .BudStateCopyFixtures: VECTOR_FIELDS, populated_state, field_values

    original = populated_state(BigFloat)
    @test !isbitstype(typeof(original.time_per_test))
    original.immediate_markov_previous_positions = original.immediate_markov_initial_probabilities
    candidate = AMAPSim._copy_apical_bud_state(original)
    reference = deepcopy(original)
    @test typeof(candidate) === typeof(original)
    @test isequal(field_values(candidate), field_values(reference))
    @test candidate.time_per_test == original.time_per_test == BigFloat(1.5)
    @test candidate.time_per_test !== original.time_per_test
    @test candidate.immediate_markov_previous_positions ===
          candidate.immediate_markov_initial_probabilities
    for name in VECTOR_FIELDS
        @test getfield(candidate, name) !== getfield(original, name)
    end
    candidate.time_per_test += BigFloat(.25)
    candidate.immediate_markov_previous_positions[2] = .5
    @test original.time_per_test == BigFloat(1.5)
    @test original.immediate_markov_initial_probabilities[2] === .25
end

@testitem "Real cycle preparation agrees with the original deep candidate and copied RNG" setup=[BudStateCopyFixtures] begin
    using Random
    using .BudStateCopyFixtures: initial_state, field_values, scalar_words

    source = initial_state()
    original = source.state
    before = deepcopy(original)
    candidate = AMAPSim._copy_apical_bud_state(original)
    reference = deepcopy(original)
    candidate_rng, reference_rng = Xoshiro(73), Xoshiro(73)
    candidate_plan = AMAPSim._prepare_cycle!(candidate, candidate_rng, source.parameters)
    reference_plan = AMAPSim._prepare_cycle!(reference, reference_rng, source.parameters)
    @test isequal(candidate_plan, reference_plan)
    @test isequal(field_values(candidate), field_values(reference))
    @test scalar_words(candidate_rng) == scalar_words(reference_rng)
    @test candidate.growth_unit_index == candidate.cycle_index == 1
    @test candidate.cycle isa AMAPSim.CycleInitialization
    @test candidate.cycle.preformed_internode_count == 1
    @test isequal(field_values(original), field_values(before))
end

@testitem "Failed real preformation abandons the staged bud and RNG before materialization" setup=[BudStateCopyFixtures] begin
    using Random
    using .BudStateCopyFixtures: MTG, PSE, PreformationStopRNG,
        stochastic_preformation_parameters, field_values, scalar_words, caught

    parameters = stochastic_preformation_parameters()
    topology = AMAPSim.build_initial_topology(parameters)
    model = AMAPSim.build_model(topology; parameters, seed=19, development_increment=0.0,
        rng_factory=seed -> PreformationStopRNG(Xoshiro(seed), 0))
    status = PSE.model_status(model, topology.plant)
    bud_id = UInt64(MTG.node_id(topology.bud))
    original = status.bud_states[bud_id]
    before = deepcopy(original)
    retained_rng = status.rng
    rng_before = scalar_words(retained_rng.inner)
    pending = AMAPSim.peek_event(status.event_queue)
    events_before = copy(status.event_queue.events)
    topology_before = AMAPSim.snapshot_table(topology; attributes=:all)

    error = caught(() -> AMAPSim.advance_to!(model, 1; outputs=:none))
    @test error !== nothing
    @test error !== nothing && occursin("authored preformation stop after candidate draw", sprint(showerror, error))
    @test status.bud_states[bud_id] === original
    @test isequal(field_values(original), field_values(before))
    @test status.rng === retained_rng
    @test status.rng.attempted_binomials == 0
    @test scalar_words(status.rng.inner) == rng_before
    @test AMAPSim.peek_event(status.event_queue) === pending
    @test status.event_queue.events == events_before
    @test isempty(status.event_trace)
    @test isempty(status.development_sites)
    @test status.processed_events == 0
    @test status.development_time == 0.0
    # The injected failure is specifically before any materializer. This is
    # not a claim that arbitrary later MTG/PSE mutations are globally undone.
    @test isequal(AMAPSim.snapshot_table(topology; attributes=:all), topology_before)
end
