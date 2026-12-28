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
