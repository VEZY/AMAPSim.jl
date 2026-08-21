# [Architecture topology](@id topology)

AMAPSim represents architecture as an ordinary MultiScaleTreeGraph. The initial
schema keeps the botanical hierarchy explicit:

!!! tip "New to the terminology?"
    Start with [Reading a plant](@ref botanical-concepts), then [Botany in
    AMAPSim](@ref botany-in-amapsim). This page assumes that internodes, growth
    units, axes, topology, and MTG nodes are already distinct concepts.

```text
Scene / Plant / Axis / AnnualShoot / GrowthUnit / GrowthCycle / Zone / TestSite
                                                                    / Internode
                                                                    / Bud
```

[`AMAPSIM_MTG_SCALES`](@ref AMAPSim.AMAPSIM_MTG_SCALES) assigns
numerical scales zero through eight to
these levels. Symbols remain the semantic selector used by AMAPSim and
PlantSimEngine. All axes stay at the axis scale; a future lateral axis will
record the stable ID of its physical `TestSite` attachment rather than changing
its numerical scale.

## Initial graph

[`build_initial_topology`](@ref) creates the smallest complete architectural
seed, including the initial truncated internode and the main apical bud. The
seed growth-unit hierarchy acts as the initial collar/truncation container;
simulated growth units are appended beside it by apical events.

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
truncated internode dimensions directly:

```julia
parameters = read_parameters("my_species.fpa")
topology = build_initial_topology(parameters; position=(0.0, 0.0, 0.0))
```

Use [`add_initial_plant!`](@ref) to append another plant to the same scene. It
rejects duplicate plant indices and preserves monotonic graph IDs across the
shared topology. Its parameter-aware overload applies the same initialization
defaults to each plant while still allowing explicit per-plant overrides.

The returned [`AMAPSimTopology`](@ref) contains direct handles to each seed
node, while `scene` is the MTG root. The realized internode is created through
PlantGeom and stores `Length`, `Width`, and `Thickness` attributes, but no mesh
is built at this stage.

Native axes store `AxisCategory` and `InitialPhysiologicalAge`; apical buds
store `CurrentPhysiologicalAge`; growth units retain the age at which they were
produced. The older scale-dependent `PhysiologicalAge` attribute remains as a
compatibility alias on axes and buds during migration. See [Axis categories
and physiological age](@ref axis-categories) for the ownership and evolution
rules.

The graph round-trips through `MultiScaleTreeGraph.write_mtg` and `read_mtg`.
[`topology_signature`](@ref AMAPSim.topology_signature) provides a
stable structural comparison containing
node ID, parent ID, link, symbol, index, and scale. Geometry attributes and
developmental state are compared separately.

This schema does not settle AMAPSim's public time representation. `stage` is an
integer request attribute here, not a duration or calendar value.
