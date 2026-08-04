# [Architecture topology](@id topology)

AMAPSim represents architecture as an ordinary MultiScaleTreeGraph. The initial
schema keeps the botanical hierarchy explicit:

```text
Scene / Plant / Axis / AnnualShoot / GrowthUnit / GrowthCycle / Zone / TestSite
                                                                    / Internode
                                                                    / Bud
```

[`AMAPSIM_MTG_SCALES`](@ref) assigns numerical scales zero through eight to
these levels. Symbols remain the semantic selector used by AMAPSim and
PlantSimEngine. All axes stay at the axis scale; a future lateral axis will
record the stable ID of its physical `TestSite` attachment rather than changing
its numerical scale.

## Initial graph

[`build_initial_topology`](@ref) creates the smallest complete architectural
state, including one realized internode and the main apical bud.

```@example topology
using AMAPSim

topology = build_initial_topology(
    stage=0,
    physiological_age=1,
    position=(0.0, 0.0, 0.0),
    internode_length=0.1,
    internode_width=0.01,
)

topology_signature(topology.scene)
```

Use [`add_initial_plant!`](@ref) to append another plant to the same scene. It
rejects duplicate plant indices and preserves monotonic graph IDs across the
shared topology.

The returned [`AMAPSimTopology`](@ref) contains direct handles to each seed
node, while `scene` is the MTG root. The realized internode is created through
PlantGeom and stores `Length`, `Width`, and `Thickness` attributes, but no mesh
is built at this stage.

The graph round-trips through `MultiScaleTreeGraph.write_mtg` and `read_mtg`.
[`topology_signature`](@ref) provides a stable structural comparison containing
node ID, parent ID, link, symbol, index, and scale. Geometry attributes and
developmental state are compared separately.

This schema does not settle AMAPSim's public time representation. `stage` is an
integer request attribute here, not a duration or calendar value.
