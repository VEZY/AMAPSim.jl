# What can you learn from a virtual plant?

A coffee tree has fewer leaves near its base. Did fewer branches form there,
did they grow more slowly, or did older leaves fall? AMAPSim lets you change
one rule at a time and inspect the history of the individual organs.
The coffee tree above grew from seed number `2026` in the
[worked coffee example](coffee.md). Move the slider to compare stages
at a fixed scale. A stage is a virtual growth coordinate.

## Follow one branch

Find the bud at the tip of a shoot (the **apical bud**). It can extend
the shoot, pause or stop. Look where a leaf joins the stem. A bud tucked
into that angle (an **axillary bud**) can give rise to a side branch.
The [plant graph](origins.md) records where each branch joins its parent.
Geometry gives the shoot a direction and the organs their dimensions.
PlantSimEngine can then connect processes such as growth and
[light interception](58-yearly-light-coupling.md).

**New to AMAPSim?** [Grow a branching plant in your browser](branching-lab.md)
or [grow a merisier in Julia](first-plant.md). Then [read the history of a coffee tree](read-coffee.md),
[fit a small plant from measurements](calibrate.md) and check it on a new individual.
If you already use Julia, the [native API quickstart](12-native-quickstart.md)
shows how to combine different plant templates in one scene.

## Cite the model and software

When publishing work that uses AMAPSim.jl, cite the software metadata in
`CITATION.cff` and the original model article by [Barczi et al. (2008),
*Annals of Botany* 101(8), 1125–1138](https://doi.org/10.1093/aob/mcm194).
The repository citation file pins the complete seven-author record and DOI.

See [supported features](90-supported-features.md) for the limits of each workflow.
