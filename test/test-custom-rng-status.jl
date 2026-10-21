@testmodule CustomRNGStatusFixtures begin
    using AMAPSim, Random
    import MultiScaleTreeGraph as MTG
    import PlantSimEngine as PSE

    const MICROPLANT = joinpath(pkgdir(AMAPSim), "reference", "legacy", "cases",
                               "replay_microplant_survival.fpa")
    const RNGSlot = Base.RefValue{Union{Nothing,Random.AbstractRNG}}

    # Inspect independent copies only: verification must not advance the stream
    # retained by a live simulation.
    function rng_words(rng, count=8)
        probe = copy(rng)
        return [rand(probe, UInt64) for _ in 1:count]
    end
end

@testitem "Custom factories share a retained RNG slot while preserving per-plant stream ownership" setup=[CustomRNGStatusFixtures] begin
    using Random
    using .CustomRNGStatusFixtures: MTG, PSE, MICROPLANT, RNGSlot, rng_words

    status_types = DataType[]
    for constructor in (Xoshiro, MersenneTwister)
        local parameters = AMAPSim.read_parameters(MICROPLANT)
        local first = AMAPSim.build_initial_topology(parameters; plant_index=1)
        local second = AMAPSim.add_initial_plant!(first.scene, parameters; plant_index=2)
        # A scientific attribute on another scale is not a plant runtime slot.
        first.axis[:rng] = 3.0
        local calls = UInt64[]
        local supplied = Dict{UInt64,AbstractRNG}()
        local factory = seed -> begin
            push!(calls, seed)
            supplied[seed] = constructor(seed)
        end
        local model = AMAPSim.build_model([first, second]; parameters,
            development_increment=0.0, seed=UInt16(41), rng_factory=factory)
        local statuses = [PSE.model_status(model, topology.plant) for topology in (first, second)]

        # This FPA has no stochastic initialization. Both the normalized call
        # order and the untouched native stream state are therefore observable.
        @test calls == UInt64[41, 42]
        @test statuses[1] !== statuses[2]
        @test statuses[1].rng !== statuses[2].rng
        @test statuses[1].event_queue !== statuses[2].event_queue
        @test statuses[1].bud_states !== statuses[2].bud_states
        @test PSE.refvalue(statuses[1], :rng) !== PSE.refvalue(statuses[2], :rng)
        @test PSE.refvalue(statuses[1], :event_queue) !== PSE.refvalue(statuses[2], :event_queue)
        @test PSE.model_status(model, first.axis).rng === 3.0
        @test PSE.refvalue(PSE.model_status(model, first.axis), :rng) isa Base.RefValue{Float64}

        for (i, status) in enumerate(statuses)
            local seed = UInt64(40 + i)
            local reference = PSE.refvalue(status, :rng)
            local topology = (first, second)[i]
            push!(status_types, typeof(status))
            @test reference isa RNGSlot
            @test reference[] === status.rng === supplied[seed]
            @test typeof(status.rng) === constructor
            @test status.random_seed === seed
            @test status.processed_events == 0
            @test length(status.event_queue) == 1
            @test isempty(status.event_trace)
            @test rng_words(status.rng) == rng_words(constructor(seed))
            @test status.node === topology.plant
            @test PSE.source_node(model, status) === topology.plant
            @test PSE.refvalue(status, :development_increment) isa Base.RefValue{Float64}
            # Supplying an all-Ref NamedTuple must select PSE's preserving
            # constructor rather than wrap each already-created Ref once more.
            @test all(reference -> reference isa Ref && !(reference[] isa Ref), PSE.refvalues(status))
            @test all(MTG.traverse(topology.plant, identity)) do node
                !haskey(MTG.node_attributes(node), :plantsimengine_status)
            end

            local before = rng_words(status.rng)
            local abandoned = copy(status.rng)
            @test abandoned !== status.rng
            @test [rand(abandoned, UInt64) for _ in 1:4] == before[1:4]
            @test rng_words(abandoned, 4) == before[5:8]
            @test rng_words(status.rng) == before
            @test reference[] === supplied[seed]
        end
    end
    # This is the retained compilation boundary, not a requirement that native
    # RNG implementations themselves have identical concrete types or methods.
    @test length(unique(status_types)) == 1
end

@testitem "Default concrete RNG storage and custom Xoshiro storage keep identical ordinary development" setup=[CustomRNGStatusFixtures] begin
    using Random
    using .CustomRNGStatusFixtures: PSE, MICROPLANT, RNGSlot, rng_words

    parameters = AMAPSim.read_parameters(MICROPLANT)
    ordinary_topology = AMAPSim.build_initial_topology(parameters)
    custom_topology = AMAPSim.build_initial_topology(parameters)
    calls = UInt64[]
    supplied = Xoshiro[]
    factory = seed -> begin
        push!(calls, seed)
        rng = Xoshiro(seed)
        push!(supplied, rng)
        rng
    end
    ordinary_model = AMAPSim.build_model(ordinary_topology; parameters,
        development_increment=0.0, seed=7)
    custom_model = AMAPSim.build_model(custom_topology; parameters,
        development_increment=0.0, seed=7, rng_factory=factory)
    ordinary_before = PSE.model_status(ordinary_model, ordinary_topology.plant)
    custom_before = PSE.model_status(custom_model, custom_topology.plant)
    ordinary_reference = PSE.refvalue(ordinary_before, :rng)
    custom_reference = PSE.refvalue(custom_before, :rng)

    @test calls == UInt64[7]
    @test ordinary_reference isa Base.RefValue{Xoshiro}
    @test custom_reference isa RNGSlot
    @test typeof(ordinary_before) !== typeof(custom_before)
    @test ordinary_before.rng isa Xoshiro
    @test custom_before.rng === only(supplied)
    @test rng_words(ordinary_before.rng) == rng_words(custom_before.rng)

    # Exercise PSE's ordinary application status view, real botanical draw,
    # transaction commit and hierarchy additions/lifecycle refresh together.
    AMAPSim.advance_to!(ordinary_model, 1; outputs=:none)
    AMAPSim.advance_to!(custom_model, 1; outputs=:none)
    ordinary_after = PSE.model_status(ordinary_model, ordinary_topology.plant)
    custom_after = PSE.model_status(custom_model, custom_topology.plant)
    @test calls == UInt64[7]
    @test PSE.refvalue(ordinary_after, :rng) === ordinary_reference
    @test PSE.refvalue(custom_after, :rng) === custom_reference
    @test custom_after.rng !== only(supplied)
    @test custom_reference[] === custom_after.rng
    @test custom_after.processed_events == ordinary_after.processed_events == 1
    @test custom_after.rng isa Xoshiro
    @test rng_words(custom_after.rng) == rng_words(ordinary_after.rng)
    @test isequal(AMAPSim.event_table(custom_model), AMAPSim.event_table(ordinary_model))
    @test isequal(AMAPSim.topology_signature(custom_topology.scene),
                  AMAPSim.topology_signature(ordinary_topology.scene))
    @test isequal(AMAPSim.summary_table(custom_topology), AMAPSim.summary_table(ordinary_topology))
    @test only(PSE.model_objects(custom_model; scale=:Plant)).status === custom_after
    @test only(PSE.model_objects(ordinary_model; scale=:Plant)).status === ordinary_after
end
