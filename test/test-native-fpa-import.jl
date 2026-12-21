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
          Symbol.("fpa_pa_" .* string.(1:11))
    @test getfield.(template.axis_categories, :initial_physiological_age) ==
          collect(1:11)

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
        category_mapping=Dict(age => named_mapping[age] for age in 2:11),
    )
    @test_throws ArgumentError import_fpa(
        parameters;
        id=:wrong_age,
        category_mapping=merge(
            named_mapping,
            Dict(2 => AxisCategory(:wrong; initial_physiological_age=3)),
        ),
    )
    sparse = import_fpa(parameters; id=:sparse, category_mapping=Dict(1 => named_mapping[1]))
    @test sparse.axis_categories == (named_mapping[1],)
    @test_throws ArgumentError advance_to!(
        compile_scene(SceneDefinition(plants=(PlantInstance(:plant, sparse; seed=1),))),
        1; outputs=:none,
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

@testitem "FPA interpolation bounds do not allocate botanical categories" setup=[BotanicalArchitectureFixtures] begin
    using AMAPSim.Modeling
    using PlantSimEngine
    # Zero in file coordinates becomes -1 in lookup coordinates.
    p = BotanicalArchitectureFixtures.parameters(
        maximum_reference_age="0 2 0 9999 1 9999",
        lateral_nature=0.0, axillary_probability=1.0,
        immediate_minimum_jump=-2002.0, maximum_branching_order=1.0,
    )
    template = import_fpa(p; id=:wide, warn_on_neutral_categories=false)
    ages = template.axis_categories
    @test sizeof(ages) == sizeof(Int)
    @test length(ages) >= 10_000
    @test ages[2002].id === :fpa_pa_2002
    @test_throws BoundsError ages[0]
    @test AMAPSim._category_by_id(ages, :fpa_pa_02002) === nothing
    @test AMAPSim._category_by_id(ages, :other) === nothing
    @test AMAPSim._category_by_id(ages, :fpa_pa_0) === nothing
    # Delayed and traumatic jumps may use 99_999 to signal inhibition.
    context = AxisInitiationContext(;
        bearer_axis_id=1, bearer_category=:fpa_pa_1,
        bearer_current_physiological_age=1, growth_unit_physiological_age=1,
        position=0, zone=1, branching_type=:traumatic, lateral_production=1,
        slot=1, time=1.0, environment=nothing, proposed_initial_physiological_age=99_999,
    )
    late = select_axis_category(template.initiation, context, ages, nothing)
    @test late.id === :fpa_pa_99999
    @test AMAPSim._resolved_selected_axis_category(late, ages) == late
    @test AMAPSim._category_by_id(ages, :fpa_pa_2002) == ages[2002]
    tree = generate_plant(p; stage=1, seed=3)
    model = compile_scene(SceneDefinition(plants=(PlantInstance(:plant, template; seed=3),)))
    advance_to!(model, 1; outputs=:none)
    @test isequal(event_table(model), event_table(tree))
    @test any(model_objects(model; scale=:Axis)) do obj
        source_node(model, obj)[:AxisCategory] == :fpa_pa_2002
    end
end
