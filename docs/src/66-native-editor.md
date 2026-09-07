# [Native scene editor](@id native-scene-editor)

AMAPSim's optional Bonito v5 extension edits the same [`PlantTemplate`](@ref),
[`PlantInstance`](@ref), and [`SceneDefinition`](@ref) values used by scripts.
It does not maintain a second project format or simulation engine.

Load Bonito explicitly to activate the extension:

```julia
using AMAPSim
using Bonito

editor = scene_editor(scene; registry)
display(editor.app)
```

In a plain Julia process, call `Bonito.browser_display()` before `display` to
open the live app in a browser. Notebook environments can display `editor.app`
directly.

## What the guided editor changes

The live editor provides forms for:

- adding or changing an axis category and its initial physiological age;
- creating a new template together with its first plant occurrence;
- adding or changing a named application, botanical selector, registered
  model, and TOML-encoded model parameters;
- adding a plant from any template already present in the scene;
- setting a compatible model override for one plant instance;
- loading, validating, marking, and downloading versioned native TOML.

The scene overview uses separate badges for **template default**, **instance
override**, and **object override · script-only**. Object overrides remain
visible, but schema version 1 cannot save them because their object selectors
do not yet have a registered declarative representation.

Model dropdowns are populated only from [`registered_models`](@ref) in the
supplied [`ModelRegistry`](@ref). If a gravitropism, heliotropism,
biomechanical, carbon-allocation, or leaf-growth implementation has not been
registered by AMAPSim, another package, or the user's script, the editor does
not invent one. The help panel names important unavailable extension points
explicitly.

## Transaction and error behavior

Every guided action follows the same boundary:

```mermaid
flowchart LR
    A["Current valid SceneDefinition"] --> B["Build immutable candidate"]
    B --> C["Compile with PlantSimEngine"]
    C --> D["Serialize with the supplied registry"]
    D --> E["Publish new editor scene"]
    B -. error .-> F["Keep current scene and retain draft"]
    C -. error .-> F
    D -. error .-> F
```

An invalid category, selector, unknown registry reference, incompatible
override, or malformed TOML is shown next to the corresponding form. The
editor retains the failed TOML draft and unsaved-state indicator while
[`editor_scene`](@ref) continues to return the last valid definition.

Programmatic access uses the same rules:

```julia
valid_scene = editor_scene(editor)
canonical_source = editor_toml(editor)
possibly_invalid_draft = editor_toml(editor; draft=true)

loaded = load_editor_toml!(editor, source) # true or false
```

`load_editor_toml!` never evaluates Julia source. On failure it returns
`false`, retains `source` as the draft, and leaves `editor_scene(editor)`
unchanged.

## Static overview and help fallback

The documentation and a shareable static export use the read-only mode. The
view renders templates, categories, model ownership, registry metadata, and
unavailable extension points without a live Julia backend:

```@example native-editor-static
using AMAPSim
using Bonito

root = AxisCategory(:orthotropic; initial_physiological_age=1)
lateral = AxisCategory(:plagiotropic; initial_physiological_age=2)
template = PlantTemplate(
    :coffee_demo;
    axis_categories=(root, lateral),
    initial_axis_category=:orthotropic,
)
scene = SceneDefinition(plants=(
    PlantInstance(:coffee_1, template),
    PlantInstance(:coffee_2, template; position=(2.0, 0.0, 0.0)),
))

static_editor = scene_editor(scene; readonly=true)
static_editor.app
```

To publish the same fallback outside Documenter:

```julia
Bonito.export_static("scene-overview.html", static_editor.app)
```

The exported page is intentionally read-only. Interactive edits, Julia-side
validation, and model construction require the live app; the overview and
model-availability help do not.

## Save and reload

The download button emits the canonical TOML of the last valid definition,
not an invalid draft. Load the file in another Julia process with the same
trusted registry:

```julia
loaded = read_native_scene("amapsim-scene.toml"; registry)
model = compile_scene(loaded)
```

This is the native collaboration format. FPA remains a one-way legacy import
boundary and is not written by the editor. See [Native TOML exchange](@ref
native-toml-exchange) for schema versioning and registry-author guidance.
