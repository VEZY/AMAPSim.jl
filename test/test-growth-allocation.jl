@testmodule GrowthAllocationFixtures begin
    using AMAPSim
    using AMAPSim.Modeling
    using MultiScaleTreeGraph
    using PlantSimEngine
    using Serialization: serialize

    include(joinpath(pkgdir(AMAPSim), "examples", "growth_demand", "run.jl"))
    const G = GrowthDemandExample.GrowthDemandModels
    const ORGANS = (
        Internode=(potential_dry_mass_g=0.02, construction_cost_gC_per_gDM=0.5),
        Leaf=(potential_dry_mass_g=0.01, construction_cost_gC_per_gDM=0.6),
    )

    plant(model) = only(model_objects(model; scale=:Plant))
    function rng_state(rng)
        buffer = IOBuffer()
        serialize(buffer, copy(rng))
        return take!(buffer)
    end
    fields(value) = (; (name => deepcopy(getfield(value, name))
        for name in fieldnames(typeof(value)))...)
    function plan_payload(plan)
        names=Tuple(propertynames(plan))
        return (names=names, types=map(name->typeof(getproperty(plan,name)),names),
            values=map(name->deepcopy(getproperty(plan,name)),names))
    end
    function queue_state(queue)
        return (
            events=sort!(collect(values(queue.events)); by=event_priority),
            next_event_id=queue.next_event_id,
            next_sequence=queue.next_sequence,
            process_ids=copy(queue.process_ids),
            next_process_id=queue.next_process_id,
            legacy_order=queue.legacy_order,
        )
    end
    function architecture_state(model, topology)
        status = plant(model).status
        return (
            topology=topology_signature(topology.scene),
            buds=Dict(id => fields(state) for (id, state) in status.bud_states),
            queue=queue_state(status.event_queue),
            trace=deepcopy(status.event_trace),
            sites=deepcopy(status.development_sites),
            processed=status.processed_events,
            last_event_id=status.last_event_id,
            rng=rng_state(status.rng),
        )
    end
    function carbon_state(status)
        return deepcopy((
            decisions=status.organ_allocation_decisions,
            remaining=status.remaining_carbon_gC,
            spent=status.spent_carbon_gC,
            credited=status.credited_carbon_supply_gC,
            history=status.allocation_history,
        ))
    end
    function carbon_balance(initial, status)
        return (
            supplied=initial + status.credited_carbon_supply_gC,
            accounted=status.remaining_carbon_gC + status.spent_carbon_gC,
            committed=sum((row.allocated_gC for row in status.allocation_history);
                init=zero(initial)),
            keys=[row.intent_key for row in status.allocation_history],
        )
    end
    function legacy(parameters, duration, steps; seed=7)
        topology = build_initial_topology(parameters)
        model = build_model(topology; parameters, seed, development_increment=duration)
        simulation = PlantSimEngine.run!(model; steps, outputs=:none)
        return (; model, topology, simulation)
    end
    function direct_status(allocator, intents; organs=ORGANS)
        demand = G.MassConstructionDemand(; organs)
        status = Status(;
            growth_intents=collect(intents),
            realized_growth_intents=eltype(intents)[],
            current_demand_gC=PlantSimEngine.outputs_(demand).current_demand_gC,
            demand_history=NamedTuple[],
            PlantSimEngine.outputs_(allocator)...,
        )
        PlantSimEngine.run!(demand, status, nothing, nothing, nothing)
        return status
    end
    intent(::Type{T}, symbol=:Internode, index=1) where {T} = AMAPSim.GrowthIntent(
        ObjectId(:allocation_plant), UInt64(7), AMAPSim.EventID(UInt64(9)),
        1, symbol, index, T(0.5),
    )

    PlantSimEngine.@process "invalid_growth_allocation_test" verbose=false
    struct InvalidDecision <: AbstractInvalid_Growth_Allocation_TestModel
        mode::Symbol
    end
    PlantSimEngine.inputs_(::InvalidDecision) = (growth_intents=Required(AbstractVector),)
    PlantSimEngine.outputs_(::InvalidDecision) = (organ_allocation_decisions=NamedTuple[],)
    PlantSimEngine.variable_contracts_(::InvalidDecision) = (
        growth_intents=AMAPSim.GROWTH_INTENT_CONTRACT,
        organ_allocation_decisions=G.ORGAN_ALLOCATION_DECISION_CONTRACT,
    )
    function PlantSimEngine.run!(model::InvalidDecision, status, environment,
                                 constants=nothing, context=nothing)
        if isempty(status.growth_intents)
            empty!(status.organ_allocation_decisions)
            return nothing
        end
        key = AMAPSim.growth_intent_key(only(status.growth_intents))
        decision = (intent_key=key, realized=true, allocated_gC=0.01)
        status.organ_allocation_decisions = if model.mode === :missing
            NamedTuple[]
        elseif model.mode === :unknown
            [(intent_key=merge(key, (organ_index=key.organ_index + 1,)),
              realized=true, allocated_gC=0.01)]
        elseif model.mode === :nonboolean
            [(intent_key=key, realized=1, allocated_gC=0.01)]
        elseif model.mode === :negative
            [(intent_key=key, realized=true, allocated_gC=-0.01)]
        elseif model.mode === :nonfinite
            [(intent_key=key, realized=true, allocated_gC=Inf)]
        elseif model.mode === :refused_spend
            [(intent_key=key, realized=false, allocated_gC=0.01)]
        else
            [decision, decision]
        end
        return nothing
    end
end

@testitem "Carbon supply is credited on steps without due growth" setup=[
    GrowthAllocationFixtures,
] begin
    using PlantSimEngine
    F = GrowthAllocationFixtures
    cumulative_supply = [0.125, 0.125, 0.25]
    initial_reserve = 0.25
    setup = F.GrowthDemandExample.scenario(rate_per_second=0.1, organs=F.ORGANS,
        duration_seconds=fill(1.0, 3), initial_reserve_gC=initial_reserve,
        cumulative_carbon_supply_gC=cumulative_supply)
    before = F.architecture_state(setup.model, setup.topology)
    simulation = PlantSimEngine.run!(setup.model; steps=1, outputs=:none)
    for step in eachindex(cumulative_supply)
        step > 1 && PlantSimEngine.continue!(simulation; steps=1)
        status = F.plant(setup.model).status
        @test status.development_time ≈ 0.1 * step
        @test isequal(F.architecture_state(setup.model, setup.topology), before)
        @test status.credited_carbon_supply_gC == cumulative_supply[step]
        @test status.remaining_carbon_gC == initial_reserve + cumulative_supply[step]
        @test iszero(status.spent_carbon_gC)
        @test isempty(status.demand_history)
        @test isempty(status.allocation_history)
        @test isempty(status.organ_allocation_decisions)
        @test isempty(status.growth_intents) && isempty(status.realized_growth_intents)
        balance = F.carbon_balance(initial_reserve, status)
        @test balance.supplied == balance.accounted
        @test iszero(balance.committed)
    end
end

@testitem "Whole-organ allocation quotes separately and settles each organ only once" setup=[
    GrowthAllocationFixtures,
] begin
    using PlantSimEngine
    F = GrowthAllocationFixtures
    G = F.G
    for T in (Float32, Float64)
        stem, leaf = F.intent(T), F.intent(T, :Leaf)
        allocator = G.CarbonReserveAllocation(initial_reserve_gC=T(0.011))
        organs = (
            Internode=(potential_dry_mass_g=T(0.02), construction_cost_gC_per_gDM=T(0.5)),
            Leaf=(potential_dry_mass_g=T(0.01), construction_cost_gC_per_gDM=T(0.6)),
        )
        status = F.direct_status(allocator, [stem, leaf, stem]; organs)
        environment = (cumulative_carbon_supply_gC=zero(T),)
        PlantSimEngine.run!(allocator, status, environment, nothing, nothing)
        decisions = status.organ_allocation_decisions
        @test length(decisions) == 2
        @test decisions[1].intent_key == AMAPSim.growth_intent_key(stem)
        @test decisions[1].realized && decisions[1].allocated_gC === T(0.01)
        @test decisions[2].intent_key == AMAPSim.growth_intent_key(leaf)
        @test !decisions[2].realized && decisions[2].allocated_gC === zero(T)
        @test status.spent_carbon_gC === zero(T)
        @test status.remaining_carbon_gC === T(0.011)
        @test isempty(status.allocation_history)

        empty!(status.growth_intents)
        status.realized_growth_intents = [stem, stem]
        PlantSimEngine.run!(allocator, status, environment, nothing, nothing)
        @test status.spent_carbon_gC === T(0.01)
        @test status.remaining_carbon_gC ≈ T(0.001)
        @test length(status.allocation_history) == 1
        @test only(status.allocation_history).intent_key == AMAPSim.growth_intent_key(stem)
        @test only(status.allocation_history).organ_symbol === :Internode
        @test isempty(status.organ_allocation_decisions)
        settled = F.carbon_state(status)
        PlantSimEngine.run!(allocator, status, environment, nothing, nothing)
        @test isequal(F.carbon_state(status), settled)

        empty!(status.realized_growth_intents)
        status.growth_intents = [leaf]
        environment = (cumulative_carbon_supply_gC=T(0.01),)
        PlantSimEngine.run!(allocator, status, environment, nothing, nothing)
        @test only(status.organ_allocation_decisions).realized
        @test only(status.organ_allocation_decisions).allocated_gC ≈ T(0.006)
        @test status.spent_carbon_gC === T(0.01) # Quote is not a debit.
        quoted_state = F.carbon_state(status)
        PlantSimEngine.run!(allocator, status, environment, nothing, nothing)
        @test isequal(F.carbon_state(status), quoted_state) # Cumulative supply is not credited twice.
        empty!(status.growth_intents)
        status.realized_growth_intents = [leaf]
        PlantSimEngine.run!(allocator, status, environment, nothing, nothing)
        @test length(status.allocation_history) == 2
        @test status.spent_carbon_gC ≈ T(0.016)
        @test status.spent_carbon_gC isa T
        @test status.remaining_carbon_gC isa T
        balance = F.carbon_balance(allocator.initial_reserve_gC, status)
        @test balance.supplied ≈ balance.accounted
        @test balance.committed == status.spent_carbon_gC
        @test length(unique(balance.keys)) == length(balance.keys)
        @test zero(T) <= status.spent_carbon_gC <= balance.supplied
        @test variable_contracts(allocator).growth_intents == AMAPSim.GROWTH_INTENT_CONTRACT
        @test variable_contracts(allocator).realized_growth_intents == AMAPSim.GROWTH_INTENT_CONTRACT
        @test variable_contracts(allocator).remaining_carbon_gC.unit === :g_carbon

        # Input priority never lets one unaffordable organ block a cheaper one.
        independent = G.CarbonReserveAllocation(initial_reserve_gC=T(0.007))
        independent_status = F.direct_status(independent, [stem, leaf]; organs)
        PlantSimEngine.run!(independent, independent_status,
            (cumulative_carbon_supply_gC=zero(T),), nothing, nothing)
        decisions = independent_status.organ_allocation_decisions
        @test decisions[1].intent_key == AMAPSim.growth_intent_key(stem)
        @test !decisions[1].realized && iszero(decisions[1].allocated_gC)
        @test decisions[2].intent_key == AMAPSim.growth_intent_key(leaf)
        @test decisions[2].realized && decisions[2].allocated_gC ≈ T(0.006)
        empty!(independent_status.growth_intents)
        independent_status.realized_growth_intents = [leaf]
        PlantSimEngine.run!(independent, independent_status,
            (cumulative_carbon_supply_gC=zero(T),), nothing, nothing)
        @test only(independent_status.allocation_history).organ_symbol === :Leaf
        @test independent_status.spent_carbon_gC ≈ T(0.006)
        @test independent_status.remaining_carbon_gC ≈ T(0.001)
        balance = F.carbon_balance(independent.initial_reserve_gC, independent_status)
        @test balance.supplied ≈ balance.accounted
        @test balance.committed == independent_status.spent_carbon_gC
    end
end

@testitem "Allocation rejects inconsistent carbon and quotes without partial publication" setup=[
    GrowthAllocationFixtures,
] begin
    using PlantSimEngine
    F = GrowthAllocationFixtures
    G = F.G
    for invalid in (true, "1", Inf, NaN)
        @test_throws ArgumentError G.CarbonReserveAllocation(initial_reserve_gC=invalid)
    end
    @test_throws DomainError G.CarbonReserveAllocation(initial_reserve_gC=-1.0)
    allocator = G.CarbonReserveAllocation(initial_reserve_gC=1.0)
    stem = F.intent(Float64)
    function pristine()
        F.direct_status(allocator, [stem])
    end
    for invalid in (true, "1", Inf, NaN)
        status = pristine()
        before = F.carbon_state(status)
        @test_throws ArgumentError PlantSimEngine.run!(allocator, status,
            (cumulative_carbon_supply_gC=invalid,), nothing, nothing)
        @test isequal(F.carbon_state(status), before)
    end
    status = pristine()
    @test_throws DomainError PlantSimEngine.run!(allocator, status,
        (cumulative_carbon_supply_gC=-0.1,), nothing, nothing)
    PlantSimEngine.run!(allocator, status, (cumulative_carbon_supply_gC=0.5,), nothing, nothing)
    before = F.carbon_state(status)
    @test_throws ArgumentError PlantSimEngine.run!(allocator, status,
        (cumulative_carbon_supply_gC=0.4,), nothing, nothing)
    @test isequal(F.carbon_state(status), before)

    status = pristine()
    empty!(status.demand_history)
    before = F.carbon_state(status)
    @test_throws ArgumentError PlantSimEngine.run!(allocator, status,
        (cumulative_carbon_supply_gC=0.0,), nothing, nothing)
    @test isequal(F.carbon_state(status), before)

    status = pristine()
    empty!(status.growth_intents)
    status.realized_growth_intents = [stem]
    before = F.carbon_state(status)
    @test_throws ArgumentError PlantSimEngine.run!(allocator, status,
        (cumulative_carbon_supply_gC=0.0,), nothing, nothing)
    @test isequal(F.carbon_state(status), before)

    status = pristine()
    PlantSimEngine.run!(allocator, status, (cumulative_carbon_supply_gC=0.0,), nothing, nothing)
    empty!(status.growth_intents)
    status.realized_growth_intents = [stem]
    PlantSimEngine.run!(allocator, status, (cumulative_carbon_supply_gC=0.0,), nothing, nothing)
    status.demand_history = [merge(only(status.demand_history), (demand_gC=0.02,))]
    before = F.carbon_state(status)
    @test_throws ArgumentError PlantSimEngine.run!(allocator, status,
        (cumulative_carbon_supply_gC=0.0,), nothing, nothing)
    @test isequal(F.carbon_state(status), before)

    # An explicit free organ still realizes and records exactly one zero debit.
    free = G.CarbonReserveAllocation(initial_reserve_gC=0.0f0)
    status = F.direct_status(free, [F.intent(Float32)]; organs=(
        Internode=(potential_dry_mass_g=0.0f0, construction_cost_gC_per_gDM=0.5f0),))
    PlantSimEngine.run!(free, status, (cumulative_carbon_supply_gC=0.0f0,), nothing, nothing)
    @test only(status.organ_allocation_decisions).realized
    status.realized_growth_intents = copy(status.growth_intents)
    empty!(status.growth_intents)
    PlantSimEngine.run!(free, status, (cumulative_carbon_supply_gC=0.0f0,), nothing, nothing)
    @test status.spent_carbon_gC === status.remaining_carbon_gC === 0.0f0
    @test only(status.allocation_history).allocated_gC === 0.0f0
end

@testitem "Abundant organ allocation preserves complete architecture and RNG state" setup=[
    GrowthAllocationFixtures, BotanicalArchitectureFixtures,
] begin
    using AMAPSim.Modeling
    using PlantSimEngine
    F = GrowthAllocationFixtures
    E = F.GrowthDemandExample
    stochastic = BotanicalArchitectureFixtures.with_organ_symbol(
        BotanicalArchitectureFixtures.parameters(
            lateral_nature=0.0, axillary_count=2.0, axillary_probability=0.5,
            immediate_branched_state_probability=0.0, maximum_branching_order=1.0,
        ), :Leaf,
    )
    for (parameters, duration, steps, seed) in (
        (nothing, 0.5, 4, 7),
        (E.mixed_parameters(), 1.0, 3, 7),
        (stochastic, 0.5, 4, 61),
    )
        baseline = E.scenario(; parameters, rate_per_second=1.0,
            duration_seconds=fill(duration, steps), organs=F.ORGANS, seed)
        funded = E.scenario(; parameters, rate_per_second=1.0,
            duration_seconds=fill(duration, steps), organs=F.ORGANS, seed,
            initial_reserve_gC=10.0)
        initial_rng = F.rng_state(F.plant(funded.model).status.rng)
        reference = PlantSimEngine.run!(baseline.model; steps=1, outputs=:none)
        simulation = PlantSimEngine.run!(funded.model; steps=1, outputs=:none)
        for step in 1:steps
            if step > 1
                PlantSimEngine.continue!(reference; steps=1)
                PlantSimEngine.continue!(simulation; steps=1)
            end
            status = F.plant(funded.model).status
            @test isequal(F.architecture_state(funded.model, funded.topology),
                F.architecture_state(baseline.model, baseline.topology))
            @test isempty(status.growth_intents)
            @test isempty(status.realized_growth_intents)
            balance = F.carbon_balance(10.0, status)
            @test balance.supplied ≈ balance.accounted
            @test balance.committed == status.spent_carbon_gC
            @test length(unique(balance.keys)) == length(balance.keys)
            @test zero(status.spent_carbon_gC) <= status.spent_carbon_gC <= balance.supplied
            @test status.spent_carbon_gC ≈ sum((row.demand_gC for row in status.demand_history); init=0.0)
        end
        if parameters === stochastic
            @test F.rng_state(F.plant(funded.model).status.rng) != initial_rng
        end
        # Compare also to the original architecture without either coupling model.
        parsed = parameters === nothing ? AMAPSim.read_parameters(joinpath(pkgdir(AMAPSim),
            "test", "fixtures", "reference", "synthetic_unbranched_stage1", "input", "synthetic.fpa")) : parameters
        legacy = F.legacy(parsed, duration, steps; seed)
        @test isequal(F.architecture_state(funded.model, funded.topology),
            F.architecture_state(legacy.model, legacy.topology))
    end
end

@testitem "Repeated deferred intentions retain identity without resampling or spending" setup=[
    GrowthAllocationFixtures,
] begin
    using AMAPSim.Modeling
    using PlantSimEngine
    F = GrowthAllocationFixtures
    E = F.GrowthDemandExample
    for (parameters, duration) in ((nothing, 0.5), (E.mixed_parameters(), 1.0))
        setup = E.scenario(; parameters, rate_per_second=1.0, organs=F.ORGANS,
            duration_seconds=fill(duration, 3), initial_reserve_gC=0.0,
            cumulative_carbon_supply_gC=[0.0, 0.0, 1.0])
        status = F.plant(setup.model).status
        before = F.architecture_state(setup.model, setup.topology)
        event = peek_event(status.event_queue)
        simulation = PlantSimEngine.run!(setup.model; steps=1, outputs=:none)
        status = F.plant(setup.model).status
        first_key = only(status.demand_history).intent_key
        prepared = F.architecture_state(setup.model, setup.topology)
        # Preparing the first intention may reserve its apical random draws.
        # Public architecture remains unchanged; subsequent refusals reuse it.
        for property in (:topology, :buds, :queue, :trace, :sites, :processed, :last_event_id)
            @test isequal(getproperty(prepared, property), getproperty(before, property))
        end
        for step in 1:2
            step > 1 && PlantSimEngine.continue!(simulation; steps=1)
            @test isequal(F.architecture_state(setup.model, setup.topology), prepared)
            @test peek_event(status.event_queue).id == event.id
            @test only(status.demand_history).intent_key == first_key
            @test length(status.demand_history) == 1
            @test isempty(status.allocation_history)
            @test status.remaining_carbon_gC == status.spent_carbon_gC == 0.0
            @test status.credited_carbon_supply_gC == 0.0
            @test status.development_time == step * duration
            @test isempty(status.growth_intents) && isempty(status.realized_growth_intents)
            decision = only(status.organ_allocation_decisions)
            @test decision.intent_key == first_key
            @test !decision.realized && iszero(decision.allocated_gC)
            balance = F.carbon_balance(0.0, status)
            @test balance.supplied == balance.accounted == balance.committed == 0.0
        end
        PlantSimEngine.continue!(simulation; steps=1)
        abundant = E.run_demo(; parameters, rate_per_second=1.0, organs=F.ORGANS,
            duration_seconds=fill(duration, 3), initial_reserve_gC=1.0)
        # These two deterministic cases have no other existing bud progressing
        # during refusal. This equality is not a claim for stochastic reordering.
        @test isequal(F.architecture_state(setup.model, setup.topology),
            F.architecture_state(abundant.model, abundant.topology))
        @test isequal(status.demand_history, F.plant(abundant.model).status.demand_history)
        @test isequal(status.allocation_history, F.plant(abundant.model).status.allocation_history)
        @test count(row -> row.intent_key == first_key, status.allocation_history) == 1
        balance = F.carbon_balance(0.0, status)
        @test balance.supplied ≈ balance.accounted
        @test balance.committed == status.spent_carbon_gC
        @test length(unique(balance.keys)) == length(balance.keys)
        @test status.spent_carbon_gC <= 1.0
    end
end

@testitem "An expensive deferred organ does not block another existing bud's cheaper organ" setup=[
    GrowthAllocationFixtures, BotanicalArchitectureFixtures,
] begin
    using AMAPSim.Modeling
    using PlantSimEngine
    F = GrowthAllocationFixtures
    E = F.GrowthDemandExample
    parameters = BotanicalArchitectureFixtures.with_organ_symbol(
        BotanicalArchitectureFixtures.parameters(
            survival_probability=0.999,
            lateral_nature=0.0, axillary_count=1.0, axillary_probability=1.0,
            immediate_branched_state_probability=0.0, maximum_branching_order=1.0,
        ), :Leaf,
    )
    # Exact binary coefficients keep the affordability boundary unambiguous.
    organs = (
        Internode=(potential_dry_mass_g=0.5, construction_cost_gC_per_gDM=0.5),
        Leaf=(potential_dry_mass_g=0.25, construction_cost_gC_per_gDM=0.5),
    )
    setup = E.scenario(; parameters, rate_per_second=1.0, organs,
        duration_seconds=fill(0.5, 4), initial_reserve_gC=0.375, seed=61,
        cumulative_carbon_supply_gC=[0.0, 0.0, 0.0, 1.0])
    simulation = PlantSimEngine.run!(setup.model; steps=1, outputs=:none)
    status = F.plant(setup.model).status
    @test length(status.allocation_history) == 1
    @test only(status.allocation_history).organ_symbol === :Internode
    @test status.spent_carbon_gC == 0.25
    @test status.remaining_carbon_gC == 0.125
    expensive = only(event for event in values(status.event_queue.events)
        if event.time == 1.0 && status.bud_states[event.bud_id].organ_symbol === :Internode)
    cheap = only(event for event in values(status.event_queue.events)
        if event.time == 1.0 && status.bud_states[event.bud_id].organ_symbol === :Leaf)
    @test expensive.time == cheap.time == 1.0
    # Deliberately make the unaffordable organ the queue head. A plant-wide
    # freeze would prevent the existing lateral bud from growing in this step.
    reschedule_event!(status.event_queue, expensive.id, expensive.time;
        legacy_priority=1_000_000)
    @test peek_event(status.event_queue).id == expensive.id
    PlantSimEngine.continue!(simulation; steps=1)
    @test length(model_objects(setup.model; scale=:Leaf)) == 1
    @test length(status.allocation_history) == 2
    @test length(status.demand_history) == 3
    @test haskey(status.event_queue, expensive.id)
    @test !haskey(status.event_queue, cheap.id)
    @test status.spent_carbon_gC == 0.375
    @test iszero(status.remaining_carbon_gC)
    refused = only(row for row in status.demand_history
        if row.intent_key.event_id == expensive.id.value)
    funded_leaf = only(row for row in status.allocation_history if row.organ_symbol === :Leaf)
    @test funded_leaf.intent_key.event_id == cheap.id.value
    @test funded_leaf.allocated_gC == 0.125
    @test all(row -> row.intent_key != refused.intent_key, status.allocation_history)
    cached = status.pending_growth_plans[expensive.id]
    held_plan = cached.plan
    held_payload = F.plan_payload(held_plan)
    shared_rng_after_other_bud = F.rng_state(status.rng)
    @test cached.rng_committed
    @test shared_rng_after_other_bud != F.rng_state(cached.candidate_rng)
    # Postpone the other real bud's future event through the scheduler API.
    # The already-refused event keeps its exact original time and payload.
    for event in collect(values(status.event_queue.events))
        event.id == expensive.id && continue
        event.time <= 2.0 || continue
        @test !haskey(status.pending_growth_plans,event.id)
        reschedule_event!(status.event_queue,event.id,2.5)
    end
    # The next refusal occurs with no intervening other-bud event; it must
    # preserve the stream already advanced by that bud in the previous step.
    PlantSimEngine.continue!(simulation; steps=1)
    retry = status.pending_growth_plans[expensive.id]
    @test retry.plan === held_plan
    @test isequal(F.plan_payload(retry.plan), held_payload)
    @test retry.plan.immediate_branches === held_plan.immediate_branches
    @test retry.plan.floating_cleanup_lateral_indices === held_plan.floating_cleanup_lateral_indices
    @test F.rng_state(status.rng) == shared_rng_after_other_bud
    balance = F.carbon_balance(0.375, status)
    @test balance.supplied == balance.accounted
    @test balance.committed == status.spent_carbon_gC
    PlantSimEngine.continue!(simulation; steps=1)
    @test count(row -> row.intent_key == refused.intent_key, status.allocation_history) == 1
    @test !haskey(status.event_queue, expensive.id)
    @test !haskey(status.pending_growth_plans, expensive.id)
    @test isequal(F.plan_payload(held_plan), held_payload)
    @test F.rng_state(status.rng) != F.rng_state(cached.candidate_rng)
    balance = F.carbon_balance(0.375, status)
    @test balance.supplied ≈ balance.accounted
    @test balance.committed == status.spent_carbon_gC
    @test length(unique(balance.keys)) == length(balance.keys)
    @test status.remaining_carbon_gC >= 0
end

@testitem "A stochastic apical plan is sampled once across repeated funding refusals" setup=[
    GrowthAllocationFixtures, BotanicalArchitectureFixtures,
] begin
    using PlantSimEngine
    F = GrowthAllocationFixtures
    E = F.GrowthDemandExample
    parameters = BotanicalArchitectureFixtures.with_organ_symbol(
        BotanicalArchitectureFixtures.parameters(
            survival_probability=0.999, lateral_nature=0.0, axillary_count=2.0,
            axillary_probability=0.5, immediate_branched_state_probability=0.0,
            maximum_branching_order=1.0,
        ), :Leaf,
    )
    setup = E.scenario(; parameters, rate_per_second=1.0, organs=F.ORGANS, seed=61,
        duration_seconds=fill(0.5, 3), initial_reserve_gC=0.0,
        cumulative_carbon_supply_gC=[0.0, 0.0, 1.0])
    status = F.plant(setup.model).status
    initial_rng = F.rng_state(status.rng)
    simulation = PlantSimEngine.run!(setup.model; steps=1, outputs=:none)
    status = F.plant(setup.model).status
    prepared = F.architecture_state(setup.model, setup.topology)
    cached = only(values(status.pending_growth_plans))
    original_plan = cached.plan
    original_payload = F.plan_payload(original_plan)
    original_candidate_rng = F.rng_state(cached.candidate_rng)
    @test length(original_payload.names) == 28
    @test original_plan isa F.AMAPSim.ApicalPlan
    @test cached.rng_committed
    key = only(status.demand_history).intent_key
    @test prepared.rng != initial_rng
    @test isempty(status.allocation_history)
    @test iszero(status.spent_carbon_gC)
    PlantSimEngine.continue!(simulation; steps=1)
    @test isequal(F.architecture_state(setup.model, setup.topology), prepared)
    retry = only(values(status.pending_growth_plans))
    @test retry.plan === original_plan
    @test isequal(F.plan_payload(retry.plan), original_payload)
    @test retry.plan.immediate_branches === original_plan.immediate_branches
    @test retry.plan.floating_cleanup_lateral_indices === original_plan.floating_cleanup_lateral_indices
    @test F.rng_state(retry.candidate_rng) == original_candidate_rng
    @test only(status.demand_history).intent_key == key
    @test isempty(status.allocation_history)
    @test iszero(status.spent_carbon_gC)
    PlantSimEngine.continue!(simulation; steps=1)
    @test count(row -> row.intent_key == key, status.allocation_history) == 1
    @test !isempty(status.event_trace)
    @test !haskey(status.pending_growth_plans, F.AMAPSim.EventID(key.event_id))
    @test isequal(F.plan_payload(original_plan), original_payload)
    balance = F.carbon_balance(0.0, status)
    @test balance.supplied ≈ balance.accounted
    @test balance.committed == status.spent_carbon_gC
    @test length(unique(balance.keys)) == length(balance.keys)
    @test zero(status.spent_carbon_gC) <= status.spent_carbon_gC <= balance.supplied
    # Limited growth can reorder other buds and their downstream random draws.
    # Abundant equality is tested separately; no limited-vs-legacy equality is inferred.
end

@testitem "Changing the time of a prepared intention cannot reuse its cached plan" setup=[
    GrowthAllocationFixtures,
] begin
    using AMAPSim.Modeling
    using PlantSimEngine
    F = GrowthAllocationFixtures
    setup = F.GrowthDemandExample.scenario(rate_per_second=1.0, organs=F.ORGANS,
        duration_seconds=[0.5, 0.5], initial_reserve_gC=0.0)
    status = F.plant(setup.model).status
    simulation = PlantSimEngine.run!(setup.model; steps=1, outputs=:none)
    status = F.plant(setup.model).status
    head = peek_event(status.event_queue)
    @test head.time == 0.5
    @test only(status.demand_history).intent_key.event_id == head.id.value
    reschedule_event!(status.event_queue, head.id, 1.0)
    prepared = F.architecture_state(setup.model, setup.topology)
    quoted = deepcopy(status.demand_history)
    @test_throws ArgumentError PlantSimEngine.continue!(simulation; steps=1)
    @test isequal(F.architecture_state(setup.model, setup.topology), prepared)
    @test isequal(status.demand_history, quoted)
    @test isempty(status.allocation_history)
    @test iszero(status.spent_carbon_gC) && iszero(status.credited_carbon_supply_gC)
    @test isempty(status.growth_intents) && isempty(status.realized_growth_intents)
end

@testitem "Malformed organ decisions cannot create organs or consume their events" setup=[
    GrowthAllocationFixtures,
] begin
    using AMAPSim.Modeling
    using PlantSimEngine
    F = GrowthAllocationFixtures
    parameters = AMAPSim.read_parameters(joinpath(pkgdir(AMAPSim), "test", "fixtures",
        "reference", "synthetic_unbranched_stage1", "input", "synthetic.fpa"))
    for mode in (:missing, :unknown, :duplicate, :nonboolean, :negative, :nonfinite, :refused_spend)
        topology = build_initial_topology(parameters)
        model = build_model(topology; parameters, seed=7, development_increment=0.5,
            growth_allocation_call=One(within=Self(), application=:invalid_allocation),
            applications=(ModelSpec(F.InvalidDecision(mode);
                name=:invalid_allocation, on=Many(scale=:Plant),
                inputs=(growth_intents=One(within=Self(),
                    application=:architecture_development, var=:growth_intents),)),))
        status = F.plant(model).status
        before = F.architecture_state(model, topology)
        @test_throws ArgumentError PlantSimEngine.run!(model; steps=1, outputs=:none)
        status = F.plant(model).status
        @test isequal(F.architecture_state(model, topology), before)
        @test isempty(status.growth_intents) && isempty(status.realized_growth_intents)
    end
end
