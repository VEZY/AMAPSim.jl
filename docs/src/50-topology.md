# [Architecture topology](@id topology)

AMAPSim represents architecture as an ordinary MultiScaleTreeGraph. The initial
schema keeps the botanical hierarchy explicit:

!!! tip "New to the terminology?"
    Start with [Reading a plant](@ref botanical-concepts), then [Botany in
    AMAPSim](@ref botany-in-amapsim). This page assumes that internodes, growth
    units, axes, topology, and MTG nodes are already distinct concepts.

```text
Scene / Plant / Axis / [AnnualShoot / GrowthUnit / GrowthCycle / Zone] / Phytomer
                                                                      / Product (:Internode, :Leaf, ...)
                                                                      / Bud
```

[`AMAPSIM_MTG_SCALES`](@ref AMAPSim.AMAPSIM_MTG_SCALES) assigns
numerical scales zero through eight to these levels. `Phytomer` occupies scale
seven and its product organs scale eight. The active developmental program's
`organ_symbol` selects the product-node symbol, with `:Internode` as the
default for FPA input. Organ-specific models are assigned separately. Symbols
remain the semantic selector used by AMAPSim and PlantSimEngine. Every realized
`Phytomer` contains exactly one direct botanical product: that node has MTG
`index == 1` and the attribute `OrganIndex=1`. This product position is
independent of lateral arrangement. When present, `WhorlSlot` records which
lateral site produced the owning developmental axis and may be copied to its
product as provenance; it does not replace or modify `OrganIndex`. All axes stay
at the axis scale; a lateral axis is a direct child of its physical bearer
`Phytomer` and records stable IDs for the phytomere, bearer axis, and bearer
internode rather than changing its numerical scale. `AnnualShoot`, `GrowthUnit`,
`GrowthCycle`, and `Zone` are optional
containers: an imported canonical phytomere may skip levels that have no
botanical meaning for that species while retaining its stable symbol and
scale.

## [Inspect the products in a simulated tree](@id inspecting-products)

Run the [Rauh profile](@ref product-symbols) and count the actual MTG nodes.
The initial scaffold carries an internode symbol for initialization. We
exclude it by counting products attached to a phytomere.

```@example rauh-nodes
using AMAPSim
using MultiScaleTreeGraph: symbol, traverse
root = pkgdir(AMAPSim)
file = joinpath(root, "test", "fixtures", "native_originals", "mod_Rauh.fpa")
profile = joinpath(root, "examples", "organs", "rauh.toml")
tree = generate_plant(file; product_symbols=profile, stage=2, seed=1)
nodes = traverse(tree.topology.plant, identity)
products = [n for n in nodes if symbol(n) in (:Internode, :Leaf, :Inflorescence)
            && symbol(parent(n)) === :Phytomer]
counts = [(s, count(n -> symbol(n) === s, products)) for s in (:Internode, :Leaf, :Inflorescence)]
@assert last.(counts) == [136, 54, 5] # hide
counts
```

Pick one of the five inflorescences. The node already exists when we ask
PlantGeom to place its drawing.

```@example rauh-nodes
organ = first(n for n in products if symbol(n) === :Inflorescence)
build_geometry!(tree)
(symbol(organ), organ[:OrganKind], organ[:GeometryPrototype])
```

Here `:Inflorescence` is the MTG symbol used by PlantSimEngine.
`:inflorescence` describes the geometry owner and `:fleu101` selects
the drawing. In the historical MTG view the 136 stem elements and five
inflorescences contribute **141 elements**. The C++ writer skips the
54 leaves because their axes have `Nature = 2`. All 195 products are
present in the Julia tree.

```@example rauh-nodes
(length(geometry_table(tree)), only(summary_table(tree)).legacy_mtg_element_count)
```

The event history answers a different question. Here 66 leaves have
appeared since the start of the run and 54 are still on the plant.

```@example rauh-nodes
born = count(e -> e.organ_symbol === :Leaf, event_table(tree))
remaining = count(n -> symbol(n) === :Leaf, nodes)
(; born, remaining)
```

See [plant input and output](@ref plant-input-output) for the historical
counts and the native MTG and OPF files.

## Initial graph

[`build_initial_topology`](@ref) creates the smallest complete teaching seed,
including one botanical `Phytomer`, its internode, and the main apical bud. The
seed growth-unit hierarchy acts as the initial collar container; simulated
growth units are appended beside it by apical events.

```@example topology
using AMAPSim
using AMAPSim.Modeling: topology_signature

topology = build_initial_topology(
    stage=0,
    physiological_age=1,
    position=(0.0, 0.0, 0.0),
    internode_length=0.1,
    internode_width=0.01,
)

topology_signature(topology.scene)
```

Passing [`AMAPSimParameters`](@ref) uses its initial physiological age and
truncated internode dimensions directly. That parameter-derived internode is a
`RuntimeScaffold`, not a developed phytomere, so `topology.phytomer === nothing`:

```julia
parameters = read_parameters("my_species.fpa")
topology = build_initial_topology(parameters; position=(0.0, 0.0, 0.0))
```

Use [`add_initial_plant!`](@ref) to append another plant to the same scene. It
rejects duplicate plant indices and preserves monotonic graph IDs across the
shared topology. Its parameter-aware overload applies the same initialization
defaults to each plant while still allowing explicit per-plant overrides.

The returned [`AMAPSimTopology`](@ref) contains direct handles to each seed
node, while `scene` is the MTG root. Its `phytomer` handle is optional because
the runtime scaffold is deliberately not botanical. An ordinary internode is
created through PlantGeom and stores `Length`, `Width`, and `Thickness`
attributes, but no mesh is built at this stage.

Native axes store `AxisCategory` and `InitialPhysiologicalAge`; apical buds
store `CurrentPhysiologicalAge`; growth units retain the age at which they were
produced. Canonical Axis and Bud nodes do not carry the older scale-dependent
`PhysiologicalAge` alias; that name remains meaningful on GrowthUnit and
product nodes. See [Axis categories and physiological age](@ref axis-categories)
for the ownership and evolution rules.

The graph round-trips structurally through [`write_plant`](@ref) and
[`read_plant`](@ref).
Both use AMAPSim.jl schema v0.3. Each realized `Phytomer` carries
`Legacy*TestIndex` attributes for matching the numerical positions in C++.
`DevelopmentSiteCount` also includes failed and cycle-tail attempts. The
private runtime ledger stays in memory.

[`topology_signature`](@ref AMAPSim.topology_signature) provides a
structural comparison containing node ID, parent ID, link, symbol, index, and
scale. Those IDs are process-local: when a pruned or imported graph has sparse
IDs, the MTG writer projects references onto dense preorder IDs for
`InitializationBearerID`, all three `Bearer*ID` references, and `BendingAxisID`.
`SourceNodeID` and `EventID` retain their own provenance namespaces, and the
live graph is not mutated. Consequently, compare exact ID-bearing signatures
only when the source already has dense preorder IDs; otherwise compare the
ID-independent structure and scientific attributes separately.

PlantSimEngine selectors may target `Many(scale=:Phytomer)`. The selection
contains only realized botanical phytomeres: failed numerical tests, cycle
tails, and the parameter-derived runtime scaffold are absent by construction.

This schema does not settle AMAPSim's public time representation. `stage` is an
integer request attribute here, not a duration or calendar value.
