# Orientation and branching order in woody profiles

Start with an FPA that actually emits each type of shoot. Add this optional
block to a template with `Axis.branch`, `Leaf.shape` and `Leaf.surface`.
The example angles and distances illustrate the convention. Choose values
from measurements of the target stage and document their provenance.

```toml
[templates.organs.Axis.crown]
model = "AMAPSim.RankedCrown@1"
crown_ages = [2, 3]
tip_inclination_deg = [40.0, 60.0]
basal_inclination_deg = [70.0, 75.0]
crown_rank_span = [30, 12]
extra_upturn_deg = [15.0, 0.0]
fan_angle_deg = [0.0, 55.0]
azimuth_spread_deg = 5.0
divergence_spread_deg = 10.0
undulation_deg = 4.0
```

Each column represents a physiological age at axis insertion. Unlisted
axes retain their original posture. The trunk keeps its own sway.
For each lateral, count the internodes beyond its insertion on its
immediate bearer. Divide by the rank span and clamp to [0, 1]. This
fraction interpolates the inclination from vertical and scales the
additional upturn along the shoot. At 15 ranks below the tip, the first
column gives 55° inclination and adds 7.5° of upturn at the distal end.
Branch spread, bending and undulation can change the final chord angle.
This is a stage-dependent empirical posture. There is no elastic solver.

A zero fan angle keeps the FPA azimuth as a starting direction. An optional
cumulative deviation per internode rotates the whorl together, including
the effect of ranks without branches. A positive fan angle uses two sides
of the bearer's local horizontal heading for singles or pairs. Random
offsets are persistent for the same identifiers and seed. For paired leaves
on lateral shoots use `placement = "opposed"` in `Leaf.surface` and
`side_angle_deg = 90.0`. The two leaf sites must already exist in the FPA.

## Check the structure

```julia
using AMAPSim
include(joinpath(pkgdir(AMAPSim), "skills/amapsim-calibration/scripts/orders.jl"))
p = generate_plant(read_profile(joinpath(pkgdir(AMAPSim), "examples/profiles/coffee.toml"));
                   stage=3, seed=2026)
rows = AxisOrders.census(profile_geometry(p))
[(order=i, axes=count(r -> r.order==i, rows)) for i in sort(unique(r.order for r in rows))]
```

The census starts at order 1 for the trunk. It follows actual bearers and
excludes leaf products and buds without internodes. A reiterated vertical
shoot can produce the same physiological class of branches as the original
trunk at a higher topological order. Keep the two columns separate.
`length_cm` follows the shoot. Elevation and azimuth describe its chord in
degrees, relative to the horizontal plane and the positive x axis.
`visible` counts leaf sites with geometry. `blades` expands displayed sprays.
The posture layer preserves the FPA event history and the number of sites.

## Parent size, axis length and leaf retention

The following synthetic example works with expanding blades. Replace the
crown table above and any existing leaf longevity table. Version 1 remains
available for a size-independent crown and fixed lifetimes.

```toml
[templates.organs.Axis.crown]
model = "AMAPSim.RankedCrown@2"
crown_ages = [2]
tip_inclination_deg = [40.0]
basal_inclination_deg = [80.0]
crown_rank_span = [20]
extra_upturn_deg = [0.0]
fan_angle_deg = [0.0]
azimuth_spread_deg = 0.0
undulation_deg = 0.0
crown_size_knots = [10, 30]
juvenile_inclination_offsets_deg = [-20.0]
length_upturn_deg_m2 = [10.0]

[templates.organs.Leaf.longevity]
model = "AMAPSim.LeafLongevity@2"
leaf_lifetimes = [0.0]
leaf_fall_time = 0.0
leaf_fall_duration = 0.0
retention_ages = [2]
retention_midpoints = [4.0]
retention_scales = [2.0]
parent_rank_lags = [5]
parent_rank_weights = [0.5]
shared_axis_fractions = [0.3]
shared_site_fractions = [0.4]
```

A parent with 20 internodes bearing a lateral at rank 10 has 10 newer
internodes. Interpolate halfway from 40° to 80° and add half the juvenile
offset to obtain 50° from vertical. The offset is constant up to the first
size knot and zero from the second. The knots are shared by all classes.
Other angular effects and scatter still apply. For an axis of length L in
metres with multiple segments, add up to `k * L^2 * sind(I)` degrees of
terminal lift, capped at the initial inclination I. Here k is 10. This
geometric rule has no load or stiffness information. Check existing branch
upturn terms before enabling it.

For a leaf on this lateral, d counts newer local internodes. With h newer
parent internodes, the effective depth is `D = d + 0.5 * max(0, h - 5)`.
Retention conditional on emission is `1 / (1 + exp((D - 4) / 2))`. The
root has h = 0. Use zero fixed lifetime for selected classes, including
`trunk_leaf_life` when selecting class 1. Seasonal fall remains independent.
An axis shares a single quantile with probability 0.3. On the other axes
each site shares its own quantile with probability 0.4 / 0.7. The remaining
leaves draw independently. Both inputs are unconditional mixture weights
and their sum cannot exceed one.

Reusing each quantile as the axis grows gives monotone survival at increasing
ranks. An arrested axis with a static parent keeps the same probability.
The detached scene updates visible area and the geometry using that area.
The event history, architectural leaf count and growth random stream are
unchanged. Measure displayed leaves in the scene. The trajectory of an
individual quantile cannot be inferred from cross-sectional inventories.

## Sizing a simple blade by cohort

Add this illustrative table to the coffee or cacao example. Use a single
`Leaf.transition` per template, with `ExpandingBlade` and an undivided
lamina. The following numbers are synthetic.

```toml
[templates.organs.Leaf.transition]
model = "AMAPSim.CohortBlade@1"
cohort_ages = [2]
cohort_ranks = [2, 6, 9]
cohort_lengths_cm = [8.0, 12.0, 9.0]
basal_scales = [0.75]
expansion_by_rank = [0.5, 0.8, 1.0]
area_linear_cm = 0.35
area_quadratic = 0.25
cohort_area_fraction = 0.69
match_mesh_area = false
```

For a blade at site k of a lateral inserted at site r on its immediate
parent, the cohort rank is r + k − 1. For the main axis it is k. Sites
start at one. This index stays fixed when either axis adds more sites.
It approximates an emission sequence if parent and lateral have similar
rates. Check this assumption against actual emergence records.

Interpolate the mature length linearly with constant ends. Apply the
basal factors from the first site onwards and use unity beyond the list.
The expansion fractions start at the tip and increase to one as newer
local sites appear. Here the second site on a lateral inserted at site
three has rank four, a mature length of 10 cm and a length of 8 cm with
one newer site, before individual variation and axis scaling.

This rule replaces timed blade expansion for the indicated physiological
ages. Blades on arrested axes stay at their last fraction. The petiole
retains its own timed growth. Other classes keep their original dimensions.
The scene stores blade length L in cm, one-sided area A = L (a + b L) in
cm² for active blades, and width (a + b L) / f in cm. Here a, b and f are
`area_linear_cm`, `area_quadratic` and `cohort_area_fraction`. Width is
inferred. Area can affect wood dimensions when pipe scaling is active.

By default the triangulation approximates the area. With a PlantGeom
version that accepts `target_area` on `add_lamina!`, set `match_mesh_area`
to true to adjust the outline while keeping the midrib and peak width.
Check both foliage detail levels. A target outside the attainable range
raises an error. Compare `EstimatedLeafAreaCm2` to 10,000 times the
matching leaf part's `area_m2`, excluding veins and petioles.

## Matching areas on other blade classes

For a simple `ExpandingBlade`, change the existing `Leaf.surface` model
from `AMAPSim.VeinedBlade@1` to `AMAPSim.AreaMatchedBlade@1` and add a field
such as `area_match_ages = [1, 3]`. Keep the other fields. These integers
select physiological ages of bearing internodes. Area matching requires
PlantGeom support for `target_area`. It rejects sprays and divided leaves.

The target is the final one-sided area from the profile after scaling by
rank. The setting is additive with `CohortBlade`'s `match_mesh_area`.
For example, when a cohort rule matches class 2, the list above extends
area matching to classes 1 and 3. This preserves the midrib, nominal
width and area demand used by the pipe model. Changing the outline may
affect interception. Check that the inferred area is biologically
appropriate before asking the mesh to reproduce it.

## Following a higher axis

When a lateral stops producing sites, a higher axis may still grow. To
use the primary's attachment on the main stem as the reference for a
secondary's leaves, replace the entire longevity table above with this
illustrative example. It assumes primary and secondary classes 2 and 3.

```toml
[templates.organs.Leaf.longevity]
model = "AMAPSim.LeafLongevity@3"
leaf_lifetimes = [0.0]
leaf_fall_time = 0.0
leaf_fall_duration = 0.0
retention_ages = [2, 3]
retention_ancestor_levels = [1, 2]
retention_midpoints = [4.0, 6.0]
retention_scales = [2.0, 2.0]
parent_rank_lags = [5, 8]
parent_rank_weights = [0.5, 0.25]
shared_axis_fractions = [0.3, 0.2]
shared_site_fractions = [0.4, 0.3]
```

Each level counts one link from the leaf-bearing axis towards the root.
Use one positive integer per entry in `retention_ages`. All ones reproduce
version 2. At level 2, count newer internodes on the grandparent above the
parent's attachment. Ignore the intervening axis length. A missing ancestor
contributes zero. The local count always refers to the leaf-bearing axis.

For example, a primary starting at site 10 of a 26-site main stem gives
16 newer sites. A secondary leaf with four newer local sites has depth
`4 + 0.25 * max(0, 16 - 8) = 6`, hence 50% retention. A newly formed
secondary low on that same stem also inherits this position effect.
If both reference and local axes stop, depth stays constant. This rule
alone cannot simulate a time-dependent loss during a resting period.
