@testmodule GrowthIntentFixtures begin
    using AMAPSim
    using AMAPSim.Modeling
    using MultiScaleTreeGraph
    using PlantSimEngine
    using Random

    include(joinpath(pkgdir(AMAPSim), "examples", "growth_demand", "models.jl"))

    parameters() = read_parameters(joinpath(
        pkgdir(AMAPSim), "test", "fixtures", "reference",
        "synthetic_unbranched_stage1", "input", "synthetic.fpa",
    ))

    plant(model) = only(model_objects(model; scale=:Plant))
    queued(status) = sort!(collect(values(status.event_queue.events)); by=event_priority)
    rng_probe(status) = rand(copy(status.rng), 16)
    attribute_snapshot(root) = [
        (id=node_id(node), attributes=deepcopy(Dict(pairs(node_attributes(node)))))
        for node in traverse(root, identity)
    ]

    PlantSimEngine.@process "growth_intent_test_observer" verbose=false

    struct IntentObserver <: AbstractGrowth_Intent_Test_ObserverModel
        fail::Bool
    end
    IntentObserver() = IntentObserver(false)
    PlantSimEngine.inputs_(::IntentObserver) = (growth_intents=Required(AbstractVector),)
    PlantSimEngine.outputs_(::IntentObserver) = (intent_observations=NamedTuple[],)
    PlantSimEngine.variable_contracts_(::IntentObserver) = (
        growth_intents=AMAPSim.GROWTH_INTENT_CONTRACT,
    )

    function PlantSimEngine.run!(model::IntentObserver, status, environment,
                                 constants=nothing, context=nothing)
        runtime = runtime_model(context)
        owner = source_node(context)
        owner_status = plant(runtime).status
        intent = only(status.growth_intents)
        topology_before = topology_signature(owner)
        attributes_before = attribute_snapshot(owner)
        queue_before = queued(owner_status)
        rng_before = rng_probe(owner_status)
        key = AMAPSim.growth_intent_key(intent)
        demand = GrowthDemandModels.construction_carbon_demand(0.02, 0.5)
        repeated_demand = GrowthDemandModels.construction_carbon_demand(0.02, 0.5)
        phytomers = model_objects(runtime; scale=:Phytomer)
        organs = model_objects(runtime; scale=:Internode)
        observation = (
            intent=intent,
            key=key,
            expected_plant_id=object_id(runtime, owner),
            existing_phytomer_count=length(phytomers),
            existing_organ_count=length(organs),
            pending_event_id=peek_event(owner_status.event_queue).id,
            bud_exists=symbol(source_node(runtime, Int(intent.bud_id))) === :Bud,
            proposed_rank_absent=all(phytomers) do object
                source_node(runtime, object)[:AxisPhytomerIndex] != intent.phytomer_rank
            end,
            demand=demand,
            repeated_demand=repeated_demand,
            topology_unchanged=topology_signature(owner) == topology_before,
            attributes_unchanged=isequal(attribute_snapshot(owner), attributes_before),
            queue_unchanged=isequal(queued(owner_status), queue_before),
            rng_unchanged=rng_probe(owner_status) == rng_before,
        )
        model.fail && throw(ArgumentError("intent observer deliberately failed"))
        push!(status.intent_observations, observation)
        return nothing
    end

    function demand_application(model=IntentObserver())
        return ModelSpec(model; name=:growth_demand, on=Many(scale=:Plant),
            inputs=(growth_intents=One(within=Self(),
                application=:architecture_development, var=:growth_intents),))
    end

    const BEFORE_CALLS = (growth_demand=One(within=Self(), application=:growth_demand),)

    function scenario(; observed=false, observer=IntentObserver(), kwargs...)
        parsed = parameters()
        topology = build_initial_topology(parsed)
        options = observed ? (
            applications=(demand_application(observer),),
            before_growth_calls=BEFORE_CALLS,
        ) : NamedTuple()
        model = build_model(topology; development_increment=0.25,
            parameters=parsed, seed=7, options..., kwargs...)
        return (; topology, model, plant=plant(model))
    end
end

@testitem "The growth demand example preserves numeric types and physical subdivision" begin
    using PlantSimEngine, Random
    using AMAPSim.Modeling: topology_signature
    include(joinpath(pkgdir(AMAPSim), "examples", "growth_demand", "run.jl"))
    for T in (Float32, Float64)
        kwargs = (
            rate_per_second=T(0.5), potential_dry_mass_g=T(0.02),
            construction_cost_gC_per_gDM=T(0.5),
        )
        small = GrowthDemandExample.run_demo(; kwargs..., duration_seconds=fill(T(0.5), 4))
        large = GrowthDemandExample.run_demo(; kwargs..., duration_seconds=T[2])
        small_status = only(model_objects(small.model; scale=:Plant)).status
        large_status = only(model_objects(large.model; scale=:Plant)).status
        @test small_status.development_time === one(T)
        @test small.total_demand_gC isa T
        @test small.total_demand_gC ≈ T(0.02)
        @test small.physical_event_seconds == T[1, 2]
        @test length(small.history) == 2
        @test small.history == large.history
        @test small.physical_event_seconds == large.physical_event_seconds
        @test isequal(small_status.event_trace, large_status.event_trace)
        @test topology_signature(small.topology.scene) == topology_signature(large.topology.scene)
        @test rand(copy(small_status.rng), 16) == rand(copy(large_status.rng), 16)
        @test_throws ArgumentError GrowthDemandExample.scenario(;
            kwargs..., duration_seconds=T[0.5, 1.0],
        )
        @test_throws DomainError GrowthDemandExample.scenario(;
            kwargs..., duration_seconds=T[0],
        )
    end
end

@testitem "Apical intentions reach a declared model before organ creation" setup=[GrowthIntentFixtures] begin
    using AMAPSim.Modeling
    using MultiScaleTreeGraph
    using PlantSimEngine
    F = GrowthIntentFixtures
    reference = F.scenario()
    observed = F.scenario(observed=true)
    compiled = Advanced.refresh_bindings!(observed.model)
    call = only(Diagnostics.explain_calls(compiled))
    @test call.call === :growth_demand
    @test call.callee_application_ids == [:growth_demand]
    schedule = Dict(row.application_id => row for row in Diagnostics.explain_schedule(compiled))
    @test schedule[:growth_demand].manual_call_only
    @test !schedule[:architecture_development].manual_call_only

    reference_simulation = advance_by!(reference.model, 0.25; outputs=:none)
    observed_simulation = advance_by!(observed.model, 0.25; outputs=:none)
    @test isempty(observed.plant.status.intent_observations)
    for increment in (0.25, 0.5)
        advance_by!(reference_simulation, increment)
        advance_by!(observed_simulation, increment)
        @test isempty(observed.plant.status.growth_intents)
        @test isequal(observed.plant.status.event_trace, reference.plant.status.event_trace)
        @test topology_signature(observed.topology.scene) == topology_signature(reference.topology.scene)
        @test isequal(F.queued(observed.plant.status), F.queued(reference.plant.status))
        @test F.rng_probe(observed.plant.status) == F.rng_probe(reference.plant.status)
        @test observed.plant.status.last_event_id == reference.plant.status.last_event_id
        @test keys(observed.plant.status.bud_states) == keys(reference.plant.status.bud_states)
        for (id, state) in reference.plant.status.bud_states
            candidate = observed.plant.status.bud_states[id]
            for field in fieldnames(typeof(state))
                @test isequal(getfield(candidate, field), getfield(state, field))
            end
        end
    end
    rows = observed.plant.status.intent_observations
    @test length(rows) == 2
    @test getfield.(getfield.(rows, :intent), :phytomer_rank) == [1, 2]
    @test getfield.(getfield.(rows, :intent), :development_time) == [0.5, 1.0]
    @test getfield.(rows, :existing_phytomer_count) == [0, 1]
    @test getfield.(rows, :existing_organ_count) == [1, 2]
    @test length(unique(getfield.(rows, :key))) == 2
    for row in rows
        @test row.intent isa AMAPSim.GrowthIntent{Float64}
        @test row.intent.plant_id == row.expected_plant_id
        @test row.intent.bud_id == UInt64(MultiScaleTreeGraph.node_id(observed.topology.bud))
        @test row.key == (plant_id=row.intent.plant_id, bud_id=row.intent.bud_id,
                         event_id=row.intent.event_id.value)
        @test row.intent.event_id == row.pending_event_id
        @test row.intent.organ_symbol === :Internode
        @test row.bud_exists && row.proposed_rank_absent
        @test row.demand ≈ 0.01
        @test row.repeated_demand == row.demand
        @test row.topology_unchanged && row.attributes_unchanged
        @test row.queue_unchanged && row.rng_unchanged
    end
    @test length(model_objects(observed.model; scale=:Phytomer)) == 2
end

@testitem "Optional intent calls preserve the legacy interface and reject unsupported modes" setup=[GrowthIntentFixtures] begin
    using AMAPSim.Modeling
    using PlantSimEngine
    F = GrowthIntentFixtures
    legacy = ArchitectureDevelopment{Float32}()
    @test !haskey(PlantSimEngine.outputs_(legacy), :growth_intents)
    @test isempty(variable_contracts(legacy))
    @test PlantSimEngine.outputs_(legacy).development_time === 0.0f0
    @test ArchitectureCoordinator{Float32}().after_event_call_names == ()
    @test !hasproperty(F.scenario().plant.status, :growth_intents)
    configured = ArchitectureDevelopment{Float32}((:growth_demand,);
        development_increment_contract=AMAPSim.DEVELOPMENT_INCREMENT_CONTRACT)
    @test variable_contracts(configured).growth_intents == AMAPSim.GROWTH_INTENT_CONTRACT
    @test variable_contracts(configured).development_increment == AMAPSim.DEVELOPMENT_INCREMENT_CONTRACT
    @test_throws ArgumentError ArchitectureDevelopment{Float64}((:same, :same))
    @test_throws ArgumentError ArchitectureDevelopment{Float64}(("wrong",))
    @test_throws ArgumentError ArchitectureDevelopment{Float64}(; development_increment_contract=:wrong)
    @test_throws ArgumentError F.scenario(before_growth_calls=(:wrong,))
    @test_throws ArgumentError F.scenario(observed=true, coordinate_plants=true)
    @test_throws ArgumentError F.scenario(coordinate_plants=true,
        development_increment_contract=AMAPSim.DEVELOPMENT_INCREMENT_CONTRACT)
end

@testitem "An unsuccessful pre-creation call clears the slot without consuming the event" setup=[GrowthIntentFixtures] begin
    using AMAPSim.Modeling
    using PlantSimEngine
    F = GrowthIntentFixtures
    candidate = F.scenario(observed=true, observer=F.IntentObserver(true))
    before = topology_signature(candidate.topology.scene)
    head = peek_event(candidate.plant.status.event_queue)
    rng = F.rng_probe(candidate.plant.status)
    @test_throws ArgumentError advance_by!(candidate.model, 0.5; outputs=:none)
    @test isempty(candidate.plant.status.growth_intents)
    @test isempty(candidate.plant.status.intent_observations)
    @test topology_signature(candidate.topology.scene) == before
    @test peek_event(candidate.plant.status.event_queue).id == head.id
    @test candidate.plant.status.processed_events == 0
    @test candidate.plant.status.last_event_id == 0
    @test F.rng_probe(candidate.plant.status) == rng
end

@testitem "Explicit physical development and construction cost preserve units and numeric types" setup=[GrowthIntentFixtures] begin
    using PlantSimEngine
    G = GrowthIntentFixtures.GrowthDemandModels
    for T in (Float32, Float64)
        @test G.physical_development_increment(T(0.25), T(2)) === T(0.5)
        @test G.physical_development_increment(T(0), T(2)) === zero(T)
        @test G.construction_carbon_demand(T(0.02), T(0.5)) === T(0.01)
        @test G.construction_carbon_demand(T(0), T(0.5)) === zero(T)
        clock = G.FixedDevelopmentRate(rate_per_second=T(0.25))
        status = Status(development_increment=zero(T))
        PlantSimEngine.run!(clock, status, (duration_seconds=T(2),), nothing, nothing)
        @test status.development_increment === T(0.5)
        @test variable_contracts(clock).development_increment == AMAPSim.DEVELOPMENT_INCREMENT_CONTRACT
    end
    for invalid in (true, "1", NaN, Inf)
        @test_throws ArgumentError G.physical_development_increment(invalid, 1.0)
        @test_throws ArgumentError G.physical_development_increment(1.0, invalid)
        @test_throws ArgumentError G.construction_carbon_demand(invalid, 0.5)
        @test_throws ArgumentError G.construction_carbon_demand(1.0, invalid)
    end
    @test_throws DomainError G.physical_development_increment(-1.0, 1.0)
    @test_throws DomainError G.construction_carbon_demand(-1.0, 0.5)
    @test_throws ArgumentError G.physical_development_increment(floatmax(Float64), 2.0)
    @test_throws ArgumentError G.construction_carbon_demand(floatmax(Float64), 2.0)
end

@testitem "Construction demand is idempotent per full plant and event identity" setup=[GrowthIntentFixtures] begin
    using PlantSimEngine
    G = GrowthIntentFixtures.GrowthDemandModels
    intent = AMAPSim.GrowthIntent(ObjectId((:plant_a, 1)), UInt64(7),
        AMAPSim.EventID(UInt64(9)), 1, :Internode, 0.5f0)
    other_plant = AMAPSim.GrowthIntent(ObjectId((:plant_b, 1)), intent.bud_id,
        intent.event_id, intent.phytomer_rank, intent.organ_symbol, intent.development_time)
    @test AMAPSim.growth_intent_key(intent) != AMAPSim.growth_intent_key(other_plant)
    demand = G.MassConstructionDemand(potential_dry_mass_g=0.02f0,
        construction_cost_gC_per_gDM=0.5f0)
    status = Status(growth_intents=AMAPSim.GrowthIntent{Float32}[intent],
        current_demand_gC=0.0f0, demand_history=NamedTuple[])
    PlantSimEngine.run!(demand, status, nothing, nothing, nothing)
    @test status.current_demand_gC === 0.01f0
    @test only(status.demand_history).intent_key == AMAPSim.growth_intent_key(intent)
    first_history = deepcopy(status.demand_history)
    PlantSimEngine.run!(demand, status, nothing, nothing, nothing)
    @test isequal(status.demand_history, first_history)
    push!(status.growth_intents, other_plant)
    PlantSimEngine.run!(demand, status, nothing, nothing, nothing)
    @test length(status.demand_history) == 2
    @test status.current_demand_gC === 0.02f0
    before_history, before_total = deepcopy(status.demand_history), status.current_demand_gC
    changed = G.MassConstructionDemand(potential_dry_mass_g=0.03f0,
        construction_cost_gC_per_gDM=0.5f0)
    @test_throws ArgumentError PlantSimEngine.run!(changed, status, nothing, nothing, nothing)
    @test isequal(status.demand_history, before_history)
    @test status.current_demand_gC === before_total
    empty!(status.growth_intents)
    PlantSimEngine.run!(demand, status, nothing, nothing, nothing)
    @test status.current_demand_gC === 0.0f0
    @test isequal(status.demand_history, before_history)
end

@testitem "One CompositeModel drives physical increments and pre-creation carbon demand" setup=[GrowthIntentFixtures] begin
    using PlantSimEngine
    F = GrowthIntentFixtures
    G = F.GrowthDemandModels
    parsed = F.parameters()
    topology = build_initial_topology(parsed)
    demand = G.MassConstructionDemand(potential_dry_mass_g=0.02,
        construction_cost_gC_per_gDM=0.5)
    applications = (
        ModelSpec(G.FixedDevelopmentRate(rate_per_second=1.0);
            name=:physical_development, on=Many(scale=:Plant)),
        F.demand_application(demand),
    )
    model = build_model(topology; development_increment=0.0, parameters=parsed,
        seed=7, applications=applications, before_growth_calls=F.BEFORE_CALLS,
        development_increment_contract=AMAPSim.DEVELOPMENT_INCREMENT_CONTRACT,
        environment=(duration_seconds=0.25,))
    simulation = PlantSimEngine.run!(model; steps=4, outputs=:none)
    status = F.plant(model).status
    @test status.development_time == 1.0
    @test isempty(status.growth_intents)
    @test length(status.demand_history) == 2
    @test sum(row.demand_gC for row in status.demand_history) ≈ 0.02
    @test length(model_objects(model; scale=:Phytomer)) == 2
    @test PlantSimEngine.current_step(simulation) == 4
end
