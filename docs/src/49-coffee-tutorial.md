```@meta
CurrentModule = AMAPSim
```

# From a real plant to an AMAPSim model

This tutorial follows one question from observation to simulation: **what do
we need to know about a plant before we can describe its architecture, and how
do we turn that description into an AMAPSim model?** The worked species is
*Coffea arabica*, but the method is intended to be reused for another plant.

![Observation to AMAPSim geometry workflow](coffee-assets/coffee-observation-to-geometry.svg)

The tutorial has two parts. Do not start by tuning a parameter file: first
write down the botanical identities, events, measurements, and evidence that
the model must preserve. The implementation then becomes a traceable mapping
from those observations to AMAPSim rules.

## Part 1 — Observe and specify the plant

Start with [five interactive observations](read-coffee.md). Reconstruct
a bud's history from scars, follow the branch back to its insertion, and
test how much of its relative age you can recover on a single visit.

Continue with the [coffee architecture review](50-coffee-architecture-review.md).
It explains how to:

1. identify persistent axis categories rather than classifying axes only by
   their current angle or branching order;
2. describe how each category grows, branches, bears leaves, and eventually
   stops or dies;
3. distinguish topology, development, geometry, and environmental responses;
4. define the observations needed for parameterization and independent
   validation; and
5. record the population, treatment, age, units, and uncertainty attached to
   every quantitative source.

The output of this part is a modelling brief: a list of botanical entities and
events, candidate parameter values, explicit assumptions, and validation
targets. It is not yet an AMAPSim input file.

## Part 2 — Implement and validate the model

Continue through three executable steps:

1. [Translate botany into AMAPSim parameters](52-coffee-parameterization.md).
   This page maps each retained observation to an axis physiological age,
   growth rule, branching event, stochastic distribution, or geometry trait.
2. [Run the coffee model](51-coffee-example.md). This page shows the complete
   input, deterministic seeds, developmental horizons, and generated MTG and
   PlantGeom geometry.
3. [Check growth, geometry, and validation](53-coffee-growth-and-geometry.md).
   This page separates deterministic replay, ensemble-level biological tests,
   geometry reconstruction, and the limits of the current calibration.

The implementation is deliberately auditable. The complete example lives in
[`examples/coffee`](https://github.com/VEZY/AMAPSim.jl/tree/main/examples/coffee),
and every parameter with a scientific interpretation is linked to the
machine-readable evidence ledger.

## What belongs in each package

The same separation is useful when extending the example:

| Responsibility | Package or adapter |
| --- | --- |
| architectural rules, events, and persistent botanical identity | AMAPSim |
| hierarchy and attached organ data | MultiScaleTreeGraph |
| organ geometry and scene reconstruction | PlantGeom |
| scheduling, model composition, selectors, and state exchange | PlantSimEngine |
| light interception | ArchimedLight |
| leaf energy balance, conductance, and photosynthesis | PlantBiophysics |

After this tutorial, [A year of growth and daily light
interception](58-yearly-light-coupling.md) introduces the AMAPSim–PlantGeom–
ArchimedLight boundary. [From light to leaf photosynthesis and plant
allocation](59-leaf-photosynthesis-and-allocation.md) then reuses that boundary
to compute leaf photosynthesis and plant-scale carbon allocation with
PlantSimEngine.
