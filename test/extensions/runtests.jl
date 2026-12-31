using AMAPSim
using Bonito
using CairoMakie
using PlantSimEngine
using Test

CairoMakie.activate!()

include("reference_axis_model.jl")
include("reference_axis_views.jl")
include("workshop_symbols.jl")
include("lateral_model.jl")
include("control_age_moves.jl")
include("lateral_replay.jl")
include("metamorphosis.jl")
include("zero_replay.jl")
include("new_plant_model.jl")
include("growth_unit_editor.jl")
include("workshop_roles.jl")
include("pick_segments.jl")
include("workshop_geometry.jl")
include("reference_columns.jl")
include("axis_surface_editor.jl")
include("branch_editor.jl")
include("organ_editor.jl")

include("plantviz.jl")

PlantSimEngine.@process "editor_carbon" verbose = false
PlantSimEngine.@process "editor_incompatible" verbose = false

struct EditorAllocation <: AbstractEditor_CarbonModel
    fraction::Float64
end

EditorAllocation(; fraction) = EditorAllocation(fraction)

struct EditorIncompatible <: AbstractEditor_IncompatibleModel end

PlantSimEngine.inputs_(::EditorAllocation) = NamedTuple()
PlantSimEngine.outputs_(::EditorAllocation) = (allocated_carbon=0.0,)
PlantSimEngine.inputs_(::EditorIncompatible) = NamedTuple()
PlantSimEngine.outputs_(::EditorIncompatible) = (wrong_output=0.0,)

function PlantSimEngine.run!(
    model::EditorAllocation,
    status,
    environment,
    constants=nothing,
    context=nothing,
)
    status.allocated_carbon = model.fraction
    return nothing
end

function PlantSimEngine.run!(
    ::EditorIncompatible,
    status,
    environment,
    constants=nothing,
    context=nothing,
)
    status.wrong_output = 1.0
    return nothing
end

function editor_fixture()
    registry = ModelRegistry()
    register_model!(
        registry,
        "AMAPSimTests.EditorAllocation@1",
        EditorAllocation;
        parameters=(
            fraction=ModelParameterSpec(Float64; minimum=0.0, maximum=1.0),
        ),
    )
    register_model!(
        registry,
        "AMAPSimTests.EditorIncompatible@1",
        EditorIncompatible,
    )
    category = AxisCategory(:orthotropic; initial_physiological_age=1)
    template = PlantTemplate(
        :coffee;
        axis_categories=(category,),
        applications=(Apply(
            :carbon_allocation,
            EditorAllocation(0.2);
            on=Plant(),
        ),),
    )
    scene = SceneDefinition(plants=(
        PlantInstance(:coffee_1, template),
        PlantInstance(:coffee_2, template; position=(1.0, 0.0, 0.0)),
    ))
    return (; registry, scene)
end

@testset "AMAPSim Bonito v5 editor" begin
    @test pkgversion(Bonito).major == 5
    @test Base.get_extension(AMAPSim, :AMAPSimBonitoExt) !== nothing

    fixture = editor_fixture()
    editor = scene_editor(fixture.scene; registry=fixture.registry)
    controls = editor.controls

    controls.template_category.category.value[] = "plagiotropic"
    controls.template_category.age.value[] = 2.0
    controls.template_category.apply.value[] = true
    edited = editor_scene(editor)
    @test getproperty.(edited.plants[1].template.axis_categories, :id) ==
          (:orthotropic, :plagiotropic)
    @test edited.plants[1].template === edited.plants[2].template

    controls.override.plant.value[] = "coffee_1"
    controls.override.application.value[] = "carbon_allocation"
    controls.override.model.value[] = "AMAPSimTests.EditorAllocation@1"
    controls.override.parameters.value[] = "fraction = 0.8"
    controls.override.apply.value[] = true
    edited = editor_scene(editor)
    @test edited.plants[1].overrides.carbon_allocation.fraction == 0.8
    @test isempty(edited.plants[2].overrides)
    @test editor.dirty[]

    saved = editor_toml(editor)
    reloaded_editor = scene_editor(fixture.scene; registry=fixture.registry)
    @test load_editor_toml!(reloaded_editor, saved)
    @test editor_toml(reloaded_editor) == saved
    reloaded = editor_scene(reloaded_editor)
    @test getproperty.(reloaded.plants[1].template.axis_categories, :id) ==
          (:orthotropic, :plagiotropic)
    @test reloaded.plants[1].overrides.carbon_allocation.fraction == 0.8
    compiled = compile_scene(reloaded)
    @test length(compiled.instances) == 2
    @test compiled.instances[1].overrides.carbon_allocation.fraction == 0.8
    @test isempty(compiled.instances[2].overrides)

    valid_scene = editor_scene(editor)
    controls.template_category.age.value[] = 0.0
    controls.template_category.apply.value[] = false
    @test editor_scene(editor) === valid_scene
    @test occursin("at least one", editor.messages.category[])

    controls.application.name.value[] = "orientation"
    controls.application.model.value[] = "AMAPSimTests.EditorAllocation@1"
    controls.application.parameters.value[] = "fraction = 0.3"
    controls.application.selector.value[] = "axis"
    controls.application.category.value[] = "missing_category"
    controls.application.apply.value[] = true
    @test editor_scene(editor) === valid_scene
    @test occursin("unknown axis category", editor.messages.application[])

    controls.application.model.value[] = "Missing.Model@1"
    controls.application.apply.value[] = false
    @test editor_scene(editor) === valid_scene
    @test occursin("unknown model", editor.messages.application[])

    controls.override.model.value[] = "AMAPSimTests.EditorIncompatible@1"
    controls.override.parameters.value[] = ""
    controls.override.apply.value[] = false
    @test editor_scene(editor) === valid_scene
    @test occursin("incompatible model contract", editor.messages.override[])

    invalid_toml = replace(saved, "initial_physiological_age = 2" =>
                                 "initial_physiological_age = 0"; count=1)
    @test !load_editor_toml!(editor, invalid_toml)
    @test editor_scene(editor) === valid_scene
    @test editor_toml(editor; draft=true) == invalid_toml
    @test occursin("at least one", editor.messages.source[])

    # A form or a save acknowledgement must never replace unvalidated TOML.
    controls.source.save.value[] = true
    @test editor_toml(editor; draft=true) == invalid_toml
    @test editor.dirty[]
    controls.override.model.value[] = "AMAPSimTests.EditorAllocation@1"
    controls.override.parameters.value[] = "fraction = 0.6"
    controls.override.apply.value[] = true
    @test occursin("TOML draft", editor.messages.override[])
    @test editor_toml(editor; draft=true) == invalid_toml
    @test editor_scene(editor) === valid_scene

    controls.source.restore.value[] = true
    @test editor_toml(editor; draft=true) == saved
    @test isempty(editor.messages.source[])
    controls.override.apply.value[] = false
    @test editor_scene(editor).plants[1].overrides.carbon_allocation.fraction == 0.6

    editor.draft[] = saved
    controls.source.apply.value[] = true
    @test editor_scene(editor).plants[1].overrides.carbon_allocation.fraction == 0.8
    @test editor.dirty[]
    controls.source.save.value[] = false
    @test !editor.dirty[]
    @test editor.saved_source[] == saved

    # Reopening the same app must leave every button addressable. Bonito
    # stores generated ids on DOM nodes, so reusing a subtree can cause a
    # button on the second page to target a different element.
    for _ in 1:2
        output = IOBuffer()
        Bonito.export_static(output, editor.app)
        page = String(take!(output))
        ids = [m.captures[1] for m in eachmatch(r"data-jscall-id=\"([^\"]+)\"", page)]
        @test occursin("restore-toml", page)
        @test allunique(ids)
    end

    static_editor = scene_editor(valid_scene; registry=fixture.registry, readonly=true)
    html_path = tempname() * ".html"
    Bonito.export_static(html_path, static_editor.app)
    html = read(html_path, String)
    @test occursin("AMAPSim native plant editor", html)
    @test occursin("Read-only static export", html)
    @test occursin("template default", html)
    @test occursin("instance override", html)
    @test occursin("Heliotropism", html)
end
