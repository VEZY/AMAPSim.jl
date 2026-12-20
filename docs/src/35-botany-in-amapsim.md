# [Botany in AMAPSim](@id botany-in-amapsim)

AMAPSim does not begin with a mesh and make it look tree-like. It begins with
virtual buds, gives each bud a differentiation state and a future event, then
records the botanical entities produced by those events. Geometry is
reconstructed only after the topology and dimensions are known.

![The AMAPSim botanical pipeline from bud state and parameters to events, hierarchy, topology, geometry, and outputs.](assets/amapsim-botany-map.svg)

*Figure 4. How botanical concepts become AMAPSim data and processes. Original
vector artwork generated for this manual, with package boundaries checked
against the current AMAPSim.jl implementation.*

## Translation table

| Botanical concept | AMAPSim representation | Important boundary |
| --- | --- | --- |
| Meristem and bud | A `Bud` MTG node plus an [`ApicalBudState`](@ref AMAPSim.ApicalBudState) and scheduled [`BudEvent`](@ref AMAPSim.BudEvent) values | The state summarizes architectural potential; it does not simulate cells or molecular regulation |
| Physiological age | A [`VigorState`](@ref AMAPSim.VigorState) and a zero-based reference-age coordinate used to query parameter surfaces | Native definitions distinguish the axis's initial age, the meristem's current age, and each growth-unit snapshot; legacy-facing MTG attributes still use one ambiguous one-based label |
| Axis | An `Axis` MTG node with order, nature, state, physiological age, and bearer information | A native [`AxisCategory`](@ref) is assigned once at birth and is not inferred from scale or branching order |
| Annual shoot | An `AnnualShoot` hierarchy node | The historical name is retained, but the current virtual development coordinate does not by itself define a calendar year |
| Growth unit | A `GrowthUnit` node created at a new flush | One unit may contain one or more growth cycles |
| Preformed / neoformed parts | `Zone` nodes whose `ZoneKind` records `preformed` or `neoformed` | The distinction is created from parameterized developmental tests |
| Potential metamer position | A private typed developmental-site record | Failed and cycle-tail tests remain auditable without masquerading as botanical MTG nodes |
| Realized repeated unit | A `Phytomer` containing one product node whose symbol is declared by the active developmental program; the newest also bears the stable apical `Bud` | Existing and unresolved programs default to `:Internode`; canonical phytomere rank is contiguous and separate `Legacy*TestIndex` attributes retain the numerical developmental rank |
| Lateral branch | A new `Axis` attached directly to its bearer `Phytomer` | Stable bearer-phytomere, bearer-axis, and bearer-internode IDs preserve immediate, delayed, cycle-delayed, traumatic, and reiterative provenance |
| Shape | Length, diameter, phyllotaxy, insertion, sympody, and bending attributes reconstructed by PlantGeom | Topology can be simulated, inspected, and written without constructing meshes |

## The explicit hierarchy

AMAPSim stores architecture as a
[multiscale tree graph](https://doi.org/10.1006/jtbi.1997.0561) (MTG):

```text
Scene / Plant / Axis / [AnnualShoot / GrowthUnit / GrowthCycle / Zone] / Phytomer
                                                                      / Product (:Internode, :Leaf, ...)
                                                                      / Bud
```

The following executable example shows the smallest teaching topology. The
numbers are MTG scales, not biological ages or branching orders.

```@example botanical-mapping
using AMAPSim

topology = build_initial_topology(
    internode_length=3.0,
    internode_width=0.35,
)

[(symbol=row.symbol, scale=row.scale, link=row.link)
 for row in snapshot_table(topology)]
```

[`AMAPSIM_MTG_SCALES`](@ref AMAPSim.AMAPSIM_MTG_SCALES) assigns one
decomposition scale to each hierarchy level. MTG nodes also carry topological
links and attributes. This lets the same graph answer questions at several
scales without pretending that an internode and an axis are interchangeable.

## Why developmental tests are private

A geometric model could record only internodes that exist. AMAPSim additionally
records every numerical developmental test in a typed, plant-private ledger.
This preserves the positions over which mortality and branching laws were
evaluated, including failed and cycle-tail tests. It also separates “the fifth
potential position” from “the fourth visible phytomere” when one earlier test
failed, without exposing a non-botanical placeholder in the MTG.

The live counters owned by each apical-bud state are the single authority for
the next developmental decision and its numerical ranks. After the topology
mutation succeeds, AMAPSim copies that result into two derived views: an
immutable ledger row for each attempted position and aggregate count attributes
on the affected MTG scopes. Neither view is read back to advance the bud. This
ordering keeps a failed or cycle-tail attempt auditable without allowing an
output-oriented MTG field to compete with the event state.

The active apical bud is a stable process target. As its axis grows, the bud is
reparented under the latest realized `Phytomer` rather than replaced by an
unrelated process. A failed test or theoretical cycle tail creates no public
node and leaves the bud on its preceding botanical bearer. This mirrors
botanical continuity while allowing the event queue to retain a stable
identity.

## One apical event, step by step

When an apical event becomes due, the current implementation can:

1. start a new growth unit or cycle when required;
2. choose the preformed or neoformed zone;
3. plan the next numerical developmental test from the bud's live counters;
4. evaluate bud survival and whether a botanical product is realized;
5. create a `Phytomer` only for a realized outcome, then create the declared
   product through PlantSimEngine and assign its symbol-independent dimensions,
   phyllotaxy, insertion state, and provenance;
6. evaluate the appropriate immediate or delayed branching mechanisms;
7. advance or end the cycle, growth unit, bud, or axis;
8. schedule the next apical, dormancy, or pruning event;
9. append the immutable trace and developmental-site audit rows after the
   topology and event-state changes succeed.

Stochastic choices use an explicit random stream per plant. Markov branching
states retain the current category; semi-Markov states also retain a residence
stock. This is why two simulations with the same parameters and seed are
reproducible, while different seeds can express natural architectural
variability.

## Physiological age becomes a reference axis

The original AMAPSim model uses a finite **reference axis** to encode the
gradient of meristem differentiation. Parameter curves describe what a bud of
a given reference age can produce. [`VigorState`](@ref AMAPSim.VigorState)
stores the current reference age, the candidate age for a later growth unit,
and the remaining residence stock.

A transition can retain the current state or move toward a more differentiated
reference state. Reiteration is recorded separately because repeating an
architectural organization is not equivalent to silently making a meristem
physiologically younger.

For native plant definitions, keep four concepts explicit: the immutable axis
category, its immutable initial physiological age, the evolving current age of
the apical meristem, and the production-time age snapshot of each growth unit.
See [Axis categories and physiological age](@ref axis-categories) for the
authoring vocabulary and its compatibility boundary.

## Runtime scaffold versus developed internode

Parameterized initialization retains the historical truncated-node length and
diameter in one internal `Internode` marked `RuntimeScaffold=true`. It supports
process initialization and parameter provenance, but it is not a developed
internode and is not wrapped in a false `Phytomer`. Geometry reconstruction,
coordinate tables, and geometry manifests omit it. OPF retains the scaffold
node in the architectural topology but emits no mesh for it. The
parameter-free teaching constructor can instead create an ordinary botanical
seed `Phytomer` and internode.

## Topology first, geometry second

Botanical events create and annotate the MTG. PlantGeom then reconstructs
internode geometry from lengths, diameters, phyllotaxy, insertion modes,
sympodial transitions, plagiotropy, and bending attributes. Makie is optional
and only visualizes the reconstructed result.

This separation supports three distinct kinds of question:

- **topological:** Which phytomere bears this axis? How many growth units were
  produced? Which potential sites failed?
- **geometrical:** Where is each geometric product? What are its stored
  dimensions and orientation?
- **developmental:** Which bud event, physiological-age state, and stochastic
  draw produced the structure?

## Is a leaf a node?

Yes, when the program declares `organ_symbol = :Leaf`. A successful growth
event creates a phytomere and a child node whose MTG symbol is `:Leaf`.
You can select that node with `symbol(node) === :Leaf` before building any
geometry. The same rule applies to `:Flower`, `:Inflorescence` and `:Fruit`.

An inflorescence is a flowering shoot or group of flowers. In the
[Rauh example](rauh.md), **one inflorescence** has **one node**, even
though a single flower illustrates it. Changing the drawing leaves the
number of inflorescences unchanged. The original FPA alone does not
declare these botanical identities. See [how to name the products](@ref product-symbols)
and [inspect their MTG nodes](@ref inspecting-products).

Lifecycle, physiology, arrangement, multiplicity and growth laws each need
their own definitions and calibration. Roots, cambial tissues, and cellular meristems also
remain outside the current aerial architecture. Some legacy plugins addressed
functional or below-ground processes, but binary compatibility with those
plugins is outside this package. See [Supported and deferred features](@ref
supported-and-deferred) and [Legacy command-line and plugin boundaries](@ref
legacy-boundaries) for the authoritative scope.

## Where to go next

- [Parameters and legacy files](@ref parameters) explains how botanical rules
  are encoded in `.fpa` surfaces.
- [Development kernels](@ref development-kernels) and [Branching
  kernels](@ref branching-kernels) give the exact equations and draws.
- [Architecture topology](@ref topology) documents MTG construction and
  round-tripping.
- [PlantSimEngine architecture model](@ref architecture-model) explains
  scheduling, plant-local state, and coupling.
- [Geometry kernels](@ref geometry-kernels) documents the topology-to-shape
  step.
