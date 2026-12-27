# [Native TOML exchange](@id native-toml-exchange)

AMAPSim's native exchange format stores plant templates, plant instances,
categories, selectors, named applications, model parameters, and instance
overrides in a versioned TOML document. It complements Julia scripts: scripts
may contain arbitrary models and rules, while TOML accepts only explicitly
registered constructors.

This is not an FPA writer. Legacy FPA remains an import boundary; the native
format describes the Julia/PlantSimEngine model composition directly and does
not promise compatibility with historical C++ software.

## Register a reusable model

A registry reference has the stable form `Namespace.Name@version`. A
registration declares the Julia model type, its parameter schema, and how to
construct and inspect it. Here is a complete category-initiation extension:

```@example native-registry
using AMAPSim

struct FixedCategory <: AbstractAxisCategoryInitiationModel
    category::Symbol
end

FixedCategory(; category) = FixedCategory(category)

function AMAPSim.select_axis_category(
    model::FixedCategory,
    context,
    categories,
    rng,
)
    return model.category
end

registry = ModelRegistry()
register_model!(
    registry,
    "Example.FixedCategory@1",
    FixedCategory;
    parameters=(
        category=ModelParameterSpec(Symbol),
    ),
)

collect(keys(registry))
```

`ModelParameterSpec` accepts `default`, inclusive `minimum` and `maximum`
bounds, and an `allowed` collection. Integer, floating-point, string, symbol,
boolean, and TOML-safe structured values are validated before a registered
constructor is called. The same registration API applies to concrete
`PlantSimEngine.AbstractModel` types used by [`Apply`](@ref).

By default, construction calls `ModelType(; parameters...)` and extraction
reads properties with the schema's names. Models with another representation
can supply `construct=values -> ...` and `extract=model -> (...)`. These are
trusted Julia functions installed by the package or script that builds the
registry; they are never read from TOML.

Register each Julia model type once. A scene names the exact versioned
reference used to construct the model. Export requires a single matching
registration for each model.

## Describe the editor palette

[`registered_models`](@ref) exposes only stable presentation metadata, sorted
by versioned reference:

```@example native-registry
metadata = registered_models(registry)
(
    references=getproperty.(metadata, :reference),
    parameter_names=keys(last(metadata).parameters),
)
```

Each record contains `reference`, `model_type`, and the named tuple of
[`ModelParameterSpec`](@ref) values. Constructor and extractor closures stay
private to the registry. The [Bonito editor](@ref native-scene-editor) uses
this view for its model dropdown and parameter help, so an unregistered or
script-only model is never presented as safely exchangeable.

## Write and read a scene

```@example native-toml
using AMAPSim

root = AxisCategory(:root; initial_physiological_age=1)
lateral = AxisCategory(:lateral; initial_physiological_age=2)

template = PlantTemplate(
    :example;
    axis_categories=(root, lateral),
    initiation=PhysiologicalAgeInitiation(),
    parameters=(cultivar=:demonstration,),
)
scene = SceneDefinition(
    plants=(
        PlantInstance(:plant_1, template),
        PlantInstance(:plant_2, template; position=(2.0, 0.0, 0.0)),
    ),
)

buffer = IOBuffer()
write_native_scene(buffer, scene)
seekstart(buffer)
loaded = read_native_scene(buffer)

(
    plant_count=length(loaded.plants),
    shared_template=loaded.plants[1].template === loaded.plants[2].template,
)
```

The path form publishes atomically in an existing directory and does not
replace a file unless `overwrite=true`:

```julia
write_native_scene("coffee.toml", scene; registry)
loaded = read_native_scene("coffee.toml"; registry)
```

Unchanged definitions are emitted in deterministic order with
`TOML.print(...; sorted=true)`. Template definitions are sorted by identifier;
plant order and application order remain meaningful and are preserved.

## Schema version 1

Every plant entry requires a nonnegative integer `seed`. The writer records
the seed even when the plant uses the default value of zero. Each plant has
its own random state. Values above TOML's signed 64-bit limit use an explicit
`uint64` tag.

```toml
format = "AMAPSim.native_scene"
schema_version = 1

[scene]
applications = []

[[templates]]
id = "coffee"
initial_axis_category = "root"
applications = []

[[templates.axis_categories]]
id = "root"
initial_physiological_age = 1

[templates.initialization]
stage = 0
internode_length = 0.0
internode_width = 0.0
runtime_scaffold = false

[templates.initialization.position]
__amapsim_type = "tuple"
values = [0.0, 0.0, 0.0]

[templates.parameters]

[[plants]]
id = "coffee_1"
template = "coffee"
seed = 0
overrides = []

[plants.initialization]
stage = 0
internode_length = 0.0
internode_width = 0.0
runtime_scaffold = false

[plants.initialization.position]
__amapsim_type = "tuple"
values = [0.0, 0.0, 0.0]
```

Registered model records occur in a template initiation slot, an application,
or a plant override:

```toml
[[templates.applications]]
name = "carbon_allocation"
model = "Example.ProportionalAllocation@1"

[templates.applications.on]
entity = "plant"

[templates.applications.parameters]
reserve_fraction = 0.15
```

Selector `entity` values are `plant`, `axis`, `apical_meristem`, `growth_unit`,
and `leaf`. Axis categories are owned by axes: meristem selectors use a nested
`bearer` axis table, while growth-unit and leaf selectors use a nested `axis`
table. This preserves the ownership semantics of the Julia selectors.

TOML has no native symbol, tuple, or `nothing` value. Schema version 1 uses
small tables with the reserved `__amapsim_type` key for those values. User
parameter tables cannot use that reserved key.

## Validation and safety boundary

Loading validates the schema version, every field name, duplicate template,
plant, application, and override identifiers, selectors, registry references,
model roles, required parameters, types, and ranges. An unknown version or
model reference fails before scene construction.

No TOML string is parsed or evaluated as Julia. A value such as
`"begin; marker[] = true; end"` remains a string and cannot become executable
source.
Only a constructor already installed in the supplied [`ModelRegistry`](@ref)
may create a model.

Schema version 1 deliberately rejects elements that do not yet have a safe
declarative representation:

- anonymous [`CategoryInitiationModel`](@ref) rules and unregistered
  PlantSimEngine models;
- direct PlantSimEngine multiplicity selectors;
- unregistered scene objects and per-object `Override` selectors;
- arbitrary structs inside model, template, environment, or application
  parameters.

Template parameters currently round-trip when they are composed of TOML-safe
scalars, arrays, tuples, symbols, `nothing`, dictionaries, and named tuples.
FPA-imported templates retain their complete `AMAPSimParameters` provenance.
That legacy structure is intentionally not serialized as a native model
definition: create a registry-backed native template for editable TOML, and
keep the original FPA as the immutable imported artifact.

## Experimental single-plant profiles

A profile is the entry point for one species. Its TOML file declares a
template, a local architecture source, leaf models and parameter origins.
The FPA remains the source of botanical events. The profile reader uses the
existing AMAPSim parameter loader and the same simulation as a direct FPA run.

```julia
using AMAPSim
dir = joinpath(pkgdir(AMAPSim), "examples", "profiles")
path = joinpath(dir, "maize.toml")
validate_profile(path)
available_models(:Leaf)
describe_model(:RankedBlade)
profile = read_profile(path)
inspect_profile(profile).parameters

plant = generate_plant(path; seed=2026)
advance_to!(plant, 10)
trial = with_parameter(plant, "organs.Leaf.shape.bend_deg", 40.0)
original = profile_geometry(plant)
variant = profile_geometry(trial)
@assert isequal(event_table(plant), event_table(trial))
```

Changing a parameter on a generated plant gives a second **view** of the
same simulation. Advancing either view advances both. For independent
runs, edit the profile first and generate a new plant from each profile.
The default origin of an edited field is `user`. Save a variant with
`write_profile("trial.toml", trial.profile)` in a directory containing
the unchanged architecture at its declared relative path. The writer
records its SHA-256 digest. The run manifest includes the resolved profile.

For a compound leaf, one AMAPSim production owns the petiole, rachis and
leaflet meshes. Compare shapes on a single simulated plant with a Makie
backend loaded.

```julia
using CairoMakie
palm = generate_plant(joinpath(dir, "pb121.toml"); stage=10, seed=2026)
plantviz(palm; bending=:planar)
plantviz(palm; bending=:prescribed)
```

The example's default `:balanced` mode and `:vpalm` need
`PlantGeom.bend_axis` from [PlantGeom PR 193](https://github.com/VEZY/PlantGeom.jl/pull/193).
The two explicit overrides above also work without that API. The detached
pinnate scene uses metres. Existing simple-leaf geometry uses centimetres.
Botanical MTG export works for both. OPF currently supports simple leaves.

### File contract

* Use `format = "AMAPSim.native_scene"`, `schema_version = 2` and one
  `[[templates]]` entry. Use [`read_profile`](@ref) for this experimental
  subset. The version-1 reader [`read_native_scene`](@ref) keeps its existing
  multi-instance scene contract.
* `templates.architecture.source` names a file under the profile directory.
  For an FPA, map production names to roles with
  `[templates.architecture.products]`, e.g. `Lamina = "Leaf"`. There is no
  implicit DTA search. A reference-axis workshop (`.axis.toml`) already
  supplies its production roles.
* Model names are versioned references in [`profile_registry`](@ref).
  The reader checks keys, parameter types, dimensions and declared roles
  before simulation. A rank encountered only during growth can still
  exceed a tabulated range at geometry construction.
* The Julia API, Bonito profile editor and [command line](@ref command-line-application)
  expose the same effective parameter values, units and origins. See
  `examples/profiles` for runnable files and calibration notes.
