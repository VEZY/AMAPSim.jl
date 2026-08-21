# [Applications and botanical selectors](@id applications-and-selectors)

[`Apply`](@ref) is the native authoring spelling for one named
PlantSimEngine `ModelSpec`. Its name identifies a replaceable model slot; it is
therefore operational rather than a display label.

```@example native-application
using AMAPSim
using PlantSimEngine

development = Apply(
    :architecture_development,
    ArchitectureDevelopment{Float64}();
    on=Plant(),
)

specification = PlantSimEngine.ModelSpec(development)
(
    name=specification.name,
    target=specification.applies_to.criteria,
)
```

Application names may be freely chosen when they are valid Julia identifiers
and unique in one template or compilation scope. The name is later used for
template, plant-instance, and individual-object model overrides. There is no
`function` field or keyword: the executable value is the PlantSimEngine model
stored in `model`.

`inputs`, `calls`, `environment`, `every`, `environment_bindings`,
`environment_window`, `output_routing`, and `updates` are forwarded to
PlantSimEngine with their existing meanings. AMAPSim does not duplicate their
validation, scheduling, or dependency semantics.

## State who owns a property

The selectors distinguish an axis property from a property of an object borne
by that axis:

```@example native-selectors
using AMAPSim

short_shoot_axes = Axes(category=:short_shoot)

(
    axes=short_shoot_axes,
    meristems=ApicalMeristems(bearer=short_shoot_axes),
    growth_units=GrowthUnits(axis=short_shoot_axes),
    leaves=Leaves(axis=short_shoot_axes),
)
```

`ApicalMeristems(bearer=...)` does not assign a category to a meristem.
Likewise, `GrowthUnits(axis=...)` and `Leaves(axis=...)` query the category of
their owning axis.

## Deterministic lowering

PlantSimEngine application targets select object labels. The native compiler
therefore propagates an axis category into the `kind` label of that axis and
the objects it bears. Botanical selectors lower as follows:

| Botanical selector | PlantSimEngine target |
| --- | --- |
| `Plant()` | `Many(scale=:Plant)` |
| `Axes(category=:c)` | `Many(scale=:Axis, kind=:c)` |
| `ApicalMeristems(bearer=Axes(category=:c))` | `Many(scale=:Bud, kind=:c)` |
| `GrowthUnits(axis=Axes(category=:c))` | `Many(scale=:GrowthUnit, kind=:c)` |
| `Leaves(axis=Axes(category=:c))` | `Many(scale=:Leaf, kind=:c)` |

This label convention is compilation metadata. The botanical MTG still owns
the explicit `AxisCategory` attribute on the axis; it does not copy that
attribute onto the meristem or organ. Lifecycle additions must inherit the
owning-axis label so future objects join the same precompiled application.

An advanced user may pass a PlantSimEngine `One`, `OptionalOne`, or `Many`
selector directly as `on`. That is an escape hatch into the same runtime, not
a separate AMAPSim selector engine.

Orientation is a useful example of a named slot, but this page does not claim
that static orientation, gravitropism, heliotropism, or biomechanics models are
already implemented. A model can occupy the slot only when its package
provides a compatible PlantSimEngine implementation.
