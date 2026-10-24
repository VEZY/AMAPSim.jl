# [Plant templates, instances, and scenes](@id templates-and-scenes)

A [`PlantTemplate`](@ref) is a reusable declaration. It owns a set of valid
axis categories, chooses the category of the seed axis, and holds named model
applications. It does not own the mutable state of a particular plant.

```@example native-scenes
using AMAPSim
using PlantSimEngine

orthotropic = AxisCategory(:orthotropic; initial_physiological_age=1)
short_shoot = AxisCategory(:short_shoot; initial_physiological_age=4)
monopodial = AxisCategory(:monopodial; initial_physiological_age=2)

coffee = PlantTemplate(
    :coffee;
    species=:coffea_arabica,
    axis_categories=(orthotropic, short_shoot),
    initial_axis_category=:orthotropic,
    initialization=(internode_length=0.02,),
)

shade_tree = PlantTemplate(
    :shade_tree;
    species=:shade_species,
    axis_categories=(monopodial,),
    initial_axis_category=:monopodial,
)

definition = SceneDefinition(plants=(
    PlantInstance(:coffee_1, coffee),
    PlantInstance(:coffee_2, coffee; position=(2.0, 0.0, 0.0)),
    PlantInstance(:shade_1, shade_tree; position=(4.0, 0.0, 0.0)),
))

model = compile_scene(definition)
(
    runtime=typeof(model),
    instances=getfield.(model.instances, :name),
    same_coffee_template=model.instances[1].template === model.instances[2].template,
    distinct_shade_template=model.instances[1].template !== model.instances[3].template,
)
```

`compile_scene` returns one ordinary `PlantSimEngine.CompositeModel`. There is
no AMAPSim scheduler beside it. Several plants may reuse the same compiled
template, while plants from unrelated templates coexist in the same object
registry.

## Definition, occurrence, and state

The three layers have deliberately different responsibilities:

| Layer | Owns | Does not own |
| --- | --- | --- |
| `PlantTemplate` | category definitions, seed-axis category, named application defaults, initialization metadata | a particular plant's mutable status |
| `PlantInstance` | instance identifier, position/initialization overrides, model overrides | another instance's topology or state |
| `SceneDefinition` | the collection of plants, optional scene applications, environment | a second simulation runtime |

Every call to [`compile_scene`](@ref) creates fresh MTG nodes and
PlantSimEngine `Status` values. Model values in a compiled template may be
shared between instances according to PlantSimEngine's immutable
application-graph contract. Mutable botanical and model state remains attached
to each instance's own objects.

[`compile_plant_template`](@ref) exposes the lower-level compilation boundary.
It returns a `PlantSimEngine.CompositeModelTemplate`; botanical category and
initialization information is retained under `parameters.amapsim` rather than
being reinterpreted by PlantSimEngine.

## Model replacement by scope

An application name is the override key. Given compatible PlantSimEngine
models `default_allocation` and `alternative_allocation`, the declaration is:

```julia
coffee = PlantTemplate(
    :coffee;
    axis_categories=(orthotropic, short_shoot),
    initial_axis_category=:orthotropic,
    applications=(
        Apply(:carbon_allocation, default_allocation; on=Plant()),
    ),
)

control = PlantInstance(:control, coffee)
alternative = replace_model(
    PlantInstance(:alternative, coffee),
    :carbon_allocation,
    alternative_allocation,
)
scene = SceneDefinition(plants=(control, alternative))
```

`replace_model` always returns a new definition and checks the PlantSimEngine
process and variable contract immediately. Its first argument makes the scope
explicit:

```julia
# New default for instances created from this new template.
coffee_with_new_leaves = replace_model(
    coffee,
    :leaf_growth,
    alternative_leaf_growth,
)

# One plant only; other instances keep the template default.
alternative = replace_model(
    PlantInstance(:alternative, coffee),
    :carbon_allocation,
    alternative_allocation,
)
```

After compilation, an exceptional existing organ can be edited
transactionally through the same name:

```julia
edited_model = replace_model(
    model,
    :alternative,
    axis_object.id,
    :axis_orientation,
    alternative_orientation,
)
```

This last form delegates to PlantSimEngine's graph-edit transaction. It checks
that the object belongs to the plant and returns a new validated
`CompositeModel`; `model` remains unchanged. The equivalent four-argument
compiled-model form replaces an application for the whole plant instance.

These operations edit configuration. They do not mutate a live `Simulation`
or migrate its state. Recompile before running, or use a predeclared switching
model when the biological hypothesis itself changes during a simulation.

## Predeclared switching during a simulation

[`SwitchingModel`](@ref) keeps one compiled application and chooses between
contract-compatible algorithms for each call. A reusable rule extends
[`select_model_variant`](@ref):

```julia
struct DevelopmentPhase
    adult_at::Float64
end

function AMAPSim.select_model_variant(
    rule::DevelopmentPhase,
    status,
    environment,
    constants,
    context,
)
    return context.time < rule.adult_at ? :juvenile : :adult
end

allocation = SwitchingModel(
    (
        juvenile=juvenile_allocation,
        adult=adult_allocation,
    );
    select=DevelopmentPhase(20.0),
)
coffee = replace_model(coffee, :carbon_allocation, allocation)
```

The rule may use object status, environment, constants, or PlantSimEngine's
runtime context. Function rules are convenient in scripts; named rule types
are reusable and can define explicit serialization policy in a model registry.
Every variant must expose the same complete PlantSimEngine interface: process,
status and environment ports, scientific variable contracts, clock, output
policies and hints. The wrapper preserves the declared `VariableContract`s,
including units, basis, temporal meaning, aggregation and extent, so connected
models retain PlantSimEngine's compatibility checks. A change of units or
normalization requires an explicit adapter before connecting the models.

All variants intentionally share the same object status. The application graph
does not change when the selected variant changes.

This is a biological switching model, not arbitrary live graph mutation. A
change that needs a different variable contract or state representation still
requires stopping, rebuilding, and an explicit state-migration procedure.

## Category labels and lifecycle growth

The explicit `AxisCategory` attribute remains on an axis. During compilation,
the axis category also becomes PlantSimEngine's `kind` label for that axis and
objects borne by it. This lets the ownership-aware selectors from
[Applications and botanical selectors](@ref applications-and-selectors) use
ordinary PlantSimEngine target matching.

The MTG-backed runtime retains this mapping for lifecycle additions. An organ
created with `PlantSimEngine.add_organ!` below an instance axis inherits the
instance's species and the owning axis's category label, then joins matching
precompiled `Many(...)` applications at the next lifecycle barrier.

The native compiler seeds one minimal plant topology per instance. Legacy FPA
architecture can enter the same layer through [`import_fpa`](@ref). FPA
remains an import format; this API does not introduce an FPA writer.
