@testmodule StatusInitializerCompilationFixtures begin
    using AMAPSim, Random, Distributions
    import MultiScaleTreeGraph as MTG
    import PlantSimEngine as PSE

    const MICROPLANT = joinpath(pkgdir(AMAPSim),"reference","legacy","cases",
        "replay_microplant_survival.fpa")
    const BRANCHING = joinpath(pkgdir(AMAPSim),"test","fixtures","reference",
        "synthetic_immediate_stage1","input","synthetic.fpa")

    function variant_parameters()
        parameters = AMAPSim.read_parameters(MICROPLANT)
        lines = split(read(MICROPLANT,String),'\n';keepempty=true)
        # In-memory authored variant: require a real nondegenerate draw during
        # bud initialization; no retained input or reference is changed.
        for (parameter,value) in (
            parameters.axis.differentiation.nondifferentiation_trial_count=>1.0,
            parameters.axis.differentiation.nondifferentiation_probability=>.5,
            parameters.axis.differentiation.nondifferentiation_shift=>1.0,
        )
            lines[parameter.provenance.line] = "0 1 1 $value"
        end
        AMAPSim.read_parameters(IOBuffer(join(lines,"\n"));source="<status-initializer-order-test>")
    end

    mutable struct InitializationOrderRNG <: Random.AbstractRNG
        inner::Random.Xoshiro
        log::Vector{Symbol}
    end
    function Random.rand(rng::InitializationOrderRNG,law::Distributions.Binomial)
        push!(rng.log,:botanical_draw)
        rand(rng.inner,law)
    end
    function Random.rand(rng::InitializationOrderRNG)
        push!(rng.log,:botanical_draw)
        rand(rng.inner)
    end
    Base.copy(rng::InitializationOrderRNG) = InitializationOrderRNG(copy(rng.inner),copy(rng.log))

    function caught(f)
        try
            f()
            nothing
        catch error
            error
        end
    end
    function registered_nodes_agree(model)
        all(PSE.model_objects(model)) do object
            node = PSE.source_node(model,object)
            PSE.model_status(model,node) === object.status &&
                !haskey(MTG.node_attributes(node),:plantsimengine_status)
        end
    end
end

@testitem "Stable status initializer retains scalar function and dictionary plant specifications" setup=[StatusInitializerCompilationFixtures] begin
    using .StatusInitializerCompilationFixtures: MTG,PSE,MICROPLANT,registered_nodes_agree
    using Random
    root = AxisCategory(:initializer_root;initial_physiological_age=1)
    lateral = AxisCategory(:initializer_lateral;initial_physiological_age=2)
    categories = (root,lateral)
    initiation = CategoryInitiationModel(context -> :initializer_lateral)
    adapter_types = DataType[]
    for mode in (:scalar,:function,:dictionary)
        local parameters = [AMAPSim.read_parameters(MICROPLANT),AMAPSim.read_parameters(MICROPLANT)]
        local first = AMAPSim.build_initial_topology(parameters[1];plant_index=1,axis_category=root)
        local second = AMAPSim.add_initial_plant!(first.scene,parameters[2];plant_index=2,axis_category=root)
        local topologies = [first,second]
        local seen = Dict(name=>Any[] for name in (:increment,:parameters,:seed,:categories,:initiation))
        local parameter_spec,increment_spec,seed_spec,category_spec,initiation_spec
        if mode === :scalar
            parameter_spec,increment_spec,seed_spec = parameters[1],.25,23
            category_spec,initiation_spec = categories,initiation
        elseif mode === :function
            parameter_spec = node -> (push!(seen[:parameters],node);parameters[MTG.index(node)])
            increment_spec = node -> (push!(seen[:increment],node);.25*MTG.index(node))
            seed_spec = node -> (push!(seen[:seed],node);30+MTG.index(node))
            category_spec = node -> (push!(seen[:categories],node);categories)
            initiation_spec = node -> (push!(seen[:initiation],node);initiation)
        else
            parameter_spec = Dict(1=>parameters[1],2=>parameters[2])
            increment_spec,seed_spec = Dict(1=>.25,2=>.5),Dict(1=>41,2=>42)
            category_spec,initiation_spec = Dict(1=>categories,2=>categories),Dict(1=>initiation,2=>initiation)
        end
        local factory_calls = UInt64[]
        local factory = seed -> (push!(factory_calls,seed);Xoshiro(seed))
        local model = AMAPSim.build_model(topologies;development_increment=increment_spec,
            parameters=parameter_spec,seed=seed_spec,axis_categories=category_spec,
            category_initiation=initiation_spec,rng_factory=factory)
        local plants = Dict(MTG.index(PSE.source_node(model,plant))=>plant for plant in PSE.model_objects(model;scale=:Plant))
        local expected_seeds = mode === :scalar ? UInt64[23,24] : mode === :function ? UInt64[31,32] : UInt64[41,42]
        @test sort(factory_calls) == expected_seeds
        @test plants[1].status.rng !== plants[2].status.rng
        @test plants[1].status.event_queue !== plants[2].status.event_queue
        for i in 1:2
            local status = plants[i].status
            @test status.amapsim_parameters === parameters[mode === :scalar ? 1 : i]
            @test status.random_seed == expected_seeds[i]
            @test status.development_increment == (mode === :scalar ? .25 : .25*i)
            @test status.axis_categories == categories
            @test status.axis_category_initiation === initiation
            @test status.processed_events == 0
            @test length(status.event_queue) == 1
            @test PSE.source_node(model,plants[i]) === topologies[i].plant
        end
        if mode === :function
            for nodes in values(seen)
                @test !isempty(nodes)
                @test all(node -> any(topology -> node === topology.plant,topologies),nodes)
                @test Set(MTG.index.(nodes)) == Set((1,2))
            end
        end
        @test registered_nodes_agree(model)
        # Deliberately inspect the private performance contract: varying the
        # specification/callback types must not change the retained adapter type.
        push!(adapter_types,typeof(model.source_adapter.status))
    end
    @test all(type -> type === AMAPSim._StatusInitializer{Float64},adapter_types)
    empty_topology = AMAPSim.build_initial_topology()
    float32_model = AMAPSim.build_model(empty_topology;development_increment=.25,time_type=Float32)
    @test typeof(float32_model.source_adapter.status) === AMAPSim._StatusInitializer{Float32}
    @test PSE.model_status(float32_model,empty_topology.plant).event_queue isa AMAPSim.BudEventQueue{Float32}
end

@testitem "Status initializer invokes the factory once before real botanical random draws" setup=[StatusInitializerCompilationFixtures] begin
    using .StatusInitializerCompilationFixtures: PSE,InitializationOrderRNG,variant_parameters
    using Random
    log = Symbol[]
    seeds = UInt64[]
    factory = seed -> begin
        push!(log,:factory)
        push!(seeds,seed)
        InitializationOrderRNG(Xoshiro(seed),log)
    end
    parameters = variant_parameters()
    topology = AMAPSim.build_initial_topology(parameters)
    model = AMAPSim.build_model(topology;development_increment=0.0,parameters,seed=19,rng_factory=factory)
    @test seeds == UInt64[19]
    @test first(log) === :factory
    @test count(==(:factory),log) == 1
    @test count(==(:botanical_draw),log) >= 1
    @test all(==(:botanical_draw),log[2:end])
    status = PSE.model_status(model,topology.plant)
    @test status.rng isa InitializationOrderRNG
    @test status.rng.log === log
    @test status.processed_events == 0
    @test length(status.bud_states) == length(status.event_queue) == 1
end

@testitem "Retained category initiation callback still selects emitted axes through ordinary development" setup=[StatusInitializerCompilationFixtures] begin
    using .StatusInitializerCompilationFixtures: MTG,PSE,BRANCHING,registered_nodes_agree
    parameters = AMAPSim.read_parameters(BRANCHING)
    root = AxisCategory(:initializer_root;initial_physiological_age=1)
    lateral = AxisCategory(:initializer_lateral;initial_physiological_age=2)
    categories = (root,lateral)
    contexts = AxisInitiationContext[]
    initiation = CategoryInitiationModel(context -> begin
        push!(contexts,context)
        :initializer_lateral
    end)
    topology = AMAPSim.build_initial_topology(parameters;axis_category=root)
    model = AMAPSim.build_model(topology;development_increment=0.0,parameters,seed=1,
        axis_categories=categories,category_initiation=initiation)
    AMAPSim.advance_to!(model,1;outputs=:none)
    children = filter(MTG.traverse(topology.scene,identity)) do node
        MTG.symbol(node) == :Axis && node !== topology.axis
    end
    @test !isempty(children)
    @test length(contexts) == length(children)
    @test all(axis -> axis[:AxisCategory] === :initializer_lateral,children)
    @test all(axis -> axis[:InitialPhysiologicalAge] == 2,children)
    @test all(context -> context.bearer_axis_id == MTG.node_id(topology.axis),contexts)
    @test all(context -> context.bearer_category === :initializer_root,contexts)
    @test all(context -> context.environment === nothing,contexts)
    @test PSE.model_status(model,topology.plant).axis_category_initiation === initiation
    @test registered_nodes_agree(model)
end

@testitem "Pre-initialization specification failures preserve the source topology and allow a clean retry" setup=[StatusInitializerCompilationFixtures] begin
    using .StatusInitializerCompilationFixtures: MTG,PSE,MICROPLANT,caught,registered_nodes_agree
    for failure in (:invalid_factory,:invalid_parameters)
        local parameters = AMAPSim.read_parameters(MICROPLANT)
        local topology = AMAPSim.build_initial_topology(parameters)
        local before = AMAPSim.snapshot_table(topology;attributes=:all)
        local factory_calls = UInt64[]
        local error = if failure === :invalid_factory
            caught(() -> AMAPSim.build_model(topology;development_increment=0.0,parameters,
                rng_factory=seed -> (push!(factory_calls,seed);nothing)))
        else
            caught(() -> AMAPSim.build_model(topology;development_increment=0.0,
                parameters=_ -> nothing,rng_factory=seed -> (push!(factory_calls,seed);nothing)))
        end
        @test error isa ArgumentError
        @test length(factory_calls) == (failure === :invalid_factory ? 1 : 0)
        @test isequal(AMAPSim.snapshot_table(topology;attributes=:all),before)
        @test all(MTG.traverse(topology.scene,identity)) do node
            !haskey(MTG.node_attributes(node),:plantsimengine_status)
        end
        local model = AMAPSim.build_model(topology;development_increment=0.0,parameters,seed=5)
        @test PSE.model_status(model,topology.plant).amapsim_parameters === parameters
        @test registered_nodes_agree(model)
    end
end
