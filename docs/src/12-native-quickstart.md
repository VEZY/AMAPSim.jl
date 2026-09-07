# [Native API quickstart](@id native-api-quickstart)

This guide builds a complete native definition: two user-owned axis
categories, a reusable PlantSimEngine model, two plant templates, three plant
instances, one heterogeneous scene, and a safe TOML round trip. Nothing in the
example depends on a legacy FPA file.

The numerical model is deliberately tiny and pedagogical. It is defined here,
not shipped by AMAPSim, and does not represent calibrated plant height.

## 1. Define the model contract

An AMAPSim application is an ordinary PlantSimEngine model. This example adds
one value to plant-level status on every execution:

```@example native-quickstart
using AMAPSim
using PlantSimEngine

PlantSimEngine.@process "docs_height_increment" verbose = false

struct HeightIncrement <: AbstractDocs_Height_IncrementModel
    increment::Float64
end

HeightIncrement(; increment) = HeightIncrement(increment)

PlantSimEngine.inputs_(::HeightIncrement) = NamedTuple()
PlantSimEngine.outputs_(::HeightIncrement) = (demonstration_height=0.0,)

function PlantSimEngine.run!(
    model::HeightIncrement,
    status,
    environment,
    constants=nothing,
    context=nothing,
)
    status.demonstration_height += model.increment
    return nothing
end

height_application(increment) = Apply(
    :height_increment,
    HeightIncrement(increment);
    on=Plant(),
)
```

The stable application name `:height_increment` is operational: it is the key
used later for template and plant-local replacement. The `Plant()` selector
says that the model runs once for each plant instance.

## 2. Name botanical categories

Category names have meaning only inside the plant model that declares them.
Their initial physiological age is required and is assigned once when an axis
is emitted.

```@example native-quickstart
orthotropic = AxisCategory(:orthotropic; initial_physiological_age=1)
plagiotropic = AxisCategory(:plagiotropic; initial_physiological_age=2)
monopodial = AxisCategory(:monopodial; initial_physiological_age=1)
```

These are not aliases for universal branching ranks. The current
physiological age of an apical meristem may later evolve without changing the
category or initial age of its bearer axis.

## 3. Build reusable templates

The two templates below intentionally use different categories and different
parameter values for the same illustrative model:

```@example native-quickstart
coffee = PlantTemplate(
    :coffee;
    species=:coffea_arabica,
    axis_categories=(orthotropic, plagiotropic),
    initial_axis_category=:orthotropic,
    applications=(height_application(0.2),),
)

shade = PlantTemplate(
    :shade;
    species=:shade_species,
    axis_categories=(monopodial,),
    applications=(height_application(0.5),),
)
```

A template is a declaration, not mutable plant state. It can therefore be
reused safely by several [`PlantInstance`](@ref) values.

## 4. Compose and run a heterogeneous scene

```@example native-quickstart
scene = SceneDefinition(plants=(
    PlantInstance(:coffee_control, coffee; seed=1),
    PlantInstance(:coffee_treatment, coffee; position=(2.0, 0.0, 0.0), seed=2),
    PlantInstance(:shade_1, shade; position=(4.0, 0.0, 0.0), seed=3),
))

model = compile_scene(scene)
simulation = PlantSimEngine.run!(model; steps=3, outputs=:none)

Dict(
    object.name => object.status.demonstration_height
    for object in PlantSimEngine.model_objects(model; scale=:Plant)
)
```

`compile_scene` returns one [`PlantSimEngine.CompositeModel`](https://virtualplantlab.github.io/PlantSimEngine.jl/)
with three independent object instances. AMAPSim does not run a second
scheduler beside PlantSimEngine.

## 5. Register and exchange the definition

TOML never embeds the Julia constructor. A registry installed by trusted Julia
code names the constructor, its parameter types, and its validation bounds:

```@example native-quickstart
registry = ModelRegistry()
register_model!(
    registry,
    "Guide.HeightIncrement@1",
    HeightIncrement;
    parameters=(
        increment=ModelParameterSpec(Float64; minimum=0.0),
    ),
)

buffer = IOBuffer()
write_native_scene(buffer, scene; registry)
source = String(take!(buffer))

loaded = read_native_scene(IOBuffer(source); registry)
recompiled = compile_scene(loaded)

(
    templates=unique(plant.template.id for plant in loaded.plants),
    plants=getproperty.(loaded.plants, :id),
    compiled_instances=length(recompiled.instances),
)
```

The same document can be edited through the [Bonito native scene editor](@ref
native-scene-editor). See [Native TOML exchange](@ref native-toml-exchange) for
the complete schema and safety boundary, or [Replacing and switching
models](@ref model-replacement) for plant-local and object-local changes.
