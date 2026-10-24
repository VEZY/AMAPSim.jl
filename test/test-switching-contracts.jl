@testmodule SwitchingContractFixtures begin
    using AMAPSim
    using PlantSimEngine

    PlantSimEngine.@process "switch_contract_source" verbose = false
    PlantSimEngine.@process "switch_contract_consumer" verbose = false

    const CARBON = VariableContract(
        unit=:g_carbon,
        basis=:plant,
        temporal=:step,
        aggregation=:total,
        extent=:extensive,
    )
    const TEMPERATURE = VariableContract(
        unit=:degree_celsius,
        basis=:air,
        temporal=:instantaneous,
        aggregation=:state,
        extent=:intensive,
    )
    const SOURCE_CONTRACTS = (supply=CARBON, flow=CARBON, temperature=TEMPERATURE)

    # Synthetic interface probes, not carbon-allocation hypotheses.
    struct ContractSource{C,P} <: AbstractSwitch_Contract_SourceModel
        value::Float64
        contracts::C
        policies::P
    end

    function source(value; contracts=SOURCE_CONTRACTS, policies=NamedTuple())
        defaults = (
            clock=ClockSpec(1.0, 0.0),
            output=(flow=HoldLast(),),
            timestep=nothing,
            environment=nothing,
        )
        return ContractSource(Float64(value), contracts, merge(defaults, policies))
    end

    PlantSimEngine.inputs_(::ContractSource) = (supply=Default(0.0),)
    PlantSimEngine.outputs_(::ContractSource) = (flow=0.0,)
    PlantSimEngine.environment_inputs_(::ContractSource) = (temperature=20.0,)
    PlantSimEngine.variable_contracts_(model::ContractSource) = model.contracts
    PlantSimEngine.timespec(model::ContractSource) = model.policies.clock
    PlantSimEngine.output_policy(model::ContractSource) = model.policies.output
    PlantSimEngine.timestep_hint(model::ContractSource) = model.policies.timestep
    PlantSimEngine.environment_hint(model::ContractSource) = model.policies.environment

    function PlantSimEngine.run!(model::ContractSource, status, environment, constants, context)
        status.flow = status.supply + model.value
        return nothing
    end

    struct ContractConsumer{C} <: AbstractSwitch_Contract_ConsumerModel
        contracts::C
    end

    consumer(contract=CARBON) = ContractConsumer((flow=contract, received=contract))
    PlantSimEngine.inputs_(::ContractConsumer) = (flow=Required(Float64),)
    PlantSimEngine.outputs_(::ContractConsumer) = (received=0.0,)
    PlantSimEngine.variable_contracts_(model::ContractConsumer) = model.contracts

    function PlantSimEngine.run!(::ContractConsumer, status, environment, constants, context)
        status.received = status.flow
        return nothing
    end

    function coupled(producer, receiver=consumer())
        return CompositeModel(
            Object(:scene; scale=:Scene),
            Object(:producer; scale=:Plant, parent=:scene),
            Object(:receiver; scale=:Leaf, parent=:scene);
            environment=(temperature=20.0,),
            applications=(
                ModelSpec(producer; name=:source, on=One(id=:producer)),
                ModelSpec(
                    receiver;
                    name=:consumer,
                    on=One(id=:receiver),
                    inputs=(flow=One(
                        id=:producer,
                        within=SceneScope(),
                        application=:source,
                        var=:flow,
                    ),),
                ),
            ),
        )
    end

    function changed_carbon(; kwargs...)
        return VariableContract(; merge(
            (unit=:g_carbon, basis=:plant, temporal=:step,
             aggregation=:total, extent=:extensive),
            (; kwargs...),
        )...)
    end
end

@testitem "Switching models preserve explicit scientific contracts" setup=[
    SwitchingContractFixtures,
] begin
    using PlantSimEngine
    using .SwitchingContractFixtures: source, SOURCE_CONTRACTS

    first = source(1.0)
    switch = SwitchingModel(first=first, second=source(3.0), select=context -> :first)

    # This is the minimal regression: ports alone do not preserve their meaning.
    @test variable_contracts(switch) == SOURCE_CONTRACTS
    @test PlantSimEngine.Authoring.model_interface(switch) ==
          PlantSimEngine.Authoring.model_interface(first)
end

@testitem "Switching model contracts survive execution and nested wrappers" setup=[
    SwitchingContractFixtures,
] begin
    using PlantSimEngine
    using .SwitchingContractFixtures: source, coupled, SOURCE_CONTRACTS

    switch = SwitchingModel(
        first=source(1.0),
        second=source(3.0),
        select=context -> context.time < 2.0 ? :first : :second,
    )
    model = coupled(switch)
    applications = model.applications
    simulation = PlantSimEngine.run!(model; steps=1, outputs=:none)
    receiver = PlantSimEngine.model_object(model, :receiver)
    @test receiver.status.received == 1.0
    PlantSimEngine.continue!(simulation; steps=1)
    @test receiver.status.received == 3.0
    @test model.applications === applications
    @test variable_contracts(switch) == SOURCE_CONTRACTS

    nested = SwitchingModel(first=switch, second=source(5.0), select=context -> :second)
    @test variable_contracts(nested) == SOURCE_CONTRACTS
    nested_model = coupled(nested)
    PlantSimEngine.run!(nested_model; steps=1, outputs=:none)
    @test PlantSimEngine.model_object(nested_model, :receiver).status.received == 5.0
end

@testitem "Switching models reject incompatible scientific variants" setup=[
    SwitchingContractFixtures,
] begin
    using PlantSimEngine
    using .SwitchingContractFixtures: source, changed_carbon, SOURCE_CONTRACTS

    for incompatible in (
        changed_carbon(unit=:mol_carbon),
        changed_carbon(basis=:leaf_area),
        changed_carbon(temporal=:day),
        changed_carbon(aggregation=:rate),
        changed_carbon(extent=:intensive),
    )
        for variable in (:supply, :flow)
            contracts = merge(SOURCE_CONTRACTS, NamedTuple{(variable,)}((incompatible,)))
            @test_throws ArgumentError SwitchingModel(
                first=source(1.0),
                second=source(3.0; contracts),
                select=context -> :first,
            )
        end
    end
    @test_throws ArgumentError SwitchingModel(
        first=source(1.0),
        second=source(3.0; contracts=NamedTuple()),
        select=context -> :first,
    )
    @test_throws ArgumentError SwitchingModel(
        first=source(1.0),
        second=source(3.0; contracts=merge(
            SOURCE_CONTRACTS,
            (temperature=VariableContract(unit=:kelvin),),
        )),
        select=context -> :first,
    )
end

@testitem "Switching model connections retain scientific contract checks" setup=[
    SwitchingContractFixtures,
] begin
    using PlantSimEngine
    using .SwitchingContractFixtures: source, consumer, coupled, changed_carbon, ContractConsumer

    switch = SwitchingModel(first=source(1.0), second=source(3.0), select=context -> :first)
    for incompatible in (
        changed_carbon(unit=:mol_carbon),
        changed_carbon(basis=:leaf_area),
        changed_carbon(temporal=:day),
        changed_carbon(aggregation=:rate),
        changed_carbon(extent=:intensive),
    )
        @test_throws "Incompatible variable contracts" PlantSimEngine.run!(
            coupled(switch, consumer(incompatible)); steps=1, outputs=:none,
        )
    end
    @test_throws "consumer declares no contract" PlantSimEngine.run!(
        coupled(switch, ContractConsumer(NamedTuple())); steps=1, outputs=:none,
    )

    unspecified = SwitchingModel(
        first=source(1.0; contracts=NamedTuple()),
        second=source(3.0; contracts=NamedTuple()),
        select=context -> :second,
    )
    @test_throws "declares none" PlantSimEngine.run!(
        coupled(unspecified); steps=1, outputs=:none,
    )
    @test isempty(variable_contracts(unspecified))
    legacy = coupled(unspecified, ContractConsumer(NamedTuple()))
    PlantSimEngine.run!(legacy; steps=1, outputs=:none)
    @test PlantSimEngine.model_object(legacy, :receiver).status.received == 3.0
end

@testitem "Switching contract forwarding preserves execution policies" setup=[
    SwitchingContractFixtures,
] begin
    using Dates
    using PlantSimEngine
    using .SwitchingContractFixtures: source

    policies = (
        clock=ClockSpec(2, 1),
        output=(flow=Aggregate(),),
        timestep=(preferred=Hour(2),),
        environment=(window=Hour(2),),
    )
    first = source(1.0; policies)
    switch = SwitchingModel(
        first=first,
        second=source(3.0; policies),
        select=context -> :first,
    )
    for trait in (
        PlantSimEngine.process,
        PlantSimEngine.inputs_,
        PlantSimEngine.outputs_,
        PlantSimEngine.environment_inputs_,
        PlantSimEngine.environment_outputs_,
        PlantSimEngine.dep,
        PlantSimEngine.timespec,
        PlantSimEngine.output_policy,
        PlantSimEngine.timestep_hint,
        PlantSimEngine.environment_hint,
        PlantSimEngine.variable_contracts,
    )
        @test trait(switch) == trait(first)
    end
end
