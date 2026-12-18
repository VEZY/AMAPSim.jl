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
    function owning_axis(node)
        current = node
        while current !== nothing && symbol(current) !== :Axis
            current = parent(current)
        end
        return current
    end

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
        mass, cost = intent.organ_symbol === :Leaf ? (0.01, 0.3) : (0.02, 0.5)
        demand = GrowthDemandModels.construction_carbon_demand(mass, cost)
        repeated_demand = GrowthDemandModels.construction_carbon_demand(mass, cost)
        phytomers = model_objects(runtime; scale=:Phytomer)
        organs = model_objects(runtime; scale=intent.organ_symbol)
        axis = owning_axis(source_node(runtime, Int(intent.bud_id)))
        axis_phytomers = filter(phytomers) do object
            owning_axis(source_node(runtime, object)) === axis
        end
        observation = (
            intent=intent,
            key=key,
            expected_plant_id=object_id(runtime, owner),
            existing_phytomer_count=length(phytomers),
            existing_organ_count=length(organs),
            existing_organ_ids=[node_id(source_node(runtime, object)) for object in organs],
            existing_axis_phytomer_count=length(axis_phytomers),
            axis_id=node_id(axis),
            pending_event_id=peek_event(owner_status.event_queue).id,
            bud_exists=symbol(source_node(runtime, Int(intent.bud_id))) === :Bud,
            proposed_rank_absent=all(axis_phytomers) do object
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

    function demand_application(model=IntentObserver(); name=:growth_demand)
        return ModelSpec(model; name, on=Many(scale=:Plant),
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
            rate_per_second=T(0.5),
            organs=(Internode=(potential_dry_mass_g=T(0.02),
                construction_cost_gC_per_gDM=T(0.5)),),
        )
        small = GrowthDemandExample.run_demo(; kwargs..., duration_seconds=fill(T(0.5), 4))
        large = GrowthDemandExample.run_demo(; kwargs..., duration_seconds=T[2])
        small_status = only(model_objects(small.model; scale=:Plant)).status
        large_status = only(model_objects(large.model; scale=:Plant)).status
        @test small_status.development_time === one(T)
        @test small.total_demand_gC isa T
        @test small.total_demand_gC ≈ T(0.02)
        @test small.potential_event_seconds == T[1, 2]
        @test length(small.history) == 2
        @test small.history == large.history
        @test small.potential_event_seconds == large.potential_event_seconds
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
                         event_id=row.intent.event_id.value,
                         organ_symbol=row.intent.organ_symbol, organ_index=row.intent.organ_index)
        @test row.intent.event_id == row.pending_event_id
        @test row.intent.organ_symbol === :Internode
        @test row.intent.organ_index == 1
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
        AMAPSim.EventID(UInt64(9)), 1, :Internode, 1, 0.5f0)
    other_plant = AMAPSim.GrowthIntent(ObjectId((:plant_b, 1)), intent.bud_id,
        intent.event_id, intent.phytomer_rank, intent.organ_symbol, intent.organ_index,
        intent.development_time)
    @test AMAPSim.growth_intent_key(intent) != AMAPSim.growth_intent_key(other_plant)
    demand = G.MassConstructionDemand(organs=(
        Internode=(potential_dry_mass_g=0.02f0, construction_cost_gC_per_gDM=0.5f0),))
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
    changed = G.MassConstructionDemand(organs=(
        Internode=(potential_dry_mass_g=0.03f0, construction_cost_gC_per_gDM=0.5f0),))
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
    demand = G.MassConstructionDemand(organs=(
        Internode=(potential_dry_mass_g=0.02, construction_cost_gC_per_gDM=0.5),))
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

@testitem "Per-organ keys and costs distinguish products sharing one event" setup=[GrowthIntentFixtures] begin
    using PlantSimEngine
    G = GrowthIntentFixtures.GrowthDemandModels
    # Authored protocol examples: the present apical kernel creates one organ
    # per event. These values test future-safe identity, not an actual leaf.
    stem = AMAPSim.GrowthIntent(ObjectId(:plant), UInt64(7), AMAPSim.EventID(UInt64(9)),
        1, :Internode, 1, 0.5f0)
    leaf = AMAPSim.GrowthIntent(stem.plant_id, stem.bud_id, stem.event_id,
        stem.phytomer_rank, :Leaf, 1, stem.development_time)
    second_stem = AMAPSim.GrowthIntent(stem.plant_id, stem.bud_id, stem.event_id,
        stem.phytomer_rank, :Internode, 2, stem.development_time)
    @test length(unique(AMAPSim.growth_intent_key.([stem, leaf, second_stem]))) == 3
    @test AMAPSim.growth_intent_key(stem).organ_symbol === :Internode
    @test AMAPSim.growth_intent_key(leaf).organ_symbol === :Leaf
    @test AMAPSim.growth_intent_key(second_stem).organ_index == 2
    organs = (
        Internode=(potential_dry_mass_g=0.02f0, construction_cost_gC_per_gDM=0.5f0),
        Leaf=(potential_dry_mass_g=0.01f0, construction_cost_gC_per_gDM=0.3f0),
    )
    demand = G.MassConstructionDemand(; organs)
    status = Status(growth_intents=AMAPSim.GrowthIntent{Float32}[stem, leaf, second_stem, stem],
        current_demand_gC=0.0f0, demand_history=NamedTuple[])
    PlantSimEngine.run!(demand, status, nothing, nothing, nothing)
    @test status.current_demand_gC isa Float32
    @test status.current_demand_gC ≈ 0.023f0
    @test length(status.demand_history) == 3
    quoted_leaf = only(row for row in status.demand_history if row.organ_symbol === :Leaf)
    @test quoted_leaf.demand_gC ≈ 0.003f0
    @test quoted_leaf.organ_index == 1
    quoted_stems = filter(row -> row.organ_symbol === :Internode, status.demand_history)
    @test sort(getfield.(quoted_stems, :organ_index)) == [1, 2]
    @test all(row -> row.demand_gC === 0.01f0, quoted_stems)
    history_before = deepcopy(status.demand_history)
    PlantSimEngine.run!(demand, status, nothing, nothing, nothing)
    @test isequal(status.demand_history, history_before)
    @test status.current_demand_gC ≈ 0.023f0

    # A valid new entry followed by an unknown kind must not publish a partial
    # batch or silently borrow the cost of another organ.
    new_stem = AMAPSim.GrowthIntent(stem.plant_id, stem.bud_id, stem.event_id,
        stem.phytomer_rank, :Internode, 3, stem.development_time)
    flower = AMAPSim.GrowthIntent(stem.plant_id, stem.bud_id, stem.event_id,
        stem.phytomer_rank, :Flower, 1, stem.development_time)
    status.growth_intents = AMAPSim.GrowthIntent{Float32}[new_stem, flower]
    total_before = status.current_demand_gC
    @test_throws ArgumentError PlantSimEngine.run!(demand, status, nothing, nothing, nothing)
    @test isequal(status.demand_history, history_before)
    @test status.current_demand_gC === total_before

    stem_only = G.MassConstructionDemand(organs=(Internode=organs.Internode,))
    absent = Status(growth_intents=AMAPSim.GrowthIntent{Float32}[leaf],
        current_demand_gC=0.0f0, demand_history=NamedTuple[])
    @test_throws ArgumentError PlantSimEngine.run!(stem_only, absent, nothing, nothing, nothing)
    @test isempty(absent.demand_history)
    @test absent.current_demand_gC === 0.0f0
    @test_throws ArgumentError G.MassConstructionDemand(organs=NamedTuple())
    @test_throws ArgumentError G.MassConstructionDemand(organs=(Internode=(potential_dry_mass_g=1.0,),))
end

@testitem "Actual Internode and Leaf products have distinct demands before creation" setup=[
    GrowthIntentFixtures, BotanicalArchitectureFixtures,
] begin
    using AMAPSim.Modeling
    using MultiScaleTreeGraph
    using PlantSimEngine
    F = GrowthIntentFixtures
    G = F.GrowthDemandModels
    parsed = BotanicalArchitectureFixtures.parameters(
        lateral_nature=0.0, axillary_count=1.0, axillary_probability=1.0,
        immediate_branched_state_probability=0.0, maximum_branching_order=1.0,
    )
    parameters = BotanicalArchitectureFixtures.with_organ_symbol(parsed, :Leaf)
    organs = (
        Internode=(potential_dry_mass_g=0.02, construction_cost_gC_per_gDM=0.5),
        Leaf=(potential_dry_mass_g=0.01, construction_cost_gC_per_gDM=0.3),
    )
    demand = G.MassConstructionDemand(; organs)
    observed_topology = build_initial_topology(parameters)
    reference_topology = build_initial_topology(parameters)
    observed = build_model(observed_topology; parameters, seed=61, development_increment=0.5,
        applications=(
            F.demand_application(F.IntentObserver(); name=:intent_probe),
            F.demand_application(demand),
        ),
        before_growth_calls=(
            intent_probe=One(within=Self(), application=:intent_probe),
            growth_demand=One(within=Self(), application=:growth_demand),
        ))
    reference = build_model(reference_topology; parameters, seed=61, development_increment=0.5)
    PlantSimEngine.run!(observed; steps=2, outputs=:none)
    PlantSimEngine.run!(reference; steps=2, outputs=:none)
    observed_status, reference_status = F.plant(observed).status, F.plant(reference).status
    rows = observed_status.intent_observations
    history = observed_status.demand_history
    @test length(rows) == length(history) == 3
    @test count(row -> row.intent.organ_symbol === :Internode, rows) == 2
    @test count(row -> row.intent.organ_symbol === :Leaf, rows) == 1
    @test length(unique(getfield.(rows, :key))) == 3
    @test sum(row.demand_gC for row in history) ≈ 0.023
    for row in rows
        @test row.proposed_rank_absent && row.bud_exists
        @test row.topology_unchanged && row.attributes_unchanged
        @test row.queue_unchanged && row.rng_unchanged
        @test row.intent.phytomer_rank == row.existing_axis_phytomer_count + 1
        @test row.intent.organ_index == 1
        @test row.intent.event_id == row.pending_event_id
        quoted_row = only(quoted for quoted in history if quoted.intent_key == row.key)
        @test quoted_row.organ_symbol === row.intent.organ_symbol
        @test quoted_row.demand_gC == row.demand
        record = only(record for record in observed_status.development_sites
            if record.event_id == row.intent.event_id && record.bud_id == row.intent.bud_id &&
               record.realized_object_id !== nothing)
        product = source_node(observed, Int(record.realized_object_id))
        @test symbol(product) === row.intent.organ_symbol
        @test index(product) == product[:OrganIndex] == row.intent.organ_index
        @test node_id(product) ∉ row.existing_organ_ids
        @test node_id(F.owning_axis(product)) == row.axis_id
        @test get(node_attributes(product), :RuntimeScaffold, false) !== true
    end
    @test only(filter(row -> row.organ_symbol === :Leaf, history)).demand_gC ≈ 0.003
    @test all(row -> row.demand_gC ≈ 0.01, filter(row -> row.organ_symbol === :Internode, history))
    @test length(model_objects(observed; scale=:Leaf)) == 1
    @test length(model_objects(observed; scale=:Internode)) == 3 # Includes one unquoted scaffold.
    @test isempty(observed_status.growth_intents)
    @test isequal(observed_status.event_trace, reference_status.event_trace)
    @test topology_signature(observed_topology.scene) == topology_signature(reference_topology.scene)
    @test isequal(F.queued(observed_status), F.queued(reference_status))
    @test F.rng_probe(observed_status) == F.rng_probe(reference_status)
    for (id, state) in reference_status.bud_states
        for field in fieldnames(typeof(state))
            @test isequal(getfield(observed_status.bud_states[id], field), getfield(state, field))
        end
    end

    # The usable example accepts this real authored program without depending
    # on the test module that constructed its parameter value.
    include(joinpath(pkgdir(AMAPSim), "examples", "growth_demand", "run.jl"))
    example = GrowthDemandExample.run_demo(; parameters, organs, seed=61,
        rate_per_second=1.0, duration_seconds=fill(0.5, 2))
    @test length(example.history) == 3
    @test example.total_demand_gC ≈ 0.023
    @test example.demand_by_organ_gC.Internode ≈ 0.02
    @test example.demand_by_organ_gC.Leaf ≈ 0.003

    retained_example = GrowthDemandExample.run_demo(
        parameters=GrowthDemandExample.mixed_parameters(),
        organs=(
            Internode=(potential_dry_mass_g=0.02, construction_cost_gC_per_gDM=0.5),
            Leaf=(potential_dry_mass_g=0.01, construction_cost_gC_per_gDM=0.6),
        ),
        rate_per_second=1.0, duration_seconds=[1.0, 1.0],
    )
    @test length(retained_example.history) == 3
    @test count(row -> row.organ_symbol === :Internode, retained_example.history) == 1
    @test count(row -> row.organ_symbol === :Leaf, retained_example.history) == 2
    @test retained_example.total_demand_gC ≈ 0.022
    @test retained_example.demand_by_organ_gC.Internode ≈ 0.01
    @test retained_example.demand_by_organ_gC.Leaf ≈ 0.012
    @test retained_example.potential_event_seconds == [1.0, 2.0, 2.0]
    @test length(model_objects(retained_example.model; scale=:Leaf)) == 2
    @test length(model_objects(retained_example.model; scale=:Internode)) == 2 # One scaffold.
end
