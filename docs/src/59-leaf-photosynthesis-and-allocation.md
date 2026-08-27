```@meta
CurrentModule = AMAPSim
```

# From light to leaf photosynthesis and plant allocation

This tutorial extends the [daily light coupling](58-yearly-light-coupling.md)
with one scene-scale ArchimedLight distributed-output application, an explicit
radiative-mesh-to-botanical-leaf conversion, leaf-scale photosynthesis and
carbon-conversion applications, and a plant-scale allocation application.
ArchimedLight runs during the ordinary PlantSimEngine step and publishes
identity-keyed raw outputs to native `Leaf` statuses.

The complete executable example is under
[`examples/ecophysiology`](https://github.com/VEZY/AMAPSim.jl/tree/main/examples/ecophysiology).
It reuses the reviewed [coffee model](49-coffee-tutorial.md), so the coupling
does not maintain a second copy of its architecture or parameters.

!!! warning "An API tutorial, not a calibrated coffee carbon model"

    The example simulates one hour on a horizon-2 coffee snapshot. It uses an
    authored atmosphere, a fixed conversion from absorbed PAR irradiance to photon
    flux, illustrative FvCB and Medlyn parameters, leaf temperature equal to
    air temperature, and fixed allocation fractions. There is no energy
    balance, respiration outside the leaf model, source–sink limitation,
    maintenance cost, reserve remobilization, or feedback from carbon to
    architectural growth. Every one of those assumptions must be replaced or
    calibrated before scientific use.

## The data flow

One execution crosses scene, organ, and plant scales without losing botanical
identity:

| Producer | Exchanged value | Consumer |
| --- | --- | --- |
| AMAPSim + PlantGeom | native `Leaf` identity, geometry, `EstimatedLeafAreaCm2`, and `SourceOwnerKey` provenance | scene-scale `ArchimedLightModel` and leaf status |
| `ArchimedLightModel` | raw `aPPFD` on `radiative_mesh_area` | `RadiativeMeshToLeafPPFD` |
| `RadiativeMeshToLeafPPFD` | `aPPFD_leaf_mean` on `botanical_leaf_area` | PlantBiophysics `Fvcb` |
| PlantBiophysics `Fvcb` + botanical leaf area | `A` per leaf and `botanical_leaf_area` | `LeafCarbonGain` |
| every `LeafCarbonGain` | `carbon_gain_g` | plant allocation |

The geometry-to-botany identity contract is the complete
`PlantGeom.SourceOwnerKey(source_instance_id, source_node_id)`.
`source_instance_id` namespaces one insertion into the radiative scene, while
`source_node_id` identifies the botanical owner inside that source object.
Scene node identifiers, raw MTG identifiers, mesh indices, and
`source_topology_id` alone are not globally valid botanical identities.

For each stable scene and PlantSimEngine model generation, the ArchimedLight
adapter compiles these complete keys to registered PlantSimEngine `ObjectId`s.
The default execution path therefore performs no positional pairing and no
post-simulation result-table join.

## Run the complete example

Start a Kaimon-controlled Julia session with `examples/ecophysiology` as its
project, then run:

```julia
include("run.jl")
result = run_example()

first(result.leaves)
result.plant
```

`result.leaves` contains `organ_id`, `radiative_mesh_area`,
`botanical_leaf_area`, `aPPFD_radiative`, `aPPFD_leaf_mean`, `A`, and
`carbon_gain_g` for every published native Leaf. `organ_id` is a reporting
identifier after ownership has been resolved; it is not the radiative coupling
key. Keeping both PPFD values and both areas visible makes the conversion
auditable.

PlantSimEngine statuses are shared by the applications attached to one Leaf.
After the adapter and photosynthesis have run, `status.aPPFD` therefore contains
the converted leaf-area value. The example reads the raw radiative value from
the retained `:archimed_light` output stream when it builds `result.leaves`.

`result.plant` contains the conserved total and the three allocated pools.

## 1. Grow native Leaves and prepare the scene writer

The driver calls the same `grow_coffee` function as the worked coffee example,
then copies the plant into a light scene. Its procedural geometry is
mesh-materialized and converted from AMAPSim's centimetre convention to metres;
the source botanical structure remains unchanged even though scene identifiers
may be relabelled.

```julia
snapshot = grow_coffee(2; seed=CANONICAL_SEED)
light = prepare_light_stage(snapshot)
```

`prepare_light_stage` builds and validates the radiative scene but does not run
the solver. Type-specific optical properties apply to `Leaf`, with a wildcard
fallback for woody components. Source-owner provenance links the copied scene
back to the original AMAPSim MTG used to build the PlantSimEngine model.

The FPA reader leaves every lateral program on the compatible `:Internode`
product. Before simulation, the coffee profile explicitly maps only its
validated third program to `organ_symbol=:Leaf`. Each successful developmental
event then creates the Leaf below its realized phytomere and registers it with
PlantSimEngine; the nature-2 program axis remains scheduling and import
provenance only. Light and physiology address the resulting botanical product
directly through `scale=:Leaf`, without parameter-file or legacy-nature
knowledge.

`organ_symbol` declares botanical identity only. It does not select geometry,
physiology, lifecycle, multiplicity, or arrangement.

The light solver is installed as a distributed writer:

```julia
kernel = ArchimedLightModel(
    light.simulation;
    output_schema=:coupling,
    output_group=:organs,
    source_roots=light.source_roots,
    par_energy_to_photon=PAR_WATT_TO_MICROMOL,
)

light_application = ModelSpec(
    kernel;
    name=:archimed_light,
    on=One(scale=:Scene),
    outputs_to=(
        organs=OutputTo(
            Many(scale=:Leaf, within=SceneScope());
            vars=archimed_light_outputs(:coupling),
            coverage=:exact,
        ),
    ),
)
```

Because the scene is assembled from a copy while PlantSimEngine owns the
original MTG, `source_roots` maps the actual `source_instance_id` recovered from
`PlantGeom.source_owners(scene)` to the exact registered plant root. The `id`
passed to `add_plant!` is placement metadata and must not be assumed to be that
namespace. A multi-plant scene needs one exact root for every source-instance
namespace, even when plants reuse the same numerical node identifiers.

`coverage=:exact` requires every selected Leaf to receive a mapped radiative
owner. Components that are not selected for publication still participate in
the light calculation. When several components or owner keys map to one Leaf,
energy quantities are summed, flux densities are weighted by radiative area,
and `radiative_mesh_area` is summed. Missing, extra, unknown, duplicate, or
schema-incompatible assignments are rejected before the distributed values are
published.

The driver initializes only the atmospheric Leaf inputs that have no producer,
then compiles and runs the complete application graph once:

```julia
atmosphere = tutorial_atmosphere()
initialize_leaf_physiology!(snapshot, atmosphere)
distributed_light = distributed_light_application(light)

model = build_model(
    snapshot.result.topology;
    development_increment=0.0,
    applications=(
        physiology_applications()...,
        distributed_light.application,
    ),
    environment=atmosphere,
)

simulation = PlantSimEngine.run!(model; steps=1, outputs=:all)
```

The light application is deliberately declared after its consumers here.
PlantSimEngine schedules from producer-consumer dependencies, not tuple order:
the scene writer precedes `RadiativeMeshToLeafPPFD`, the adapter precedes
photosynthesis, and photosynthesis precedes `LeafCarbonGain`, which precedes
allocation. Medlyn remains a manual same-Leaf hard-call target of FvCB.

The writer applies the explicit spectral approximation

```math
aPPFD_{radiative} = 4.57\,Ra_{PAR}.
```

The factor depends on the radiation spectrum; `4.57` is an assumption of this
tutorial, not information inferred from the forcing. This raw value is still
normalized by the radiative mesh area and must not be connected directly to
`Fvcb`. The explicit boundary is

```math
aPPFD_{leaf} = aPPFD_{radiative}\frac{A_{radiative}}{A_{botanical}}.
```

The tutorial derives `A_botanical` from AMAPSim's leaf state as
`EstimatedLeafAreaCm2 * 1e-4`. The adapter checks both areas and preserves the
absorbed photon rate:

```math
aPPFD_{radiative} A_{radiative}
= aPPFD_{leaf} A_{botanical}.
```

PlantSimEngine's variable contracts reject a direct `ArchimedLightModel.aPPFD`
to `Fvcb.aPPFD` binding because their area bases differ. `Tₗ`, `Cₛ`, and `Dₗ`
are initialized separately from the tutorial atmosphere.

!!! warning "Radiative and botanical areas are not interchangeable"

    `radiative_mesh_area` is the summed surface area of the discretization used
    by the light solver for normalization. It is neither a canonical living
    leaf-area state nor a projected area. This tutorial uses
    `EstimatedLeafAreaCm2` as its botanical leaf-area state, converts it to m²,
    and uses that botanical area for photosynthesis and carbon gain. The area
    estimate remains a model output that requires validation for scientific use.

!!! warning "This example has a static radiative scene"

    `run_example` disables architectural advance and runs one one-hour step.
    Its `ArchimedLightModel` has no `scene_provider`, so this kernel must not be
    continued after organ creation, abscission, movement, or geometry changes.
    At such a lifecycle barrier, rebuild the PlantGeom scene and its source-root
    mapping, or provide coordinated `scene_provider` and `source_roots`
    callbacks. Invalidating light caches does not reconstruct stale geometry.

## 2. Compute photosynthesis on every leaf

PlantBiophysics models are ordinary PlantSimEngine models. The area adapter and
photosynthesis application target every native coffee `Leaf`; the FvCB model
explicitly owns a same-leaf hard call to the Medlyn conductance application.

```julia
ModelSpec(
    RadiativeMeshToLeafPPFD();
    name=:radiative_to_leaf_ppfd,
    on=Many(scale=:Leaf),
    inputs=(
        :aPPFD_radiative => One(
            within=Self(),
            application=:archimed_light,
            var=:aPPFD,
            policy=HoldLast(),
        ),
        :radiative_mesh_area => One(
            within=Self(),
            application=:archimed_light,
            var=:radiative_mesh_area,
            policy=HoldLast(),
        ),
    ),
)

ModelSpec(
    Fvcb(VcMaxRef=80.0, JMaxRef=140.0, RdRef=1.0);
    name=:photosynthesis,
    on=Many(scale=:Leaf),
    inputs=(
        :aPPFD => One(
            within=Self(),
            application=:radiative_to_leaf_ppfd,
            var=:aPPFD_leaf_mean,
            policy=HoldLast(),
        ),
    ),
    calls=(
        :stomatal_conductance => One(
            within=Self(),
            application=:stomatal_conductance,
        ),
    ),
)

ModelSpec(
    Medlyn(0.03, 12.0);
    name=:stomatal_conductance,
    on=Many(scale=:Leaf),
)
```

`Fvcb` writes `A`, `Gₛ`, and `Cᵢ` in each leaf status. A small conversion model
then performs the unit conversion from a rate per unit leaf area to grams of
carbon during the environment timestep:

```julia
PlantSimEngine.inputs_(::LeafCarbonGain) = (
    A=PlantSimEngine.Required(Real),
    botanical_leaf_area=PlantSimEngine.Required(Real),
)
```

```julia
ModelSpec(
    LeafCarbonGain();
    name=:leaf_carbon_gain,
    on=Many(scale=:Leaf),
    inputs=(
        :A => One(
            within=Self(),
            application=:photosynthesis,
            var=:A,
            policy=HoldLast(),
        ),
    ),
)
```

The explicit `HoldLast()` is important. PlantBiophysics declares an integrated
output policy for `A`, but `LeafCarbonGain` needs the instantaneous rate because
it applies the duration itself. Omitting this policy would multiply by the
timestep twice.

```math
C_{leaf} = A \times A_{botanical} \times \Delta t \times 12\,10^{-6}.
```

Here `A` is in `μmol[CO₂] m[leaf]⁻² s⁻¹`, `A_botanical` is the
leaf's `botanical_leaf_area` in `m²`, and `Δt` is in seconds. The result
`carbon_gain_g` is in grams of carbon.

`carbon_gain_g` and the allocation input share an explicit contract for grams
of carbon per organ and timestep. PlantBiophysics does not yet declare a
`VariableContract` for `Fvcb.A`; that upstream boundary is therefore kept
explicit with `HoldLast()` and checked numerically here rather than being
described as dimensionally compiler-validated.

## 3. Gather and allocate at plant scale

The allocation model runs once on each plant. Its input is not a global vector:
`within=Subtree()` gathers only the leaves descended from the current plant.
The same application therefore remains valid in a heterogeneous scene with
several independently parameterized plants.

```julia
ModelSpec(
    FixedFractionAllocation(0.30, 0.50, 0.20);
    name=:carbon_allocation,
    on=Many(scale=:Plant),
    inputs=(
        :leaf_carbon_g => Many(
            scale=:Leaf,
            within=Subtree(),
            application=:leaf_carbon_gain,
            var=:carbon_gain_g,
            policy=HoldLast(),
        ),
    ),
)
```

The tutorial model checks that the three fractions sum to one, sums the leaf
carbon gains, and updates leaf, wood, and reserve pools. The executable example
also checks carbon conservation after the PlantSimEngine step.

## Replace a model programmatically

The application names and selectors stay stable while model instances can
change. For example, change only the allocation hypothesis:

```julia
alternative = physiology_applications(
    allocation_model=FixedFractionAllocation(0.20, 0.60, 0.20),
)

alternative_result = run_example(applications=alternative)
```

The same keyword boundary accepts another model that satisfies the declared
PlantSimEngine schemas, hard calls, and available variable contracts:

```julia
applications = physiology_applications(
    photosynthesis_model=my_photosynthesis_model,
    conductance_model=my_conductance_model,
    allocation_model=my_allocation_model,
)
```

PlantSimEngine compiles and validates the complete application graph before
execution. Use the diagnostics to inspect ownership, bindings, hard calls, and
the inferred execution order:

```julia
Diagnostics.explain_writers(result.physiology.simulation)
Diagnostics.explain_bindings(result.physiology.simulation)
Diagnostics.explain_calls(result.physiology.simulation)
Diagnostics.explain_schedule(result.physiology.simulation)
```

For model changes during an already running biological scenario, predeclare a
contract-compatible [`SwitchingModel`](@ref) or use the scoped replacement
workflow described in [Replacing and switching models](56-model-replacement.md).
Changing Julia types arbitrarily inside a compiled execution graph is not the
runtime switching contract.

## What to add next

A scientific coffee simulation would normally replace the tutorial assumptions
in this order:

1. hourly measured or reconstructed meteorology and wavelength-aware PAR to
   photon conversion;
2. leaf energy balance so `Tₗ` and `Dₗ` respond to radiation and transpiration;
3. coffee-specific photosynthesis and conductance calibration with independent
   validation;
4. daily integration with respiration and source–sink constraints; and
5. an allocation model whose outputs drive explicit AMAPSim organ growth at a
   documented coupling time.

That last step closes the feedback loop. The present tutorial deliberately
stops before it: it demonstrates model composition and state exchange without
claiming that allocated carbon already changes coffee architecture.
