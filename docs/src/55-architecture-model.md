# [PlantSimEngine architecture model](@id architecture-model)

[`ArchitectureDevelopment`](@ref) is the first PlantSimEngine model contract for
AMAPSim. The ordinary uncoupled path runs once per `Plant` object and owns no
mutable simulation state. Each plant status instead contains:

- a required `development_increment`;
- its own typed [`BudEventQueue`](@ref);
- the current internal `development_time`;
- processed-event counters.

The increment is required because its physical meaning and its future mapping
to calendar or thermal time remain unresolved. [`build_model`](@ref) therefore
does not silently select a duration:

```@example architecture-model
using AMAPSim

topology = build_initial_topology()
model = build_model(topology; development_increment=0.25)

(model_type=typeof(model), nodes=length(topology_signature(topology.scene)))
```

Several plants can share the same scene while retaining independent queues and
increments:

```@example architecture-model
second = add_initial_plant!(topology.scene; plant_index=2, position=(1, 0, 0))
multi_model = build_model(
    [topology, second];
    development_increment=Dict(1 => 0.25, 2 => 0.5),
)

typeof(multi_model)
```

For coupled plants, request the scene-level [`ArchitectureCoordinator`](@ref):

```@example architecture-model
coupled_model = build_model(
    [topology, second];
    development_increment=Dict(1 => 0.25, 2 => 0.5),
    coordinate_plants=true,
)

typeof(coupled_model)
```

The coordinator does not merge the queues. It repeatedly selects the next due
event using `(time, legacy priority, plant node ID, local sequence)` and records
a normalized coordination trace on the scene status. Thus each plant retains
its own RNG and event identities while cross-plant observers see one globally
chronological order.

The increment may also be a function of the plant node. Additional
PlantSimEngine applications passed to `build_model` can produce the same
`development_increment` variable; the normal binding graph then schedules that
producer before architecture development. In coordinated mode, pass that
application's name as `development_increment_source` so the scene-level `Many`
binding and its ordering dependency are explicit.

The current model advances scheduling state and deliberately rejects botanical
event kinds that have not yet been implemented. The next vertical slice adds
unbranched apical-growth event handlers. Dynamic lifecycle regression tests
already verify that an MTG organ created through PlantGeom joins later
PlantSimEngine applications in the same outer step, and that registry removal
is mirrored in the MTG.
