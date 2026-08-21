@testitem "Axis category initiation models receive explicit botanical context" begin
    using Random

    juvenile = AxisCategory(:juvenile; initial_physiological_age=2)
    adult = AxisCategory(:adult; initial_physiological_age=3)
    categories = (juvenile, adult)
    context = AxisInitiationContext(
        bearer_axis_id=17,
        bearer_category=:orthotropic,
        bearer_current_physiological_age=3,
        growth_unit_physiological_age=2,
        position=4,
        zone=1,
        branching_type=:immediate,
        lateral_production=2,
        slot=1,
        time=1.5,
        environment=(light_direction=(0.0, 0.0, 1.0),),
        proposed_initial_physiological_age=2,
    )

    deterministic = CategoryInitiationModel(ctx ->
        ctx.bearer_current_physiological_age >= 3 ? :adult : :juvenile)
    with_categories = CategoryInitiationModel((ctx, available) ->
        last(available))
    stochastic = CategoryInitiationModel((ctx, available, rng) ->
        available[rand(rng, eachindex(available))])

    @test select_axis_category(
        deterministic,
        context,
        categories,
        Xoshiro(1),
    ) === :adult
    @test select_axis_category(
        with_categories,
        context,
        categories,
        Xoshiro(1),
    ) === adult
    @test select_axis_category(
        stochastic,
        context,
        categories,
        Xoshiro(1),
    ) in categories
    @test select_axis_category(
        PhysiologicalAgeInitiation(),
        context,
        categories,
        Xoshiro(1),
    ) === juvenile

    duplicate_age = AxisCategory(:other_juvenile; initial_physiological_age=2)
    @test_throws ArgumentError select_axis_category(
        PhysiologicalAgeInitiation(),
        context,
        (juvenile, duplicate_age),
        Xoshiro(1),
    )
    @test_throws ArgumentError AMAPSim._resolved_selected_axis_category(
        :missing,
        categories,
    )
    invalid_rule = CategoryInitiationModel((a, b, c, d) -> :juvenile)
    @test_throws ArgumentError select_axis_category(
        invalid_rule,
        context,
        categories,
        Xoshiro(1),
    )
end

@testitem "Plant templates retain reusable category-initiation models" begin
    root = AxisCategory(:root; initial_physiological_age=1)
    lateral = AxisCategory(:lateral; initial_physiological_age=2)
    initiation = CategoryInitiationModel(context -> :lateral)
    template = PlantTemplate(
        :branched_plant;
        axis_categories=(root, lateral),
        initial_axis_category=:root,
        initiation,
    )
    compiled = compile_plant_template(template)

    @test template.initiation === initiation
    @test compiled.parameters.amapsim.initiation === initiation
    @test_throws ArgumentError PlantTemplate(
        :invalid_initiation;
        axis_categories=(root,),
        initiation=:not_a_model,
    )
end
