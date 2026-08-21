# [Axis categories and physiological age](@id axis-categories)

An [`AxisCategory`](@ref) is the stable, user-defined identity assigned to an
axis when that axis is emitted. Every category declares an
`initial_physiological_age`, and both values remain fixed throughout the life
of the axis.

```@example axis-category-definition
using AMAPSim

categories = (
    AxisCategory(:orthotropic; initial_physiological_age=1),
    AxisCategory(:plagiotropic; initial_physiological_age=2),
    AxisCategory(:short_shoot; initial_physiological_age=2),
)
```

The identifier is chosen by the plant-model author. AMAPSim does not attach
universal semantics to names such as `trunk`, `primary`, or `secondary`, and
it does not infer a category from topological branching order. Two categories
may intentionally share an initial physiological age, as `:plagiotropic` and
`:short_shoot` do above.

## Four distinct state concepts

| Owner | State | Evolution |
| --- | --- | --- |
| Axis | category | Assigned once at birth; immutable |
| Axis | initial physiological age | Derived from its category at birth; immutable |
| Apical meristem | current physiological age | May differentiate during development |
| Growth unit | physiological age | Snapshot recorded when the unit is produced; immutable |

Meristem activity is a fifth, orthogonal concept. Active, dormant, dead,
aborted, or ended are statuses; they are not axis categories.

This distinction is important when one bearer emits several lateral axes. The
child category is selected once from the bearer context, then belongs to that
child for life. Later differentiation of either meristem does not rename the
bearer or the child.

## Deliberately small first definition

The category value currently contains only its identifier and required initial
physiological age. Free-form tags and parameter-profile fields are omitted
until they have selector, compilation, or exchange semantics. Models are
attached through named applications and explicit selectors in the next native
authoring layer rather than through informal metadata.

The historical `.fpa` reader remains a legacy input adapter. Native category
names are not required to match historical numeric ranks, and no legacy
matching field is part of [`AxisCategory`](@ref).
