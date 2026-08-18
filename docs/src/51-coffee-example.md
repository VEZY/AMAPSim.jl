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
| 24 trunk internodes; branch axes developing | 250 realized leaves | 423 realized leaves |

The topology is generated dynamically at every stage. Leaves are not added as
decoration after growth: each one descends from an immediate nature-2 lateral
production and keeps its bearer, rank, whorl slot, birth time, and PA.

## Read the plant

The first version uses three developmental categories:

| Visible role | AMAPSim representation | Reviewed behaviour |
|---|---|---|
| Orthotropic trunk | primary PA1 axis | upright, monopodial, 24 developed metamers |
| Plagiotropic primary branch | immediate nature-0 PA2 axis | eight opposite pairs at trunk ranks 7–14; 12 metamers each |
| Leaf | immediate nature-2 PA3 axis | one realized organ, never branches, opposite pair phase retained |

Successive branch and leaf pairs rotate by `90°`; the two members of each
complete pair differ by `180°`. PA describes a developmental category and is
not interchangeable with visible branching order.

The final canonical plant is `127.3 cm` high and about `91.3 cm` wide in both
horizontal directions. It contains 216 woody internodes and 423 leaves. Those
numbers are authored acceptance targets for a compact documentation plant, not
field calibration results.

## What comes next

The [parameterization page](52-coffee-parameterization.md) traces the botanical
observations into the complete version-2 file. The
[growth and geometry page](53-coffee-growth-and-geometry.md) follows one leaf
from its lateral rule to a shared reference-mesh instance and records the
validation gates.
