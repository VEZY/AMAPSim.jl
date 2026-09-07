@testmodule NativeTemplateFixtures begin
    using PlantSimEngine

    PlantSimEngine.@process "native_template_signal" verbose = false

    struct NativeTemplateSignal{T<:Real} <: AbstractNative_Template_SignalModel
        value::T
    end

    PlantSimEngine.inputs_(::NativeTemplateSignal) = NamedTuple()
    PlantSimEngine.outputs_(::NativeTemplateSignal) = (signal=0.0,)

    function PlantSimEngine.run!(
        model::NativeTemplateSignal,
        status,
        environment,
        constants=nothing,
        context=nothing,
    )
        status.signal = model.value
        return nothing
    end
end

@testitem "Native plant templates lower with botanical initialization metadata" setup=[
    NativeTemplateFixtures,
] begin
    using PlantSimEngine

    orthotropic = AxisCategory(:orthotropic; initial_physiological_age=1)
    short_shoot = AxisCategory(:short_shoot; initial_physiological_age=4)
    signal = NativeTemplateFixtures.NativeTemplateSignal(1.0)
    template = PlantTemplate(
        :coffee;
        axis_categories=(orthotropic, short_shoot),
        initial_axis_category=orthotropic,
        species=:coffea_arabica,
        applications=(Apply(
            :axis_signal,
            signal;
            on=Axes(category=:orthotropic),
        ),),
        initialization=(internode_length=0.2, runtime_scaffold=true),
        parameters=(cultivar=:demo,),
    )
    compiled = compile_plant_template(template)

    @test template.id === :coffee
    @test template.initial_axis_category === :orthotropic
    @test template.initialization == (
        stage=0,
        position=(0.0, 0.0, 0.0),
        internode_length=0.2,
        internode_width=0.0,
        runtime_scaffold=true,
    )
    @test compiled isa CompositeModelTemplate
    @test compiled.kind === :coffee
    @test compiled.species === :coffea_arabica
    @test only(compiled.applications).model === signal
    @test compiled.parameters.amapsim.axis_categories === template.axis_categories
    @test compiled.parameters.amapsim.initialization === template.initialization
    @test compiled.parameters.amapsim.user_parameters == (cultivar=:demo,)

    single_category = PlantTemplate(
        :single;
        axis_categories=orthotropic,
        initial_axis_category=:orthotropic,
    )
    @test single_category.axis_categories == (orthotropic,)

    @test_throws ArgumentError PlantTemplate(
        :unknown_initial;
        axis_categories=(orthotropic,),
        initial_axis_category=:missing,
    )
    @test_throws ArgumentError PlantTemplate(
        :unknown_selector;
        axis_categories=(orthotropic,),
        applications=(Apply(:probe, signal; on=Axes(category=:missing)),),
    )
    @test_throws ArgumentError PlantTemplate(
        :duplicate_categories;
        axis_categories=(orthotropic, orthotropic),
    )
end

@testitem "Native parameterized botanical seeds are rejected before status attachment" setup=[
    BotanicalArchitectureFixtures,
] begin
    using AMAPSim
    using AMAPSim.Modeling
    using MultiScaleTreeGraph
    using PlantSimEngine

    parameters = BotanicalArchitectureFixtures.parameters()
    category = AxisCategory(:axis; initial_physiological_age=1)
    template = PlantTemplate(
        :botanical_seed;
        axis_categories=(category,),
        initial_axis_category=category,
        parameters,
    )
    definition = SceneDefinition(
        plants=(PlantInstance(:plant_1, template; seed=42),),
    )
    error = try
        compile_scene(definition)
        nothing
    catch caught
        caught
    end
    @test error isa ArgumentError
    @test occursin(
        "native compile_scene instance :plant_1 cannot initialize Plant 1",
        sprint(showerror, error),
    )
    @test occursin("private developmental state", sprint(showerror, error))

    seed = build_initial_topology(parameters; runtime_scaffold=false)
    attributes_before = [
        (id=node_id(node), attributes=Dict(pairs(node_attributes(node))))
        for node in traverse(seed.scene, identity)
    ]
    @test_throws ArgumentError AMAPSim._validate_parameterized_plant_seed(
        seed.plant,
        parameters;
        context="native compile_scene transaction probe",
    )
    @test attributes_before == [
        (id=node_id(node), attributes=Dict(pairs(node_attributes(node))))
        for node in traverse(seed.scene, identity)
    ]
    @test all(
        node -> !haskey(node_attributes(node), :plantsimengine_status),
        traverse(seed.scene, identity),
    )

    imported = import_fpa(
        parameters;
        id=:imported_fpa,
        warn_on_neutral_categories=false,
    )
    @test imported.initialization.runtime_scaffold === true
    imported_model = compile_scene(SceneDefinition(
        plants=(PlantInstance(:imported_1, imported; seed=42),),
    ))
    imported_plant = only(model_objects(imported_model; scale=:Plant))
    imported_plant_node = source_node(imported_model, imported_plant)
    @test imported_plant.status.amapsim_parameters === parameters
    @test model_status(imported_model, imported_plant_node) === imported_plant.status
    @test all(
        node -> !haskey(node_attributes(node), :plantsimengine_status),
        traverse(imported_plant_node, identity),
    )
    @test count(
        node -> symbol(node) == :Internode &&
                get(node_attributes(node), :RuntimeScaffold, false) === true,
        traverse(imported_plant_node, identity),
    ) == 1
end

@testitem "Heterogeneous scenes share templates but keep state and overrides local" setup=[
    NativeTemplateFixtures,
] begin
    using MultiScaleTreeGraph
    using PlantSimEngine

    function instance_identifier(model, object)
        node = source_node(model, object)
        while MultiScaleTreeGraph.symbol(node) != :Plant
            node = parent(node)
        end
        return node[:NativePlantInstance]
    end

    orthotropic = AxisCategory(:orthotropic; initial_physiological_age=1)
    short_shoot = AxisCategory(:short_shoot; initial_physiological_age=4)
    monopodial = AxisCategory(:monopodial; initial_physiological_age=2)

    coffee = PlantTemplate(
        :coffee;
        axis_categories=(orthotropic, short_shoot),
        initial_axis_category=:orthotropic,
        species=:coffea_arabica,
        applications=(
            Apply(
                :axis_signal,
                NativeTemplateFixtures.NativeTemplateSignal(1.0);
                on=Axes(category=:orthotropic),
            ),
            Apply(
                :leaf_signal,
                NativeTemplateFixtures.NativeTemplateSignal(10.0);
                on=Leaves(axis=Axes(category=:orthotropic)),
            ),
        ),
    )
    shade_tree = PlantTemplate(
        :shade_tree;
        axis_categories=(monopodial,),
        initial_axis_category=:monopodial,
        species=:shade_species,
        applications=(Apply(
            :axis_signal,
            NativeTemplateFixtures.NativeTemplateSignal(3.0);
            on=Axes(category=:monopodial),
        ),),
    )

    definition = SceneDefinition(plants=(
        PlantInstance(:coffee_1, coffee),
        PlantInstance(
            :coffee_2,
            coffee;
            position=(2.0, 0.0, 0.0),
            overrides=(
                axis_signal=NativeTemplateFixtures.NativeTemplateSignal(2.0),
            ),
        ),
        PlantInstance(:shade_1, shade_tree; position=(4.0, 0.0, 0.0)),
    ))
    model = compile_scene(definition)

    @test length(model.instances) == 3
    @test model.instances[1].template === model.instances[2].template
    @test model.instances[1].template !== model.instances[3].template
    @test length(model_objects(model; scale=:Plant)) == 3
    @test length(model_objects(model; scale=:Axis)) == 3

    simulation = run!(model; steps=1)
    axis_signals = Dict(
        instance_identifier(model, axis) => axis.status.signal
        for axis in model_objects(model; scale=:Axis)
    )
    @test axis_signals == Dict(
        :coffee_1 => 1.0,
        :coffee_2 => 2.0,
        :shade_1 => 3.0,
    )

    coffee_1_axis = only(filter(
        axis -> instance_identifier(model, axis) == :coffee_1,
        model_objects(model; scale=:Axis),
    ))
    leaf_status = add_organ!(
        source_node(model, coffee_1_axis),
        simulation,
        :/,
        :Leaf,
        8;
        index=1,
    )
    leaf_id = object_id(model, leaf_status)
    leaf_node = source_node(model, leaf_status)
    @test model_status(model, leaf_node) === leaf_status
    continue!(simulation; steps=1)
    leaf = model_object(model, leaf_id)
    @test source_node(model, leaf) === leaf_node
    @test model_status(model, leaf_node) === leaf.status
    @test !haskey(node_attributes(leaf_node), :plantsimengine_status)
    @test leaf.kind === :orthotropic
    @test leaf.species === :coffea_arabica
    @test leaf.status.signal == 10.0

    refreshed = PlantSimEngine.Advanced.refresh_bindings!(model)
    targets = Dict(
        application.id => Set(application.target_ids)
        for application in refreshed.applications
    )
    @test leaf_id in targets[:coffee_1__leaf_signal]
    @test leaf_id ∉ targets[:coffee_2__leaf_signal]

    fresh = compile_scene(definition)
    @test isempty(model_objects(fresh; scale=:Leaf))
    original_axis = only(filter(
        axis -> instance_identifier(model, axis) == :coffee_1,
        model_objects(model; scale=:Axis),
    ))
    fresh_axis = only(filter(
        axis -> instance_identifier(fresh, axis) == :coffee_1,
        model_objects(fresh; scale=:Axis),
    ))
    @test original_axis.status !== fresh_axis.status
    @test source_node(model, original_axis) !== source_node(fresh, fresh_axis)
end

@testitem "Native scene definitions reject ambiguous composition early" setup=[
    NativeTemplateFixtures,
] begin
    using PlantSimEngine

    category = AxisCategory(:axis; initial_physiological_age=1)
    base_model = NativeTemplateFixtures.NativeTemplateSignal(1.0)
    template = PlantTemplate(
        :plant;
        axis_categories=(category,),
        applications=(Apply(:signal, base_model; on=Axes(category=:axis)),),
    )
    instance = PlantInstance(:plant_1, template)
    @test instance.seed === UInt64(0)
    @test PlantInstance(:seeded, template; seed=42).seed === UInt64(42)

    @test_throws ArgumentError SceneDefinition(plants=())
    @test_throws ArgumentError SceneDefinition(plants=(instance, instance))
    @test_throws ArgumentError PlantInstance(
        :bad_initialization,
        template;
        initialization=(physiological_age=2,),
    )
    @test_throws ArgumentError PlantInstance(
        :duplicate_position,
        template;
        position=(0, 0, 0),
        initialization=(position=(1, 0, 0),),
    )
    @test_throws ArgumentError PlantInstance(
        :bad_override,
        template;
        overrides=(signal=1.0,),
    )
    @test_throws ArgumentError PlantInstance(:bad_seed, template; seed=true)
    @test_throws ArgumentError PlantInstance(:bad_seed, template; seed=1.5)
    @test_throws DomainError PlantInstance(:bad_seed, template; seed=-1)
    @test_throws ErrorException compile_scene(SceneDefinition(plants=(
        PlantInstance(
            :unknown_override,
            template;
            overrides=(missing=NativeTemplateFixtures.NativeTemplateSignal(2.0),),
        ),
    )))

    conflicting_template = PlantTemplate(
        :plant;
        axis_categories=(AxisCategory(:other; initial_physiological_age=2),),
    )
    @test_throws ArgumentError compile_scene(SceneDefinition(plants=(
        instance,
        PlantInstance(:plant_2, conflicting_template),
    )))
end
