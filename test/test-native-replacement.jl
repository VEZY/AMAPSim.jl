@testmodule NativeReplacementFixtures begin
    using AMAPSim
    using PlantSimEngine

    PlantSimEngine.@process "native_replacement_carbon" verbose = false
    PlantSimEngine.@process "native_replacement_leaf_growth" verbose = false
    PlantSimEngine.@process "native_replacement_orientation" verbose = false

    struct CarbonAllocation <: AbstractNative_Replacement_CarbonModel
        value::Float64
    end

    struct IncompatibleCarbon <: AbstractNative_Replacement_CarbonModel end

    struct DistributedCarbonAllocation{D} <: AbstractNative_Replacement_CarbonModel
        declaration::D
        value::Float64
    end

    struct LeafGrowth <: AbstractNative_Replacement_Leaf_GrowthModel
        value::Float64
    end

    struct AxisOrientation <: AbstractNative_Replacement_OrientationModel
        value::Float64
    end

    struct DevelopmentPhase
        adult_at::Float64
    end

    PlantSimEngine.inputs_(::CarbonAllocation) = NamedTuple()
    PlantSimEngine.outputs_(::CarbonAllocation) = (carbon_pool=0.0,)
    PlantSimEngine.inputs_(::IncompatibleCarbon) = NamedTuple()
    PlantSimEngine.outputs_(::IncompatibleCarbon) = (wrong_output=0.0,)
    PlantSimEngine.outputs_(model::DistributedCarbonAllocation) = (
        carbon_pool=PlantSimEngine.Distributed(model.declaration),
    )

    function PlantSimEngine.run!(
        model::DistributedCarbonAllocation,
        status,
        environment,
        constants,
        context,
    )
        targets = PlantSimEngine.output_targets(context, (:carbon_pool,))
        targets.columns.carbon_pool .= model.value
        return nothing
    end
    PlantSimEngine.inputs_(::LeafGrowth) = NamedTuple()
    PlantSimEngine.outputs_(::LeafGrowth) = (leaf_size=0.0,)
    PlantSimEngine.inputs_(::AxisOrientation) = NamedTuple()
    PlantSimEngine.outputs_(::AxisOrientation) = (axis_angle=0.0,)

    function PlantSimEngine.run!(
        model::CarbonAllocation,
        status,
        environment,
        constants=nothing,
        context=nothing,
    )
        status.carbon_pool = model.value
        return nothing
    end

    function AMAPSim.select_model_variant(
        rule::DevelopmentPhase,
        status,
        environment,
        constants,
        context,
    )
        return context.time < rule.adult_at ? :juvenile : :adult
    end

    function PlantSimEngine.run!(
        ::IncompatibleCarbon,
        status,
        environment,
        constants=nothing,
        context=nothing,
    )
        status.wrong_output = 1.0
        return nothing
    end

    function PlantSimEngine.run!(
        model::LeafGrowth,
        status,
        environment,
        constants=nothing,
        context=nothing,
    )
        status.leaf_size = model.value
        return nothing
    end

    function PlantSimEngine.run!(
        model::AxisOrientation,
        status,
        environment,
        constants=nothing,
        context=nothing,
    )
        status.axis_angle = model.value
        return nothing
    end

    function template()
        category = AxisCategory(:orthotropic; initial_physiological_age=1)
        return PlantTemplate(
            :coffee;
            axis_categories=(category,),
            applications=(
                Apply(:carbon_allocation, CarbonAllocation(1.0); on=Plant()),
                Apply(:leaf_growth, LeafGrowth(1.0); on=Leaves()),
                Apply(
                    :axis_orientation,
                    AxisOrientation(1.0);
                    on=Axes(category=:orthotropic),
                ),
            ),
            parameters=(cultivar=:demo,),
        )
    end
end

@testitem "Switching models change behavior without rebuilding applications" setup=[
    NativeReplacementFixtures,
] begin
    using PlantSimEngine

    switch = SwitchingModel(
        (
            juvenile=NativeReplacementFixtures.CarbonAllocation(1.0),
            adult=NativeReplacementFixtures.CarbonAllocation(5.0),
        );
        select=NativeReplacementFixtures.DevelopmentPhase(2.0),
    )
    @test process(switch) == process(switch.models.juvenile)
    @test keys(PlantSimEngine.inputs_(switch)) ==
          keys(PlantSimEngine.inputs_(switch.models.juvenile))
    @test keys(PlantSimEngine.outputs_(switch)) ==
          keys(PlantSimEngine.outputs_(switch.models.juvenile))

    category = AxisCategory(:axis; initial_physiological_age=1)
    template = PlantTemplate(
        :switching_plant;
        axis_categories=(category,),
        applications=(Apply(:carbon_allocation, switch; on=Plant()),),
    )
    model = compile_scene(SceneDefinition(plants=(
        PlantInstance(:plant, template),
    )))
    application_graph = model.applications
    simulation = run!(model; steps=1, outputs=:none)
    plant = only(model_objects(model; scale=:Plant))
    @test plant.status.carbon_pool == 1.0
    @test model.applications === application_graph

    continue!(simulation; steps=1)
    @test plant.status.carbon_pool == 5.0
    @test model.applications === application_graph
    @test length(model.applications) == 1

    function_switch = SwitchingModel(
        first=NativeReplacementFixtures.CarbonAllocation(1.0),
        second=NativeReplacementFixtures.CarbonAllocation(2.0),
        select=context -> :first,
    )
    @test function_switch.selector(nothing) === :first

    @test_throws ArgumentError SwitchingModel(
        (only=NativeReplacementFixtures.CarbonAllocation(1.0),);
        select=context -> :only,
    )
    @test_throws ArgumentError SwitchingModel(
        (
            valid=NativeReplacementFixtures.CarbonAllocation(1.0),
            invalid=NativeReplacementFixtures.IncompatibleCarbon(),
        );
        select=context -> :valid,
    )

    invalid_switch = SwitchingModel(
        first=NativeReplacementFixtures.CarbonAllocation(1.0),
        second=NativeReplacementFixtures.CarbonAllocation(2.0),
        select=context -> :missing,
    )
    invalid_template = replace_model(template, :carbon_allocation, invalid_switch)
    invalid_model = compile_scene(SceneDefinition(plants=(
        PlantInstance(:invalid, invalid_template),
    )))
    @test_throws ArgumentError run!(invalid_model; outputs=:none)
end

@testitem "Template and plant replacements are immutable and contract checked" setup=[
    NativeReplacementFixtures,
] begin
    template = NativeReplacementFixtures.template()
    replaced_template = replace_model(
        template,
        :leaf_growth,
        NativeReplacementFixtures.LeafGrowth(2.0),
    )

    @test replaced_template !== template
    @test template.applications[2].model.value == 1.0
    @test replaced_template.applications[2].model.value == 2.0
    @test replaced_template.applications[2].on == template.applications[2].on
    @test replaced_template.parameters === template.parameters

    plant = PlantInstance(:coffee_1, template; seed=42)
    replaced_plant = replace_model(
        plant,
        "carbon_allocation",
        NativeReplacementFixtures.CarbonAllocation(3.0),
    )
    @test replaced_plant !== plant
    @test isempty(plant.overrides)
    @test replaced_plant.overrides.carbon_allocation.value == 3.0
    @test replaced_plant.seed == plant.seed

    replaced_again = replace_model(
        replaced_plant,
        :carbon_allocation,
        NativeReplacementFixtures.CarbonAllocation(4.0),
    )
    @test keys(replaced_again.overrides) == (:carbon_allocation,)
    @test replaced_again.overrides.carbon_allocation.value == 4.0
    object_replaced = replace_model(
        plant,
        99,
        :axis_orientation,
        NativeReplacementFixtures.AxisOrientation(5.0),
    )
    object_replaced = replace_model(
        object_replaced,
        99,
        :axis_orientation,
        NativeReplacementFixtures.AxisOrientation(6.0),
    )
    @test length(object_replaced.object_overrides) == 1
    @test only(object_replaced.object_overrides).model.value == 6.0

    @test_throws ArgumentError replace_model(
        template,
        :missing,
        NativeReplacementFixtures.LeafGrowth(2.0),
    )
    @test_throws ArgumentError replace_model(
        plant,
        :carbon_allocation,
        NativeReplacementFixtures.IncompatibleCarbon(),
    )
end

@testitem "Plant and object replacements preserve scope transactionally" setup=[
    NativeReplacementFixtures,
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

    template = NativeReplacementFixtures.template()
    control = PlantInstance(:control, template)
    alternative = replace_model(
        PlantInstance(:alternative, template),
        :carbon_allocation,
        NativeReplacementFixtures.CarbonAllocation(3.0),
    )
    model = compile_scene(SceneDefinition(plants=(control, alternative)))

    alternative_axis = only(filter(
        object -> instance_identifier(model, object) == :alternative,
        model_objects(model; scale=:Axis),
    ))
    edited = replace_model(
        model,
        :alternative,
        alternative_axis.id,
        :axis_orientation,
        NativeReplacementFixtures.AxisOrientation(9.0),
    )
    whole_plant_edited = replace_model(
        model,
        :control,
        :carbon_allocation,
        NativeReplacementFixtures.CarbonAllocation(7.0),
    )

    @test edited !== model
    @test isempty(model.instances[2].object_overrides)
    @test length(edited.instances[2].object_overrides) == 1

    run!(model; outputs=:none)
    run!(edited; outputs=:none)
    run!(whole_plant_edited; outputs=:none)
    original_carbon = Dict(
        instance_identifier(model, object) => object.status.carbon_pool
        for object in model_objects(model; scale=:Plant)
    )
    edited_carbon = Dict(
        instance_identifier(edited, object) => object.status.carbon_pool
        for object in model_objects(edited; scale=:Plant)
    )
    @test original_carbon == Dict(:control => 1.0, :alternative => 3.0)
    @test edited_carbon == original_carbon
    @test Dict(
        instance_identifier(whole_plant_edited, object) => object.status.carbon_pool
        for object in model_objects(whole_plant_edited; scale=:Plant)
    ) == Dict(:control => 7.0, :alternative => 3.0)

    original_angles = Dict(
        instance_identifier(model, object) => object.status.axis_angle
        for object in model_objects(model; scale=:Axis)
    )
    edited_angles = Dict(
        instance_identifier(edited, object) => object.status.axis_angle
        for object in model_objects(edited; scale=:Axis)
    )
    @test original_angles == Dict(:control => 1.0, :alternative => 1.0)
    @test edited_angles == Dict(:control => 1.0, :alternative => 9.0)

    @test_throws ErrorException replace_model(
        model,
        :control,
        alternative_axis.id,
        :axis_orientation,
        NativeReplacementFixtures.AxisOrientation(5.0),
    )
end

@testitem "Model replacement preserves distributed output declarations" setup=[
    NativeReplacementFixtures,
] begin
    using PlantSimEngine

    distributed(value; declaration=Default(0.0)) =
        NativeReplacementFixtures.DistributedCarbonAllocation(declaration, value)
    local_model = NativeReplacementFixtures.CarbonAllocation(1.0)
    template = NativeReplacementFixtures.template()

    # An identical variable name cannot move between the execution object and
    # destination objects behind a precompiled application or switching model.
    @test_throws ArgumentError replace_model(
        template, :carbon_allocation, distributed(1.0),
    )
    for alternative in (
        local_model,
        distributed(2.0; declaration=Required(Float64)),
        distributed(2.0; declaration=Default(0.0f0)),
    )
        @test_throws ArgumentError SwitchingModel(
            first=distributed(1.0),
            second=alternative,
            select=context -> :first,
        )
    end

    # Distributed defaults may depend on model parameters. Equal payload types
    # keep the binding compatible even when the initial values differ.
    switch = SwitchingModel(
        first=distributed(1.0),
        second=distributed(2.0; declaration=Default(10.0)),
        select=context -> :second,
    )
    @test PlantSimEngine.outputs_(switch).carbon_pool isa Distributed
    model = CompositeModel(
        Object(:scene; scale=:Scene),
        Object(:leaf_1; parent=:scene, scale=:Leaf),
        Object(:leaf_2; parent=:scene, scale=:Leaf);
        applications=(ModelSpec(
            switch;
            name=:carbon_allocation,
            on=One(scale=:Scene),
            outputs_to=(OutputTo(Many(scale=:Leaf, within=SceneScope())),),
        ),),
    )
    run!(model; steps=1, outputs=:none)
    @test !hasproperty(only(model_objects(model; scale=:Scene)).status, :carbon_pool)
    @test [object.status.carbon_pool for object in model_objects(model; scale=:Leaf)] ==
          [2.0, 2.0]
end
