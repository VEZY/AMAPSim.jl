# [Replacing and switching models](@id model-replacement)

AMAPSim model slots are named [`Apply`](@ref) declarations. A compatible model
can be replaced for a whole template, one plant instance, or one exceptional
object. All three scopes use PlantSimEngine contracts; there is no parallel
AMAPSim plugin interface.

The concrete models on this page are **illustrative local test models defined
in the example**. They demonstrate composition and scoping, not built-in or
scientifically calibrated carbon-allocation, leaf-growth, or orientation
implementations.

## Declare three replaceable slots

```@example model-replacement
using AMAPSim
using PlantSimEngine
using MultiScaleTreeGraph

PlantSimEngine.@process "docs_allocation" verbose = false
PlantSimEngine.@process "docs_leaf_expansion" verbose = false
PlantSimEngine.@process "docs_orientation" verbose = false

struct Allocation <: AbstractDocs_AllocationModel
    fraction::Float64
end

struct LeafExpansion <: AbstractDocs_Leaf_ExpansionModel
    rate::Float64
end

struct FixedOrientation <: AbstractDocs_OrientationModel
    angle::Float64
end

PlantSimEngine.inputs_(::Allocation) = NamedTuple()
PlantSimEngine.outputs_(::Allocation) = (allocated_carbon=0.0,)
PlantSimEngine.inputs_(::LeafExpansion) = NamedTuple()
PlantSimEngine.outputs_(::LeafExpansion) = (leaf_area=0.0,)
PlantSimEngine.inputs_(::FixedOrientation) = NamedTuple()
PlantSimEngine.outputs_(::FixedOrientation) = (axis_angle=0.0,)

function PlantSimEngine.run!(model::Allocation, status, environment, constants=nothing, context=nothing)
    status.allocated_carbon = model.fraction
    return nothing
end

function PlantSimEngine.run!(model::LeafExpansion, status, environment, constants=nothing, context=nothing)
    status.leaf_area += model.rate
    return nothing
end

function PlantSimEngine.run!(model::FixedOrientation, status, environment, constants=nothing, context=nothing)
    status.axis_angle = model.angle
    return nothing
end

orthotropic = AxisCategory(:orthotropic; initial_physiological_age=1)
coffee = PlantTemplate(
    :coffee;
    axis_categories=(orthotropic,),
    applications=(
        Apply(:carbon_allocation, Allocation(0.4); on=Plant()),
        Apply(:leaf_growth, LeafExpansion(0.02); on=Leaves()),
        Apply(:axis_orientation, FixedOrientation(0.0); on=Axes(category=:orthotropic)),
    ),
)
```

The application names are free user conventions as long as they are valid
Julia identifiers and unique in the template. Names are operational keys, not
informational tags and not a reserved `function` argument.

## Change a template or one plant

`replace_model` returns a new immutable definition. It checks process, input,
output, and environment-variable names immediately.

```@example model-replacement
# A new reusable template default; `coffee` remains unchanged.
coffee_with_larger_leaves = replace_model(
    coffee,
    :leaf_growth,
    LeafExpansion(0.05),
)

# One plant-local carbon-allocation choice.
control = PlantInstance(:control, coffee)
enriched = replace_model(
    PlantInstance(:enriched, coffee; position=(2.0, 0.0, 0.0)),
    :carbon_allocation,
    Allocation(0.8),
)

scene = SceneDefinition(plants=(control, enriched))
model = compile_scene(scene)
PlantSimEngine.run!(model; steps=1, outputs=:none)

allocation = Dict(
    object.name => object.status.allocated_carbon
    for object in PlantSimEngine.model_objects(model; scale=:Plant)
)

(
    allocation,
    original_leaf_rate=coffee.applications[2].model.rate,
    replacement_leaf_rate=coffee_with_larger_leaves.applications[2].model.rate,
)
```

The control and enriched plants reuse one template, but only `:enriched` gets
the `0.8` instance override. A third plant can use
`coffee_with_larger_leaves`; that is a different template definition, not a
mutation of the original.

## Change one exceptional object

After compilation, target an existing object through PlantSimEngine's
transactional graph editor:

```@example model-replacement
function owning_plant(model, object)
    node = PlantSimEngine.source_node(model, object)
    while MultiScaleTreeGraph.symbol(node) != :Plant
        node = parent(node)
    end
    return node[:NativePlantInstance]
end

enriched_axis = only(filter(
    object -> owning_plant(model, object) == :enriched,
    PlantSimEngine.model_objects(model; scale=:Axis),
))

edited_model = replace_model(
    model,
    :enriched,
    enriched_axis.id,
    :axis_orientation,
    FixedOrientation(0.35),
)

(
    original_object_overrides=length(model.instances[2].object_overrides),
    edited_object_overrides=length(edited_model.instances[2].object_overrides),
)
```

The input model remains unchanged. The graph edit verifies application
identity, selector membership, contract compatibility, and plant ownership
before returning the new `CompositeModel`.

These operations edit configuration. They do not replace an arbitrary model
inside an already-running `Simulation` and do not claim to migrate hidden
state.

## Biological switching during a run

When a model should change because the biology changes, predeclare all
contract-compatible alternatives through [`SwitchingModel`](@ref). Its rule
may inspect object state, environment, constants, and PlantSimEngine context,
while the compiled application graph stays fixed. See the executable
[switching example](@ref templates-and-scenes) for the complete pattern.

Stopping a simulation, rebuilding a different graph, and explicitly migrating
state is a separate workflow. AMAPSim does not disguise it as a setter.

## Orientation, tropisms, and biomechanics: honest status

| Model idea | Status in AMAPSim.jl | How to compose it |
| --- | --- | --- |
| `FixedOrientation` above | **Illustrative**, defined only on this page | Put a compatible PlantSimEngine model in a named `Apply` slot on `Axes(...)`. |
| Light- or gravity-responsive orientation | **Extension point**, no generic built-in scientific implementation | Define explicit light/gravity inputs and units in an external PlantSimEngine model, then replace the same slot. |
| Biomechanical reorientation | **Planned/external**, not implied by the existing reconstruction kernel | Own material parameters, loads, state, and numerical validation in a dedicated model; use PlantGeom only for the resulting geometry. |
| Legacy insertion and bending modes from FPA | **Implemented for FPA-derived reconstruction** | Use [`import_fpa`](@ref) and [`build_geometry!`](@ref); this is not a universal tropism API. |

A hypothetical environmental orientation model would need to declare the same
process and output contract as the static model plus an explicit environment
binding designed consistently for every variant. Merely naming a model
`Heliotropism` or `Gravitropism` does not provide its science, units, or
environment data.
