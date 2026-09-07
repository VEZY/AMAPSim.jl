# Part 2.2 — Run the coffee model

This worked example grows a recognizable young *Coffea arabica* plant from a
complete AMAPSim parameter file, then reconstructs both wood and leaves with
PlantGeom. The biological assumptions and quantitative evidence are reviewed
first on [Coffee architecture: evidence review and modelling brief](50-coffee-architecture-review.md).
For the complete learning sequence, start from the [coffee tutorial
path](49-coffee-tutorial.md), then read the [botany-to-parameter
mapping](52-coffee-parameterization.md) before running this page.

!!! warning "Thesis-backed structure, not a calendar-calibrated coffee model"

    Horizon 3 targets the irrigated Rubi S3 population summaries measured by
    Pérez-Molina (2018). The mapping from AMAPSim horizon 3 to the experiment's
    352 days after planting is deliberately not calibrated, and the example is
    not a yield or resource-response model.

![Final coffee plant generated at developmental horizon 3](coffee-assets/coffee-final-perspective.png)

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

The full run validates three S3-targeted developmental horizons, replays 20
fixed seeds, compares horizon 5 with the shipped PlantGeom specimen at the
same 40 trunk metamers, and audits continued growth at horizon 8. It writes
Tables-compatible summaries and exports the final S3 plant as MTG and OPF.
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
| 8 trunk metamers | 16 trunk metamers | 24 trunk metamers, 30 primary axes, 16 of 23 initiated secondary axes developed, 643 active leaves |

The topology is generated dynamically at every stage. The raw FPA reader keeps
the compatible `:Internode` product for every lateral program; the coffee
profile explicitly changes only the validated third program to
`organ_symbol=:Leaf`. When that program realizes a developmental test, the
ordinary apical event creates its `Phytomer` and `Leaf` product through
PlantSimEngine in the same transaction. A pending test creates neither. The
Leaf stays below the phytomere on its owning PA4 program axis and carries its
woody-bearer, rank, whorl, birth-time, and physiological-age provenance
directly from the original event and lifecycle transaction. As the phytomere's
single product, it has MTG `index == 1` and `OrganIndex=1`. Its separately
copied `WhorlSlot` is `1` or `2`: it identifies the opposite lateral site that
produced the PA4 program axis, not a second product position inside the
phytomere.

## Read the plant

The example uses four developmental categories:

| Visible role | AMAPSim representation | Reviewed behaviour |
|---|---|---|
| Orthotropic trunk | primary PA1 axis | upright, monopodial, 24 developed metamers |
| Plagiotropic primary branch | sylleptic nature-0 PA2 axis | born with its supporting trunk metamer; basal axes complete more shared three-metamer growth units |
| Plagiotropic secondary branch | proleptic nature-0 PA3 axis | emitted from lignified primary growth units, then delayed by AMAPSim's sampled negative-binomial dormancy |
| Leaf | native scale-8 `Leaf` emitted below the realized `Phytomer` of a profile-3 PA4 program axis | one Leaf per realized declared product, never a conversion based only on nature 2; opposite pair phase and woody-bearer provenance retained |

Successive branch and leaf pairs rotate by `90°`. Complete leaf pairs retain
exact opposition, while each complete primary pair receives one shared
AMAPSim-owned residual and differs by `180° ± 5°` without moving its pair
centre. PA describes a developmental category and is not interchangeable with
visible branching order.

Initial insertion and later posture are separate. For seed `2026`, the median
PA2 and PA3 insertion angles are `51.7°` and `59.9°`, compared with `50.0°`
and `60.0°` measured directly from the shipped PlantGeom Rubi transforms. The
axes then turn upward by `5.5°` and `1.5°` in median, versus `6.6°` and `1.1°`
in the reference. These quantities are sampled from replaceable AMAPSim
distributions and stored on the MTG. A specimen-informed leaf-pitch
distribution similarly changes the median leaf elevation from an erect pose
to `-9.7°`, close to the reference `-10.7°`.

For canonical seed `2026`, horizon 3 produces 24 trunk metamers, 30 primary
axes with 252 metamers, 23 initiated secondary axes of which 16 have developed
at least one metamer, 55 secondary metamers, and 643 active leaf organs. The
Rubi leaf-length allometry estimates about `1.45 m²` of total leaf area. These
are one stochastic realization; acceptance is based on the fixed 20-seed
ensemble rather than selecting a visually convenient seed. The measured
primary positional polynomial is a validation target, not a branch-length
generator.

Woody diameter is not constant. AMAPSim accumulates native leaf area
supported beyond each PA1–PA3 internode and applies an irreversible pipe-model
allometry before PlantGeom reconstruction. At horizon 3 the canonical trunk
has a `2.23 cm` basal diameter (`3.90 cm²` basal area); at horizon 5 it reaches
`4.36 cm`, compared with `4.18 cm` in the shipped PlantGeom specimen.

Horizon 5 is the direct comparison point because both plants then have 40
trunk metamers. AMAPSim has `1,468` woody metamers and `2,823` developed leaf
organs, versus `1,853` and `2,179` in the shipped PlantGeom specimen. Horizon 8 is no
longer treated as the visual target: it is a continuation audit. By then the
same seed has 64 trunk metamers, 98 primaries, and 217 secondaries; every PA1,
PA2, and PA3 apex remains open, and all woody counts increase again at horizon
9.

## What comes next

The [evidence review](50-coffee-architecture-review.md) defines what is known,
context-dependent, or still missing. The
[parameterization page](52-coffee-parameterization.md) traces the retained
observations into the complete version-2 file. The
[growth and geometry page](53-coffee-growth-and-geometry.md) follows one leaf
from its lateral rule to a shared reference-mesh instance and records the
validation gates.
