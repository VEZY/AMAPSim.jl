@testmodule NativeFpaImportSupport begin
    using AMAPSim
    using AMAPSim.Modeling
    using MultiScaleTreeGraph
    using PlantSimEngine
    using TOML

    const FIXTURE_ROOT = joinpath(pkgdir(AMAPSim), "test", "fixtures", "reference")

    function fixture(case_name)
        case_root = joinpath(FIXTURE_ROOT, case_name)
        manifest = TOML.parsefile(joinpath(case_root, "fixture.toml"))
        parameter_path = joinpath(case_root, manifest["parameter_file"])
        return (; manifest, parameter_path)
    end

    function scene_root(node)
        current = node
        while parent(current) !== nothing
            current = parent(current)
        end
        return current
    end
end

@testitem "FPA import owns neutral categories and preserves provenance" setup=[
    NativeFpaImportSupport,
] begin
    fixture = NativeFpaImportSupport.fixture("synthetic_immediate_stage1")
    parameters = read_parameters(fixture.parameter_path)

    template = @test_logs (:warn, r"neutral adapter categories") import_fpa(
        parameters;
        id=:legacy_synthetic,
    )
    @test template.parameters === parameters
    @test template.initial_axis_category === :fpa_pa_1
    @test template.initiation isa PhysiologicalAgeInitiation
    @test only(template.applications).name === :architecture_development
    @test only(template.applications).model isa ArchitectureDevelopment{Float64}
    @test template.initialization.runtime_scaffold === true
    @test template.initialization.internode_length ==
          parameters.initialization.initial_truncated_internode_length
    @test template.initialization.internode_width ==
          parameters.initialization.initial_truncated_internode_diameter
    @test getfield.(template.axis_categories, :id) ==
          Tuple(Symbol.("fpa_pa_" .* string.(1:11)))
    @test getfield.(template.axis_categories, :initial_physiological_age) ==
          Tuple(1:11)

    named_mapping = Dict(
        age => AxisCategory(Symbol("known_age_", age); initial_physiological_age=age)
        for age in 1:11
    )
    mapped = import_fpa(
        IOBuffer(read(fixture.parameter_path, String));
        id=:mapped,
        source="memory fixture",
        category_mapping=named_mapping,
    )
    @test mapped.initial_axis_category === :known_age_1
    @test mapped.parameters.source.path == "memory fixture"
    @test mapped.parameters.source.sha256 == parameters.source.sha256
    @test getfield.(mapped.axis_categories, :id) ==
          Tuple(Symbol.("known_age_" .* string.(1:11)))

    @test_throws ArgumentError import_fpa(
        parameters;
        id=:missing,
        category_mapping=Dict(age => named_mapping[age] for age in 1:10),
    )
    @test_throws ArgumentError import_fpa(
        parameters;
        id=:wrong_age,
        category_mapping=merge(
            named_mapping,
            Dict(2 => AxisCategory(:wrong; initial_physiological_age=3)),
        ),
    )
    @test :legacy_match ∉ fieldnames(AxisCategory)
    @test :legacy_match ∉ fieldnames(PlantTemplate)
    @test :legacy_match ∉ fieldnames(PlantInstance)
    @test :write_parameters ∉ names(AMAPSim)
end

@testitem "Representative FPA imports reproduce legacy development exactly" setup=[
    NativeFpaImportSupport,
] begin
    using MultiScaleTreeGraph
    using PlantSimEngine
    using AMAPSim.Modeling

    for case_name in (
        "synthetic_immediate_stage1",
        "synthetic_delayed_stage1",
        "synthetic_traumatic_stage1",
    )
        fixture = NativeFpaImportSupport.fixture(case_name)
        stage = fixture.manifest["stage"]
        seed = fixture.manifest["seed"]
        parameters = read_parameters(fixture.parameter_path)
        direct = generate_plant(parameters; stage, seed)

        template = import_fpa(
            parameters;
            id=Symbol(case_name),
            warn_on_neutral_categories=false,
        )
        definition = SceneDefinition(plants=(
            PlantInstance(:plant, template; seed),
        ))
        model = compile_scene(definition)
        advance_to!(model, stage; outputs=:none)

        plant = source_node(model, only(model_objects(model; scale=:Plant)))
        plant[:Stage] = stage
        imported_scene = NativeFpaImportSupport.scene_root(plant)
        @test event_table(model) == event_table(direct)
        @test summary_table(imported_scene) == summary_table(direct)
        @test topology_signature(imported_scene) == topology_signature(direct)

        axes = filter(
            node -> symbol(node) == :Axis,
            collect(traverse(imported_scene, identity)),
        )
        categories = Dict(category.id => category for category in template.axis_categories)
        @test !isempty(axes)
        @test all(axes) do axis
            attributes = MultiScaleTreeGraph.node_attributes(axis)
            category = categories[attributes[:AxisCategory]]
            attributes[:InitialPhysiologicalAge] ==
                category.initial_physiological_age
        end
    end
end
