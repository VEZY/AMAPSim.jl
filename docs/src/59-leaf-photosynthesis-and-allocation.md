```@meta
CurrentModule = AMAPSim
```

# From light to leaf photosynthesis and plant allocation

This tutorial extends the [daily light coupling](58-yearly-light-coupling.md)
with two PlantSimEngine applications. ArchimedLight first computes absorbed PAR
for every geometric coffee leaf. PlantBiophysics then computes photosynthesis
on those same leaves, and a plant-scale model gathers the leaf carbon gains and
allocates them to destination pools.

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

One execution crosses three scales without losing organ identity:

| Producer | Exchanged value | Consumer |
| --- | --- | --- |
| AMAPSim + PlantGeom | topology, leaf identity, geometry, area | ArchimedLight |
| ArchimedLight | absorbed PAR flux per `source_topology_id` | leaf status |
| PlantBiophysics `Fvcb` | `A` per leaf | `LeafCarbonGain` |
| every `LeafCarbonGain` | `carbon_gain_g` | plant allocation |

`source_topology_id` is the important adapter key. ArchimedLight may assign
runtime scene identifiers, but its query table retains the identifier of the
source AMAPSim node. The coupling writes results back to that node before
building the PlantSimEngine model.

## Run the complete example

Start a Kaimon-controlled Julia session with `examples/ecophysiology` as its
project, then run:

```julia
include("run.jl")
result = run_example()

first(result.leaves)
result.plant
```

`result.leaves` contains one row per geometric leaf with its source node id,
area, absorbed photon flux, net assimilation rate, and carbon gain.
`result.plant` contains the conserved total and the three allocated pools.

## 1. Grow a plant and simulate light

The driver calls the same `grow_coffee` function as the worked coffee example,
then copies the plant into a light scene. The copy is materialized and converted
from AMAPSim's centimetre convention to metres; the botanical topology remains
unchanged.

```julia
snapshot = grow_coffee(2; seed=CANONICAL_SEED)
light = run_light_stage(snapshot)
```

The light stage uses type-specific optical properties for `Leaf` and a
wildcard fallback for woody components. It then asks ArchimedLight for a
Tables-compatible leaf result:

```julia
leaves = light_metric_values(
    light_simulation,
    light_step,
    :absorbed_par_flux;
    type="Leaf",
)
```

The coffee FPA example represents a simple leaf as the organ of a one-organ
axis, so the source node symbol is historically `:Internode`. The adapter marks
those geometric components with light type `"Leaf"` and PlantSimEngine kind
`:leaf`; a native model with explicit leaf nodes could instead select
`scale=:Leaf` directly.

The returned `value` is absorbed PAR in `W m⁻²`. PlantBiophysics `Fvcb`
expects absorbed PPFD in `μmol[quanta] m⁻² s⁻¹`, so the tutorial applies the
explicit approximation

```math
aPPFD = 4.57\,Ra_{PAR}.
```

The factor depends on the radiation spectrum; `4.57` is an assumption of this
tutorial, not information inferred by either package. The adapter also stores
the geometric leaf area in square metres and initializes `Tₗ`, `Cₛ`, and `Dₗ`.

```julia
for row in Tables.rows(leaves)
    leaf = get_node(snapshot.result.topology.scene, row.source_topology_id)
    leaf[:aPPFD] = max(0.0, row.value) * PAR_WATT_TO_MICROMOL
    leaf[:leaf_area_m2] = areas[row.node_id]
    leaf[:Tₗ] = atmosphere.T
    leaf[:Cₛ] = atmosphere.Cₐ
    leaf[:Dₗ] = atmosphere.VPD
end
```

## 2. Compute photosynthesis on every leaf

PlantBiophysics models are ordinary PlantSimEngine models. The application
targets every legacy coffee organ labelled with `kind=:leaf`; the FvCB model
explicitly owns a same-leaf hard call to the Medlyn conductance application.

```julia
ModelSpec(
    Fvcb(VcMaxRef=80.0, JMaxRef=140.0, RdRef=1.0);
    name=:photosynthesis,
    on=Many(scale=:Internode, kind=:leaf),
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
    on=Many(scale=:Internode, kind=:leaf),
)
```

`Fvcb` writes `A`, `Gₛ`, and `Cᵢ` in each leaf status. A small adapter model
then performs the unit conversion from a rate per unit leaf area to grams of
carbon during the environment timestep:

```julia
ModelSpec(
    LeafCarbonGain();
    name=:leaf_carbon_gain,
    on=Many(scale=:Internode, kind=:leaf),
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
C_{leaf} = A \times S_{leaf} \times \Delta t \times 12\,10^{-6}.
```

Here `A` is in `μmol[CO₂] m⁻² s⁻¹`, `S_leaf` in `m²`, and `Δt` in seconds.
The result `carbon_gain_g` is in grams of carbon.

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
            scale=:Internode,
            kind=:leaf,
            within=Subtree(),
            application=:leaf_carbon_gain,
            var=:carbon_gain_g,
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

The same keyword boundary accepts another contract-compatible photosynthesis,
conductance, or allocation model:

```julia
applications = physiology_applications(
    photosynthesis_model=my_photosynthesis_model,
    conductance_model=my_conductance_model,
    allocation_model=my_allocation_model,
)
```

PlantSimEngine validates the complete application graph when `build_model` is
called. Use `Diagnostics.explain_bindings(model)` and
`Diagnostics.explain_calls(model)` to inspect the resolved leaf-to-plant inputs
and the FvCB-to-conductance hard calls.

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
