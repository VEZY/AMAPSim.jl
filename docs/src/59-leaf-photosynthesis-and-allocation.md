```@meta
CurrentModule = AMAPSim
```

# From light to carbon-limited organ growth

This tutorial connects ArchimedLight, PlantBiophysics and AMAPSim in one
PlantSimEngine simulation. Existing leaves exchange carbon during an interval;
that carbon can then fund new organs. Each organ has its own construction
demand and can be financed or deferred independently.

The executable examples live in
[`examples/ecophysiology`](https://github.com/VEZY/AMAPSim.jl/tree/main/examples/ecophysiology).
They require the optional ecosystem dependencies declared in that directory's
`Project.toml`, including Julia 1.12 or later for ArchimedLight 0.2. The code
below uses plain Julia blocks because these dependencies are optional for the
AMAPSim manual build. Start a Kaimon-controlled session with that example project
to run it.

!!! warning "A bounded coupling prototype"

    The dynamic example uses a small synthetic branching program, authored
    hourly weather, illustrative organ masses and construction costs, and
    illustrative physiology parameters. Its explicit conversion from seconds
    to AMAPSim's virtual developmental coordinate is not a phenological
    calibration. Carbon conservation and consistent model execution do not
    establish physiological validity.

## Run a few coupled intervals

```julia
using AMAPSim

example_dir = joinpath(pkgdir(AMAPSim), "examples", "ecophysiology")
include(joinpath(example_dir, "dynamic_growth.jl"))

result = DynamicGrowthExample.run_example()

[(execution=frame.execution,
  leaves_at_start=length(frame.leaves_at_start),
  leaves_at_end=length(frame.leaves_at_end),
  plant=only(frame.plants)) for frame in result.frames]
```

In a fresh session using the same example project, run both the frozen and
dynamic example checks with
`include(joinpath(example_dir, "test", "runtests.jl"))` after defining
`example_dir` as above.

`result.model` is the live PlantSimEngine `CompositeModel`, and
`result.topology` is its botanical MTG. `result.frames` records the leaf
identities present at each interval boundary, accepted physiology on the
interval's existing leaves, and the plant's cumulative carbon ledger. The
radiative scene provider is available as `result.provider`.

The returned light scene describes the start of the last interval. Organs born
at that interval's end enter the light scene on the next interval. Geometry
changes outside the demonstrated birth lifecycle must also invalidate the
PlantSimEngine/ArchimedLight geometry revision before reusing light results.

The default forcing contains six one-hour intervals, including one zero-PAR
interval. Change the authored weather or initial reserve through the scenario
boundary:

```julia
weather = DynamicGrowthExample.forcing(
    par=(450.0, 450.0, 450.0),
    development_increment=0.5,
)

short_run = DynamicGrowthExample.run_example(
    weather=weather,
    initial_reserve_gC=0.01,
    seed=7,
    geometry_seed=17,
)
```

The prescribed `development_increment` is per physical interval. The forcing
supplies its corresponding rate per second explicitly; PlantSimEngine's
execution index is not interpreted as physical time.

## What happens during an interval

The scene-scale controller declares ordinary PlantSimEngine calls. Their
ordering defines the causal boundary:

1. ArchimedLight computes radiation on the geometry present at interval start.
2. Each existing native `Leaf` supplies its characteristic dimension to
   PlantBiophysics. Monteith solves energy balance, calling FvCB, which calls
   Medlyn. The accepted leaf temperature, assimilation, conductance and energy
   fluxes remain on that leaf's status.
3. The carbon adapter integrates accepted net assimilation over the same
   represented surface and the explicit duration. A `Many` binding gathers
   only leaves in the current plant's subtree.
4. The architecture advances to the interval end. Its pre-creation calls quote
   demand and request allocation for each organ. Funded organs are created;
   deferred intentions remain available for a later attempt.
5. At the next interval, the rebuilt scene includes the new organs and the
   distributed light bindings address their registered identities. New leaves
   first contribute carbon during this next interval.

The example uses `SurfaceEnergyBalance`, a small wrapper around native
PlantBiophysics `Monteith`. It adds the documented metre contract for leaf
characteristic dimension `d` while forwarding the native ports, hard calls,
output policies and numerical implementation. `LeafDimension` converts native
`Width` from centimetres to metres.

This explicit ordering prevents an organ born at the interval end from
photosynthesizing retrospectively over that interval. The complete light
ownership key is
`PlantGeom.SourceOwnerKey(source_instance_id, source_node_id)`, resolved to a
registered PlantSimEngine `ObjectId`. Scene node numbering and mesh ordering
are not coupling identities.

## Keep the same surface reference

ArchimedLight's distributed outputs include `aPPFD`, `Ra_SW_f`, `sky_fraction`
and `area`. Its `aPPFD` and the PlantBiophysics input use the same
`:surface_area` contract. They connect directly; this workflow applies no
radiative-to-botanical area conversion.

| Quantity | Meaning in this composition |
| --- | --- |
| `aPPFD` | Absorbed photon flux density per represented surface, in μmol photons m⁻² s⁻¹ |
| `Ra_SW_f` | Absorbed shortwave irradiance per represented surface, in W m⁻² |
| `area` | Sum of the mapped organ's geometric mesh surface areas, in m² |
| `A` | Accepted net assimilation per that same surface, in μmol CO₂ m⁻² s⁻¹ |
| `carbon_step_gC` | Signed net carbon exchange of one leaf over one interval, in gC |

Geometry is materialized in the radiative copy and converted from centimetres
to metres once at the scene boundary. A botanical leaf-area estimate remains a
separate quantity; it is not substituted for the surface used to normalize
radiation. Projected area is also a different quantity.

The PAR conversion uses `4.57` μmol photons per joule of PAR as an explicit
spectral approximation. It is a tutorial assumption. `A` is bound from the
accepted energy-balance output with `HoldLast()` because the carbon adapter
applies the duration itself:

```math
\Delta C_i = A_i\,S_i\,\Delta t\,(12\times10^{-6}).
```

Here `S_i` is ArchimedLight's represented area in m² and `Δt` is in seconds.
Negative net exchange remains negative. FvCB already includes leaf day
respiration in net `A`; adding it again as a separate debit would count it
twice. The accumulated positive and negative net exchanges are therefore not
estimates of gross photosynthesis and total respiration.

PlantBiophysics currently supplies no variable contract for `A`. Its rate
meaning is kept explicit through this binding and numerical conversion, rather
than being described as a fully compiler-validated unit boundary.

## Finance each organ and close the ledger

The scenario accepts separate construction coefficients for each native organ
symbol:

```julia
organs = (
    Internode=(potential_dry_mass_g=0.0001,
               construction_cost_gC_per_gDM=0.5),
    Leaf=(potential_dry_mass_g=0.00005,
          construction_cost_gC_per_gDM=0.5),
)

funded = DynamicGrowthExample.run_example(; organs)
```

Each quoted demand is target dry mass multiplied by construction cost. The
COUP-2 intention key includes the plant, bud, event, organ symbol and local
organ index. A deferred intention is retained and is not sampled again. The
allocator consumes no random values and settles a construction charge only
once, after successful creation. An unaffordable organ does not stop other
eligible organs from being considered.

For every successfully settled interval, the cumulative plant ledger obeys

```math
C_{initial} + C_{positive\ net}
= C_{reserve} + C_{construction} + C_{negative\ net}.
```

The frame's plant record exposes these terms as `positive_net_gC`,
`reserve_gC`, `construction_gC` and `negative_net_gC`; the initial amount is
`result.initial_reserve_gC`. Repeated architecture calls credit a cumulative
supply or pay a cumulative loss once. Negative exchange is paid before new
construction quotes. If it exceeds the available reserve after committed
construction, the allocator raises an explicit error. This prototype creates
no hidden carbon debt and supplies no tissue-remobilization or starvation
model.

The initial seed has no photosynthetic leaves. Its first organs are funded by
the explicit initial reserve. To make this bootstrap boundary visible, a short
run with zero reserve defers construction:

```julia
unfunded = DynamicGrowthExample.run_example(
    weather=DynamicGrowthExample.forcing(par=(450.0, 450.0)),
    initial_reserve_gC=0.0,
)
```

A small nonphotosynthetic stem collar makes the initial radiative scene valid.
It belongs to the existing seed Internode in a disposable geometry copy,
creates no botanical organ and supplies no carbon. It disappears when real
organ geometry becomes available. Its dimensions are authored initial
conditions, not values inferred from the FPA file.

The geometry provider rebuilds the scene through ArchimedLight's coordinated
`scene_provider` and `source_roots` callbacks. Its named geometry stream is
separate from the architecture RNG. Changing geometry preparation must not
consume architecture draws. Carbon limitation can change later event ordering;
the retained guarantee is that each intention is prepared once and the
abundant case preserves historical architecture and RNG behavior.

## A simpler frozen coffee snapshot

`run.jl` keeps a separate one-step example on the reviewed coffee architecture.
It freezes architectural development, initializes leaf temperature from air
temperature, runs FvCB with Medlyn, and splits net carbon into fixed fractions.
It has no Monteith energy balance or feedback into growth. Load it in a separate
module if both examples share a session:

```julia
module FrozenCoffeeExample
using AMAPSim
include(joinpath(pkgdir(AMAPSim), "examples", "ecophysiology", "run.jl"))
end

snapshot_result = FrozenCoffeeExample.run_example(horizon=1)
first(snapshot_result.leaves)
snapshot_result.plant
```

Its result rows retain `radiative_mesh_area` as a descriptive reporting name
for the distributed `area`, `botanical_leaf_area` as an independent estimate,
and `aPPFD_radiative` and `aPPFD_surface` for the producer and consumer values
on the shared surface reference. These PPFD values agree without an area-ratio
adapter. Carbon integration uses the radiative surface. The three allocation
fractions are illustrative accounting pools, not organ construction decisions.

The dynamic prototype closes a short carbon-to-creation loop. Continuous organ
expansion, abscission, multiple interacting plants, non-leaf maintenance
respiration and physiological calibration remain to be developed. See the
[architecture model](55-architecture-model.md) for intention and allocation
contracts, and [model replacement](56-model-replacement.md) for changing a
component while preserving the declared PlantSimEngine interfaces.
