# Internode length across successive growth units

Add this optional block to a copy of [coffee.toml](coffee.toml) alongside
its FPA. The values illustrate a temporary difference between axes and a
later reduction in mean internode length. They have no calibration status.

```toml
[templates.organs.Axis.growth]
model = "AMAPSim.AxisGrowth@2"
growth_age = 2
growth_unit_knots = [2]
growth_rate_factors = [1.0]
length_unit_knots = [1, 3, 4]
length_unit_factors = [1.0, 0.8, 0.8]
axis_length_log_sd = [0.2, 0.2, 0.0]
```

Each axis of initial physiological age 2 starts its own sequence at unit
1. A growth unit can contain several internodes, and a developmental test
may produce none. AMAPSim reads the unit index from the active bud at
emission. Counting emitted internodes or grouping events by date can give
different results. The FPA sets the number of units and sites.

| Local unit | Mean length multiplier | Shared log standard deviation |
|---|---:|---:|
| 1 | 1.0 | 0.2 |
| 2 | 0.9 | 0.2 |
| 3 | 0.8 | 0.2 |
| 4 and later | 0.8 | 0.0 |

Supply three equally long vectors, with strictly increasing positive integer
indices, positive factors and nonnegative log standard deviations. AMAPSim
interpolates both curves linearly and extends the end values. One knot
also works. For a curve value *f* and log standard deviation *s*, the
multiplier is *f* × exp(*s z* − *s*² / 2). The correction gives mean *f*
over independent standard normal draws. The seed and axis node ID select
one draw *z* shared by all units on that axis, independently of event
draws and site residuals. Use zero deviations for a deterministic curve.
Changing branching or timing can also change the IDs assigned to later axes.

Unit 4 in this example produces internodes with no extra axis scatter.
Earlier differences in length persist. AMAPSim saves the combined
multiplier in `AxisLengthFactor` on each target internode and reuses it
during maturation. Each internode's ancestor `GrowthUnit` records its
`GrowthUnitIndex`. The [version 1](axis-growth.md) rhythm, site residuals
and axis inputs remain available. Length effects multiply. The local
`blade_elasticity` applies only to the site residual. Rhythm factors begin
at unit 2 and are relative to the original FPA rate at each renewal.
The neutral rate shown above leaves event dates unchanged.

## Check the developmental history

```julia
using AMAPSim
reference = generate_plant(read_profile("coffee.toml"); seed=2026, stage=3)
p = read_profile("my-coffee.toml")
plant = generate_plant(p; seed=2026, stage=3)
@assert isequal(event_table(plant), event_table(reference))
only(run_manifest(plant)["plants"])["axis_growth"]
```

Compare lengths at the same local unit and at the same date. Use repeated
measurements on the same axes to distinguish inherited differences from
new scatter at each site. A reduction in relative variation can result
from the addition of similar new internodes to all axes. Check absolute
dispersion as well. A shared random effect alone provides no evidence of
an underlying carbon flux, light environment or water limitation.
