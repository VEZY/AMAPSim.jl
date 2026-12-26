```@meta
CurrentModule = AMAPSim
```

# From a real plant to an AMAPSim model

What do we need to know about a plant before we can simulate it? Follow
one *Coffea arabica* tree from a field sketch to a set of AMAPSim rules.
You can use the same questions on your own species.

![Observation to AMAPSim geometry workflow](coffee-assets/coffee-observation-to-geometry.svg)

## Part 1 — Observe and specify the plant

Try [five interactive observations](read-coffee.md). On the illustrated
twig, decide whether the same tip continues (**monopodial growth**) or
successive side shoots take over (**sympodial growth**). Then switch to
coffee. Count the trunk nodes above a primary branch. What can this count
tell you about its age if the branch began developing as soon as its
supporting node appeared (**sylleptic branching**)?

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

## Part 3 — Calibrate Rubi from leaves to wood

The model gets leaf area about right. Why does it produce so much wood?
[Compare the diameter laws and inspect the stem](54-coffee-calibration.md).
Start with a published leaf equation, fit primary branch diameters on
whole trees, then check the result against the harvest. Each step explains
which values we fixed, which we estimated and what we still need to measure.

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
PlantSimEngine. In the [expanding leaf example](@ref rubi-blade-cost),
follow the cost of one blade and compare published coffee traits with
measurements on irrigated Rubi. Then [add the cost of wood](@ref rubi-wood-cost)
and check how much carbon goes into thickening even when no new internode appears.
