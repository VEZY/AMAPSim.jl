@testmodule NativeApplicationFixtures begin
    using PlantSimEngine

    PlantSimEngine.@process "native_application_probe" verbose = false

    struct NativeApplicationProbe <: AbstractNative_Application_ProbeModel end

    PlantSimEngine.inputs_(::NativeApplicationProbe) = NamedTuple()
    PlantSimEngine.outputs_(::NativeApplicationProbe) = (selection_count=0,)

    function PlantSimEngine.run!(
        ::NativeApplicationProbe,
        status,
        environment,
        constants=nothing,
        context=nothing,
    )
        status.selection_count += 1
        return nothing
    end
end

@testitem "Botanical applications lower directly to PlantSimEngine ModelSpec" setup=[
    NativeApplicationFixtures,
] begin
    using PlantSimEngine

    category = AxisCategory(:short_shoot; initial_physiological_age=2)
    selector = Axes(category=category)
    application = Apply(
        :orientation,
        NativeApplicationFixtures.NativeApplicationProbe();
        on=selector,
        every=2.0,
        output_routing=(selection_count=:stream_only,),
        updates=PlantSimEngine.Updates(:selection_count),
    )
    specification = PlantSimEngine.ModelSpec(application)

    @test application.name === :orientation
    @test application.model isa NativeApplicationFixtures.NativeApplicationProbe
    @test application.on === selector
    @test specification.name === :orientation
    @test specification.model === application.model
    @test specification.applies_to.criteria == (
        selectors=(),
        scale=:Axis,
        kind=:short_shoot,
    )
    @test specification.timestep == 2.0
    @test specification.output_routing == (selection_count=:stream_only,)
    @test only(specification.updates).variables == (:selection_count,)

    direct = PlantSimEngine.Many(; scale=:Axis)
    direct_application = Apply(
        :direct_axis_probe,
        NativeApplicationFixtures.NativeApplicationProbe();
        on=direct,
    )
    @test PlantSimEngine.ModelSpec(direct_application).applies_to === direct
end

@testitem "Bearer-aware selectors preserve property ownership and targets" setup=[
    NativeApplicationFixtures,
] begin
    using PlantSimEngine

    category_axes = Axes(category=:short_shoot)
    selectors = (
        plant=Plant(),
        axes=category_axes,
        meristems=ApicalMeristems(bearer=category_axes),
        growth_units=GrowthUnits(axis=category_axes),
        leaves=Leaves(axis=category_axes),
    )
    applications = (
        Apply(
            :plant_probe,
            NativeApplicationFixtures.NativeApplicationProbe();
            on=selectors.plant,
        ),
        Apply(
            :axis_probe,
            NativeApplicationFixtures.NativeApplicationProbe();
            on=selectors.axes,
        ),
        Apply(
            :meristem_probe,
            NativeApplicationFixtures.NativeApplicationProbe();
            on=selectors.meristems,
        ),
        Apply(
            :growth_unit_probe,
            NativeApplicationFixtures.NativeApplicationProbe();
            on=selectors.growth_units,
        ),
        Apply(
            :leaf_probe,
            NativeApplicationFixtures.NativeApplicationProbe();
            on=selectors.leaves,
        ),
    )

    plant = Object(:plant; scale=:Plant, status=Status())
    short_axis = Object(
        :short_axis;
        scale=:Axis,
        kind=:short_shoot,
        parent=:plant,
        status=Status(),
    )
    long_axis = Object(
        :long_axis;
        scale=:Axis,
        kind=:orthotropic,
        parent=:plant,
        status=Status(),
    )
    short_bud = Object(
        :short_bud;
        scale=:Bud,
        kind=:short_shoot,
        parent=:short_axis,
        status=Status(),
    )
    long_bud = Object(
        :long_bud;
        scale=:Bud,
        kind=:orthotropic,
        parent=:long_axis,
        status=Status(),
    )
    short_growth_unit = Object(
        :short_growth_unit;
        scale=:GrowthUnit,
        kind=:short_shoot,
        parent=:short_axis,
        status=Status(),
    )
    long_growth_unit = Object(
        :long_growth_unit;
        scale=:GrowthUnit,
        kind=:orthotropic,
        parent=:long_axis,
        status=Status(),
    )
    short_leaf = Object(
        :short_leaf;
        scale=:Leaf,
        kind=:short_shoot,
        parent=:short_axis,
        status=Status(),
    )
    long_leaf = Object(
        :long_leaf;
        scale=:Leaf,
        kind=:orthotropic,
        parent=:long_axis,
        status=Status(),
    )
    model = CompositeModel(
        plant,
        short_axis,
        long_axis,
        short_bud,
        long_bud,
        short_growth_unit,
        long_growth_unit,
        short_leaf,
        long_leaf;
        applications=AMAPSim._lower_applications(applications),
    )
    compiled = PlantSimEngine.Advanced.refresh_bindings!(model)
    targets = Dict(
        application.id => getfield.(application.target_ids, :value)
        for application in compiled.applications
    )

    @test selectors.meristems.bearer === category_axes
    @test selectors.growth_units.axis === category_axes
    @test selectors.leaves.axis === category_axes
    @test targets == Dict(
        :plant_probe => [:plant],
        :axis_probe => [:short_axis],
        :meristem_probe => [:short_bud],
        :growth_unit_probe => [:short_growth_unit],
        :leaf_probe => [:short_leaf],
    )
end

@testitem "Application names and selector forms fail before compilation" setup=[
    NativeApplicationFixtures,
] begin
    model = NativeApplicationFixtures.NativeApplicationProbe()
    first = Apply(:orientation, model; on=Axes())
    duplicate = Apply("orientation", model; on=Axes(category=:other))

    @test_throws ArgumentError Apply(Symbol(""), model; on=Axes())
    @test_throws ArgumentError Apply(Symbol("not-an-identifier"), model; on=Axes())
    @test_throws ArgumentError Apply(:invalid_target, model; on=:axes)
    @test_throws ArgumentError Axes(category=Symbol(""))
    @test_throws ArgumentError Axes(category=1)
    @test_throws ArgumentError ApicalMeristems(bearer=Leaves())
    @test_throws ArgumentError GrowthUnits(axis=Plant())
    @test_throws ArgumentError Leaves(axis=Plant())
    @test_throws ArgumentError AMAPSim._validated_applications((first, duplicate))
    @test_throws ArgumentError AMAPSim._validated_applications((first, model))
end
