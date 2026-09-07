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

Several versions of one identifier may be registered for loading older files.
When the same Julia type has several registered versions, export uses the
highest version; registering the same type under unrelated identifiers is
rejected as ambiguous.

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

Every document has these top-level fields:

Each plant's nonnegative integer `seed` is optional on input for backward
compatibility, defaults to zero, and is always emitted. This keeps stochastic
instances reproducible without sharing random state between plants. Values
above TOML's signed 64-bit integer limit use an explicit, validated `uint64`
tag rather than executable code.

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
