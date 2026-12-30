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
Start Julia 1.12 or later with that directory as the active project.
The example uses this checkout of AMAPSim with ArchimedLight 0.5.x or 0.4.x
starting at 0.4.1, PlantBiophysics 0.19 and PlantSimEngine 0.16.1 or later
in the 0.16 series. Run the following once to install the dependencies
from the General registry.

```julia
import Pkg
Pkg.instantiate()
```

!!! compat "Native output histories with PlantSimEngine 0.16"

    The registered 0.16 series includes the
    [newborn retained-stream fix (#224)](https://github.com/VirtualPlantLab/PlantSimEngine.jl/pull/224)
    and [manual-call membership correction (#225)](https://github.com/VirtualPlantLab/PlantSimEngine.jl/pull/225).
    Named requests now track birth and removal boundaries across accepted
    manual publications. Use the example environment to reproduce this workflow.

!!! warning "A bounded coupling prototype"

    The first dynamic example uses a small synthetic branching program, authored
    hourly weather, illustrative organ masses and construction costs, and
    illustrative physiology parameters. Its explicit conversion from seconds
    to AMAPSim's virtual developmental coordinate is not a phenological
    calibration. Carbon conservation and consistent model execution do not
    establish physiological validity. The short FPA runs below use historical
    architectural parameters with the same illustrative physiological inputs.

## Drive a merisier from XPalm's daily thermal time

The optional `examples/growth_demand/xpalm` project couples XPalm 0.8's
`DailyDegreeDays` to an authentic Merisier FPA. In a Kaimon session for
that project, try:

```julia
using AMAPSim, PlantSimEngine
include(joinpath(pkgdir(AMAPSim), "examples", "growth_demand", "xpalm", "run.jl"))
example = ThermalGrowthExample.run_example()
[(day=d.day, stage=d.stage, organs=length(d.organs), spent_gC=d.spent_gC)
 for d in example.days]
```

PlantSimEngine advances one `CompositeModel` by one physical day per step.
XPalm computes the interval's thermal time (`TEff`) from minimum and maximum
temperature. The example declares XPalm's documented °C d unit on that
output. `ThermalTimeDevelopment` converts each increment to virtual stages
using an explicit `degree_days_per_stage`, then divides by the interval in
seconds. AMAPSim retains the FPA's branching decisions, random draws and
potential dimensions. XPalm's own phytomer-emission model is a separate
topology producer and is omitted from this composition.

The warm days initiate potential organs. On the final two days the thermal
increment is zero, while a prescribed cumulative carbon supply increases.
The demand model prices the gap between each organ's present dry mass and
its FPA-derived target. Allocation and expansion can therefore lengthen the
same organ on a later day while developmental age stays fixed.
`example.days[i].organs` records each native organ's stable ID, role, potential
and realized lengths in centimetres, and constructed dry mass in grams. To compare with an initially funded plant,
replace the allocation application:

```julia
A = ThermalGrowthExample.Adapter
funded = ThermalGrowthExample.run_example(;
    allocation=A.SequentialGrowthAllocation(; initial_reserve_gC=10.0))
```

The demonstration uses 20 °C d per virtual stage. The FPA dimensions are
[centimetres](@ref parameter-units). Each internode's target is its frustum
volume times an illustrative wood density of 0.5 g dry matter/cm³. Each
`feuilles` product represents one flat diamond whose length is its native
length and whose maximum width is 0.378184 times its native bottom diameter.
This width factor is the transverse span of the normalized Merisier `feumeri`
symbol. The example uses that single blade approximation for every leaf.
Its one-sided area is
length × maximum width / 2. An assumed leaf mass per area of 0.005 g/cm²
(50 g/m²) converts this area to dry mass. Both organ types cost 0.5 g carbon
per gram of dry matter. For a funded mass fraction `f`, the linear dimensions
scale by `sqrt(f)` for a leaf and by `cbrt(f)` for an internode.

With seed 1 the plant has 22 potential organs at stage 1. Leaf 6 has a
potential length of 22 cm. With zero supply its realized length is zero on day 3.
It reaches 15.49 cm on day 4 when cumulative supply reaches 0.5 g carbon,
then 22 cm on day 5 when cumulative supply reaches 10 g carbon. Development
stays at stage 1 on all three days. Total construction costs 2.79946 g carbon.

The sibling `runtests.jl` compares both simulations with an architecture-only
reference. It checks final topology and random state, reconstructs the
target masses in centimetres and follows a partially funded leaf. The
thermal conversion, biomass coefficients, sequential allocation priority
and prescribed carbon budget are illustrative. A species application needs
calibration of these quantities. The light-driven examples below calculate
carbon supply from leaf exchange.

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
changes outside the demonstrated birth, optional expansion and leaf-abscission
lifecycle must also invalidate the PlantSimEngine/ArchimedLight geometry revision before
reusing light results.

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
   deferred intentions remain available for a later attempt. When enabled,
   organ expansion then updates the accepted dimensions at this endpoint.
   Optional leaf abscission removes terminal leaves whose physical lifespan
   has elapsed, after their final valid interval contribution.
5. At the next interval, the rebuilt scene includes surviving and new organs and the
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
| `sky_fraction` | Geometric view of the isotropic sky for longwave exchange, summed over both leaf faces, dimensionless |
| `area` | Sum of the mapped organ's geometric mesh surface areas, in m² |
| `A` | Accepted net assimilation per that same surface, in μmol CO₂ m⁻² s⁻¹ |
| `carbon_step_gC` | Signed net carbon exchange of one leaf over one interval, in gC |

The six-interval example uses 0.5 mm pixels to resolve the first small
blades and 16 geodesic sky directions. Try inspecting the leaves at
intervals 3 and 4, then compare them with the dark interval 5. A blade can
still see the sky in the dark while absorbing no shortwave radiation.

ArchimedLight treats the canopy as opaque for this calculation. It
weights each visible horizontal projection by twice the sector's solid-angle
weight times the vertical component of its direction. It then divides the
sum by the one-sided mesh area. The direct solar beam is excluded. For an
unobstructed flat leaf, the estimate approaches one at any inclination as
the sky grid is refined. On a coarse grid, ArchimedLight 0.4 can return
values above one. Version 0.5 bounds `sky_fraction` to [0, 1] and defaults
to `area_ratio=false`. When comparing leaf energy balances across versions,
record the light settings and check both pixel size and sky discretization.

The scene provider uses the same [PlantGeom shapes](meshes.md) as
`build_geometry!`. It converts the radiative copy from centimetres to metres
once at the scene boundary. ArchimedLight sums the areas of the triangles
in the resulting mesh. Projected area and botanical leaf-area estimates
remain separate quantities.

To try a different blade, pass
`organ_prototypes=Dict(:Leaf => PlantGeom.organ_prototype(:broadleaf; bend=15))`
when constructing `DynamicSceneProvider` or `MultiPlantSceneProvider`. A
change in shape can alter both the surface area and the light intercepted by
neighbouring organs. Rerun the light calculation before comparing carbon gains.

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

## Couple a short Rauh or Merisier FPA run

`fpa_growth.jl` reuses the same application graph with the reviewed Rauh and
Merisier FPA fixtures. The bounded cases use seed `1` and these explicit inputs:

| Profile | Hourly intervals | Virtual horizon | Internode / Leaf dry mass (g) | Initial reserve: abundant / limited (gC) |
| --- | ---: | ---: | --- | --- |
| Rauh | 3 | 1.5 | 0.1 / 0.05 | 10 / 0.3375 |
| Merisier | 4 | 2.0 | 0.0001 / 0.00005 | 1 / 0.0002875 |

Both organ types use a construction cost of `0.5` gC per g dry mass. These
coefficients are chosen to exercise funding and deferral; they are not measured
masses or a calibration of either architecture.

```julia
include(joinpath(example_dir, "fpa_growth.jl"))

rauh_options = (
    steps=3, horizon=1.5, seed=1,
    organs=(
        Internode=(potential_dry_mass_g=0.1, construction_cost_gC_per_gDM=0.5),
        Leaf=(potential_dry_mass_g=0.05, construction_cost_gC_per_gDM=0.5),
    ),
)
merisier_options = (steps=4, horizon=2.0, seed=1)

rauh = FPAGrowthExample.run_example(
    :rauh; rauh_options..., initial_reserve_gC=10.0,
)
rauh_limited = FPAGrowthExample.run_example(
    :rauh; rauh_options..., initial_reserve_gC=0.3375,
)
merisier = FPAGrowthExample.run_example(
    :merisier; merisier_options..., initial_reserve_gC=1.0,
)
merisier_limited = FPAGrowthExample.run_example(
    :merisier; merisier_options..., initial_reserve_gC=0.0002875,
)

only(last(rauh_limited.frames).plants)
only(last(merisier_limited.frames).plants)
```

Compare the [Rauh](rauh.md) and [wild cherry](cherry.md) leaves in the
gallery. The light scene uses the same PlantGeom drawings, including
`feulit2` for Rauh and `feumeri2` for the young cherry. Rauh's `inflo`
production carries a flower mesh (`fleu101`) and keeps its historical
internode role. It casts shade without running leaf gas exchange.

Only Rauh production 3 (`feuille`) or Merisier production 2 (`feuilles`)
receives the explicit `Leaf` role. You can inspect this choice in `mapping`,
alongside `raw_parameters` and the effective `parameters`. The FPA bytes and
all numeric parameter groups remain unchanged.

Each forcing row lasts one physical hour and advances the virtual
developmental coordinate by `0.5`: `1.5 / 3` for Rauh and `2.0 / 4` for
Merisier. This is an authored mapping for a short integration check, not a
Rauh or Merisier growth calendar. The FPA drives
architecture and potential dimensions; organ dry masses, construction costs
and physiological parameters remain illustrative inputs. Native leaf width is
converted from centimetres to metres by the same dimension adapter as above.

The abundant-carbon control uses a plain architectural simulation with the
same annotated parameters, seed and developmental increments. It supplies no
light, physiology, demand or allocation applications. Exact comparison of
botanical state, event queues and the complete serialized architecture RNG
then distinguishes a coupling effect from the explicit leaf-role annotation.
Under carbon limitation, the relevant checks are organ-wise deferral, unique
intention/payment keys and the signed carbon balance at every interval;
equality with the unrestricted architecture RNG is not promised.

In each final frame, compare `construction_gC` with the initial reserve.
If construction costs exceed that reserve, net carbon uptake has funded
additional growth. Check `deferred_attempts` to see whether some organs
still had to wait for funding. Negative leaf exchange also draws on the
reserve. The outcome depends on the chosen geometry and forcing.

In the separate `native_growth.jl` example, `NativeSurfaceGeometry` also
uses the original drawing for each recognized organ. Leave
`leaf_width_per_native_diameter` unset to preserve the drawing's transverse
span. Set a ratio to test a different blade width. The light and carbon
calculations use the area of the resulting triangles in square metres.

## [Can a Rubi coffee tree afford its next shoot?](@id rubi-carbon)

Start with two established trees 20 cm apart. The younger tree has 20
leaves and no stored carbon. Its neighbour has 186 leaves and starts
with 0.50 g of carbon. Can the young tree pay for new growth from its
own photosynthesis?

```julia
using AMAPSim
include(joinpath(pkgdir(AMAPSim), "examples", "ecophysiology", "coffee_carbon.jl"))
limited = CoffeeCarbon.run_example(; reserves_gC=(0.0, 0.50))
funded = CoffeeCarbon.run_example(; reserves_gC=(0.50, 0.50))

map(limited.frames) do frame
    b = frame.budgets[1]
    (; step=frame.step, net=b.net_gC, spent=b.construction_gC, left=b.reserve_gC,
       internodes=b.new_internodes, leaves=b.new_leaves, waiting=b.pending)
end
```

In the reference run the young tree earned 0.0333 g C in the first
hour. At the end of hour two it had earned 0.0692 g C in total. It
spent 0.060 g C on three internodes and six leaves. The funded tree
formed four internodes and eight leaves in the same interval. One
growth event waited until hour three in the limited run.

You can see the effect on the **other** tree. Compare its net exchange
before and after the two canopies diverge.

```julia
[(step=i, limited=limited.frames[i].budgets[2].net_gC,
          funded=funded.frames[i].budgets[2].net_gC) for i in 1:3]
```

The neighbour receives the same light in the first two hours. In hour
three its net uptake reaches about 0.3050 g C beside the smaller canopy
and 0.3046 g C beside the funded one. To remove the neighbour entirely,
run `CoffeeCarbon.run_example(; neighbour_x_m=nothing, reserves_gC=(0.0,))`.

### Follow one hour

1. Both trees enter one ArchimedLight scene **before** either grows.
   The [bud sensors](@ref coffee-phototropism) measure incident PAR and
   its direction. Each leaf receives absorbed light, sky view and mesh
   area. A leaf is identified by its plant and local organ ID together.
2. In the optical scene's PlantSimEngine model, Monteith calls FvCB and
   Medlyn to resolve leaf temperature and net assimilation. Multiply the
   accepted rate by leaf mesh area, 3,600 seconds and 12 × 10⁻⁶ g C per
   µmol CO₂. Inspect these inputs in `limited.frames[1].leaves`.
3. Each tree keeps its own persistent AMAPSim simulation. Credit positive
   net exchanges to that tree and pay negative exchanges before growth.
   The opening reserve plus net exchange equals construction cost plus
   closing reserve. A loss exceeding the available reserve stops the
   example. There is no borrowing between trees.
4. In the fixed-cost control a new internode costs 0.010 g C and a leaf
   costs 0.005 g C. The model
   charges the full amount once the organ is created. A deferred event
   keeps its original botanical date. Use the interval budget to find
   when it was paid. Existing organs are the opening stock.
   Costs are fixed per organ, independent of
   its eventual size. Light at the bud controls orientation and elongation.
   If a bud catches up several nodes, only the first uses that reading.
5. Rubi's expansion and leaf lifespan rules update the geometry. Only
   the next hour sees the new leaves and shadows. `frame.growth` lists
   extensions with a measured bud. `frame.budgets` counts all paid organs.

!!! note "What the experiment assumes"
    The default forcing holds PAR at 400 W m⁻² with the sun in the west,
    air at 25 °C and wind at 2 m s⁻¹. Each hour advances 1/16 of a virtual
    stage. The temperature iteration stops at a difference of 0.05 °C.
    A leaf reaching 100 iterations stops the interval before any growth.
    The time mapping, physiology, costs and light responses are illustrative.
    This short experiment omits woody maintenance and carbon recycling.

To see respiration draw down the reserve, try two hours in darkness
between illuminated intervals.

```julia
cycle = CoffeeCarbon.run_example(; par=(400., 400., 0., 0., 400., 400.),
    reserves_gC=(0.50, 0.50))
[(f.step, f.budgets[1].net_gC, f.budgets[1].reserve_gC) for f in cycle.frames]
```

### Run the leaf energy balance on a GPU

The two trees share one optical scene. At the start of each hour, the
example converts each leaf's width from centimetres to metres and passes
it to PlantBiophysics as the characteristic dimension `d`. Width stays
fixed during that hour. PlantSimEngine can therefore group leaves from
both trees for the same Monteith calculation, including the FvCB and
Medlyn calls. It reads the updated widths after the next growth step.

The default calculation runs on the CPU. To repeat the six hours above
on Apple silicon, make Metal.jl available in the Julia environment and
load it first. Only the leaf exchange moves to the GPU. ArchimedLight
still calculates light for the whole canopy on the CPU.

```julia
import Metal, PlantSimEngine
gpu_cycle = CoffeeCarbon.run_example(;
    par=(400., 400., 0., 0., 400., 400.), reserves_gC=(0.50, 0.50),
    leaf_executor=PlantSimEngine.GPU(Metal.MetalBackend(); strict=true))

[(hour=a.step, cpu_gC=a.budgets[1].net_gC, gpu_gC=b.budgets[1].net_gC)
 for (a, b) in zip(cycle.frames, gpu_cycle.frames)]
```

With `strict=true`, an hour without a GPU batch raises an error. Expect
small rounding differences because the GPU uses single precision. Check
that both trees still draw on their reserves during the two dark hours.

### [How much light do neighbours take?](@id rubi-plantation)

Place 25 copies of the same stage-2 Rubi tree on a square grid. Compare
them with an isolated copy under the same sky. The isolated tree still
shades its own leaves. The difference measures the extra shade from
neighbours before growth changes the crowns.

After loading `coffee_carbon.jl` [above](@ref rubi-carbon), run one hour
at two spacings. Use an odd number of trees per side to keep a centre tree.

```julia
using Statistics
side = 5  # Try 3 for a smaller scene
dense = CoffeeCarbon.run_plantation(; side, spacing_m=0.5)
wide = CoffeeCarbon.run_plantation(; side, spacing_m=1.0)

function compare_trees(run)
    trees = run.competition
    (; leaves=length(first(run.frames).leaves),
       shade_pct=100 * mean(t.shade for t in trees),
       carbon_loss_pct=-100 * mean(t.net_change_gC for t in trees) / run.isolated.net_gC)
end
compare_trees.((dense, wide))
```

In the 5 × 5 reference run, each stand had 4,650 leaves. With the sun in the
west at 45° elevation, moving the neighbours farther away reduced both
losses. Percentages are per-tree means relative to the isolated tree.

| Spacing | Fewer photons absorbed | Lower net carbon uptake |
|---|---:|---:|
| 0.50 m | 9.43% | 3.49% |
| 1.00 m | 0.47% | 0.22% |

Why do the percentages differ? A sunlit leaf near photosynthetic
saturation can lose some light with little change in assimilation.
The model also solves leaf temperature and stomatal conductance. It
calculates net carbon exchange for each leaf before summing it per tree.

To find the shaded trees, read each row from west to east. This matrix
puts the northern row at the top. Each entry is a percentage.

```julia
shade = [100 * t.shade for t in dense.competition]
round.(reverse(permutedims(reshape(shade, side, side)); dims=1); digits=1)
```

The centre tree lost about 12% of its absorbed photons. Check the
calculation by summing photon flux density times leaf area. A straight
average across leaves would give a small leaf the same weight as a large one.

```julia
centre = dense.competition[(side^2 + 1) ÷ 2]
leaves = first(dense.frames).leaves
absorbed = sum(l.aPPFD * l.area_m2 for l in leaves if l.plant == centre.plant)
@assert absorbed ≈ centre.absorbed_umol_s
@assert centre.shade ≈ 1 - absorbed / dense.isolated.absorbed_umol_s
```

The grid has open edges and uses 2 mm pixels. Set `pixel_size_m=0.001`
to check the sensitivity to raster resolution. Use `hours=2` to see how
growth changes the next scene. The `competition` table always describes
the first hour. Later frames include growth feedback and separate carbon
accounts. These illustrative spacings and a fixed sun angle cannot
predict annual yield or an optimal planting density.

To benchmark on Apple silicon, load Metal as above. The first call
replays the measured light, sky fraction and width of every leaf with
the same weather. The second rebuilds the trees and includes radiation,
exchange and growth. Both compare CPU with GPU leaf exchange and keep
host transfers in the timings. The isolated control is outside the timer.

```julia
include(joinpath(pkgdir(AMAPSim), "benchmark", "rubi_plantation.jl"))
device = Metal.MetalBackend()
RubiPlantationBenchmark.exchanges(first(dense.frames), device)
RubiPlantationBenchmark.full_step(device; side)
```

## [When will the next pair of leaves appear?](@id rubi-thermal-time)

Try a year of potential growth at two air temperatures. Load
`coffee_carbon.jl` as [above](@ref rubi-carbon). The daily run only
computes architecture, so you can explore a season without solving
light interception or photosynthesis every hour.

```julia
profile = CoffeeCarbon.thermal_profile(; base_temperature_C=10., trunk=300.)
cool = CoffeeCarbon.run_days(fill(20., 365); profile...)
warm = CoffeeCarbon.run_days(fill(25., 365); profile...)
slower = CoffeeCarbon.run_days(fill(25., 365);
    CoffeeCarbon.thermal_profile(; primary=450., secondary=600.)...)

for run in (cool, warm, slower)
    d = last(run.days)
    @show d.thermal_time d.stage d.trunk d.primary d.secondary
end
```

The **phyllochron** is the thermal interval between successive visible
metamers on an active axis. In coffee, a metamer carries a pair of opposite
leaves. Count one internode per pair. The table counts all emitted internodes
of each type, summed over the tree, with the same random seed in each run.

| Air temperature | Thermal time (°C d) | Trunk | Primary branches | Secondary branches |
|---|---:|---:|---:|---:|
| 20 °C | 3,650 | 12 | 25 | 0 |
| 25 °C | 5,475 | 18 | 110 | 8 |
| 25 °C, slower branches | 5,475 | 18 | 56 | 0 |

At 25 °C, each day adds 15 °C d above the chosen base. The first trunk
metamer therefore appears after 20 days. At 20 °C it takes 30 days.
The third run changes only lateral phyllochrons. Fewer primary metamers
have formed by day 365, so fewer sites are available for secondary buds.
Zero here means no secondary internode has appeared yet.

### How the clock drives the plant

For each interval the PlantSimEngine model `ThermalDevelopment` takes
the mean air temperature `T` (°C) and duration in seconds. It adds
`max(0, T - base_temperature_C) × duration_seconds / 86400` degree-days.
Rubi produces eight potential trunk metamers per virtual stage. At the
illustrative 300 °C d per metamer, one stage takes 2,400 °C d. The
model supplies the change in stage through `development_increment`.
Dates of bud break, dormancy and organ survival still follow the
architectural rules.

By default the primary and secondary branches keep their relative
rhythms from the [Rubi profile](52-coffee-parameterization.md).
To specify phyllochrons explicitly, `thermal_profile` changes the
growth-unit frequency in memory for PA2 or PA3. Each unit contains
three tests, so 450 °C d per metamer gives `2400 / (3 × 450)` units
per stage. This mapping works because Rubi keeps each axis at a fixed
physiological age (PA). The leaf program (PA4) and source FPA stay intact.

To include light and carbon, supply hourly temperature and PAR together.
Both plants use the same thermal increment. Each keeps its own initial
stage and reserve.

```julia
stand = CoffeeCarbon.run_example(; profile..., temperature_C=(9., 25., 25., 10.),
    par=(400., 400., 400., 400.), reserves_gC=(0.50, 0.50))
[(f.thermal_time, f.ages, f.budgets[1].net_gC) for f in stand.frames]
```

The first and last hours add no thermal time. Leaves still exchange
carbon. The two middle hours add 1.25 °C d in total, a small fraction
of one phyllochron. Compare this with the accelerated clock used in
the [short carbon experiment](@ref rubi-carbon).

### Which parameters can we borrow from DynACof?

[Vézy et al. (2020), equation 27](https://doi.org/10.1016/j.envsoft.2019.104609)
use a daily canopy temperature threshold for reproductive development.
The [DynACof.jl coffee parameters](https://github.com/VEZY/DynACof.jl/blob/v1.0.0/src/parameters_struct.jl#L116)
set `MinTT` to 10 °C. Here we test this threshold on vegetative growth
using air temperature. Applying the threshold hourly can give a different
sum from applying it to the daily mean when the day crosses the threshold.

**To calibrate Rubi**, match temperatures to tagged axes and estimate
the slope of cumulative metamer count against accumulated degree-days
while each axis grows. The reciprocal is the phyllochron. Record the
delay before growth separately. [Rakočević and Matsunaga (2018)](https://doi.org/10.1093/aob/mcy042)
used 10.2 °C and the mean of daily air temperature extremes on adult
coffee trees. Compare estimates using the same base and sampling
interval. The [six Rubi harvests](50-coffee-architecture-review.md)
sampled different plants, already five months old at planting. These
simulations start at virtual age zero with synthetic temperatures.

## [How much carbon does an expanding blade need?](@id rubi-blade-cost)

Start with the same two trees as in the [short experiment](@ref rubi-carbon).
Give each 0.04 g C in reserve, then repeat with ample carbon. Keep the
accelerated clock for this comparison so that you can see several births
in four steps.

```julia
sun = CoffeeCarbon.LeafConstruction()
limited = CoffeeCarbon.run_example(; leaf_construction=sun)
funded = CoffeeCarbon.run_example(; leaf_construction=sun, reserves_gC=(10., 10.))

for run in (limited, funded)
    budget = first(run.frames).budgets[1]
    @show budget.expansion_demand_gC budget.expansion_gC budget.reserve_gC
end
```

In the first interval the young tree has no new organs. Its existing
leaves would need about **0.170 g C** to reach their potential size.
The reserve and photosynthesis together provide **0.073 g C**. Each
expanding blade therefore gains about 43% of its potential increase in
area. In the funded run every blade reaches its target. The two trees
share the sky and keep separate accounts.

### Follow the payment for one leaf

```julia
frame = first(limited.frames)
leaf = first(r for r in frame.leaf_growth if r.plant == 1)
@show leaf.organ_id leaf.opening_cm2 leaf.area_cm2 leaf.potential_cm2
@show leaf.dry_mass_increment_g leaf.emergence_gC leaf.expansion_gC
```

1. The initial canopy is opening stock. A new leaf must first pay for
   the smallest blade allowed by the Rubi profile. Its length is
   `12 × 0.35 × 0.80 = 3.36` cm, or about 5.01 cm² using the
   [Rubi allometry](50-coffee-architecture-review.md). The tree defers
   the birth if it cannot pay. The short experiment still charges
   0.010 g C for each new internode.
2. After births, each active leaf requests the difference between
   its potential area at this age and the area already paid for.
   The remaining reserve covers the same fraction of each request.
   A later carbon gain can fund the rest, even at the same developmental age.
3. AMAPSim converts the funded area back to blade length, adjusts the petiole
   and width, and then computes supporting wood and rebuilds the meshes.
   ArchimedLight uses those meshes at the next interval. Fallen leaves
   retain their historical area for wood growth and receive no more carbon.

Use the pair `(plant, organ_id)` to follow a leaf across frames. The
`leaf_growth` rows cover new leaves and requests for additional area.
`birth_gC` includes the first payment for each leaf and internode.
`construction_gC` adds `expansion_gC` to those birth payments.
Keep enough reserve for dark intervals. The example stops when respiration
would cause a negative balance.

### Choose measured traits

The **specific leaf area** (SLA) is one-sided blade area per unit of dry
mass. For a gain of `ΔA` cm², dry mass increases by `0.1 × ΔA / SLA`
grams when SLA is in m²/kg. Multiply by the carbon cost per gram of dry
matter. This calculation uses blade area estimated from length.
Light interception uses the triangle surface of the displayed organ.

[Cavatte et al. (2012), figures 1b and 3a](https://doi.org/10.1093/jxb/ers027)
measured SLA and estimated construction cost from leaf composition and
calorimetry on Catuaí Vermelho IAC 44. The first two rows below are
approximate readings from the bars for plants watered to field capacity.
The light treatments describe acclimation over time. Keep these parameters
fixed when hourly light changes.

| Scenario | SLA (m²/kg dry matter) | Construction (g glucose/g dry matter) | Cost (g C/m²) |
|---|---:|---:|---:|
| Catuaí, full sun (HH–FC), default | 10.9 | 1.34 | 49.2 |
| Catuaí, 15% sunlight (LL–FC) | 14.9 | 1.21 | 32.5 |
| Irrigated Rubi SLA with the Catuaí sun cost | 9.6 | 1.34 | 55.8 |

[Pérez-Molina (2018), table S1, pp. 51–52](https://locus.ufv.br/server/api/core/bitstreams/be1cdf4c-2e3c-433c-9aae-e91ee0bbc71c/content#page=60)
reports an SLA of 9.6 ± 0.16 m²/kg for irrigated Rubi at S3. This is
a whole-tree ratio. Using it for each expanding leaf and transferring
the Catuaí construction cost are two hypotheses to test. The reported
carbon fraction of 47.7% describes carbon retained in tissue.
The glucose-equivalent cost already includes growth respiration.
Multiplying that cost by a second respiration factor would charge it twice.

Compare the cost of a 10 cm blade, then run with the thermal clock.

```julia
shade = CoffeeCarbon.LeafConstruction(; sla_m2_kg=14.9, cost_gC_gDM=1.21 * 72 / 180)
rubi = CoffeeCarbon.LeafConstruction(; sla_m2_kg=9.6)
area_cm2 = CoffeeCarbon.Rubi.rubi_leaf_area_cm2(10.)
costs = [CoffeeCarbon.leaf_cost_gC(p, area_cm2) for p in (sun, shade, rubi)]

stand = CoffeeCarbon.run_example(; CoffeeCarbon.thermal_profile()...,
    leaf_construction=rubi, temperature_C=(9., 25.), par=(400., 400.))
[(f.thermal_time, f.budgets[1].expansion_gC) for f in stand.frames]
```

The factor `72 / 180` converts grams of glucose to grams of carbon.
The 10 cm blade costs about 0.174 g C using the sun treatment and
0.197 g C using the Rubi SLA. In the coupled run, the initially funded
canopy needs no additional area at 9 °C. At 25 °C the young tree spends
about 0.00077 g C on expansion in one hour.

For comparison, use the Caturra parameters from
[DynACof, table 1](https://doi.org/10.1016/j.envsoft.2019.104609).

```julia
area_m2 = area_cm2 / 10_000
dry_mass_g = 1000 * area_m2 / 10.97
structural_gC = dry_mass_g * 0.463
allocated_gC = structural_gC * 1.279
```

This gives 0.322 g of dry matter and 0.190 g C including growth
respiration. The fixed 0.005 g C per leaf in the original demonstration
remains available as a teaching control with `leaf_construction=nothing`.

## [What does an internode cost as it grows?](@id rubi-wood-cost)

A tree can spend carbon on wood without producing a single new internode.
Use the [same two trees](@ref rubi-carbon) and let both leaves and wood
draw from each tree's reserve.

```julia
wood = CoffeeCarbon.WoodConstruction()
trees = CoffeeCarbon.run_example(; leaf_construction=CoffeeCarbon.LeafConstruction(),
    wood_construction=wood)
frame = first(trees.frames)
b = frame.budgets[1]
segments = filter(r -> r.plant == 1, frame.wood_growth)
added_cm3 = sum(r.volume_cm3 - r.opening_volume_cm3 for r in segments)
@show b.new_internodes added_cm3 b.wood_expansion_gC b.leaf_expansion_gC
```

With the accelerated clock, the young tree has **zero new internodes**
in the first hour. Seven existing ones thicken. Their combined volume
increases by **0.0661 cm³**. Of the 0.0733 g C available, wood uses
0.0237 g C and blades use 0.0496 g C. These are demonstration results.
To isolate the wood response, omit `leaf_construction` and keep the
fixed fee for leaves.

### From diameter to carbon

Each internode is a truncated cone. Its basal diameter `B` equals the
previous tip diameter **on the same axis**. The first internode of a
branch starts with its own tip diameter `D`. For length `L` in cm the volume
in cm³ is `π L (B² + B D + D²) / 12`. Recompute the whole volume when a
diameter changes, including the adjoining internode's base.

```julia
segment = first(segments)
@show segment.organ_id segment.length_cm segment.base_cm segment.tip_cm
@show segment.dry_mass_increment_g segment.structural_gC segment.respiration_gC
@show CoffeeCarbon.wood_cost_gC(wood, 1.0)
```

| Trait | Starting value | Evidence and transfer to Rubi |
|---|---:|---|
| `density_g_cm3` | 0.608 g dry matter/cm³ | [Pereira et al. (2014), Table I](https://doi.org/10.1590/0104776020142003833) measured oven-dry mass per saturated volume in mature Mundo Novo stems. We use geometric volume as a proxy for saturated volume. |
| `carbon_fraction` | 0.4911 g C/g dry matter | [Marroquín Morales et al. (2024), Table 4](https://doi.org/10.29312/remexca.v15i2.3315) measured carbon in arabica trunk wood. We apply the same fraction to the whole internode, including young branches. |
| `growth_multiplier` | 1.20 | [DynACof.jl v1.0.0](https://github.com/VEZY/DynACof.jl/blob/v1.0.0/src/parameters_struct.jl#L160) uses this coefficient for [resprout wood](https://github.com/VEZY/DynACof.jl/blob/v1.0.0/src/coffee.jl#L68). Its transfer to growing Rubi internodes is a hypothesis. |

One additional cm³ gives 0.608 g dry matter, containing 0.299 g C.
The example adds 20% of that carbon for growth respiration, bringing
the total to **0.358 g C**. Set `growth_multiplier=1.0` to count only
structural carbon. Keep the traits fixed within each run.

### When carbon runs short

1. The existing wood is opening stock. A new internode prepays 0.03387 cm³
   instead of the fixed 0.010 g C fee. This common minimum comes from the
   smallest Rubi axis (2.2 cm long, 0.28 cm diameter) at the 25% light
   response floor. The prepaid length depends on the segment's actual
   diameters. Revisit this minimum if you change the FPA dimensions.
2. After births, the tree estimates the full demand of expanding blades
   and wood. Blades receive their proportional share. The pipe model then
   recalculates target diameters from the funded leaf areas, retaining the
   historical contribution of fallen leaves.
3. The remaining carbon pays for wood up to that revised target. One
   fraction of the remaining length and diameter increments applies to
   the whole tree, keeping joints continuous. The solver adjusts that
   fraction until the volume added fits the budget. The next light
   calculation sees the funded geometry. Deferred growth can resume at
   the same developmental age.

Track an internode by `(plant, organ_id)`. Its `emergence_gC` is already
in `birth_gC`. Its `expansion_gC` covers the additional volume only.
The sum equals `structural_gC + respiration_gC`. The two descriptions
refer to the same payment. The split between sinks is experimental.
A dark interval after reserve exhaustion stops the example because
there is no provision for carbon debt or protected overnight reserves.

### Check the standing mass against a harvest

Use the [20 gallery seeds at horizon 3](53-coffee-growth-and-geometry.md)
to check the conversion from geometry to mass separately from the
carbon budget. This includes all wood already present at the harvest.

```julia
stocks = map(CoffeeCarbon.Rubi.ENSEMBLE_SEEDS) do seed
    tree = CoffeeCarbon.Rubi.grow_coffee(3; seed).result
    CoffeeCarbon.wood_inventory(tree, wood)
end
mean_volume_cm3 = sum(s.volume_cm3 for s in stocks) / length(stocks)
mean_mass_g = sum(s.dry_mass_g for s in stocks) / length(stocks)
primary_mass_g = sum(s.primary_dry_mass_g for s in stocks) / length(stocks)
@show mean_volume_cm3 mean_mass_g primary_mass_g
```

The mean of 475.3 cm³ gives **289.0 g dry matter**. For irrigated Rubi at
the third harvest (352 days after planting), [Pérez-Molina (2018), Table S1](https://locus.ufv.br/server/api/core/bitstreams/be1cdf4c-2e3c-433c-9aae-e91ee0bbc71c/content#page=59)
reports **108.8 ± 8.95 g** of shoots per plant (mean ± SE, leaves weighed
separately). The model estimate is **2.66 times** that mean. The gallery
matches several organ counts at S3, yet its wood mass needs calibration.

Keeping the same lengths and only the primary diameters gives about
118.8 g. This diagnostic shows how strongly secondary growth affects
the result. Before fitting a respiration coefficient, measure lengths,
basal and tip diameters, fresh volume and dry mass by axis order and age.
Check the radial growth law and the density transfer separately. Changing
respiration alone cannot change the mass inferred from a given geometry.

### [Fit the primary branches separately](@id rubi-branch-fit)

[Compare the candidate curves](@ref rubi-calibration) before running
this experiment. On the same trees a refitted additive section law
and the diameter floor give very similar errors. Here we follow the
diameter floor through the carbon calculation.

How much wood does the model save if we change only the diameters of
primary branches (PA2)? Use the same seeds and the same wood density.
This comparison gives both trees their full potential dimensions.

```julia
fitted_wood = CoffeeCarbon.WoodConstruction(branch_diameter=:rubi_s3)
areas_cm2 = [0, 100, 162, 500, 1000, 2000]
@show CoffeeCarbon.rubi_branch_diameter_mm.(areas_cm2)

fitted_stocks = map(CoffeeCarbon.Rubi.ENSEMBLE_SEEDS) do seed
    tree = CoffeeCarbon.harvest_tree(fitted_wood; seed)
    CoffeeCarbon.wood_inventory(tree, fitted_wood)
end
@show sum(s.dry_mass_g for s in fitted_stocks) / length(fitted_stocks)
```

For supported leaf area `S` in cm², the total diameter in mm is
`max(1.45, 3.582806 * (S / 100)^0.2277475)`. The 1.45 mm floor replaces
the gallery's 4.5 mm initial diameter. We never add the initial section
again. The curve reaches 4 mm near 162 cm² and 6.05 mm at 1,000 cm².
The trunk and secondary branches retain the gallery law.

We fitted basal diameters from the first metamer of 237 primary branches
on ten irrigated Rubi trees in the S3 OPF reconstructions. We excluded
41 of 278 branches with a likely default diameter of 9 mm. We summed
leaf area over each branch and all its descendants. Among 14 branches
with two metamers the minimum was 1.45 mm and the median was 3.39 mm.
We chose the minimum as a starting hypothesis. The number of metamers
does not determine the diameter.

We minimized squared errors in diameter, giving each tree equal weight.
Refitting the two coefficients with one tree held out in turn gave an
RMSE of 0.55 mm, compared with 0.91 mm for the original thickening term
alone and 1.97 mm for the complete gallery law. This is an internal
comparison at S3. The starting diameter and model family were selected
with knowledge of these data.

Across the 20 simulated trees the median primary branch base changed
from 6.52 to 4.96 mm (observed median 5.00 mm). Mean standing wood mass
fell from 289.0 to **218.7 g** at unchanged density. Applying a relationship
between branch bases to successive internodes assumes a taper profile.
The harvest observations also omit the area of leaves already lost.
Test taper and trunk dimensions before inferring wood density from the
remaining mass difference.

To try this profile with a limited carbon supply, pass
`wood_construction=fitted_wood` to `CoffeeCarbon.run_example`. PA2 now
has the smallest cylinder at emergence. The common prepayment for **all**
new internodes drops to 0.01362 cm³ (3.3 cm × 25% at 1.45 mm diameter).
This can change which organs the plant can afford to produce.

## Two plants with overlapping source identifiers

`two_plant_growth.jl` places two independently growing plants in one
PlantSimEngine `CompositeModel` and one ArchimedLight scene. They receive
radiation from the shared scene while keeping separate carbon reserves,
construction histories and architecture RNG objects:

```julia
include(joinpath(example_dir, "two_plant_growth.jl"))

two_plants = TwoPlantGrowthExample.run_example(
    initial_reserves_gC=(0.01, 0.02),
    seed=7,
    geometry_seed=17,
)

[(execution=frame.execution, plants=frame.plants)
 for frame in two_plants.frames]
```

The scenario constructs two separate input seed MTGs with exactly overlapping
raw node identifiers. It retains these input trees unchanged in
`two_plants.source_topologies`. Copies are merged into the execution Scene;
those copies receive globally unique **current** MTG node IDs, as required by
the shared MTG and PlantSimEngine registry. This example does not support
colliding current node IDs inside one runtime forest.

Each execution copy carries its original identifier as `source_topology_id`.
As organs are born, `MultiPlantSceneProvider` extends each plant's source-local
identifier sequence independently. On removal, it releases the corresponding
node references and retains a scalar high-water mark for each plant, preventing
reuse without keeping detached organs alive. These provenance identifiers can
overlap between plants. Light ownership
uses the complete `SourceOwnerKey(source_instance_id, source_node_id)`, so an
equal source-local number in two different scene-instance namespaces identifies
two different organs. The provider maps each actual namespace to the exact
registered Plant root; raw source numbers are not runtime `ObjectId`s.

Each frame's leaf records expose all three relevant identifiers:

| Field | Meaning |
| --- | --- |
| `plant_id` | The registered Plant `ObjectId` whose subtree owns the leaf |
| `source_node_id` | Original or subsequently assigned source-local provenance ID |
| `runtime_node_id` | Current, globally unique MTG node ID in the execution Scene |

The `Many(..., within=Subtree())` carbon binding gathers each plant's own
leaves. Its initial reserve, positive and negative net exchanges, construction
charges and remaining reserve close the carbon equation separately. There is
no transfer between the plants' carbon accounts. The same explicit architecture
seed initializes distinct RNG objects, while geometry uses a separate named
stream for each plant.

To inspect an unfunded seed beside a funded neighbour, change only the reserve
selection:

```julia
mixed_reserves = TwoPlantGrowthExample.run_example(
    initial_reserves_gC=(0.01, 0.0),
)
```

The second seed has no leaves to assimilate carbon and cannot borrow its
neighbour's reserve. Each plant's organs are still financed or deferred
individually. This is a small synthetic seed projection; it is not a general
importer for a developed forest and its private simulation state.

## Deploy prepaid organs progressively

The default `expansion=nothing` preserves the earlier instantaneous-dimension
example. Enable an illustrative physical-time expansion law explicitly:

```julia
progressive = TwoPlantGrowthExample.run_example(
    initial_reserves_gC=(0.01, 0.02),
    expansion=(maturation_seconds=7200.0, birth_fraction=0.25),
)

last(progressive.frames).expansion
last(progressive.frames).plants
```

A realized organ starts at age zero at its actual creation endpoint, including
when a carbon deferral delayed its creation. It is not credited with the
preceding interval's duration or aged from its originally scheduled event.
Older organs advance by the explicit physical duration at subsequent accepted
endpoints, up to `maturation_seconds`.

The deployment fraction rises linearly from `birth_fraction` to one:

```math
f(t)=f_{birth}+(1-f_{birth})\min(t/T,1).
```

Each potential dimension is multiplied by `cbrt(f)`. For a uniformly scaled
leaf, each triangle's area therefore varies as `f^(2/3)`. A tapered stem
attached to a predecessor at a different expansion stage need not follow
that area ratio.
The fraction is an authored deployment
coordinate; it is not dry mass or tissue carbon inferred from a leaf mesh.
This isotropic rule is a kinematic prototype, not calibrated expansion
allometry.

COUP-2 still pays the **full construction demand at birth**. Expansion partitions
that prepaid construction-cost equivalent without withdrawing more reserve:

```math
C_{construction}=C_{deployed\ construction}+C_{unexpanded\ construction}.
```

Each `frame.expansion` record reports the organ and plant identities,
`age_seconds`, `fraction`, potential `target` dimensions, accepted `dimensions`,
and the prepaid, deployed and unexpanded construction-cost equivalents. With
expansion enabled, each plant record adds `deployed_construction_gC` and
`unexpanded_construction_gC`. They describe active organs; without abscission,
their sum equals its cumulative `construction_gC`. These are accounting
partitions of the earlier payment, not tissue-carbon pools or a new per-interval
allocation scheme. The ordinary
reserve-plus-construction carbon equation remains unchanged.

Accepted expanded status drives the next interval's leaf characteristic
dimension. The geometry provider applies these dimensions to a disposable
whole-plant botanical view **before** rebuilding attachment frames, so child
organs follow their expanded bearers. Native potential dimensions remain
unchanged, and expansion consumes no architecture RNG draws.

After an accepted batch changes any dimensions, the controller calls
`mark_environment_binding_dirty!` for the complete geometry backend.
ArchimedLight rebuilds the coordinated scene and bindings on the next interval,
even if no organ was born. The current interval's light results keep their
start-of-interval meaning. Expansion preserves the same complete owner keys,
source-local provenance and unique current runtime IDs described above.

## Remove terminal leaves at the end of their lifespan

Enable an illustrative physical lifespan independently or together with
progressive expansion:

```julia
turnover = TwoPlantGrowthExample.run_example(
    initial_reserves_gC=(0.01, 0.02),
    expansion=(maturation_seconds=7200.0, birth_fraction=0.25),
    abscission=(lifespan_seconds=7200.0,),
)

[(execution=frame.execution, removed=frame.abscission, plants=frame.plants)
 for frame in turnover.frames]
```

The default `abscission=nothing` disables this lifespan rule. With a lifespan
enabled, leaf age starts at zero at its actual realization endpoint. At later accepted
endpoints it advances by the explicit interval duration. This rule uses no
random draws and is independent of the virtual developmental coordinate.
The selected lifespan is a tutorial assumption, not a calibrated senescence
model or a resource-stress response.

A leaf present at interval start contributes its accepted physiology and carbon
exchange over that interval. If it reaches its lifespan at the endpoint, the
controller then removes it from the PlantSimEngine registry and botanical MTG.
Only terminal `Leaf` products are eligible: their bearer `Phytomer` remains,
marked with `AbscisedOrganSymbol=:Leaf` so a later architecture call recognizes
the absent product. This prototype does not remove axes, internodes or complete
subtrees.

The retained phytomer also carries a scalar `AbscisedLeafGeometry` snapshot.
During reconstruction it supplies a frame and length anchor, with dimensions
fixed at removal, so the remaining organs keep their attachment positions.
This anchor has no mesh or radiative surface and does not undergo further
expansion. It stores no reference to the removed leaf, its status or its mesh.

Each `frame.abscission` entry records the removal endpoint, organ and plant
identities, source-local and current runtime node IDs, physical age, and prepaid
construction-cost partition. The cumulative history contains numerical records
and identifiers, without references to removed MTG nodes. Previously recorded
physiology and interval histories remain historical observations; they are not
rewritten when an organ disappears. Deleted leaves leave the current model
objects, call targets, carbon gathers and source-provenance maps.

The construction payment remains cumulative after removal. There is no refund
or remobilization. Each plant's records distinguish the cost still associated
with active organs from the historical cost of abscised organs:

```math
C_{construction}=C_{active\ construction}+C_{abscised\ construction}.
```

The corresponding fields are `construction_gC`, `active_construction_gC` and
`abscised_construction_gC`. When expansion is also enabled,
`deployed_construction_gC` and `unexpanded_construction_gC` count only active
organs, so the complete partition is

```math
C_{construction}=C_{active\ deployed}+C_{active\ unexpanded}
                 +C_{abscised\ prepaid}.
```

These remain construction-cost equivalents. They neither measure tissue carbon
nor define a tissue-to-litter carbon flux, and they are not extra terms in the
ordinary reserve-plus-construction cash ledger. Both plants keep separate
accounts before and after removal.

An accepted removal invalidates the geometry environment. At the next interval,
the provider reconstructs the scene without the deleted leaves and ArchimedLight
refreshes its geometry, source-owner map and distributed light bindings. Thus
removed leaves neither shade the next interval nor receive its radiation or
physiology. The current interval's light results retain their start-of-interval
meaning. Source IDs are never reused, even after all references to a removed
botanical node have been released.

The maintained two-plant tests also stop new development, let every remaining
leaf reach its lifespan, and continue with an empty leaf canopy. The plants'
stems remain in the radiative scene while the leaf targets and carbon gathers
become empty; the plant accounts and architecture RNG remain consistent.

## Retain native output histories across birth and removal

`DynamicGrowthExample.run_example`, `TwoPlantGrowthExample.run_example` and
`FPAGrowthExample.run_example` accept PlantSimEngine's `outputs` selection.
Their default, `outputs=:none`, keeps the example's numeric interval records
without retaining additional native streams. Set `outputs=:all` to retain every
application's outputs, or request just the leaf carbon exchange:

```julia
using PlantSimEngine: Many, OutputRequest, collect_outputs

carbon_history = OutputRequest(
    Many(scale=:Leaf), :carbon_step_gC;
    name=:leaf_carbon_history,
    application=:leaf_carbon,
)

tracked = TwoPlantGrowthExample.run_example(
    outputs=carbon_history,
    expansion=(maturation_seconds=7200.0, birth_fraction=0.25),
    abscission=(lifespan_seconds=7200.0,),
)

carbon_rows = collect_outputs(
    tracked.simulation, :leaf_carbon_history; sink=nothing,
)
```

The `Many(scale=:Leaf)` request follows the dynamic leaf population, including
leaves created after the simulation starts. Each row identifies its application,
object and variable, with the accepted `value`, publication `timestep` and
forcing-row `datetime`. Here `timestep` matches the frame's `execution`; its
index is not a physical duration. `datetime` records the corresponding weather
row's date, not a separately inferred organ-birth or interval-end date.

A newborn leaf's first carbon sample comes from its first accepted physiology
interval after birth. Initializing its retained stream adds no pre-birth values
or placeholder zero samples. A leaf reaching its lifespan keeps the sample
from its final valid interval, then leaves the live targets. Earlier observations
remain available through `collect_outputs` after removal, with no later samples
for that leaf and no duplicate samples at a publication step.

The example also preserves `frames` for interval audits and visualization,
independently of the selected native streams and the current live objects:

```julia
leaf_history = [(; execution=frame.execution, leaf...)
    for frame in tracked.frames for leaf in frame.leaves]
```

These frame records carry the interval's light ownership, carbon accounts,
expansion and abscission context in addition to leaf values. Native retention
observes the same accepted computation: selecting it does not change the carbon
balances or consume architecture RNG draws.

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

The dynamic prototype closes a short carbon-to-creation loop for one plant or
two plants sharing a radiative scene, with optional progressive kinematic
expansion and terminal-leaf abscission. Removal of other organs or complete
subtrees, general forest import, incremental carbon payment during expansion,
non-leaf maintenance respiration, tissue-to-litter carbon transfer and
physiological calibration remain to be developed. See the
[architecture model](55-architecture-model.md) for intention and allocation
contracts, and [model replacement](56-model-replacement.md) for changing a
component while preserving the declared PlantSimEngine interfaces.
