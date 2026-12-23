# Environmental response experiments

Start in the AMAPSim project with a clean Julia session.

```julia
using AMAPSim
include(joinpath(pkgdir(AMAPSim), "examples", "environment", "coffee.jl"))
scene = coffee_snapshot()
result = experiment(scene)
result.turn_degrees
result.competition
result.winds[2]
```

This example takes a snapshot of the Rubi structural example at stage 1
(seed 2026). It uses the FPA dimensions and default leaf geometry. It has
20 leaf products and 10 woody products. The tests keep their coordinates
unchanged while they compare possible responses to different surroundings.

| Change one input | Inspect | Expected result |
| --- | --- | --- |
| Swap two light sectors 45° above opposite horizons | Next shoot direction | −7.29°, 0°, +7.29° for weights (4,1), (1,1), (1,4) |
| Move an identical neighbour 2 cm away, then 2 m away | Highest woody tip as a candidate bud | Waiting, then active |
| Keep the neighbour 2 cm away for three steps | Same bud | Death after three consecutive exposures |
| Raise wind speed from 2 to 4 m/s | Resultant blade force | About 0.107 N, then 0.428 N |
| Reverse the wind | Moment at the base | Same magnitude, opposite direction |

## What the controls mean

- **Orientation.** Directions point from the bud to the sky. Each weight
  represents incident energy in a sector over the same interval. The
  component of the weighted mean perpendicular to the shoot drives a
  bounded rotation of the next increment. A target direction and the
  previous turn allow separate restoring and straightening terms. The
  dimensionless `vigor` response uses total light separately.
- **Space.** Each segment is a capsule with the larger endpoint radius.
  We compare the bud with the nearest point of each foreign segment,
  including its interior. All buds see the same scene. A gap threshold
  is an experimental proxy for crowding. It does not establish contact
  damage, shading or the physiological cause of crown shyness.
- **Wind.** Blade triangle areas are projected onto the plane normal to a
  uniform wind. Each triangle contributes a force at its centroid. The
  model assumes air density 1.225 kg/m³ and drag coefficient 1. It ignores
  sheltering, overlapping projections, woody drag and blade reconfiguration.
  The separate `bend` test uses a circular cantilever, a prescribed tip
  load and a small-deflection limit. `acclimate` tests exponentially
  weighted strain memory with opposite effects on future elongation and
  thickening. None of these coefficients is fitted to Rubi.
- **Other historical controls.** `cohort!` shifts independent plant clocks.
  It warns when the local age exceeds the FPA calculation horizon
  (`glmaxcalc`) and continues. This check is local to the example.
  `cut_points` previews crossings of a horizontal plane on a treatment date.
  It leaves the tree and event queue intact. `conducting_area` checks the
  annular area of the youngest rings given a series of measured outer radii.

The package suite exercises these hypotheses in
[the environment tests](../../test/test-environment-responses.jl).
The experiment never feeds its predictions back into AMAPSim development.

## Replace prescribed light by a measurement

Use the `examples/ecophysiology` project for the optional ArchimedLight
experiment. In that Julia session run

```julia
using AMAPSim
include(joinpath(pkgdir(AMAPSim), "examples", "ecophysiology", "test", "phototropism.jl"))
PhototropismExperiment.apex_response(-0.75)
```

This is a separate sensor fixture. Two first-order solves illuminate a
transparent square from opposite sectors. An opaque screen masks all or
half of one beam. The unobstructed 100 + 100 W/m² leaves the apex vertical.
The half screen gives 50 + 100 W/m² and a turn of about 0.071 rad.
Full shading of either beam reaches the chosen limit of 0.2 rad.
The responses test sign, symmetry and saturation. Biological validation
would require independent shoot trajectories, local light and load data.

## Grow two coffee trees under the same sky

In the same optional project, run the [coupled Rubi example](../ecophysiology/coffee_light_model.jl).

```julia
using AMAPSim
include(joinpath(pkgdir(AMAPSim), "examples", "ecophysiology", "coffee_light_model.jl"))
stand = CoffeeLightModel.run_example(; steps=4)
frame = first(stand.frames)
first(frame.leaves)
first(frame.measurements)
```

One ArchimedLight calculation per growth interval covers the entire stand.
PlantSimEngine routes absorbed photon flux density to leaves and first-order
incident PAR and its mean direction to bud probes. Wood contributes to shading.

### Reproduce the four beams of the interactive example

For comparison, the [four-beam experiment](../ecophysiology/coffee_phototropism.jl)
retains separate readings for each compass direction.

```julia
include(joinpath(pkgdir(AMAPSim), "examples", "ecophysiology", "coffee_phototropism.jl"))
east = CoffeePhototropism.run_example()
[(g.birth, sum(g.par), g.vigor, g.length_cm, g.tip_cm) for g in CoffeePhototropism.leader(east)]
```

ArchimedLight measures east, west, north and south PAR in W/m² before
either tree advances. `turn` uses the directions. `shoot_response` uses
total PAR to compute a relative vigor index and the length fraction stored
on each newly formed internode. Both functions can run on supplied numbers
without ArchimedLight. The new lengths and headings affect the next scene.

Try `neighbour_x_m=-0.20` to move the taller tree west or
`neighbour_x_m=nothing` for one tree. Set `sensitivity=0` to disable
phototropism and `elongation=false` to disable the effect on length.
The [coffee tutorial](../../docs/src/53-coffee-growth-and-geometry.md)
gives the assumptions and expected tip positions.
