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
| Pinnate crown | `Leaf.shape` → `PinnateLeaf`, `Leaf.expansion` → `Expansion`, `Leaf.rachis` → `PlantGeom.BendAxis@1` | `Leaf.cohort` → `PinnateCohorts`, `Infructescence.bunch` → `AxillaryCluster` |
| Expanding broad leaves | `Leaf.shape` → `ExpandingBlade`, `Axis.branch` → `BranchPosture`, `Leaf.surface` → `VeinedBlade` | `Leaf.transition` → `RankTransition` or `CohortBlade`, `Axis.coordination` → `CoordinatedExpansion` |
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
  order. The inclination series starts at the youngest rank. Coconut PB121
  uses the same pinnate model without the cohort or fruit tables.
* **Coffee and cacao** share the same three broadleaf models. Branch posture,
  leaf placement, expansion and flush colour vary by profile. For observations
  at one stage, `SimpleLeaf` instead indexes length, area and retention by
  physiological age and rank counted from the apex.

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
| Display a pinnate crown | `profile_geometry(palm; bending=:planar)` | A detached assembly in metres with one botanical leaf per frond. Use MTG for the botanical state. Native geometry tables and OPF are unavailable for this assembly. |

For grass and broadleaf profiles, the detailed view is the default.
Native geometry already uses the profile's blade dimensions. Broadleaf
profiles can also apply leaf retention and a pipe model to the reconstructed
frame. The detailed copy can change the visible stem shape and attach parts
to an existing organ. Follow `SourceID` to identify the bearer. These parts
stay outside the native geometry table, OPF, event log and simulated topology.

For palms, `:prescribed` and `:planar` are available without the spatial
bending solver. The `:balanced` and `:vpalm` modes require
`PlantGeom.bend_axis` from [PlantGeom PR 193](https://github.com/VEZY/PlantGeom.jl/pull/193).
Oil palm defaults to `:prescribed` and PB121 defaults to `:balanced`.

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
