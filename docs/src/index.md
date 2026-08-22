```@meta
CurrentModule = AMAPSim
```

# Build, exchange, and grow plant architectures

AMAPSim.jl is a botanical authoring layer and a Julia implementation of the
AMAPSim plant-architecture model. Define stable axis categories, attach
replaceable PlantSimEngine applications, reuse templates across individuals,
and put unrelated plant models in one scene. The resulting architecture is an
ordinary multiscale tree graph that can be simulated, inspected, reconstructed
with PlantGeom, visualized, and exchanged.

![Generated coffee architecture used as a documented structural demonstration](coffee-assets/coffee-final-perspective.png)

The rendered coffee plant above demonstrates the implemented topology and
geometry workflow. It is not presented as a calibrated coffee cultivar or as
evidence that every physiological, tropism, or biomechanical model is bundled.

The smallest native definition separates a reusable plant model from its
occurrences in a scene:

```@example home-native
using AMAPSim

orthotropic = AxisCategory(:orthotropic; initial_physiological_age=1)
plagiotropic = AxisCategory(:plagiotropic; initial_physiological_age=2)

coffee = PlantTemplate(
    :coffee;
    axis_categories=(orthotropic, plagiotropic),
    initial_axis_category=:orthotropic,
    species=:coffea_arabica,
)

scene = SceneDefinition(plants=(
    PlantInstance(:coffee_1, coffee),
    PlantInstance(:coffee_2, coffee; position=(2.0, 0.0, 0.0), seed=42),
))

model = compile_scene(scene)
(
    plants=length(model.instances),
    templates=unique(plant.template.id for plant in scene.plants),
    categories=getproperty.(coffee.axis_categories, :id),
)
```

Continue with the [native API quickstart](@ref native-api-quickstart) to add
named models, run a heterogeneous scene, and round-trip the definition through
TOML. The [native scene editor](@ref native-scene-editor) provides the same
workflow through Bonito v5. Existing FPA users can instead start from the
[one-way legacy import](@ref parameters).

## Choose your path

| I want to... | Start here |
| --- | --- |
| define a native plant and run a heterogeneous scene | [Native API quickstart](@ref native-api-quickstart) |
| edit categories, applications, plants, and TOML in Bonito | [Native scene editor](@ref native-scene-editor) |
| write a reusable PlantSimEngine model and register its parameters | [Native TOML exchange](@ref native-toml-exchange) |
| replace carbon allocation, leaf growth, or orientation by scope | [Replacing and switching models](@ref model-replacement) |
| learn what nodes, internodes, buds, growth units, and axes are | [Reading a plant](@ref botanical-concepts) |
| understand extension, growth flushes, and branching modes | [How plants extend and branch](@ref growth-and-branching) |
| understand axis categories, reiteration, and physiological age | [Architecture through ontogeny](@ref architecture-and-ontogeny) |
| see exactly how botanical concepts map to package objects | [Botany in AMAPSim](@ref botany-in-amapsim) |
| import a legacy FPA file without promising a reverse conversion | [Parameters and legacy files](@ref parameters) |
| run one or several plants | [PlantSimEngine architecture model](@ref architecture-model) |
| reconstruct and inspect geometry | [Geometry kernels](@ref geometry-kernels) |
| export MTG or OPF | [Plant input and output](@ref plant-input-output) |
| generate a plant from the terminal | [Command-line application](@ref command-line-application) |
| understand the evidence behind a compatibility claim | [Validation and reference evidence](@ref validation) |
| migrate an old `gaspp` option or plugin | [Legacy command-line and plugin boundaries](@ref legacy-boundaries) |
| prepare or audit a release candidate | [Release-readiness checklist](@ref release-checklist) |

## Cite the model and software

When publishing work that uses AMAPSim.jl, cite the software metadata in
`CITATION.cff` and the original model article: [Barczi et al. (2008),
*Annals of Botany* 101(8), 1125–1138](https://doi.org/10.1093/aob/mcm194).
The repository citation file pins the complete seven-author record and DOI.

## Current scope

The current implementation includes native templates and heterogeneous scenes,
registry-backed TOML, one-way FPA import, scoped model replacement,
predeclared switching, stable plant-local event queues, live apical development
and branching, PlantGeom reconstruction, deterministic tables and manifests,
MTG round trips, standalone embedded OPF 2.0, and optional Makie and Bonito
extensions.

!!! note "Active implementation"
    In the FPA-derived development model, `stage` is the legacy virtual developmental horizon, not a calendar,
    thermal, physiological-age, or calibrated phenological unit. A physical
    time mapping remains future work; the repository already includes a thin
    command-line application around the same public generation workflow.
    [Supported and deferred features](@ref supported-and-deferred) is the
    authoritative boundary for the current development version. The separate
    [legacy boundary](@ref legacy-boundaries) records unsupported `gaspp`
    options, compiled plugins, and output modules explicitly.
