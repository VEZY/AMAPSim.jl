# [PlantSimEngine architecture model](@id architecture-model)

[`ArchitectureDevelopment`](@ref) is the PlantSimEngine model contract for
AMAPSim. The ordinary uncoupled path runs once per `Plant` object and owns no
mutable simulation state. Each plant status instead contains:

- a required `development_increment`;
- its own typed [`BudEventQueue`](@ref);
- the current internal `development_time`;
- processed-event counters.

When a parameter set is supplied, the status also owns an independent random
stream, a registry of [`ApicalBudState`](@ref) values, and an event trace. No
mutable botanical state is stored in the model object itself.

The increment is required because its physical meaning and its future mapping
to calendar or thermal time remain unresolved. [`build_model`](@ref) therefore
does not silently select a duration:

```@example architecture-model
using AMAPSim

topology = build_initial_topology()
model = build_model(topology; development_increment=0.25)

(model_type=typeof(model), nodes=length(topology_signature(topology.scene)))
```

## Botanical initialization and apical events

Supply parsed parameters and a seed to opt into botanical initialization:

```julia
parameters = read_parameters("my_species.fpa")
topology = build_initial_topology(parameters)
model = build_model(
    topology;
    development_increment=0.25,
    parameters=parameters,
    seed=42,
)
```

This path initializes the main bud's legacy vigor residence state, derives its
growth-unit timing, and schedules the first `:apical_growth` event. Each due
event creates hierarchy nodes through PlantSimEngine, creates realized
internodes through PlantGeom, and reparents the same stable bud node to the new
test site. The initial seed hierarchy remains the collar/truncation container;
the first event creates the first simulated growth unit.

The current vertical slice supports deterministic and stochastic preformed and
neoformed cycles. It advances tests, creates the second zone on successful
neoformation entry, represents unrealized tests without an internode, closes
cycles and growth units, updates vigor, schedules continuation, and records one
normalized trace row per processed event. The reference entry case that ends a
neoformed cycle without creating a test site is represented explicitly and
leaves the bud on its preceding site. Invalid negative realized preformation
counts are rejected before graph mutation. At a growth-unit boundary, the
handler advances vigor and ends the axis without rescheduling when either its
initially parameterized maximum growth-unit count or maximum physiological age
has been reached. The axis and bud MTG states then become `"ended"`.

Each apical event also maintains completed test-site and realized-internode
counts within the growth unit, cycle, and axis. The configured counting base
and unit select the zero-based position passed to the survival surface. A
failed survival draw ends the current growth unit, stops scheduling that bud,
and marks the axis and bud states `"dead"`; the trace distinguishes this path
with `mortality_position`, `mortality_death_position`, `survived`, and
`bud_died`. When a cycle closes and mortality uses test-site positions, the
handler also creates every remaining theoretical test site as unrealized,
samples survival only through the first death, reparents the bud to the end of
the completed stack, and records the filled and sampled tail counts.

A scalar seed creates independent plant streams by adding `plant_index - 1`.
A function or dictionary supplies explicit per-plant seeds instead. The seed,
RNG state, queues, and bud states remain private to each plant even when a
scene-level coordinator is used.

Immediate lateral production supports Markov and semi-Markov
branching on realized internodes. It applies the configured production window,
advances one state per lateral-production type, and retains the semi-Markov
residence stock between positions. Both state forms restart at the first test
of the configured topology-counting unit; the Markov form also restarts when
its positional initial-probability surface changes. It computes the child
vigor and rhythm once per whorl, samples ordered axillary slots, and creates
each child as
`Axis → AnnualShoot → Bud` through PlantSimEngine. Child buds join the same
plant-private registry and queue, with their first development event scheduled
at the sampled rhythm and legacy priority `parent + 11`. That event evaluates
initial dormancy before any apical topology is created. Floating apical-window
cleanup removes immediate branches that have moved beyond the configured tip
distance, recursively unregisters their PlantSimEngine objects, cancels pending
bud events, and removes their bud states.

Ordinary delayed production runs the three-state Markov process when a growth unit
ends. It scans realized bearer sites in the configured basal or apical order,
does not overwrite sites that already produced an immediate branch, applies
the delayed type-specific vigor and rhythm laws, and creates and schedules the
resulting child whorls through the same PlantSimEngine lifecycle. Delayed
semi-Markov uses the same scan and carries its state-specific residence stock
between positions within that scan. Only its final categorical state persists
to a later growth unit, matching the local stock used by the reference.

The corresponding source-activated paths also cover cycle-delayed, traumatic,
and reiterative production. Every created child uses the same lifecycle,
private queue, and event-priority contract. Reiteration additionally persists
the source order needed by later geometry and pruning work. These modes are
tested as architecture behavior, but reference-fixture parity remains a
separate validation milestone. Each root or lateral bud first enters the
source's initial proleptic-dormancy process. Whole-growth-unit sleeps use the
legacy absolute delay, non-aging test sleeps are aggregated when the source
does so, and all other test sleeps remain separate queue events so vigor can
change at growth-unit timing boundaries. A sleeping bud is marked `"dormant"`
without creating apical topology; it returns to `"active"` when growth starts,
or ends its unsprouted axis if the fatal law is selected.

When an axis dies or reaches its configured limit, the model now schedules the
source-defined total or progressive pruning process on the same private queue.
Progressive events remove terminal growth units and their borne branches one at
a time; total pruning removes the complete axis. Both paths cancel descendant
events and mirror every removal through the PlantSimEngine lifecycle and MTG.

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

Unknown event kinds are rejected transactionally. Dynamic lifecycle regression
tests verify that organs created through PlantGeom join later PlantSimEngine
applications in the same outer step and that registry removal is mirrored in
the MTG. The apical regression additionally verifies hierarchy creation, bud
reparenting, continuation scheduling, trace output, the neoformed no-site
entry path, and private botanical state under coordinated multi-plant growth.
