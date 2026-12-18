@testmodule NativeTomlFixtures begin
    using AMAPSim
    using PlantSimEngine

    PlantSimEngine.@process "native_toml_probe" verbose = false

    struct NativeTomlProbe <: AbstractNative_Toml_ProbeModel
        gain::Float64
        label::Symbol
    end

    NativeTomlProbe(; gain, label=:default) = NativeTomlProbe(gain, label)

    PlantSimEngine.inputs_(::NativeTomlProbe) = NamedTuple()
    PlantSimEngine.outputs_(::NativeTomlProbe) = (native_toml_value=0.0,)

    function PlantSimEngine.run!(
        model::NativeTomlProbe,
        status,
        environment,
        constants=nothing,
        context=nothing,
    )
        status.native_toml_value = model.gain
        return nothing
    end

    function registry()
        registry = ModelRegistry()
        register_model!(
            registry,
            "AMAPSimTests.NativeTomlProbe@1",
            NativeTomlProbe;
            parameters=(
                gain=ModelParameterSpec(Float64; minimum=0.0, maximum=10.0),
                label=ModelParameterSpec(Symbol; default=:default),
            ),
        )
        return registry
    end

    function scene()
        registry = NativeTomlFixtures.registry()
        root = AxisCategory(:root; initial_physiological_age=1)
        lateral = AxisCategory(:lateral; initial_physiological_age=2)
        coffee = PlantTemplate(
            :coffee;
            axis_categories=(root, lateral),
            initial_axis_category=:root,
            initiation=PhysiologicalAgeInitiation(),
            applications=(
                Apply(
                    :allocation,
                    NativeTomlProbe(; gain=1.0, label=:coffee);
                    on=Plant(),
                ),
            ),
            species=:coffea,
            initialization=(position=(1.0, 0.0, 0.0),),
            parameters=(cultivar=:demo, weights=(1.0, 2.0)),
        )
        shade = PlantTemplate(
            :shade;
            axis_categories=(root,),
            applications=(
                Apply(
                    :orientation,
                    NativeTomlProbe(; gain=3.0, label=:shade);
                    on=Axes(category=:root),
                ),
            ),
            species=:shade_tree,
        )
        definition = SceneDefinition(
            plants=(
                PlantInstance(:coffee_1, coffee),
                PlantInstance(
                    :coffee_2,
                    coffee;
                    position=(2.0, 0.0, 0.0),
                    seed=42,
                    overrides=(
                        allocation=NativeTomlProbe(; gain=2.0, label=:override),
                    ),
                ),
                PlantInstance(:shade_1, shade; seed=typemax(UInt64)),
            ),
            applications=(
                Apply(
                    :leaf_probe,
                    NativeTomlProbe(; gain=4.0, label=:scene);
                    on=Leaves(axis=Axes(category=:lateral)),
                ),
            ),
            environment=(site=:plot_a, coordinates=(44.0, 3.0)),
        )
        return (; registry, definition)
    end
end

@testitem "Model registry enforces stable references and parameter schemas" setup=[
    NativeTomlFixtures,
] begin
    using PlantSimEngine

    registry = NativeTomlFixtures.registry()

    @test length(registry) == 2
    @test haskey(registry, "AMAPSim.PhysiologicalAgeInitiation@1")
    @test haskey(registry, "AMAPSimTests.NativeTomlProbe@1")
    @test !haskey(registry, "not a reference")
    metadata = registered_models(registry)
    @test getproperty.(metadata, :reference) == [
        "AMAPSim.PhysiologicalAgeInitiation@1",
        "AMAPSimTests.NativeTomlProbe@1",
    ]
    probe_metadata = last(metadata)
    @test probe_metadata.model_type === NativeTomlFixtures.NativeTomlProbe
    @test keys(probe_metadata.parameters) == (:gain, :label)
    @test probe_metadata.parameters.gain.minimum == 0.0
    @test probe_metadata.parameters.gain.maximum == 10.0
    @test_throws ArgumentError register_model!(
        registry,
        "AMAPSimTests.NativeTomlProbe@2",
        NativeTomlFixtures.NativeTomlProbe;
        parameters=(
            gain=ModelParameterSpec(Float64; minimum=0.0, maximum=10.0),
            label=ModelParameterSpec(Symbol; default=:default),
        ),
    )
    record = AMAPSim._registered_model_record(
        registry,
        NativeTomlFixtures.NativeTomlProbe(; gain=1.0),
        "test model",
    )
    @test record.reference == "AMAPSimTests.NativeTomlProbe@1"
    @test_throws ArgumentError AMAPSim._construct_registered_model(
        registry,
        "AMAPSimTests.NativeTomlProbe@9",
        (gain=1.0,),
        PlantSimEngine.AbstractModel,
        "test model",
    )
    @test_throws ArgumentError register_model!(
        registry,
        "missing-version",
        NativeTomlFixtures.NativeTomlProbe,
    )
    @test_throws ArgumentError register_model!(
        registry,
        "Other.Probe@1",
        NativeTomlFixtures.NativeTomlProbe,
    )
    @test_throws ArgumentError ModelParameterSpec(
        Float64;
        minimum=2.0,
        maximum=1.0,
    )
    @test_throws DomainError AMAPSim._construct_registered_model(
        registry,
        "AMAPSimTests.NativeTomlProbe@1",
        (gain=11.0,),
        PlantSimEngine.AbstractModel,
        "test model",
    )
    @test_throws ArgumentError AMAPSim._construct_registered_model(
        registry,
        "AMAPSimTests.NativeTomlProbe@1",
        (gain=1.0, unknown=true),
        PlantSimEngine.AbstractModel,
        "test model",
    )
end

@testitem "Heterogeneous native scenes round-trip byte-stably through TOML" setup=[
    NativeTomlFixtures,
] begin
    using MultiScaleTreeGraph
    using PlantSimEngine

    fixture = NativeTomlFixtures.scene()
    first_io = IOBuffer()
    write_native_scene(first_io, fixture.definition; registry=fixture.registry)
    first_text = String(take!(first_io))

    loaded = read_native_scene(
        IOBuffer(first_text);
        registry=fixture.registry,
        source="round-trip fixture",
    )
    second_io = IOBuffer()
    write_native_scene(second_io, loaded; registry=fixture.registry)
    second_text = String(take!(second_io))

    @test first_text == second_text
    @test length(loaded.plants) == 3
    @test loaded.plants[1].template === loaded.plants[2].template
    @test loaded.plants[1].template.axis_categories == (
        AxisCategory(:root; initial_physiological_age=1),
        AxisCategory(:lateral; initial_physiological_age=2),
    )
    @test loaded.plants[1].template.initiation isa PhysiologicalAgeInitiation
    @test loaded.plants[1].template.parameters == (
        cultivar=:demo,
        weights=(1.0, 2.0),
    )
    @test loaded.plants[2].overrides.allocation.gain == 2.0
    @test loaded.plants[2].overrides.allocation.label === :override
    @test loaded.plants[1].seed === UInt64(0)
    @test loaded.plants[2].seed === UInt64(42)
    @test loaded.plants[3].seed === typemax(UInt64)
    @test loaded.plants[2].initialization.position == (2.0, 0.0, 0.0)
    @test loaded.applications[1].on == Leaves(axis=Axes(category=:lateral))
    @test loaded.environment == (coordinates=(44.0, 3.0), site=:plot_a)

    compiled = compile_scene(loaded)
    run!(compiled; outputs=:none)
    plant_values = Dict(
        object.status.NativePlantInstance => object.status.native_toml_value
        for object in model_objects(compiled; scale=:Plant)
        if hasproperty(object.status, :native_toml_value)
    )
    @test plant_values == Dict(:coffee_1 => 1.0, :coffee_2 => 2.0)
    @test length(model_objects(compiled; scale=:Plant)) == 3

    mktempdir() do directory
        path = joinpath(directory, "scene.toml")
        @test write_native_scene(
            path,
            fixture.definition;
            registry=fixture.registry,
        ) == path
        @test read(path, String) == first_text
        @test_throws ArgumentError write_native_scene(
            path,
            fixture.definition;
            registry=fixture.registry,
        )
        @test write_native_scene(
            path,
            loaded;
            registry=fixture.registry,
            overwrite=true,
        ) == path
        @test read(path, String) == first_text
    end
end

@testitem "Native TOML rejects code, unknown models, and invalid schema data" setup=[
    NativeTomlFixtures,
] begin
    using TOML

    fixture = NativeTomlFixtures.scene()
    io = IOBuffer()
    write_native_scene(io, fixture.definition; registry=fixture.registry)
    document = TOML.parse(String(take!(io)))

    missing_seed = deepcopy(document)
    delete!(first(missing_seed["plants"]), "seed")
    @test_throws "missing required field" read_native_scene(
        IOBuffer(sprint(stream -> TOML.print(stream, missing_seed; sorted=true)));
        registry=fixture.registry,
    )

    future = deepcopy(document)
    future["schema_version"] = 2
    @test_throws ArgumentError read_native_scene(
        IOBuffer(sprint(stream -> TOML.print(stream, future; sorted=true)));
        registry=fixture.registry,
    )

    unknown = deepcopy(document)
    unknown["templates"][1]["applications"][1]["model"] = "Unknown.Model@1"
    @test_throws ArgumentError read_native_scene(
        IOBuffer(sprint(stream -> TOML.print(stream, unknown; sorted=true)));
        registry=fixture.registry,
    )

    out_of_range = deepcopy(document)
    out_of_range["templates"][1]["applications"][1]["parameters"]["gain"] = 99.0
    @test_throws DomainError read_native_scene(
        IOBuffer(sprint(stream -> TOML.print(stream, out_of_range; sorted=true)));
        registry=fixture.registry,
    )

    unknown_selector = deepcopy(document)
    unknown_selector["templates"][1]["applications"][1]["on"] = Dict(
        "entity" => "eval_julia",
    )
    @test_throws ArgumentError read_native_scene(
        IOBuffer(sprint(stream -> TOML.print(stream, unknown_selector; sorted=true)));
        registry=fixture.registry,
    )

    duplicate_application = deepcopy(document)
    push!(
        duplicate_application["templates"][1]["applications"],
        deepcopy(duplicate_application["templates"][1]["applications"][1]),
    )
    @test_throws ArgumentError read_native_scene(
        IOBuffer(sprint(
            stream -> TOML.print(stream, duplicate_application; sorted=true),
        ));
        registry=fixture.registry,
    )

    unknown_field = deepcopy(document)
    unknown_field["execute"] = "marker[] = true"
    @test_throws ArgumentError read_native_scene(
        IOBuffer(sprint(stream -> TOML.print(stream, unknown_field; sorted=true)));
        registry=fixture.registry,
    )

    executed = Ref(false)
    malicious = deepcopy(document)
    malicious["templates"][1]["applications"][1]["model"] =
        "begin; executed[]=true; end@1"
    @test_throws ArgumentError read_native_scene(
        IOBuffer(sprint(stream -> TOML.print(stream, malicious; sorted=true)));
        registry=fixture.registry,
    )
    @test executed[] === false

    root = AxisCategory(:root; initial_physiological_age=1)
    script_only = PlantTemplate(
        :script_only;
        axis_categories=(root,),
        initiation=CategoryInitiationModel(context -> :root),
    )
    scene = SceneDefinition(plants=(PlantInstance(:plant, script_only),))
    @test_throws ArgumentError write_native_scene(
        IOBuffer(),
        scene;
        registry=fixture.registry,
    )
end
