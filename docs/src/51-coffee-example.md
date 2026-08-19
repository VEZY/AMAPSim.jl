# Grow a coffee plant

This worked example grows a recognizable young *Coffea arabica* plant from a
complete AMAPSim parameter file, then reconstructs both wood and leaves with
PlantGeom. The biological assumptions and quantitative evidence are reviewed
first on [Coffee architecture: evidence review and modelling brief](50-coffee-architecture-review.md).

!!! warning "Thesis-backed structure, not a calendar-calibrated coffee model"

    Horizon 3 targets the irrigated Rubi S3 population summaries measured by
    Pérez-Molina (2018). The mapping from AMAPSim horizon 3 to the experiment's
    352 days after planting is deliberately not calibrated, and the example is
    not a yield or resource-response model.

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
day, month, thermal time, or plant age. S3 is used as a structural target only:
its organ-count means and standard errors validate the final ensemble, while
the snapshots remain labelled by AMAPSim horizon.

| Horizon 1 | Horizon 2 | Horizon 3 |
|:--:|:--:|:--:|
| ![Wood architecture at horizon 1](coffee-assets/coffee-horizon-1.svg) | ![Partially expanded foliage at horizon 2](coffee-assets/coffee-horizon-2.svg) | ![Final foliage at horizon 3](coffee-assets/coffee-horizon-3.svg) |
| 8 trunk metamers, 4 primary axes, 14 leaves | 16 trunk metamers, 17 primary axes, 2 of 4 initiated secondary axes developed, 156 leaves | 24 trunk metamers, 26 primary axes, 18 of 23 initiated secondary axes developed, 606 leaves |

The topology is generated dynamically at every stage. Leaves are not added as
decoration after growth: each one descends from an immediate nature-2 lateral
production and keeps its bearer, rank, whorl slot, birth time, and PA.

## Read the plant

The example uses four developmental categories:

| Visible role | AMAPSim representation | Reviewed behaviour |
|---|---|---|
| Orthotropic trunk | primary PA1 axis | upright, monopodial, 24 developed metamers |
| Plagiotropic primary branch | sylleptic nature-0 PA2 axis | born with its supporting trunk metamer; basal axes complete more shared three-metamer growth units |
| Plagiotropic secondary branch | proleptic nature-0 PA3 axis | emitted from lignified primary growth units, then delayed by AMAPSim's sampled negative-binomial dormancy |
| Leaf | immediate nature-2 PA4 axis | one realized organ, never branches, opposite pair phase retained on PA1-PA3 bearers |

Successive branch and leaf pairs rotate by `90°`; the two members of each
complete pair differ by `180°`. PA describes a developmental category and is
not interchangeable with visible branching order.

For canonical seed `2026`, horizon 3 produces 24 trunk metamers, 26 primary
axes with 227 metamers, 23 initiated secondary axes of which 18 have developed
at least one metamer, 58 secondary metamers, and 606 realized leaf organs. The
Rubi leaf-length allometry estimates about `1.55 m²` of total leaf area. These
are one stochastic realization; acceptance is based on the fixed 20-seed
ensemble rather than selecting a visually convenient seed. The measured
primary positional polynomial is a validation target, not a branch-length
generator.

## What comes next

The [evidence review](50-coffee-architecture-review.md) defines what is known,
context-dependent, or still missing. The
[parameterization page](52-coffee-parameterization.md) traces the retained
observations into the complete version-2 file. The
[growth and geometry page](53-coffee-growth-and-geometry.md) follows one leaf
from its lateral rule to a shared reference-mesh instance and records the
validation gates.
