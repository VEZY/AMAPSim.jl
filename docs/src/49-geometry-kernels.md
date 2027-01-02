# [Geometry kernels](@id geometry-kernels)

```@meta
CurrentModule = AMAPSim
```

AMAPSim keeps its botanical dimension laws separate from scene construction.
[`internode_dimensions`](@ref) ports the reference length and top-diameter
equations as a pure function over normalized parameter coordinates. It returns
an [`InternodeDimensions`](@ref) value that can be tested before PlantGeom
creates or updates any geometry.

These lower-level functions are exposed through the explicit implementer
namespace:

```julia
using AMAPSim
using AMAPSim.Modeling
```

The kernel combines three effects:

1. the initial organ length or diameter indexed by the axis's initial
   physiological age;
2. a positional ratio surface indexed by the current growth-unit age and the
   configured geometry-counting position;
3. linear maturation from the young value to the configured final ratio,
   indexed by the number of theoretical tests remaining above the internode.

The legacy diameter law also uses the sign of `diameter_variation_ratio` as a
mode. A non-negative value selects maturation controls at the axis's initial
age; a negative value selects controls at the current growth-unit age and uses
its absolute magnitude as the final ratio. This source-specific switch remains
explicit rather than being delegated to PlantGeom.

PlantGeom owns internode primitives and scene invalidation. After every live
apical event, AMAPSim recomputes dimensions for the affected axis, applies them
through `PlantGeom.set_growth_attributes!`, and invalidates the scene once.
The MTG retains `GeometryPosition` and `IndexFromTheoreticalEnd` beside
`Length`, `Width`, and `Thickness`, so supported MTG output carries the inputs
needed to audit the calculation. Live bending and orientation transforms
outside the supported bending and sympodial modes remain deferred until their
attributes and reference behavior are validated.

## Optional expansion of emitted organs

Use the qualified helpers below for a detached view of a live generated plant.
The example assumes that the input parameters declare leaf products as
`:Leaf`. The durations are illustrative and measured in virtual development
units. They require a separate calibration to convert to days.

```julia
plant = generate_plant(parameters; stage=0, seed=1)
blade = AMAPSim.ExpansionLaw(duration=0.4, initial=0.05)
width = AMAPSim.ExpansionLaw(duration=0.3, delay=0.1, initial=0.02)
stem = AMAPSim.ExpansionLaw(duration=0.25, initial=0.1, curve=:linear)
laws = (Leaf=(length=blade, width=width), Internode=(length=stem,))
for t in 0.125:0.125:2.0
    advance_to!(plant.simulation, t)
    frame = AMAPSim.expanded_geometry(plant; laws)
    # Render frame.scene or inspect geometry_table(frame).
end
```

Each call starts from the **current** botanical dimensions, including any
existing rank-dependent maturation. It applies the specified multipliers once
on a fresh topology before reconstructing child attachment frames. The view
preserves the live topology, its dimensions and its random stream. It can be
requested repeatedly at the same time without advancing PlantSimEngine.
Each `advance_to!` call, in contrast, executes a PlantSimEngine step. Choose
that cadence according to the coupled models.

The clock starts at the latest `EmissionTime` along the organ's
`BearerInternodeID` chain. This accounts for a retrospectively scheduled
lateral whose bearer appeared later. The axis's `BirthTime` and the initial
generation stage do not determine organ age. Scaffolds, inactive products and
products on inactive axes are skipped. The rule cannot recover delays due to deferred
resource allocation. Use an explicit realization clock in that case, as in
the [coupled example](59-leaf-photosynthesis-and-allocation.md).

Rules accept `length`, `width` and `thickness` for `Internode`, `Leaf`,
`Flower`, `Inflorescence` and `Fruit`. The prototype decides which dimensions
affect its mesh. For example, LineTree drawings use width on both transverse
axes. A zero initial fraction can produce a degenerate mesh at emission.
Choose a positive initial value if your renderer requires a nonzero surface.

```@docs
AMAPSim.ExpansionLaw
AMAPSim.expansion_fraction
AMAPSim.expanded_geometry
```

## Mechanical bending kernels

[`initialize_axis_bending`](@ref) ports the multi-internode mechanical branch
of the source. It converts Young's
modulus, the initial direction's world-Z component, realized internode count,
and total conicity ratio into an [`AxisBendingInitialization`](@ref). The target
remains a vertical direction component because that is the state retained by
the C++ helper, including its weak-deflection shortcut and half-degree numerical
integration threshold.

[`axis_bending_increment`](@ref) then computes the non-initial internode's
flexion angle from the current vertical direction, target direction, local
conicity, current growth-unit size, and the source's truncated inflexion
position. Its sign reverses after that position.

[`initialize_terminal_straightening`](@ref) and
[`apply_terminal_straightening`](@ref) expose the source's per-axis terminal
correction as an explicit state transition. The initial state uses the smaller
of the theoretical remainder and configured terminal-zone length. At the
actual zone boundary, the current vertical direction recalibrates the stored
increment while the ordinary mechanical increment still applies; only the
subsequent positions nearer the tip use the stored override. This delayed
application is intentional and matches the inspected source ordering.

[`single_internode_bending_angle`](@ref) ports the separate signed `rgflexion`
shortcut used by one-internode axes.

The kernels remain independently testable, and parameter-aware
[`build_geometry!`](@ref AMAPSim.build_geometry!) now composes them during
PlantGeom reconstruction.
Each axis is initialized from its inherited frame, then every non-initial
internode uses the direction produced by its predecessor. Ordinary flexion and
reversal are evaluated before the source-ordered terminal correction, and the
resulting gravity-plane rotation is applied before sympodial orientation. A
nature-2 axis with one internode instead uses the signed `rgflexion` shortcut.

The realized radian rotation is stored as `GravityBendingAngle` on the source
internode. A later parameter-free reconstruction consumes that attribute and
therefore reproduces the bent frames without needing the `.fpa` file. In
insertion modes 1 through 9, randomized lateral axes also persist the
shared `GeometryRandomDraw`. Mode 1 uses the draw for insertion angle, phyllotaxy, and
the source Young-modulus multiplier. Straight mode 3 ignores the first two but
still shares the draw with the Young-modulus law. Mode 6 uses mode 1's realized
angles and then directs the branch's secondary axis toward world `+Z`. None
consumes the bud-development RNG. Tests cover the pure laws, their sequential
live composition, source-frame persistence, and parameter-free reconstruction.

[`projected_axis_test_count`](@ref) reproduces the source's ended-axis geometry
horizon without defining a public time type. When an axis ends, AMAPSim retains
its realized current-unit test count, planned unit end, and next unit duration.
At each later PlantSimEngine output clock, complete hypothetical unit intervals
extend `ProjectedTheoreticalTestCount`; dimensions, sympodial maturation, and
terminal-straightening initialization then consume the resulting
`IndexFromTheoreticalEnd`. The botanical topology and event queue remain
unchanged. Imported or hand-built MTGs without these live projection attributes
still fall back to their realized current-axis remainder. To opt an imported
ended axis into projection, call [`synthesize_projection_metadata!`](@ref) with
its current-unit test count, unit end, unit duration, and requested output time:

```julia
synthesize_projection_metadata!(
    imported_axis,
    parameters;
    growth_unit_test_count=12,
    growth_unit_end_time=4.0,
    growth_unit_duration=1.0,
    output_time=7.0,
)
build_geometry!(imported_scene; parameters)
```

All four values use the caller's simulation-internal clock. The function
validates the imported axis's one-based test sequence and requires its state to
be `"ended"` or `"dead"`; it does not infer calendar time, thermal time, or a
public botanical stage.

## Phyllotaxy and whorls

[`advance_phyllotaxy`](@ref) accumulates each lateral production's phyllotaxy
after successive bearer internodes. [`branch_azimuth`](@ref) then combines the
angle accumulated before the current bearer internode, the production's phase,
and the evenly spaced position of a branch inside its whorl. AMAPSim normalizes
the result to `[0, 2π)` before storing it as the PlantGeom-compatible
`Phyllotaxy` attribute on the child axis. The child's first realized internode
inherits that attribute so PlantGeom reconstruction can apply the orientation
without depending on AMAPSim-specific state.

## Insertion angle

[`branch_insertion_angle`](@ref) reproduces the source's growth-unit-based
maturation from the initial branch insertion angle to its configured final
ratio. It retains the historical clamped interpolation, including its behavior
when the lag and maturation endpoint coincide or appear in reverse order. The
live architecture recomputes this value as the bearer grows and stores
`YInsertionAngle` on both the child axis and its first realized internode.

[`randomized_insertion_angles`](@ref) ports insertion mode 1's geometric
randomization. The source advances its geometry generator four times and uses
the fourth draw for all three axis effects. Its centered value `0.5 - draw`
scales `YInsertionAngle` and adds a `π * geometric_randomness_ratio`
perturbation to phyllotaxy; the raw draw also scales the lateral Young modulus.
[`normal_axis_insertion_frame`](@ref) then reproduces the source frame sequence:
insertion rotates around the bearer's normal axis before phyllotaxy rotates
around its direction axis. This differs from PlantGeom's generic secondary-axis
insertion convention.

After gravity bending, AMAPSim projects world `+Z` onto the plane normal
to the stem to define the secondary axis. This preserves the azimuth of a
small, resolvable tilt. For a vertical stem the projection vanishes, so
AMAPSim uses `+X` to define the initial phase. A zero bend preserves the
stem direction.

PlantGeom frames may also accumulate roundoff through deep transform chains.
The bridge conditions only drift below `sqrt(eps(Float64))` and still rejects
larger shear or an improper frame.
Parameter-aware reconstruction stores the draw as `GeometryRandomDraw` on the
axis and the realized `GeometryInsertionAngle` and `GeometryPhyllotaxy` on its
first internode. Rebuilding the MTG without parameters reuses the saved
insertion frame. Supplying the parameters recomputes it from the stored
draw and current inputs.

Insertion mode 9 uses the rotation of mode 1. The difference is visible
at the base of a lateral with a nonzero nominal insertion angle. In modes
2 through 9, the bridge projects the child direction onto the plane
perpendicular to the bearer. For a nondegenerate projection, the branch
and its descendants shift along that radial direction by 0.4 times the
bearer's top diameter. A 2 cm bearer therefore gives a 0.8 cm offset.
The primary axis has no bearer and receives no offset.

Insertion mode 3 is the source's straight mode. It ignores the configured
insertion angle and phyllotaxy, preserves the bearer direction, and stores zero
realized angles so parameter-free reconstruction retains that frame. A
nonzero geometric-randomness ratio still produces the shared fourth draw for
the lateral Young-modulus multiplier.

Insertion mode 6 first applies the same randomized insertion and phyllotaxy as
mode 1 through [`secondary_up_insertion_frame`](@ref), then directs the local
secondary axis toward world `+Z` without changing the branch direction. AMAPSim
passes the completed source frame through PlantGeom's orientation hook and
persists it with the realized mode and angles.

Insertion mode 4 uses mode 1's randomized insertion angle and phyllotaxy but
places the resulting frame relative to the absolute gravity frame instead of
the bearer. Insertion mode 7 ignores the configured angles and derives both
absolute angles from the source's shared centered fourth draw: `π * (0.5 - u)`
for insertion and `2π * (0.5 - u)` for phyllotaxy. This draw is required even
when the geometric-randomness ratio is zero. Both modes use PlantGeom's generic
validated frame-orientation hook and persist their complete pre-bending frame
as direction, secondary, and normal MTG attributes.

Insertion mode 8 uses [`light_directed_insertion_frame`](@ref). It projects an
explicit plant-level light vector into the plane normal to the inherited branch
direction, rotates that direction by the configured insertion angle, and then
projects the secondary axis toward world `+Z`. Only the direction of light
matters. When the two directions are parallel or antiparallel to machine
precision, the plane of rotation is ambiguous. AMAPSim projects the least
aligned world axis onto the transverse plane, choosing `+X` for vertical
stems. Parameter-aware reconstruction requires `light_direction` rather
than silently selecting an environment, and stores its three components plus
the complete realized frame. Parameter-free reconstruction therefore needs
neither the `.fpa` file nor a live environment. The untouched legacy
`VitisConfig` default is `(0, 0, 100)`. Generated plants retain the same
explicit keyword contract. A light-interception model can calculate direction
from the sky and scene geometry. The [Rubi experiment](@ref coffee-phototropism)
uses a separate response law to turn each new shoot toward the light measured
at its own bud. Mode 8 uses one direction for the whole plant.

Insertion mode 2 combines [`plagiotropic_phyllotaxy`](@ref) with
[`plagiotropic_insertion_frame`](@ref). It uses ordinary randomized phyllotaxy
for global branching orders zero and one. At higher orders it replaces that
angle with `π` times the zero-based source bearer-internode index plus the
shared centered perturbation. The frame law levels the bearer toward world
`+Z`, applies insertion around the bearer's original secondary axis and
phyllotaxy around its direction, then levels the final branch frame again.
This last step is the source's true plagiotropy.

Insertion mode 5 first applies ordinary shared-draw randomization, then uses
[`pseudo_plagiotropic_phyllotaxy`](@ref) to reproduce the source's nonlinear
compression toward the vertical planes at zero and `π`, including its
logarithmic power selection and near-horizontal threshold. The compressed
angle feeds [`pseudo_plagiotropic_insertion_frame`](@ref): insertion occurs in
the bearer's leveled frame, but the final roll is retained rather than leveled
again. Reconstruction persists the compressed phyllotaxy and the complete
realized frames for both modes, so parameter-free replay does not need to
re-evaluate bearer-dependent laws.

The mode-2 and mode-5 tests use the same `mod_Rauh` age-6, seed-1
configuration as the historical captures. The mode-5 reference test
passes `+X` explicitly to reproduce the transverse convention of that
capture. Production uses world up. In mode 5, changing the azimuth
of the secondary axis near vertical can rotate the lateral substantially,
even when the tilt of the bearer is small.

To recompute older plants with the current convention, regenerate the
geometry from the parameters and original inputs. Repeat any downstream
light or growth calculations that depend on the regenerated geometry.

[`random_absolute_insertion_angles`](@ref) exposes the mode-7 formula already
used by live reconstruction.

## [Rebuilding a growing plant](@id geometry-streams)

Use `build_geometry!(tree)` to draw a growing plant at any stage. The
default generator is `Xoshiro(0)`. A generator from `stochastic_stream`
also uses Xoshiro. Each lateral axis has a stream identified by its MTG
node ID. Each sympodial transition has a separate stream identified by
the product node ID. For leaves we use the parent phytomer so the
same choice survives leaf fall. Drawing another axis first, removing a neighbour
or delaying the first product on an axis cannot shift those streams.

AMAPSim reads the Xoshiro state without advancing it. Use the same
state on each call. The growth generator stays separate. If you supply
a different kind of generator, AMAPSim respects its sequential sampling
contract. With a sequential generator, persist the stream between calls
and keep the same reconstruction schedule when comparing runs.

A stored `GeometryRandomDraw` or `SympodialDirectionSign` still wins,
including values supplied from an external measurement or a recorded
run. Keep IDs stable for choices that have yet to be made. Renumbering
a tree, changing the parameters or using geometry as input to growth
can change the result. For a new random realization, start from a
tree without saved choices.

## Sympody

[`sample_sympodial_transition`](@ref) preserves the historical signed
probability convention: the magnitude drives the Bernoulli trial and a
negative sign marks planar deviation. Growth-unit and growth-cycle trials are
sampled at their source lifecycle boundaries and retained on the corresponding
MTG nodes. At a non-initial boundary, the live model applies growth-unit
sympody to the unit's first realized internode. Cycle sympody follows the
stricter source lifetime: it applies only when the cycle's first test realizes
an internode, because the reference deletes that test's temporary internode and
its flag otherwise. An applicable boundary stores `SympodialBoundary`,
`SympodialTransition`, and `SympodialPlanar`.

[`sympodial_angle`](@ref) matures the signed deviation from its initial to its
final value using the internode's `IndexFromTheoreticalEnd`. The resulting
`SympodialAngle` is updated with the other whole-axis geometry attributes.
During reconstruction, [`sample_sympodial_direction_sign`](@ref) uses the
separate geometry RNG for the historical equiprobable direction choice.
Every realized transition persists that choice as `SympodialDirectionSign`.
A negative transition probability selects the planar mode: successive
segments rotate around the inherited transverse axis and keep the same
deviation plane. A positive probability selects spatial composition in the
current local frame, so the inherited frame determines the new deviation
plane. When that nonplanar transition also has a negative initial sympodial
angle, the reference instead rotates around the fixed near-vertical world axis
`(0.05, 0.05, 0.9)`. AMAPSim retains the initial angle on the internode to
select that branch, and passes the axis and signed angle to PlantGeom's generic
world-axis-angle stage. None of these modes consumes the bud-development RNG.

## PlantGeom reconstruction

[`build_geometry!`](@ref AMAPSim.build_geometry!) turns the validated AMAPSim attributes into concrete
PlantGeom geometry without changing the botanical MTG hierarchy. Internodes in
that hierarchy are components of phytomeres and axes; optional modular
containers such as growth cycles may occur between them. They are not one flat
organ chain. The bridge therefore creates a temporary organ-only MTG view:
successor internodes use `:<`, and the first internode of a lateral axis uses
`:+` from its bearer internode. PlantGeom uses radians for placement and
returns procedural `ExtrudedTubeGeometry` objects for stems. A historical
internode can also carry a [leaf, flower or fruit drawing](meshes.md).
AMAPSim copies the resulting geometry back onto the original nodes.

```julia
topology = build_initial_topology(
    internode_length=0.25,
    internode_width=0.02,
)
build_geometry!(topology; internode_sides=8)

topology.internode[:geometry]
```

Each tube uses the AMAPSim `Length`, top `Width`, and the preceding internode's
width as its basal diameter. Root axes start at their plant's `X`, `Y`, `Z`
position. A lateral starts at the top of its bearer internode, with the
radial offset described above when applicable. Insertion and phyllotaxy
set the frame of the first internode of each axis. Successive internodes
inherit the frame without compounding the angle.

This reconstruction currently supports straight segments, branch insertion,
planar sympodial direction, and positive-probability sympody in the current
local frame or around the reference's fixed near-vertical world axis. Passing
`parameters` additionally enables sequential multi-internode mechanical
bending, terminal straightening, the nature-2 one-internode shortcut, and the
source geometry draw shared by the randomized insertion laws and lateral-axis
Young modulus, plus mode 2's true plagiotropy, mode 5's
pseudo-plagiotropy, mode 6's world-up secondary frame, the absolute frames of
modes 4 and 7, the explicit light-directed frame of mode 8, and the radial
placement of mode 9. Broader direct
coordinate-level reference comparisons are still pending. The generated
geometry is already consumable by PlantGeom's optional Makie extension;
neither AMAPSim nor this reconstruction function loads Makie.

## [Optional visualization](@id plot-amapsim)

Load a Makie backend to plot an `AMAPSimTopology` or a `GeneratedPlant`.
The example sets the number of sides on each internode before drawing
the scene in green.

```julia
using CairoMakie

figure, axis, plot = plantviz(
    topology;
    geometry_options=(internode_sides=8,),
    color=:forestgreen,
)
```

AMAPSim extends and re-exports `PlantGeom.plantviz`. By default both methods
call [`build_geometry!`](@ref) with the keywords in `geometry_options`.
A generated plant supplies its own parameters. Pass
`plantviz(topology; reconstruct_geometry=false)` to keep the current meshes.
For a bare MTG, call `build_geometry!(scene)` first and then `plantviz(scene)`
to use PlantGeom's existing recipe.
