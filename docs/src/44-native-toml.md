# [Native TOML exchange](@id native-toml-exchange)

Choose a [single-plant profile](@ref single-plant-profiles) (schema version 2)
to pair an existing architecture with reusable organ models. Choose a scene
(schema version 1) to store templates, plant instances, categories, selectors,
applications and instance overrides.

Both use registered constructors. Julia scripts can define additional models
and rules. AMAPSim imports legacy FPA files and keeps them separate from the
TOML definitions.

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

## [Experimental single-plant profiles](@id single-plant-profiles)

A schema-version-2 profile describes **one reusable plant template**. The
architecture source supplies the botanical events. Registered organ models
translate the emitted sites and their ages into dimensions and meshes.
For instance, a grass can carry an ear only once its bearing internode exists.
Moving the ear to another rank changes the view and leaves the simulation
history intact.

### File contract

Use [`read_profile`](@ref) for version 2. The version-1 reader
[`read_native_scene`](@ref) handles multi-instance scenes. This minimal
version-2 document works alongside `examples/profiles/maize.fpa`.

```toml
format = "AMAPSim.native_scene"
schema_version = 2

[[templates]]
id = "maize"
species = "zea_mays"

[templates.architecture]
source = "maize.fpa"

[templates.architecture.products]
Lamina = "Leaf"
```

The document must contain exactly one `[[templates]]` entry. The relative
architecture path must resolve inside the profile directory. For an FPA,
map production names to roles with `templates.architecture.products`.
There is no implicit DTA search. A reference-axis workshop (`.axis.toml`)
already supplies its production roles, so omit the products table.

### Choose organ models by slot

The complete maize example adds a table for each model. In
`[templates.organs.Ear.ear]`, `Ear` is the organ and `ear` is the slot
that accepts the model. The table contains `model = "AMAPSim.AxillaryEar@1"`
and its parameters. The species name is metadata. The same models work with
another compatible architecture and set of parameter values.

Development rules can be used without a geometry palette. The
`Axis.branching` slot selects a lateral production. The `Axis.growth` slot
accepts `AMAPSim.AxisGrowth@1` to change the rhythm of future growth units
by their index on the axis. For example, `growth_age = 2`,
`growth_unit_knots = [2, 5]` and `growth_rate_factors = [1.0, 0.6]` keep
the initial rhythm through unit two and reduce it linearly to 60% by unit
five. For external inputs and site allometry see
`examples/profiles/axis-growth.md`. Change development rules before generation.

`AMAPSim.AxisGrowth@2` also sets the mean internode length multiplier
and the magnitude of a shared axis effect by local growth unit, starting
with unit one. Earlier internodes retain their multipliers when the axis
enters a new unit. See `examples/profiles/axis-units.md`.

For woody profiles, `AMAPSim.RankedCrown@2` adjusts inclination with parent
size and terminal lift with axis length. `AMAPSim.LeafLongevity@2` can
correlate visible leaf survival across leaves on a site or axis. With
`AMAPSim.LeafLongevity@3`, supply one positive integer in
`retention_ancestor_levels` per retention class. A value of 1 uses the
parent as in version 2. A value of 2 counts sites on the grandparent above
the parent's attachment. A missing reference contributes zero. These rules
affect the profile scene and preserve architectural events. Version 1
remains available. See `examples/profiles/ranked-crown.md` for examples.

With `AMAPSim.CohortBlade@1`, a simple blade can reach a different mature
length according to the attachment site of its axis and its own site.
The number of newer local sites controls expansion for the selected
physiological ages. With rank alone a stopped axis also stops expanding its blades.
The model estimates one-sided area from length and infers width from both.
Setting `match_mesh_area = true` requires a PlantGeom version supporting
the `target_area` keyword on `add_lamina!`. See the worked example in
`examples/profiles/ranked-crown.md` for units and assumptions.

Use `Axis.coordination` with `AMAPSim.CoordinatedExpansion@1` for simple
expanding blades. The detached scene applies separate expansion fractions
to the internode and to its leaves using the same count of newer local
sites. Optional durations let both finish expanding on a stopped axis.
The model reuses any applicable cohort fractions. See
`examples/profiles/coordination.md` for a complete example.

To match the estimated area of simple blades independently of their
expansion rule, use `AMAPSim.AreaMatchedBlade@1`. Supply `area_match_ages` as
a nonempty list of distinct positive internode physiological ages. This
option also requires PlantGeom support for `target_area`. It applies after
the rank transition. It can cover classes outside the cohort rule without
changing their growth or dimensions.

For a geometry palette, the architecture must supply a `Leaf` production
and the profile must define `Leaf.shape`. The table below lists
the supported combinations. The references use `AMAPSim.Name@1` unless a
different namespace is shown.

| Architecture | Required slots and models | Optional slots and models |
| --- | --- | --- |
| Ranked blades | `Leaf.shape` → `RankedBlade` | `Internode.culm` → `RankedCulm`. With a culm, add `Ear.ear` → `AxillaryEar` and/or `Panicle.panicle` → `TerminalPanicle`. |
| Tillering grasses | `Leaf.shape` → `TilleringCulm` or `NoddingCulm` | Complete assembly, including a terminal spike on each eligible culm. |
| Single axis with overlapping sheaths | `Leaf.shape` → `SheathingRosette` or `PendantRosette` | Complete assembly. Use an empty `fingers_per_hand` to omit the pendant cluster. |
| Pinnate crown | `Leaf.shape` → `PinnateLeaf`, `Leaf.expansion` → `Expansion`, `Leaf.rachis` → `PlantGeom.BendAxis@1` | `Leaf.cohort` → `PinnateCohorts`, `Leaf.allometry` → `JuvenileAllometry`, `Leaf.deployment` → `PinnaDeployment`, `Leaf.inclination` → `ExpandingInclination`, `Leaf.frond_posture` → `FrondPosture`, `Leaf.curvature` → `OpeningCurvature`, `Leaf.rest_shape` → `RachisRestShape`, `Internode.establishment` → `StemEstablishment`, `Leaf.frond_longevity` → `FrondLongevity`, `Leaf.pruning` → `FrondPruning`, `Leaf.petiole` → `PetioleExposure` or `SheathedPetiole`, `Leaf.stiffness` → `RachisStiffness`, `Leaf.roll` → `RachisRoll`, `Leaf.loading` → `LateralLoad`, `Leaf.mechanics` → `RachisMechanics`, `Leaf.rachis_sections` → `RachisSections`, `Leaf.rachis_mass` → `RachisMass`, `Leaf.attachment` → `PinnateAttachment`, `Leaf.pinna` → `PinnaBeta`, `Leaf.pinna_profile` → `PinnaProfile`, `Leaf.support` → `FrondSupport`, `Infructescence.bunch` → `AxillaryCluster` |
| Expanding broad leaves | `Leaf.shape` → `ExpandingBlade`, `Axis.branch` → `BranchPosture`, `Leaf.surface` → `VeinedBlade` | `Leaf.transition` → `RankTransition` or `CohortBlade`, `Axis.coordination` → `CoordinatedExpansion`, `Leaf.orientation` → `LocalLeafDirection` |
| Observations at a single stage | `Leaf.shape` → `SimpleLeaf` | Add `Axis.branch` → `BranchPosture` and `Leaf.surface` → `VeinedBlade` together. |

Use `registered_models(profile_registry())` to inspect the full
[`profile_registry`](@ref). The reader
checks model references, slots, parameter types, ranges and table dimensions.
A simulated rank can still exceed the available measurements when constructing
geometry. Check axis order and units before reusing a table.

* **Maize** counts blades and internodes from the base, starting at rank 1.
  The length and width arrays and the optional culm array share that order.
* **Tillering grasses** use one row per physiological age. Within each row,
  count sites from the base, including compressed internodes. Each blade
  begins at the end of its own sheath. The four thermal dates per rank
  describe tip visibility, collar, senescence and loss. A late FPA emission
  can delay visibility. The terminal spike needs the last internode.
  `spike_width_scale` changes the transverse dimensions of the spike and
  keeps the axial length fixed. Specify projection angle and included parts
  before using a measured side area to estimate this factor.
  `AMAPSim.NoddingCulm@1` extends `AMAPSim.TilleringCulm@1` with
  `spike_bend_deg` (0–65°, default 0). The whole spike rotates outwards
  in the culm's azimuthal plane about its base. The peduncle stays fixed.
  The angle relative to the peduncle increases smoothly from zero at full
  heading to the chosen value at `grain_fill_end_dd`. For a positive angle,
  this date must follow full heading in each class. Full heading occurs
  `heading_duration_dd` after the later of final internode emission and
  final collar date plus `heading_delay_dd`. On the `Spike` node,
  `VisualBase`, `VisualTip` and `AwnTip` mark the base and the axial tips
  without and with awns.
* **Sheathing rosettes** have one leaf per site on a single axis. The
  dimensions and functional leaf count share the same age grid in days.
  The column grows from zero to the first observation, interpolates linearly
  between observations and holds the last dimensions afterwards. Site
  emissions still come from the FPA. A cluster needs the terminal site and
  the shooting date. Removing the cluster from the view does not change
  the FPA (use `profile_geometry(p; detailed=false)`).
  `AMAPSim.PendantRosette@1` extends `AMAPSim.SheathingRosette@1` with
  `bare_rachis_m` (non-negative, default 0). This additional length grows
  smoothly from zero at the later of terminal site availability and
  `shooting_day` to its full value at the last observation age. It moves only
  the male bud along the rachis. The final distance from the last hand to
  the bud is `hand_spacing_m + bare_rachis_m`. On `Infructescence`,
  `LastHandBase` marks the insertion of the last visible hand (`nothing`
  before any hand appears) and `BudBase` marks the base of the bud.
  `MaleBud` carries its axial tip, `BudTip`.
* **Oil palm** distinguishes insertion order from current crown rank. The
  height series starts at the oldest site. Cohort dimensions follow insertion
  order. The inclination series starts at the youngest rank. The PB121
  coconut example uses a uniform profile along the axis instead of
  cohort-specific dimensions. For a census counting the youngest fully
  unfolded frond as rank one use

  ```toml
  [templates.organs.Leaf.cohort]
  model = "AMAPSim.UniformCrown@2"
  end_length_ratio = 0.374006
  end_width_ratio = 0.374006
  rank_at_full_opening = true
  ```

  `UniformCrown@1` and `UniformCrown@2` with the flag set to false retain
  the original onset clock. With the flag set to true, a count of 19 green
  fronds can coexist with three additional spears. Sum blade area on
  positive ranks only when comparing with a census of unfolded leaves.
  `FrondPruning` and axillary bunches use the same selected rank clock.
  Replaying census losses in that table does not establish their cause.

  `AMAPSim.PinnateCohorts@1` starts rank one when opening begins.
  `AMAPSim.PinnateCohorts@2` accepts all the same fields and three additional
  entries. Set `rank_at_full_opening = true` to count only fully unfolded leaves,
  or `false` to count from the start of opening. Expanding spears retain rank
  zero, their own site and their expansion clock. In this convention
  `crown_size` counts ranked fronds. Extra spears can be visible. Bunch ranks
  follow the same clock, while the FPA continues to determine emissions.

  In prescribed mode, supply `tip_declinations_deg` from the youngest rank
  outwards, one angle from vertical in [0, 180] for each value of
  `join_profile`. The last entry also serves older ranks. For a fully open
  frond, the local tangent moves from the junction angle to the tip angle
  by a fraction `(1+k)*u^2/(1+k*u^2)` at relative rachis position `u`.
  The shape parameter `k` must exceed −1. Larger values move bending closer
  to the base. During unfolding only the difference between the two angles
  is scaled by the opening fraction. This replaces the fixed droop in
  prescribed mode. Mechanical solvers still compute their own tip angles.
  See [Perez et al. (2016)](https://doi.org/10.1093/jxb/erw203) for the
  empirical curvature model.

  The optional `AMAPSim.StemEstablishment@1` in
  `templates.organs.Internode.establishment` reads
  `basal_diameter_ratios`, a nondecreasing vector of `sites + 1` values
  in (0, 1]. Its first entry covers the period before the first ranked
  frond. At opened site `n` the bare basal diameter in metres equals
  `stem_diameter_m * basal_diameter_ratios[n+1]`. In this model
  `stem_diameter_m` sets the reference **basal** diameter.
  `basal_flare` in [0, 1] gives the relative excess over the reference
  shaft diameter. Stem rings and leaf origins use the same radii.
  The tabulation controls basal enlargement. Axial taper remains a
  geometric approximation. Without this model the original growth and
  flare remain active.

  Optional tables refine pinnate geometry. Omitting them preserves the
  previous geometry. These examples illustrate units and indexing.
  Calibrate them independently for each species.

  Use `Leaf.allometry` when the first field cohorts follow a different
  size trajectory. This optional rule requires a complete
  `PinnateCohorts` table with a strictly increasing reference rachis
  length through the return to the reference curve. Later lengths may plateau but must never decrease. The following example assumes at least
  46 sites and a reference curve that brackets the requested lengths.

  ```toml
  [templates.organs.Leaf.allometry]
  model = "AMAPSim.JuvenileAllometry@1"
  prior_sites = 6
  first_length_m = 1.0
  increment_m = 0.03
  last_juvenile_site = 15
  resume_site = 40
  ```

  Field site `i = Insertion - prior_sites` is fixed throughout a leaf's life.
  The first six simulated insertions keep their original dimensions.
  The next 15 have potential rachis lengths of 1.00 to 1.42 m.
  The rule interpolates linearly from field site 15 to the reference
  length at field site 40 (insertion 46). From there the reference
  table applies exactly. Neither join may decrease in length.
  `inspect_profile` preserves the input tables. Geometry interpolates
  leaflet length, width, pair count and fresh mass against reference
  rachis length before expansion. Verify each trait on its own.

  The rule labels leaf nodes with `:FieldSite` in `profile_geometry`.
  It does not create initial leaves. Include prior insertions in the FPA,
  advance the clock through them and supply compatible stem tables.
  Use `prior_sites = 0` for field-only simulations. `Leaf.pruning` acts
  on the cumulative opened site, including any initial sites. Pruning
  never renumbers subsequent insertions. An unchanged reference table
  at site 40 does not imply an unchanged crown while older leaves persist.

  For an expanding frond, the following two optional models separate
  local leaflet unfolding and the inclination of the growing petiole.
  Either can be used independently. Both use the opening clock supplied
  by `Leaf.expansion`. Neither changes the growth clock, rank, length,
  phyllotaxy or the table of events.

  ```toml
  [templates.organs.Leaf.deployment]
  model = "AMAPSim.PinnaDeployment@1"
  direction = "tip_first"
  lag_fraction = 0.7

  [templates.organs.Leaf.inclination]
  model = "AMAPSim.ExpandingInclination@1"
  initial_fraction = 0.0
  inclination_exponent = 1.0
  ```

  For `PinnaDeployment`, take `o` from the leaf's opening coefficient and
  `x` from the actual relative position of each leaflet on the rachis,
  including spacing and grouping. With `tip_first`, set `u = 1 - x`.
  With `base_first`, set `u = x`. The angles of separation and droop of
  each leaflet use `clamp((o - lag_fraction*u)/(1 - lag_fraction), 0, 1)`.
  The lag lies in [0, 1). A zero lag recovers simultaneous opening.
  The rachis still follows its original angular clock. This index does
  not directly measure the proportion of detached leaflets.

  `ExpandingInclination` multiplies the two zenith angles at the base
  and tip of the petiole by
  `initial_fraction + (1-initial_fraction)*p^inclination_exponent`.
  Here `p` runs from zero at `opening_initial` to one at full opening.
  The exponent must be positive. An initial fraction of zero starts
  vertically and one preserves the original posture. The resulting
  junction direction feeds both prescribed and mechanical bending.
  A fully open frond is unchanged by both rules. The example values
  are illustrative and can be evaluated on the oil and coconut profiles.

  **Profiles along the rachis.** The optional `PinnaProfile` interpolates
  adjustments linearly at the actual attachment positions after grouping.
  For example, to modify the last quarter with a short transition zone on
  every frond, use

  ```toml
  [templates.organs.Leaf.pinna_profile]
  model = "AMAPSim.PinnaProfile@1"
  positions = [0.0, 0.70, 0.75, 1.0]
  length_factors = [1.0, 1.0, 1.1, 1.1]
  axial_factors = [1.0, 1.0, 0.85, 0.85]
  axial_measure = "spatial"
  plane_factors = [1.0, 1.0, 1.0, 1.0]
  plane_offsets_deg = [0.0, 0.0, 0.0, 0.0]
  drop_factors = [1.0, 1.0, 0.5, 0.5]
  site_weights = [1.0]
  lateral_mass = "fixed"
  ```

  Positions increase strictly from 0 to 1. Give one positive length
  factor, three nonnegative angular factors and one signed plane offset
  (±90°) per knot. `site_weights` interpolates from the original profile
  (0) to full strength (1). Use one weight or one per **insertion from
  the base**, fixed across snapshots. Width and opening time are unchanged.

  The spatial axial angle measures departure from the local tangent.
  The transverse angle B tilts a blade towards the upper normal on either
  side. Its factor is applied before the signed offset. For input azimuth A
  measured in the local tangent–transverse plane, use `axial_measure =
  "projected"`. This converts A to `atan(sin(A), cos(A)*cos(B))` before
  opening, with |B| < 90°. The conversion applies at all positions on
  selected sites. Angles in this formula are in radians. A change of plane
  can change elevation and lateral spread in different directions.

  Drop scales the prescribed change of inclination along a blade. The
  rachis still uses its own bending model. `fixed` keeps the lateral mass
  budget. With `RachisMass` and gravity, `planform` multiplies each lateral
  interval mass by the ratio of summed length × width after and before
  the change. Empty intervals retain their original mass. This assumes
  constant fresh mass per unit length × width within an interval. Section
  mass, the choice of lever model and external line loads are unchanged.
  These illustrative factors do not constitute a calibration.

  With `PinnateCohorts@2`, two optional models separate **where a rachis
  bends** from its orientation at the end of the petiole. The prescribed
  shape uses the tangent at the junction and the current tip direction.
  To concentrate the change of direction nearer the tip early in opening,
  add this table to a profile with `Leaf.rachis.mode = "prescribed"`.

  ```toml
  [templates.organs.Leaf.curvature]
  model = "AMAPSim.OpeningCurvature@1"
  initial_shape = 0.0
  curvature_exponent = 4.0
  ```

  With normalised opening progress `p` as above, `w = p^curvature_exponent`
  and `k = (1-w)*initial_shape + w*curvature_shape`. The latter parameter
  belongs to `Leaf.cohort`. Both shapes must exceed −1 and the exponent must
  be positive. When `opening_initial = 1`, the mature shape applies immediately.
  Without this table, the cohort shape applies at all stages. The fraction
  of total turning at relative distance `u` along the rachis is
  `(1+k)*u^2/(1+k*u^2)`. Larger values concentrate turning closer to the base.
  This changes the intermediate tangents, the tip **position** and the path
  supporting the leaflets. Arc length and the two prescribed end directions
  are unchanged. Finite segment directions approximate the tangents.

  To compute bending and torsion **under load**, set `mode = "gravity"`
  in the existing `Leaf.rachis` table and add a separate rest shape.

  ```toml
  [templates.organs.Leaf.rest_shape]
  model = "AMAPSim.RachisRestShape@1"
  rest_drop_deg = 10.0
  ```

  The base follows the terminal tangent of the petiole. The unloaded elevation
  offset in radians is `-deg2rad(rest_drop_deg)*opening*turn_fraction(u,k)`.
  Positive drop bends down. The unloaded axis must remain forward.
  This option uses PlantGeom's `bend_axis` with `rest_elevation` support.
  PlantGeom then computes the loaded shape. The prescribed tip angle does
  not set a loaded end condition. A zero drop recovers the straight reference
  beam. Omit `Leaf.curvature` for constant concentration in the unloaded shape.
  `Leaf.curvature` alone requires prescribed bending. With `Leaf.rest_shape`,
  the saved profile requires gravity bending. The rendering override
  described below leaves the profile unchanged.

  To vary unloaded curvature amplitude independently of its distribution,
  replace the rest table above with this one.

  ```toml
  [templates.organs.Leaf.rest_shape]
  model = "AMAPSim.RachisRestShape@2"
  initial_drop_deg = 0.8
  rest_drop_deg = 10.0
  rest_exponent = 1.0
  ```

  For normalised progress `p` from `opening_initial` to 1, the downward
  turn in degrees is `initial_drop_deg + (rest_drop_deg-initial_drop_deg)*p^rest_exponent`.
  The exponent must be positive. If opening starts at 1 the full drop
  applies immediately. Both signed angles lie in [−90°, 90°] and the
  full unloaded curve must still be forward. With `opening_initial = 0.08`
  these illustrative values recover the first example. Neither law
  changes the insertion, the rank clock or the expansion of a leaf.
  The detached leaf node reports `CurvatureShape` and, with a rest shape,
  `RestDropDeg` for the current stage. When estimating lever arms from blade
  geometry, the unrolled reference geometry stays fixed across these changes.
  The example values are illustrative. Do not equate an observed loaded
  deflection with the drop of the unloaded beam.

  **Individual frond posture.** This optional model requires
  `ExpandingInclination` and an initial opening below one. It leaves
  emission, axial expansion, the leaflet clock and rank assignment intact.

  ```toml
  [templates.organs.Leaf.frond_posture]
  model = "AMAPSim.FrondPosture@1"
  inclination_span = 1.0
  rest_span = 1.0
  junction_shift_deg = 0.0
  rest_shift_deg = 0.0
  posture_weights = [1.0, 0.75, 0.5, 0.25, 0.0]
  ```

  Each positive span multiplies the duration of opening, with the same
  start time. A span above one allows the petiole inclination or the
  unloaded rachis shape to continue changing after the first fully open
  rank. A non-unit rest span or nonzero rest shift requires
  `RachisRestShape@2`. The latter clock drives both unloaded drop and
  its distribution. The leaf node reports `InclinationProgress` and
  `RestProgress` in [0,1] before the respective exponents.

  Set signed deviations once per individual with `with_parameter`.
  Each weight in [0,1] multiplies both deviations. Index from the
  youngest ranked leaf, use its weight for spears, and repeat the final
  value thereafter. Positive shifts increase junction zenith angle and
  unloaded downward turning respectively. The junction stays between
  the basal angle and 180 degrees. The unloaded shift ramps up with
  the rest clock. Zero shifts and unit spans recover the original model.
  Compare loaded angles on the same portions of the axis as field
  observations before interpreting either deviation.

  **Length and departure by insertion.** For a measured organ or a
  sensitivity test, these two independent tables can override the
  proportionality between the petiole and the rachis and the assumption
  of a radial path.

  ```toml
  [templates.organs.Leaf.axial_lengths]
  model = "AMAPSim.PinnateLengths@1"
  rachis_factors = [1.05]
  petiole_factors = [1.0]

  [templates.organs.Leaf.departure]
  model = "AMAPSim.PetioleDeparture@1"
  bearing_offsets_deg = [0.0]
  lateral_peaks_deg = [-15.0]
  ```

  Each vector has one value for all leaves or one value per site from
  the base. Site identity persists as rank changes. For example, with
  21 open leaves and no earlier sites, entries 19–21 represent the first
  three open ranks. Keep other factors at 1 and angles at 0 to leave
  the other sites unchanged. Omitted tables preserve the radial profile.

  Positive length factors scale the two components independently after
  cohort allometry. Rank exposure and enclosure still apply. The model
  preserves leaflet count, blade dimensions, event history and the
  tabulated axial mass in legacy profiles. Check mechanical consequences.
  With `RachisMass`, changing length also changes the predicted sections,
  volume, mass and loaded centreline. Petiole position is prescribed.

  The bearing offset rotates the free direction about the fixed attachment
  around vertical Z. A lateral peak bends the exposed petiole out of that
  plane and back to the original tangent direction at the junction, leaving
  the distal axis in a parallel plane. The signed tangent deflection follows
  `lateral_peaks_deg * sinpi(u)`, with `u` running from 0 to 1 across the
  exposed edges. Positive turns towards the left looking outwards. Both
  angles must lie strictly inside (−90°, 90°). The lateral excursion uses
  part of the existing arc length. Any enclosed run remains vertical.
  Inspect `BearingDeg` and `LateralPeakDeg` on detached leaves. The imposed
  petiole path changes the boundary of the existing planar beam. It does
  not solve lateral elasticity or specify tissue roll. Check the mesh for
  folds and collisions when using large offsets.

  Use `Leaf.roll` to distinguish a signed orientation at the junction
  between petiole and rachis from a signed orientation at the tip.
  The positive direction follows the right-hand rule around the
  proximal-to-distal tangent. Zero places the transverse axis horizontally.

  ```toml
  [templates.organs.Leaf.roll]
  model = "AMAPSim.RachisRoll@1"
  base_roll_deg = [4.0]
  tip_roll_deg = [-17.0]
  base_roll_fractions = [1.0]
  tip_roll_fractions = [0.25, 0.5, 1.0]
  roll_exponent = 1.3
  ```

  Each angle array has one value or one per site, in insertion order from
  the stem base. Each fraction array uses open rank from the apex, with
  the first and last values extended at the boundaries. Opening multiplies
  both fractions. This keeps the same signed draws on each phytomer as it
  ages. With `prescribed` or `planar`, the section and leaflets rotate by
  `base + (tip - base) * x^roll_exponent` at relative rachis position
  `x` from zero to one. The petiole rotates linearly to meet the base.
  Read the scaled angles as `BaseRollDeg` and `TipRollDeg` on the leaf.
  This table supersedes `twist_deg`. With `vpalm`, `balanced` or
  `gravity`, only the basal value supplies a uniform initial rotation.
  The mechanical solver computes the terminal value. The tip fields
  remain required to allow rendering the same profile in prescribed mode.

  To test bilateral gravity loads, set `mode = "gravity"` in
  `templates.organs.Leaf.rachis` and optionally add this table.

  ```toml
  [templates.organs.Leaf.loading]
  model = "AMAPSim.LateralLoad@1"
  left_fractions = [0.55]
  lever_multipliers = [1.0]
  normal_ratios = [0.0]
  ```

  Supply one value or four values from the base to the tip for each
  parameter. The left fraction redistributes the existing leaflet mass
  while preserving its sum. A positive multiplier scales each lever arm.
  A signed normal ratio times that scaled lever gives the displacement
  of the mass centre normal to the unrolled section. A positive value
  places the centre above the axis for a horizontal rachis. Use this
  experimental planar calculation to check sensitivity to asymmetry and
  mesh resolution. It requires a PlantGeom version supporting `:gravity`.
  With the same `gravity` solver, choose the section law and lever
  calculation independently using this optional table.

  ```toml
  [templates.organs.Leaf.mechanics]
  model = "AMAPSim.RachisMechanics@1"
  torsion_model = "saint_venant"
  lever_source = "leaflets"
  ```

  Gravity bending always requests equilibrium unless the profile
  explicitly pins the historical algorithm. This also applies without
  a mechanics table and to `RachisMechanics@1`. PlantGeom must support
  `bend_axis(...; solver=:equilibrium)`. It recomputes every weight's
  moment on each successive shape. Failure to reach equilibrium throws.
  Review previously fitted rest angles and loads when migrating. To
  reproduce archived increments, set `model = "AMAPSim.RachisMechanics@2"`
  and `solver = "incremental"` in the same table, retaining the original
  torsion and lever settings. Explicit `solver = "equilibrium"` is unchanged.

  The defaults without this table are `polar` and `profile`. The latter
  uses the reference arms. The `leaflets` option builds each unrolled
  blade on the prescribed path and integrates the transverse and normal
  first moments of its triangles. The model assumes uniform mass per
  area on each side within an interval. It uses the two separate centres
  with the supplied left mass fraction, preserving interval totals.
  These offsets stay fixed in material coordinates during loading. The
  first two open ranks and intervals missing a blade on either side keep
  the reference arms. If combined with `Leaf.loading`, lever multipliers
  scale both transverse coordinates and normal ratios add to the normal
  offset as a fraction of the scaled half-distance between the centres.

  The `saint_venant` option uses the torsion constant of each ideal solid
  section. The `polar` option retains the raster polar moment. A change of
  section law at constant shear modulus changes rigidity. Check the
  original torque–angle experiment before reusing a calibrated modulus.
  This table requires PlantGeom support for `torsion_model` and
  `lateral_offset`. Omit both `Leaf.loading` and `Leaf.mechanics` when
  switching to another bending mode.

  Two optional tables let a gravity profile with a cohort and attachment
  specify the mechanical dimensions and fresh load separately. This
  example uses illustrative values. Use `load_n_m = 0.0` for self-weight
  alone in this volume model.

  ```toml
  [templates.organs.Leaf.rachis_sections]
  model = "AMAPSim.RachisSections@1"
  width_factors = [1.0, 1.0, 1.0, 0.95, 1.0]
  height_factors = [1.0, 1.0, 1.0, 0.9, 1.0]

  [templates.organs.Leaf.rachis_mass]
  model = "AMAPSim.RachisMass@1"
  density_kg_m3 = 800.0
  leaflet_mass_ratio = 0.8
  distribution = "reference"
  ```

  Section factors multiply the five mechanical widths and depths in
  order from base to tip. Supply five positive values or five per
  cohort, in the same order as `rachis_profile`. They affect the
  mechanical calculation, leaving the display tube's outline law alone.
  The two laws can differ. The mass model uses PlantGeom's
  `axis_interval_volumes` and replaces cohort axial masses during bending.
  The cohort's original mass table remains required for its schema.
  With `distribution = "reference"`, distribute the density times
  total volume using the reference fractions. With `"volume"`, use
  each interval's own volume. Total leaflet mass is a ratio to the
  fresh axis alone. The extra `load_n_m` acts uniformly along the axis
  after expansion scaling and contributes once, without increasing the
  leaflet mass. This differs from the legacy cohort calculation below.

  ```toml
  [templates.organs.Leaf.petiole]
  model = "AMAPSim.PetioleExposure@1"
  exposed_fractions = [0.55, 0.8, 1.0]

  [templates.organs.Leaf.attachment]
  model = "AMAPSim.PinnateAttachment@1"
  apex_rate = 0.30
  min_apex_ratio = 0.025
  excluded_diameter_m = 0.0
  base_width_m = 0.30
  base_thickness_m = 0.10
  junction_intercept_m = 0.010
  junction_slope = 0.012
  junction_aspect = 0.57
  distal_width_m = 0.003
  snag_dimensions_m = [0.10, 0.20, 0.15]

  [templates.organs.Leaf.pinna]
  model = "AMAPSim.PinnaBeta@1"
  peak_positions = [0.18, 0.26]
  beta_scales = [0.51, 0.48]

  [templates.organs.Leaf.support]
  model = "AMAPSim.FrondSupport@1"
  floor_z_m = 0.0
  ```

  - **Exposure** multiplies the expanded petiole length by a positive,
    nondecreasing fraction up to one. Rank zero uses the first entry.
    Older ranks keep the final value. This leaves rachis length, leaf
    emission and growth clocks unchanged.
    This legacy fraction scales the **whole path** between insertion
    and rachis. No separate length is restored under a sheath. Check
    whether the calibration targeted the full or the visible petiole.
  - **Sheathed petiole** replaces the exposure table. It separates the
    realised fraction of the current potential length from the fraction
    of this realised length guided vertically at the base. Both series
    have equal length and use the same open ranks as exposure. The first
    must be nondecreasing in (0, 1], the second in [0, 1). The free
    segment retains the prescribed basal and terminal angles. The two
    segments share a ring at emergence, with spines on the free part.
    No extra length, opaque sheath or contact solver is implied. A
    subsequent ground correction rotates both segments together.
    Leaf attributes `EnclosedPetioleM` and `FreePetioleM` store arc lengths.
  - **Rachis stiffness** multiplies the elastic modulus by a positive
    factor in gravity mode. The **first entry is rank zero** (spears),
    then come ranks 1, 2 and so on. The last entry persists. A single
    factor affects all ranks. This changes bending rigidity at fixed
    section and leaves the shear modulus, loads and opening clock alone.
    Inspect `ElasticModulusPa` on each leaf. Check any change in bending
    against both horizontal reach and height, with a stated load budget.

  Example alternatives for a gravity profile (illustrative values)

  ```toml
  [templates.organs.Leaf.petiole]
  model = "AMAPSim.SheathedPetiole@1"
  length_fractions = [0.55, 0.8, 1.0]
  enclosed_fractions = [0.4, 0.2, 0.0]

  [templates.organs.Leaf.stiffness]
  model = "AMAPSim.RachisStiffness@1"
  elastic_factors = [1.0, 1.2, 1.2, 1.2, 1.0]
  ```

  - **Attachment** reduces upper stem radii by the factor
    `max(min_apex_ratio, 1 - exp(-apex_rate * rank))` and places the
    petiole on that ring. A nonzero diameter allowance removes up to
    60% of the basal diameter before tapering, for measurements that
    include old leaf bases. The three snag dimensions give length,
    width and thickness. Detached bases persist on the stem. The width
    at the petiole–rachis junction equals the expanded intercept plus
    the slope times current rachis length. Thickness is width times
    `junction_aspect`. The two spatial solvers also use the junction
    dimensions, VPalm section proportions and, for cohort profiles,
    rachis masses with additional lateral loads. Inspect mass units
    before adding any uniform external load. With both attachment and
    cohort tables, the additional `load_n_m` contributes to the axial
    mass before lateral mass fractions are applied. At full size the
    resulting total increment is about 1.84115 times its value.
  - **Pinna** interpolates two dimensionless outline coefficients
    along the rachis. The maximum width position and the VPalm beta
    scale each have a proximal and a distal value. The mesh matches
    the integral of the reference width function at 100 subdivisions.
    The actual triangle area can vary with fold, bending and resolution.
  - **Support** raises the complete petiole, rachis and leaflets by
    a single rigid rotation around the insertion, after bending.
    Inspect `SupportAngleDeg` on each `Leaf` node. The local horizontal
    plane can be at or below zero. This geometry constraint is independent
    of any rendered ground. It does not resolve elastic contact, spines,
    bunches or other plants. An infeasible rotation throws an error.
    Compare with a free run before interpreting any posture change.

  For a green crown determined by the lifetime of individual fronds, use
  a positive duration and a shared schedule of relative ageing rates.

  ```toml
  [templates.organs.Leaf.frond_longevity]
  model = "AMAPSim.FrondLongevity@1"
  green_duration = 1.5
  ageing_times = [0.0, 7.0, 8.0]
  ageing_rates = [1.0, 2.0, 1.0]
  ```

  Times and duration use the same units as `advance_to!`. Each rate
  starts at the corresponding time and continues until the next entry.
  Times must increase from zero. The last rate persists. Use a single
  entry at zero for constant conditions. The nonnegative rates multiply
  elapsed time from the instant each frond first ranks one, following the
  cohort's opening convention. A spear at rank zero thus has zero green
  age. In this example a frond ranked one at time 6.5 leaves the green
  crown at 7.5. The integral is available as `GreenAge` on surviving
  `Leaf` nodes of the detached geometry.

  Expiry removes the oldest green fronds at or beyond the duration.
  A return to lower rates never restores an expired frond. The crown
  size cap and any pruning also apply. Check that the cap is inactive
  when predicting retention. The model preserves emission events and
  axillary fruit. Dry leaves, physical abscission and effects on growth
  would require additional models. Omitting the table preserves the
  original crown behaviour.

  To trim to 35 open ranks when site 90 opens, then 38 at site 108,
  set the following on a pinnate profile with at least 108 sites and
  `crown_size >= 38`.

  ```toml
  [templates.organs.Leaf.pruning]
  model = "AMAPSim.FrondPruning@1"
  prune_at = [90, 108]
  keep_open = [35, 38]
  ```

  Each pair removes the oldest ranked leaves through insertion
  `prune_at[i] - keep_open[i]`, inclusive. Entries in `prune_at` must
  increase. Keep at least two open ranks per operation. Earlier cuts
  still apply. The schedule can only reduce the crown allowed by the
  other models. The clock follows the rank convention of the cohort,
  so spears with rank zero are exempt. Bunches still within their
  own rank window remain attached to the bearer, represented on the stem
  after the leaf is cut. These are geometric changes. The FPA emission
  history, harvest, carbon balance and subsequent development are
  unaffected.

* **Coffee and cacao** share the same three broadleaf models. Branch posture,
  leaf placement, expansion and flush colour vary by profile. For observations
  at one stage, `SimpleLeaf` instead indexes length, area and retention by
  physiological age and rank counted from the apex.

  For simple alternate or opposed leaves, an optional model samples the
  direction from insertion to tip (including the petiole). This example
  uses two joint directions with relative weights 1 and 2, for lateral
  bearers of physiological ages 2 and 3.

  ```toml
  [templates.organs.Leaf.orientation]
  model = "AMAPSim.LocalLeafDirection@1"
  direction_ages = [2, 3]
  chord_angles_deg = [70.0, 95.0]
  chord_rotations_deg = [-15.0, 10.0]
  direction_weights = [1.0, 2.0]
  ```

  Each angle (0 to 180 degrees) is measured from the supporting internode
  tangent. Each paired rotation (−90 to 90 degrees) starts at the lateral
  direction on that leaf's side and goes toward the local upward normal
  for positive values. For a vertical tangent the branch azimuth defines
  the frame. The sampled row (`DirectionIndex`) is stable per leaf and seed.
  The organ rotates rigidly during the second half of `flush_time`, or
  immediately when this duration is zero. This preserves triangle areas
  and event history. Omit the block to keep the original posture.

Both assemblies return a detached MTG in centimetres via
`profile_geometry(p)`. Both extensions use the same smooth progression
`u²(3 − 2u)`, where `u` is the elapsed fraction of the interval clamped to
[0, 1]. Setting the new parameter to zero reproduces the original meshes.
For each mesh, `SourceID` identifies an existing
botanical site in the simulation. One source can have many parts. For
example a grass leaf may retain a sheath after the blade disappears.
Use `describe_model("TilleringCulm")` or `describe_model("SheathingRosette")`
for the registry contract. For both, a constant conversion factor maps
development time to thermal time or days. Changing it changes the view.
Revisit the timing in the FPA separately when recalibrating.

### Inspect, compare and save a variant

```julia
using AMAPSim
dir = joinpath(pkgdir(AMAPSim), "examples", "profiles")
path = joinpath(dir, "maize.toml")
validate_profile(path)
available_models(:Ear)
describe_model("AMAPSim.AxillaryEar@1")
profile = read_profile(path)
key = "organs.Ear.ear.ear_rank"
row = only(r for r in inspect_profile(profile).parameters if r.path == key)
(row.value, row.unit, row.origin, row.source)
```

Inspection returns the effective value, unit, model, description, provenance
and whether a default was used. Edit using the full `path` returned by
`inspect_profile`. In TOML, the provenance table uses the **parameter name**
alone, such as `[templates.provenance.ear_rank]`. Parameter names must
therefore be unique within a profile. Each provenance entry has a nonempty
`source` and an `origin` of `measured`, `derived`, `fitted`, `transferred`,
`assumed` or `user`. Inspection labels missing entries `unspecified`.

```julia
plant = generate_plant(profile; seed=2026)
advance_to!(plant, 10)
before = snapshot_table(plant)
trial = with_parameter(plant, key, 12)
original = profile_geometry(plant; detailed=true)
variant = profile_geometry(trial; detailed=true)
@assert isequal(before, snapshot_table(plant))
```

The two views share a simulation. Advancing either advances both. For independent
runs, edit the profile with `with_parameter(profile, key, 12)` and generate
each plant separately. A guided edit replaces the old provenance for that
field with origin `user` by default. When editing TOML directly, update its
provenance alongside the value.

Save the variant with `write_profile("trial.toml", trial.profile)` in a
directory containing the unchanged architecture at its declared relative
path. The writer records the architecture's SHA-256 digest. The run manifest
includes the profile. The [Bonito editor](@ref native-scene-editor) and
[command line](@ref command-line-application) use the same registry and
inspection data.

### Choose the geometry for your task

| Goal | API | Contents |
| --- | --- | --- |
| Inspect development | `event_table(plant)`, `snapshot_table(plant)`, MTG export | Botanical state and history from AMAPSim. MTG saves the plant state. |
| Measure or export native geometry | `geometry_table(plant)`, OPF export | Reconstructed organs in centimetres for the grass and broadleaf profiles. |
| Display a detailed grass or broadleaf plant | `profile_geometry(plant; detailed=true)` | A copy with visual meshes, including collars, husks and silks or petioles and midribs. Use `detailed=false` for the native scene. |
| Display a pinnate crown | `profile_geometry(palm; bending=:prescribed)` | A detached assembly in metres with one botanical leaf per frond. Use MTG for the botanical state. Native geometry tables and OPF are unavailable for this assembly. |

For grass and broadleaf profiles, the detailed view is the default.
Native geometry already uses the profile's blade dimensions. Broadleaf
profiles can also apply leaf retention and a pipe model to the reconstructed
frame. The detailed copy can change the visible stem shape and attach parts
to an existing organ. Follow `SourceID` to identify the bearer. These parts
stay outside the native geometry table, OPF, event log and simulated topology.

For pinnate leaves, choose a physical calculation or a quick drawing.

```julia
physical = profile_geometry(palm; bending=:gravity)
preview  = profile_geometry(palm; bending=:prescribed)
```

Gravity uses the specified mass, sections and unloaded shape when present.
An omitted rest shape gives a straight unloaded beam. The preview uses
the prescribed tip directions and curvature, skipping the physical load
and unloaded shape. It leaves the botanical state and profile unchanged.
Read `physical[:Bending]` and `physical[:GravitySolver]` to record the method.
An override does not calibrate missing physical or visual parameters.

With no override, AMAPSim respects the mode stored in the profile.
Older `:planar`, `:balanced` and `:vpalm` selections remain readable.
The oil example specifies `:prescribed` and PB121 specifies `:balanced`.

### Preview in the browser

Load WGLMakie in an environment that includes it, then use the maize plant
created above. With `ground=:auto`, PlantGeom projects a shadow onto the
ground added by `PlantGeom.add_ground!` in the displayed scene. For a plant
without a ground, it supplies a temporary plane at `z = 0`. The preview
does not change growth, light interception or the exported geometry.

```julia
using WGLMakie
WGLMakie.activate!()
figure, axis, plot = plantviz(plant; ground=:auto)
display(figure)
```

The default `ground=false` leaves existing ground meshes visible without
requesting a shadow. `ground=true` is an alias for `:auto`. The optional
shadow requires [PlantGeom #194](https://github.com/VEZY/PlantGeom.jl/pull/194).

If you call `PlantGeom.add_ground!(scene)` on a scene prepared from
`profile_geometry(plant)`, use `plantviz(scene.mtg; ground=:auto)` to
show that scene. Calling `plantviz(plant)` builds a new view each time.

See [Interactive visualization](@ref interactive-visualization) for browser
setup and `examples/profiles/README.md` for the origin of each example's
parameters and its visual assumptions.
