# [Native scene editor](@id native-scene-editor)

AMAPSim's optional Bonito v5 extension edits the same [`PlantTemplate`](@ref),
[`PlantInstance`](@ref), and [`SceneDefinition`](@ref) values used by scripts.
It does not maintain a second project format or simulation engine.

To calibrate the dimensions and developmental transitions of an existing
FPA, open the reference-axis workshop. Its table, curves and simulation view
share the same file. [Reference-axis workshop](67-historical-workflow.md)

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

## Edit a plant profile

Open a trusted local schema-version-2 profile with [`profile_editor`](@ref).
The following example opens the maize profile and its neighbouring FPA.

```julia
using AMAPSim, Bonito

path = joinpath(pkgdir(AMAPSim), "examples", "profiles", "maize.toml")
editor = profile_editor(path)
display(editor.app)
```

In **Adjust a parameter**, select `organs.Leaf.shape.lengths_m`, choose
**Rank 3**, enter `0.124` metres and press **Apply value**. The editor uses
[`with_parameter`](@ref) to validate the change. It marks the edited series
with origin `user` and source `Bonito`. The previous measurements and their
provenance remain in the original file. Models with nested numeric series
offer a separate position for each physiological age and rank.

**Effective parameters** shows the resolved values, units, model references
and provenance returned by [`inspect_profile`](@ref). Filter the table by
name or source and expand a series to inspect the full list. To change a
model or a nonnumeric field, edit the TOML and click **Validate**. When
editing the TOML directly, update provenance alongside any changed values.
A failed validation preserves the draft and the last valid profile.
**Restore validated** discards the draft. Resolve pending TOML changes
before applying a guided edit.

```julia
current = editor_profile(editor)
validated = editor_toml(editor)
draft = editor_toml(editor; draft=true)
ok = load_editor_toml!(editor, validated)
```

Validation uses [`profile_registry`](@ref) by default. Supply a trusted
`registry` keyword to use your own models. The editor fixes
`architecture.source` to the initial relative file name before resolving
any draft. To switch architecture, open a different profile in Julia.

**Download validated TOML** exports only the latest valid canonical profile.
Canonical serialization pins the architecture digest and rewrites formatting
without retaining comments. Keep the referenced architecture at the same
relative path when reopening the downloaded file. Editing and downloading
leave the original profile and architecture files unchanged.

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

## Compare coupled Rauh and Merisier growth

The optional GLMakie visualizer provides a two-pane comparison using the native
architecture engine, ArchimedLight and PlantBiophysics. Start Kaimon with the
`examples/interactive_growth` project active (Julia 1.12 or later), then run on
its main thread (`mt=true`):

```julia
using AMAPSim
include(joinpath(pkgdir(AMAPSim), "examples", "interactive_growth", "viewer.jl"))
comparison = AMAPSimGrowthViewer.create_coupled_viewer(profile=:rauh)
```

Choose Rauh or Merisier and set the initial carbon reserves, structural density,
leaf width/diameter ratio and construction cost. **Run abundant + limited** starts two fresh
simulations with the same seed, FPA and horizon. Their only difference is the
initial resource budget. Units are shown next to every carbon field.

Each pane shows realized geometry in metres, constructed/underfunded organs
and its own carbon ledger. Potential architecture and RNG remain equal at
matching developmental controls; limited carbon changes realized size and mass.
The shared history slider
selects detached captures at matching hourly endpoints and virtual stages,
without advancing or rewinding either simulation. Edited inputs leave the last
complete comparison visible, with a label identifying its actual settings.
Invalid input, failed runs and cooperative cancellation preserve that result.

Leaves are selected by explicit native product roles. Light uses opening realized
geometry, followed by FvCB/Medlyn exchange and construction; the display uses the
closing geometry. Leaf temperature and surface conditions are imposed from the
air. The lamina conversion, structural-mass law and physiological coefficients
are illustrative, with no Monteith energy balance or species calibration claimed.
The older [From light to carbon-limited organ growth](@ref) remains a separate
example. These controls do not edit FPA or serialize native TOML bindings.
The optional project pins its measured PlantSimEngine native-boundary revision
until a registered release includes it.

See the [visualizer guide](https://github.com/VEZY/AMAPSim.jl/tree/main/examples/interactive_growth#compare-lightcarbongrowth-scenarios)
for presets, bounds and closure behavior. Close the window with
`comparison.close!()` and wait for `comparison.task` when a worker is active.
