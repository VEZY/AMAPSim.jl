# Experimental plant profiles

## Extending profiles to mature plants

* [Axillary branching by age, rank, local site and shared vigor with FPA state transitions](bearer-branching.md)
* [Growth by successive units, external signals and local blade allometry](axis-growth.md)
* [Orientation, local rank and a census of woody branching orders](ranked-crown.md)
* [Leaf turnover, flowering, fruit and scheduled axis removal](managed-trees.md)
* [Basal shoots and terminal panicles](clustered-culms.md)
* [Simple and compound foliage, aerial and underground pods](compound-blades.md)
* [Spines and pendant fruit clusters](pendant-bunches.md)

## Profile inputs

Each TOML file selects organ models and records where the parameters came
from. Keep the referenced FPA beside it. The FPA controls which sites appear,
when they appear and how they branch. The optional Axis branching rule
scales axillary probabilities during development. These files are constructed scenarios.
The evidence supports individual traits, with no validation of a complete
developmental trajectory. Stage is an AMAPSim developmental coordinate.

![Maize and oil palm above cacao and coffee, with shadows cast onto the ground](portraits.jpg)

The four examples use separate camera framing. Heights cannot be compared
across the panels. The ground and light sources exist only in the renderer.

The [sympodial tomato](sympodium/README.md) shows how a terminal site
passes growth to a lateral shoot. A cumulative rank controls leaf size on
the apparent stem. A delayed cluster is attached only at an actual relay.

## Measured grass leaves

The three tillering culm models accept two optional Leaf tables. Use just
one or both. Omitting both preserves the original rendering. This synthetic
fragment belongs beside an existing `[templates.organs.Leaf.shape]`.

```toml
[templates.organs.Leaf.posture]
model = "AMAPSim.RankedPosture@1"
angles = [[1, 200, 55, 60, 65, -5, 0, 5],
          [1, 500, 35, 40, 45, 10, 20, 30],
          [2, 200, 30, 35, 40, 20, 30, 40]]

[templates.organs.Leaf.outline]
model = "AMAPSim.ExposedOutline@1"
widths = [[0.6, 1.0, 0.8, 0.0], [0.7, 1.0, 0.6, 0.0]]
dry_width_ratio = 0.5
```

Rank one is the last potential leaf on its own axis. Sort angle rows by
rank then thermal date (°C d). The next six columns are the three quartiles
of basal elevation above horizontal and the three quartiles of signed drop
from base to tip, in degrees. Use three equal values for a fixed angle.
The model interpolates each quartile between dates, holds endpoints and
uses the nearest available rank (smaller rank on ties). A stable uniform
draw per leaf and variable interpolates between quartiles and extends
each side linearly to the tails, bounded by ±180°. This overrides the
default insertion and drop, including their age corrections. Twist,
azimuth and sweep still apply. The two angle distributions are independent.

Each outline samples width at equal fractions of the fully expanded blade
from base to tip, normalized to unit maximum. Lower ranks beyond the
table reuse the last row. For an exposed fraction `f`, the visible
interval is `[1-f,1]`. Drying narrows the distal fraction. The stock
senescence date is the start of drying. Check the source convention.
PlantGeom builds the mesh with the custom outline and constant camber.
The built-in grass outline reduces camber toward the tip. Use
[periodic stand cover](../../skills/amapsim-calibration/references/stand.md)
to evaluate layout and projection separately from one-sided blade area.

### Tracking a drying tip

For culms, `AMAPSim.SenescingOutline@1` extends the exposed outline with
a separate clock for tip drying. This example assumes a single class with
two blades, with `senescence_dd = [[700, 810]]` in the shape.

```toml
[templates.organs.Leaf.outline]
model = "AMAPSim.SenescingOutline@1"
widths = [[0.6, 1.0, 0.0]]
dry_width_ratio = 0.5
dry_fronts = [[1, 1, 750, 0.2, 850, 1], [1, 2, 930, 1]]
```

Provide one row per blade in class and basal rank order. The first two
numbers identify the class and rank. Each remaining pair gives a thermal
date after onset and the dry fraction of **exposed length** from the tip.
The fraction increases linearly between knots, starting from zero at onset
and ending at one. Time keeps passing after extension stops. A fully dry
blade remains present until its own removal date or the loss of the culm.
Blade loss preserves the sheath and attachment sites. The example studio
rounds the colour boundary to a mesh section. For measurement, [clip the
triangles at the continuous front](../../skills/amapsim-calibration/scripts/lamina.jl).
Existing `ExposedOutline` profiles retain their original drying duration.

### Following an emerging blade

Replace the posture block with this example for a single culm class. It
works with or without the outline table. Keep the existing FPA and shape.

```toml
[templates.organs.Leaf.posture]
model = "AMAPSim.DeployingPosture@1"
directions = [[1, 200, 45, -5, 65, 20], [1, 500, 35, -20, 50, 5]]
rank_offset = [0]
opening_fraction = 0.6
sheath_exit = true
local_frame = true
azimuth_spread_deg = 12.0
sweep_deg = 18.0
```

Each row contains a top rank, thermal date and one or more **paired**
base and terminal tangent elevations above horizontal in degrees. Use the
same number and ordering of pairs throughout. A fixed per-leaf draw selects
a position on the evenly spaced pairs. It interpolates within each date,
then between dates. One pair gives a fixed curve. The rank lookup follows
the same nearest-rank and endpoint conventions as RankedPosture. Supply
one nonnegative integer offset per culm class. This increases the top rank
used for posture when a culm stops early. It leaves the blade outline,
sizes, calendar, FPA and event stream intact.

The base elevation lies strictly between −90° and 90°. The terminal
tangent may turn back. The two angular half-ranges give uniform variation
around the emitted phyllotaxy plus the blade plane offset, and the change
of azimuth along the midrib at full expansion. The example uses the defaults.
With a local frame, the entire curved blade tilts with its culm. With
`local_frame = false` angles refer to world axes. At the specified exposed
fraction the blade reaches its assigned posture, starting parallel to the
vertical of its frame. Use zero to skip that interpolation.

With `sheath_exit = true` a blade emerges from the highest older sheath
on its own axis, limited by its mature sheath length. The sheath retains
its own growth trajectory. The leaf records `SheathTip`, `EnclosedDepth`,
`VisualBase`, `VisualTip`, `PostureRank` and `BladeAzimuthRad` on the detached
scene. The collar ring appears at full expansion. This approximation omits
the enclosing tube of the parent culm at the first leaf of a tiller.
The [calibration protocol](../../skills/amapsim-calibration/references/growth.md)
describes separate checks of the insertion, tip and projected canopy.

| Profile | Stage | What to look for with seed 2026 |
| --- | ---: | --- |
| [Maize](maize.toml) | 10 | 17 blades, one lateral ear and a terminal tassel |
| [Oil palm](oil.toml) | 10 | 145 emitted leaves, 45 retained fronds and four illustrative fruit bunches |
| [Coffee](coffee.toml) | 3 | Opposite leaf pairs, green emerging leaves and stems sized by supported leaf area |
| [Cacao](cacao.toml) | 10 | Four branches at the first fork, alternate leaves on lateral axes and a bronze flush |
| [Coconut PB121](pb121.toml) | 10 | 98 emitted leaves and 19 retained fronds, using [coconut.fpa](coconut.fpa) |

## Calibrate a new profile

The [calibration skill](../../skills/amapsim-calibration/SKILL.md) covers field
measurements, published coefficients, photographs and provisional visual models.
The [PB121 example](../calibration/pb121/) runs a reproducible fit on the
simulated crown and a separate conditional check using published treatment means.
The matched frond area is an in-sample constraint. Examine the change in area
at twice the leaflet resolution before transferring the exponent.

Run from the package root. Set `PROJECT` to a Julia environment with this AMAPSim
checkout, CairoMakie and [PlantGeom with bend_axis](https://github.com/VEZY/PlantGeom.jl/pull/193).
Set `CASE` to an unused directory outside the package. The first call creates
the case, leaving the example inputs untouched. Inspect `report.md` before
recording a review. Re-running the case updates derived results only.

```sh
julia --project="$PROJECT" examples/calibration/pb121/calibrate.jl "$CASE"
julia --project="$PROJECT" skills/amapsim-calibration/scripts/dossier.jl record "$CASE"
julia --project="$PROJECT" skills/amapsim-calibration/scripts/dossier.jl check "$CASE"
julia --project="$PROJECT" "$CASE/calibrate.jl"
```

For a different architecture, [start a fresh dossier](../../skills/amapsim-calibration/references/dossier.md).
This workflow uses `inspect_profile` and an external evidence record. It adds
no runtime dependency or new fields to the native profile schema.

## Grow and inspect a plant

```julia
using AMAPSim

dir = joinpath(pkgdir(AMAPSim), "examples", "profiles")
path = joinpath(dir, "maize.toml")
validate_profile(path)
profile = read_profile(path)
available_models(:Internode)
describe_model("AMAPSim.RankedCulm@1")
inspect_profile(profile).parameters

p = generate_plant(profile; seed=2026)
advance_to!(p, 7)
vegetative = profile_geometry(p)
advance_to!(p, 8.5)
ear_emerging = profile_geometry(p)
advance_to!(p, 10)
mature = profile_geometry(p)
```

The timing of each visual part depends on the presence of its bearer.
In this maize scenario, the ear is half expanded at 8.5. The tassel appears
only once the final internode exists and the onset time has passed.

## Compare views of the same plant

A slot specifies what a model does for an organ. For example, the
`[templates.organs.Ear.ear]` table selects `AMAPSim.AxillaryEar@1` for the
ear slot. Use the exact parameter path returned by `inspect_profile`.

```julia
key = "organs.Ear.ear.ear_rank"
row = only(r for r in inspect_profile(profile).parameters if r.path == key)
(row.value, row.unit, row.origin, row.source)
trial = with_parameter(p, key, 12)
shifted = profile_geometry(trial; detailed=true)
@assert trial.result === p.result
```

The original view keeps the ear at rank 11. The variant displays it one
internode higher and marks the edit as `user`. Advancing either view
advances their shared simulation. For independent runs, edit the profile
before calling `generate_plant` separately. Use `write_profile` to save a
variant next to a copy of the unchanged FPA.

See the [model and slot guide](../../docs/src/44-native-toml.md),
[Bonito profile editor](../../docs/src/66-native-editor.md) and
[JSON commands](../../docs/src/62-command-line.md).

## Evidence and visual assumptions

### Maize

`RankedBlade` uses blade length and maximum width by rank from the base,
derived from [Demarco et al., equations 2–4 and table 3](https://doi.org/10.1093/aob/mcaf328)
for a scenario with 17 leaves. `RankedCulm` assigns short basal internodes,
a total mature culm length of 2.10 m, alternating lean and drying of the
five basal blades. Those choices, blade curvature, the ear at rank 11 and
the terminal panicle are illustrative.

The ear example ends around silk emergence. In `AxillaryEar`, the shank
carries overlapping husks. The model distinguishes the dehusked ear from
the covered envelope. Visible silk starts after `silk_delay` has elapsed
since the later of nominal onset and bearer emission. The bundle grows
through the distal opening over `silk_duration`. This sequence follows
[Nielsen, Purdue Extension](https://www.agry.purdue.edu/ext/corn/news/timeless/Silks.html).
The times, number of strands, 5 cm shank and 36 mm outer diameter are
visual choices. The model does not simulate pollination or grain filling.

* [Cui et al. (2016), table 1](https://doi.org/10.1186/s12864-016-3229-6)
  report means of 9.67 layers, 20.13 cm length and 8.29 cm width at
  maturity. We transfer these to the envelope near silking, rounding to
  ten bracts. Actual lengths and widths of the individual wraps vary.
* [Wang et al. (2022), equation 3, figures 2–3 and table 1](https://doi.org/10.3390/plants11243515)
  give logistic fits for **dehusked** ears. Evaluating the four control
  curves at the approximate R1 observations gives a reference near
  16 cm long and 21 mm across. The example uses length and radius ratios
  of 0.80 and 0.58, yielding 16.10 cm and 20.88 mm. This combines sources
  from different materials and is an illustrative reconstruction.

Remove the `Ear` and `Panicle`
tables and their provenance entries to reuse the models for a vegetative shoot.

### Oil palm and coconut

Both use `PinnateLeaf`, `Expansion` and `PlantGeom.BendAxis@1`. Each
emitted leaf supplies one site for a petiole, rachis and set of leaflets.
`PinnateCohorts` adds oil palm data derived from the VPalm parameter file
in [XPalm](https://github.com/PalmStudio/XPalm.jl/tree/101d03b2869d03cd205324eb4a09c800fdee0212)
([licence](../../LICENSE-XPalm)). Stem heights and frond dimensions follow
insertion order. Inclinations depend on current rank, with rank 1 at the
young end of the crown. The opening schedule, droop, residual petiole bases
and `AxillaryCluster` bunches are visual assumptions. Bunch counts and fruit
sizes have no yield calibration.

PB121 dimensions and crown size use the K2Cl2 treatment from
[Mialet-Serra and Bonneau (2004)](https://doi.org/10.37833/cord.v20i02.387).
The fitted leaflet profile targets 6.90 m² per frond at ranks 10–17.
Elastic properties and taper come from oil palm. The opening schedule,
load and posture are illustrative.

```julia
palm = generate_plant(joinpath(dir, "oil.toml"); stage=10, seed=2026)
prescribed = profile_geometry(palm; bending=:prescribed)
planar = profile_geometry(palm; bending=:planar)
```

Oil palm defaults to `:prescribed`. PB121 defaults to `:balanced`.
The spatial `:balanced` and `:vpalm` modes need `PlantGeom.bend_axis`
from [PlantGeom PR 193](https://github.com/VEZY/PlantGeom.jl/pull/193).
Use `:planar` or `:prescribed` if that API is unavailable.

### Coffee and cacao

Both use `ExpandingBlade` for leaf size through time, `BranchPosture` for
wood geometry and `VeinedBlade` for the leaf surface, insertion and flush.

* **Coffee.** Mature blade dimensions (11.16 × 5.0 cm), petiole length
  (0.93 cm), expansion time, branch angles and pipe-model coefficients
  come from the public [coffee profile](../coffee/coffee_profile.jl)
  and [trait reconstruction](../coffee/coffee_traits_geometry.jl).
  Blade variation, curvature and flush appearance are illustrative.
* **Cacao.** [Tosto et al., DANS v2](https://doi.org/10.17026/LS/7PQIBR)
  supplies the median field blade length of 21.374 cm (207 leaves on two
  trees) and the greenhouse petiole median of 2.43 cm (13 petioles).
  The trunk taper of 0.45 comes from diameter medians on eight two-year-old
  trees. Blade width, branch curvature, flush colour, initial droop and
  trunk leaf lifetime are visual assumptions.

## Native geometry and interactive preview

All five profiles support botanical MTG export. For maize, coffee and cacao,
`geometry_table(p)` and OPF use the native reconstruction in centimetres.
`profile_geometry(p; detailed=true)` adds visual parts such as maize silks or
coffee petioles and midribs to a separate copy. These additions leave the
simulation, native table and export unchanged. Use `detailed=false` to inspect
the native scene. The two palm profiles use a detached crown in metres and
support botanical MTG export only.

With WGLMakie available, display the current maize view in a browser.

```julia
using WGLMakie
WGLMakie.activate!()
figure, axis, plot = plantviz(p; ground=:auto)
display(figure)
```

With [PlantGeom #194](https://github.com/VEZY/PlantGeom.jl/pull/194), this projects the
shadow onto the existing ground or a temporary plane at `z = 0` when the
scene has none. The preview leaves the MTG unchanged. `ground=true` is an
alias for `:auto`. The default `ground=false` displays the original meshes
without adding a plane or shadow.

To specify the extent and elevation of a real ground, prepare the detached
view, add the ground once and plot that MTG. The maize coordinates below
are in centimetres. A fresh call to `plantviz(p)` rebuilds the plant view
and will not include the ground attached to the detached scene.

```julia
import PlantGeom
scene = PlantGeom.prepare_scene(profile_geometry(p); domain=(-150., -150., 150., 150.))
PlantGeom.add_ground!(scene; nx=6, ny=5, z=0.0)
figure, axis, plot = plantviz(scene; ground=:auto)
display(figure)
```

![Maize on the same grid with and without projected shadows](ground.png)

Only `add_ground!` adds nodes to the scene. The projected shadow is a
display aid and has no role in light interception or soil contact.

## Ray-traced portraits and growth

[meshes.jl](meshes.jl) groups triangles from `profile_geometry` by material
in metres. [studio.jl](studio.jl) uses RayMakie and Hikari to light those
triangles with three area lights, transmissive blades and an opaque floor
at zero height. Parts below the surface are occluded. Colours and lighting
are illustrative. The mesh exporter is independent of Makie.

Run both stages from the repository root with the same Julia version.
Keep the ray tracer in a separate project as it uses development versions
of Makie. The examples below use Julia 1.13.4. Set `RAY_PROJECT` to an
environment with FileIO, GeometryBasics, Makie, Mantle, Hikari and RayMakie.
The tested Metal environment used [Makie and RayMakie](https://github.com/MakieOrg/Makie.jl/tree/b6830245e386e572a2a5fbce249084beacb4a17b),
[Hikari](https://github.com/JuliaGraphics/Hikari.jl/tree/ef19805bfce4ee04cb46c13c750b479cedb84bec),
[Raycore](https://github.com/JuliaGeometry/Raycore.jl/tree/ca74c3dac427e5101e3a3bbcdece72e4c11df24d)
and [Mantle and Shaders](https://github.com/SimonDanisch/Mantle.jl/tree/913d194c2d56501ee282de7e9f082167a7e2f87f).
Other backends are untested. Only load trusted Julia serialization files
created locally with the matching exporter.

```sh
export PROFILE_MESH_DIR="$PWD/profile-meshes"
julia --project=. examples/profiles/meshes.jl maize oil cacao coffee
RES=1200 SPP=192 julia --project="$RAY_PROJECT" examples/profiles/studio.jl maize oil cacao coffee
```

[The growth example](growth.jl) advances a single plant per profile to 125
successive times. It writes the time, cumulative leaf count and event count
to `growth.csv` for maize and `<name>_growth.csv` for each other species.
It checks the final events and summary against direct generation. Each
camera fits the complete trajectory once and stays fixed during growth.
Playback slows down during ear and tassel expansion. Oil palm advances one
plastochron per frame and starts with 21 emitted fronds. Coffee runs from
0.5 to 3, cacao from 0.6 to 10. Cacao can intersect the floor during the
first four frames, so the presentation starts at frame 5. The time axis
has no conversion to calendar days. With no names, only maize is rendered.

```sh
julia --project=. examples/profiles/growth.jl meshes maize oil cacao coffee
RES=672 SPP=16 julia --project="$RAY_PROJECT" examples/profiles/growth.jl render maize oil cacao coffee
```

The PNG frames are written to `PROFILE_MESH_DIR` unless `DESTDIR` is set.
Play them at 12 frames per second. To resume an interrupted render with
unchanged meshes, view and sampling settings, set `FIRST_FRAME` to the
first missing index (1–125). It applies to the first species in the command.
Camera framing still uses all meshes. On Metal, run one renderer at a time.

To package the frames as H.264 movies, use an environment containing
`FFMPEG_jll`. [The encoder](encode.jl) writes one MP4 per species alongside
the PNGs. It expects even image dimensions and adds a final hold so all
four films have 143 frames, including the shorter cacao presentation.

```sh
julia --project="$VIDEO_PROJECT" examples/profiles/encode.jl maize oil cacao coffee
```

## One workflow for different species

The [sunflower dossier](../calibration/sunflower/rapport.md) is a complete
example with its [architecture](../calibration/sunflower/sunflower.fpa),
[organ models](../calibration/sunflower/sunflower.toml), published adult
dimensions, assumptions and decision ledger. Its time coordinate is illustrative.

Run this example from the AMAPSim checkout with Julia 1.11 or newer after
`julia --project=. -e 'using Pkg; Pkg.instantiate()'`. Assembled organ views need
the [PlantGeom mesh builder](https://github.com/VEZY/PlantGeom.jl/pull/195).
Its revision is pinned in this project's sources while it is under review.
In a separate Julia project select that revision there as well, or use matching
local checkouts with `Pkg.develop`. Palm mechanics and the automatic ground
preview have their own PlantGeom branches linked above.

```julia
using AMAPSim
folder = joinpath(pkgdir(AMAPSim), "examples", "calibration", "sunflower")
profile = read_profile(joinpath(folder,"sunflower.toml"))
rows = profile_series(profile, [1.0, 4.0, 7.0, 8.0, 10.0]; seed=2026) do _, plant
    profile_dimensions(plant)
end
@show last(rows).leaves last(rows).result.parts last(rows).result.height_m
```

This individual emits 32 sites and carries one visible capitulum at the end.
The last internode is about 1.65 m above the ground. The tips of the rays
can rise above 1.86 m. Compare heights using the same measurement landmarks.
`profile_series` advances one individual, checks that observation preserves
its events and summary, and replays the endpoint independently. Save values
in the callback. A returned live plant would keep changing.

### Match visible parts to their botanical sources

Read both measurements from the same scene. On the sunflower above, each
leaf has a blade, a petiole and a raised midrib. Count a leaf site once
and sum just the blade triangles for its area.

```julia
plant = generate_plant(profile; stage=10, seed=2026)
scene = profile_geometry(plant)
parts = profile_parts(plant; scene)
sites = unique(r.source_id for r in parts if r.source_symbol === :Leaf)
blade_area_m2 = sum(r.area_m2 for r in parts if r.part === :Leaf)
@assert length(sites) == profile_dimensions(plant; scene).parts[:Leaf] == 32
```

Each row gives the visual `node_id` and `part`, the botanical `source_id`
and `source_symbol`, whether the link was explicit (`explicit_source`), and
the total mesh area in m². Native views use centimetres and pinnate crowns
use metres. The conversion is automatic. In sheathing rosettes select
`:Blade`, in pinnate crowns `:Leaflets`. Dry tissue remains part of the
mesh. Use the individual profile's definition of a functional leaf when
comparing with field observations.

### Taper along a pinnate frond

For fronds with a common distribution of leaflet sizes, the optional
`Leaf.cohort` model in [pb121.toml](pb121.toml) separates two ratios.

```toml
[templates.organs.Leaf.cohort]
model = "AMAPSim.UniformCrown@1"
end_length_ratio = 0.374006
end_width_ratio = 0.374006
```

These are relative sizes at the two ends of the continuous rachis profile.
The first and last pairs are sampled half a spacing inside the ends. Both
ratios range from zero to one. The largest sampled pair keeps the dimensions
defined in `Leaf.shape`. Changing length also changes the lever arms used
by spatial bending. The prescribed total load is independent of leaflet area.
The two values above reproduce the earlier PB121 calibration. Omitting
`Leaf.cohort` preserves this legacy behaviour. Use `PinnateCohorts` instead
when individual cohorts have measured sizes, masses and spacing.

### Choose an assembly

| Profile slot | Model | Interpretation |
|---|---|---|
| Leaf.transition | `AMAPSim.RankTransition@1` | Interpolate leaf, width and petiole multipliers from local or main-axis insertion ranks. |
| Leaf.division | `AMAPSim.DividedBlade@1` | Generate paired leaflets and a terminal leaflet from one existing leaf. |
| Cluster.cluster | `AMAPSim.RankedCluster@1` | Attach a cluster at selected internodes and stagger the filling of individual fruits. |
| Head.head | `AMAPSim.RadiateHead@1` | Require the declared final main-axis rank before growing a peduncle, receptacle, bracts and florets. |
| Leaf.shape | `AMAPSim.MixedCulm@1` | Describe fertile and regressing culms using axis-specific stop and loss times. A surviving shoot can retain a structural anchor. |

Use `describe_model` to see bounds and units. Branching and leaf emission
belong to AMAPSim. A visible fruit or capitulum here is a display rule
attached to a bearer. It does not schedule an independent reproductive event.
PlantGeom's `OrganMeshBuilder` supplies surfaces. A separate PlantGeom program
can reuse `add_tube!`, `add_lamina!` and `add_ellipsoid!` directly.

For distant views of dense simple foliage try
`profile_geometry(plant; foliage_detail=:canopy)`. This option samples six
sections along each blade and one per half width and omits the raised vein.
Use full meshes for close-ups and check resolution effects before interpreting
area, light interception or silhouette differences.

### Render the same series

Copy the [series settings](../calibration/sunflower/series.toml), profile and
FPA into a writable case folder. Change the profile filename, clock, title,
material colors and the visible part to count. The profile alone remains
sufficient to simulate a plant. Settings in `series.toml` are for the example
driver. It accepts multiple directories and contains no species dispatch.

```sh
CASE=examples/calibration/sunflower
julia --project=. examples/profiles/series.jl meshes "$CASE"
julia --project="$RAY" examples/profiles/series.jl render "$CASE"
julia --project="$PLOTS" examples/profiles/series.jl finish "$CASE"
```

Use a RayMakie and Hikari project as described above for `RAY`. `PLOTS`
provides CairoMakie and FFMPEG_jll. Run all passes from the same directory
and with the same Julia version. The default cache is `build/series`. Set
`SERIES_CACHE` to a trusted local directory to override it. Always rerun all
passes after changing the implementation. They replace results in the case
folder. A new review requires comparing them to the previous run.

The first pass writes metric dimensions in `results/series.csv`. The second
uses one fixed camera per plant, an opaque floor and studio lighting. Check
minimum z for hidden vertices. The last pass exports `figures/growth.png`
and a checked 12 fps MP4 with a 15-frame hold. All stages in the film come
from the AMAPSim trajectory. The renderer consumes serialized local meshes.
