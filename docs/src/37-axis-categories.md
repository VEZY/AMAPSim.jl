# [Axis categories and physiological age](@id axis-categories)

On a [coffee tree](coffee.md), compare the upright trunk with a spreading
branch. Which buds can produce a new trunk? Which can flower? Botanists
group axes with similar form and developmental roles into an **axis category**.
**Physiological age** describes the state of differentiation
of a growing tip. Two tips of the same calendar age can already have
different roles.

In AMAPSim you give each [`AxisCategory`](@ref) a name and an
`initial_physiological_age`. The axis keeps both values throughout its life.

```@example axis-category-definition
using AMAPSim

categories = (
    AxisCategory(:orthotropic; initial_physiological_age=1),
    AxisCategory(:plagiotropic; initial_physiological_age=2),
    AxisCategory(:short_shoot; initial_physiological_age=2),
)

topology = build_initial_topology(axis_category=categories[1])
(
    category=topology.axis[:AxisCategory],
    initial_age=topology.axis[:InitialPhysiologicalAge],
    current_meristem_age=topology.bud[:CurrentPhysiologicalAge],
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

The native MTG attributes make ownership visible in inspection tables and
saved native MTG files:

- `AxisCategory` and `InitialPhysiologicalAge` belong to an `Axis` node;
- `CurrentPhysiologicalAge` belongs to its active apical `Bud` node;
- `PhysiologicalAge` on a `GrowthUnit` is the production-time snapshot, and on
  a realized product it is production provenance.

Use these same attributes when building a graph by hand. For example,
the pipe model reads the axis's `InitialPhysiologicalAge` to decide
whether that axis contributes woody demand.

## Deliberately small first definition

The category value currently contains only its identifier and required initial
physiological age. Free-form tags and parameter-profile fields are omitted
until they have selector, compilation, or exchange semantics. Models are
attached through named applications and explicit selectors in the next native
authoring layer rather than through informal metadata.

The historical `.fpa` reader remains a legacy input adapter. Native category
names are not required to match historical numeric ranks, and no legacy
matching field is part of [`AxisCategory`](@ref).
