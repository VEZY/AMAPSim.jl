# Grow a coffee plant

This worked example grows a recognizable young *Coffea arabica* plant from a
complete AMAPSim parameter file, then reconstructs both wood and leaves with
PlantGeom.

!!! warning "Pedagogical architecture, not a calibrated coffee model"

    The dimensions and rules combine published observations with explicit
    authored and tuned choices. The example is not a calibrated cultivar,
    phenology, yield, or calendar-time model.

![Final coffee plant generated at developmental horizon 3](coffee-assets/coffee-final-perspective.svg)

The image is an original vector projection generated from the realized
PlantGeom transformations for seed `2026`. It is reproducible from
[`examples/coffee/run.jl`](https://github.com/VEZY/AMAPSim.jl/blob/main/examples/coffee/run.jl).

## Run the complete example

Start a Kaimon-controlled Julia session with `examples/coffee` as its project,
then run:

```julia
include("run.jl")
result = main()
```

For a quick run without the reviewed render set:

```julia
include("run.jl")
result = main(smoke=true, render=false, output_dir=mktempdir())
```

The full run validates three developmental horizons, replays 20 fixed seeds,
writes Tables-compatible summaries, and exports the final plant as MTG and OPF.
All inputs are under
[`examples/coffee`](https://github.com/VEZY/AMAPSim.jl/tree/main/examples/coffee);
no private or historical parameter file is needed.

## Development in three integer horizons

AMAPSim's generation stage is an integer developmental horizon. It is not a
day, month, thermal time, or plant age. The example therefore labels each
snapshot by horizon and makes no calendar claim.

| Horizon 1 | Horizon 2 | Horizon 3 |
|:--:|:--:|:--:|
| ![Wood architecture at horizon 1](coffee-assets/coffee-horizon-1.svg) | ![Partially expanded foliage at horizon 2](coffee-assets/coffee-horizon-2.svg) | ![Final foliage at horizon 3](coffee-assets/coffee-horizon-3.svg) |
| 12 trunk internodes, 12 primaries, 12 leaves | 24 trunk internodes, 28 primaries, 119 leaves | 389 realized leaves |

The topology is generated dynamically at every stage. Leaves are not added as
decoration after growth: each one descends from an immediate nature-2 lateral
production and keeps its bearer, rank, whorl slot, birth time, and PA.

## Read the plant

The first version uses three developmental categories:

| Visible role | AMAPSim representation | Reviewed behaviour |
|---|---|---|
| Orthotropic trunk | primary PA1 axis | upright, monopodial, 24 developed metamers |
| Plagiotropic primary branch | immediate nature-0 PA2 axis | 28 realized primaries from ranks 7–22; 5–12 developed metamers according to axis age |
| Leaf | immediate nature-2 PA3 axis | one realized organ, never branches, opposite pair phase retained |

Successive branch and leaf pairs rotate by `90°`; the two members of each
complete pair differ by `180°`. PA describes a developmental category and is
not interchangeable with visible branching order.

The final canonical plant is `128.1 cm` high and about `70.2 × 76.6 cm` across
the horizontal directions. It contains 266 woody internodes and 389 leaves. Those
numbers are authored acceptance targets for a compact documentation plant, not
field calibration results.

## What comes next

The [parameterization page](52-coffee-parameterization.md) traces the botanical
observations into the complete version-2 file. The
[growth and geometry page](53-coffee-growth-and-geometry.md) follows one leaf
from its lateral rule to a shared reference-mesh instance and records the
validation gates.
