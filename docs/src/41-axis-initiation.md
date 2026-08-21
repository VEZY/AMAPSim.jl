# [Child-axis initiation](@id child-axis-initiation)

An axis category is selected once, when an emitted child axis is initialized.
The category then remains fixed for the lifetime of that axis. Its
`initial_physiological_age` initializes both the axis and the current
physiological age of its new apical meristem.

This is different from the meristem's later differentiation. A bearer may
produce children of different categories as its context changes without
changing its own category, and a child meristem may later change current
physiological age without changing the child's category.

## A reusable selection model

[`AxisInitiationContext`](@ref) states which values belong to the bearer, the
current growth unit, and the proposed child. A script rule can be wrapped in
[`CategoryInitiationModel`](@ref):

```@example category-initiation
using AMAPSim
using Random

juvenile = AxisCategory(:juvenile_lateral; initial_physiological_age=2)
adult = AxisCategory(:adult_lateral; initial_physiological_age=3)
categories = (juvenile, adult)

initiation = CategoryInitiationModel() do context
    context.bearer_current_physiological_age < 3 ?
        :juvenile_lateral : :adult_lateral
end

context = AxisInitiationContext(
    bearer_axis_id=12,
    bearer_category=:orthotropic,
    bearer_current_physiological_age=3,
    growth_unit_physiological_age=2,
    position=4,
    zone=1,
    branching_type=:immediate,
    lateral_production=1,
    slot=1,
    time=1.5,
    proposed_initial_physiological_age=2,
)

select_axis_category(initiation, context, categories, Xoshiro(1))
```

The rule may instead accept `(context, categories)` or
`(context, categories, rng)`. The last form makes stochastic selection
explicit. Reusable packages can define a named subtype of
[`AbstractAxisCategoryInitiationModel`](@ref) and implement
[`select_axis_category`](@ref); that form can later be registered for safe TOML
exchange. An anonymous Julia rule remains script-only.

There is no `function` field. The operational model is stored as `initiation`
on a [`PlantTemplate`](@ref), and the selection callable is named `rule` only
inside the script convenience wrapper.

## Available context

The context contains:

- the bearer axis identifier and stable category;
- the bearer's current meristem physiological age;
- the current growth-unit physiological-age snapshot;
- position and branching zone;
- branching type (`:immediate`, `:delayed_type_1`, `:delayed_type_2`,
  `:cycle_delayed`, or `:traumatic`);
- lateral-production and whorl-slot identifiers;
- event time and the PlantSimEngine environment received by the architecture
  application;
- the numeric proposed child age used by the compatibility path.

The selection model returns a category or its identifier. AMAPSim verifies that
it belongs to the plant's template before creating topology. The selected
category's age replaces the proposed age for child initialization, so the new
axis and meristem cannot start inconsistently.

[`PhysiologicalAgeInitiation`](@ref) selects the unique category whose initial
age equals the numeric proposed child age. It is useful when adapting a numeric
physiological-age model. It deliberately rejects an ambiguous match because
several categories are allowed to share one initial physiological age.

## Use with architecture development

For a direct topology workflow, configure the existing
[`build_model`](@ref) boundary:

```julia
root = AxisCategory(:orthotropic; initial_physiological_age=1)
juvenile = AxisCategory(:juvenile_lateral; initial_physiological_age=2)
adult = AxisCategory(:adult_lateral; initial_physiological_age=3)

topology = build_initial_topology(parameters; axis_category=root)
model = build_model(
    topology;
    development_increment=0.5,
    parameters,
    axis_categories=(root, juvenile, adult),
    category_initiation=initiation,
)
```

The same model can be stored as `initiation=initiation` in a
[`PlantTemplate`](@ref). Each compiled plant status receives its template's
category set and initiation model; heterogeneous templates do not share these
definitions accidentally.

Selection happens only after the branching and emission checks succeed and
before the child topology is materialized. An inhibited, dead, aborted, or
dormant site does not create a partial axis. Those outcomes remain meristem or
site states and never become axis categories.
