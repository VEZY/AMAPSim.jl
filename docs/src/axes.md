# 2. Build the axes one order at a time

In the [guided calibration](calibrate.md), you choose between different
branching rules. Here you will build each one from the workshop defaults.

[Try these four plants in the branching lab](branching-lab.md).
Change the stage and branching rules in your browser, then download
the corresponding files below to explore the full model.

Use the [local workshop](first-plant.md) with **Julia architecture
(PlantSimEngine)**, seed **1**, stages **0–3** and **Skeleton**. The four
small FPA files below are editable checkpoints. Open each through
**Open FPA or project**. You can also run the script at the bottom of the page.

```@example checkpoints
using AMAPSim # hide
include(joinpath(pkgdir(AMAPSim), "docs", "checkpoints.jl")) # hide
checkpoint_views(("axis" => "A · Main axis", "delayed" => "B · Delayed", "immediate" => "C · Immediate", "tertiary" => "D · Third level")) # hide
```

These views use the same scale at stage 3. Brown marks the founding axis,
green the first laterals and orange the new order on the lower left of D.
Each dot marks the end of one segment (an **internode**). A **ring** around
a dot marks a lateral bud waiting for its first internode. The axis count
includes both extended shoots and these buds.

Compare B with C for **timing**, then B with D for **branching order**,
the number of successive lateral branches from the founding axis.

Here a stage spans a whole flush. In [Timing](read-coffee.md) and example
**G** of the [branching lab](branching-lab.md) a stage spans just one
of the two internodes in a flush. Follow the same bud at node 1 in each
case. A bud can start developing within a frame and still have time to
produce an internode before that frame ends.

## A. Keep just the main axis

Choose **New plant → Single axis**, name it *Field tree* and keep initial
physiological age 1. Simulate. Three successive segments form the founding
axis, order 0. [Download the axis](assets/tree-axis.fpa).

In a real calibration first match the **number** of growth units and
metamers per unit. In **Shoot development**, separate preformed and
neoformed tests, their shifts and probabilities of elongation. Keep a single
cycle until observed rest boundaries justify additional cycles.
Change rhythm only after you know which observed interval a stage represents.

## B. Allow a secondary axis

In **Lateral productions** choose **Add a lateral production**, enter
*Side shoots* and confirm. Simulate first. The new production starts with zero
axillary probability. In **Across the production**, set **Axillary probability**
at bearer age 1 to **1** and **Apply value**. Leave the other defaults in place.
Simulate again. Each lateral waits until the end of its bearing growth
unit (**delayed branching**, or **prolepsis**). At stage 3, shoots at ranks
1 and 2 have extended. The ring at node 3 marks the third lateral bud.
[Download the delayed model](assets/tree-delayed.fpa).

For real data, count eligible sites first. If 12 of 20 comparable sites
with known fate have a visible shoot, 0.60 is an estimate of **realized**
branching. It estimates axillary probability only if there is one potential
slot, conditional emission is certain and no branches have been lost.
Otherwise separate bud availability, activation and subsequent survival.

## C. Change timing without changing branch order

Start from B. Under **Preformed zone → Immediate**, set **Initial branching
probability** at bearer age 1 and position 1 to **1**. Apply and simulate.
With **immediate branching** (**syllepsis**), a lateral starts developing
as its supporting node appears. Both models have four axes. In C, all
three laterals have extended by stage 3. Each has one more internode
than its counterpart in B. [Download the immediate model](assets/tree-immediate.fpa).

## D. Let a lateral branch in turn

Return to **B**. Change the maximum order of nature-zero branching
(`rtmaxbrazero`, record 11) from 1 to 2 at age 1.
[Open the prepared third-order example](assets/tree-tertiary.fpa) to try
that single change directly. The third level has order 2, because the
founder has order 0. At stage 3 only one of the three order-2 axes has
extended (orange). Two rings on green shoots mark the other two. The
third ring, on the main axis, is the same order-1 bud as in B.

For a real species, fit that third level only on eligible **secondary**
shoots. Record their ages and positions at bud break and the length of the
rest. In the [coffee example](52-coffee-parameterization.md) those shoots
have their own delay and restricted positions. Simply raising the order
limit would miss this pattern.

## Check the four outcomes

```@example axes
using AMAPSim
function measure_tree(case)
    path = joinpath(pkgdir(AMAPSim), "docs", "src", "assets", "tree-$case.fpa")
    tree = generate_plant(path; stage=3, seed=1, outputs=:none)
    build_geometry!(tree)
    axes = filter(r -> r.symbol == :Axis, snapshot_table(tree; attributes=(:Order,)))
    segments = geometry_table(tree)
    extended = length(Set(r.axis_id for r in segments))
    (; case, axes=length(axes), waiting=length(axes) - extended,
       order=maximum(r.attr_Order for r in axes), segments=length(segments))
end
results = measure_tree.(["axis", "delayed", "immediate", "tertiary"])
@assert getproperty.(results, :axes) == [1, 4, 4, 7] # hide
@assert getproperty.(results, :waiting) == [0, 1, 0, 3] # hide
@assert getproperty.(results, :segments) == [3, 6, 9, 7] # hide
@assert getproperty.(results, :order) == [0, 1, 1, 2] # hide
results
```

| Checkpoint | All axes | Waiting buds | Highest order | Segments |
|---|---:|---:|---:|---:|
| A · Main axis | 1 | 0 | 0 | 3 |
| B · Delayed | 4 | 1 | 1 | 6 |
| C · Immediate | 4 | 0 | 1 | 9 |
| D · Third level | 7 | 3 | 2 | 7 |

Keep a copy of the best branching model. [Add shape and foliage](shape.md).
