# [PlantSimEngine architecture model](@id architecture-model)

[`ArchitectureDevelopment`](@ref) is the PlantSimEngine model contract for
AMAPSim. The ordinary uncoupled path runs once per `Plant` object and owns no
mutable simulation state. Each plant status instead contains:

- a required `development_increment`;
- its own typed [`BudEventQueue`](@ref AMAPSim.BudEventQueue);
- the current internal `development_time`;
- processed-event counters.

When a parameter set is supplied, the status also owns an independent random
stream, a registry of
[`ApicalBudState`](@ref AMAPSim.ApicalBudState) values, and an event
trace. No
mutable botanical state is stored in the model object itself.

For parameterized plants, the `amapsim_organ_birth` process declares
the status fields needed when an internode, leaf or other product appears.
Inspect `Length`, `Width`, `Thickness`, `OrganIndex`, birth and emission
times, physiological age, and lateral provenance in the product status.
Zero in a bearer ID or whorl rank means that there is no lateral origin.
Read structural annotations such as insertion angles, phyllotaxy and
growth-unit indices on the MTG nodes. A graph attribute alone does not
declare a PlantSimEngine input.

The increment is required because it explicitly advances AMAPSim's legacy
virtual developmental coordinate. [`build_model`](@ref) does not silently
select a calendar or thermal duration:

```@example architecture-model
using AMAPSim
using AMAPSim.Modeling: topology_signature

topology = build_initial_topology()
model = build_model(topology; development_increment=0.25)

(model_type=typeof(model), nodes=length(topology_signature(topology.scene)))
```

Use [`advance_by!`](@ref) and [`advance_to!`](@ref) for validated one-execution
advancement. The latter is also the boundary used by [`generate_plant`](@ref):

```@example architecture-model
using PlantSimEngine

simulation = advance_by!(model, 0.5)
advance_to!(simulation, 1.25)

only(model_objects(model; scale=:Plant)).status.development_time
```

These values are developmental horizons, not physical-time quantities. A
coupled producer may map weather or another driver to
`development_increment`; that model owns the mapping and its unit.

## Demand before creating an organ

The executable `examples/growth_demand/run.jl` couples a deterministic
microplant to two replaceable PlantSimEngine models: one converts an explicit
duration in seconds to a developmental increment, and one quotes a construction
demand for each organ before it is created. This small branching example
explicitly declares lateral products as leaves and supplies separate masses
and costs for internodes and leaves:

```@example growth-demand
using AMAPSim
include(joinpath(pkgdir(AMAPSim), "examples", "growth_demand", "run.jl"))
result = GrowthDemandExample.run_demo(
    rate_per_second=1.0,
    duration_seconds=fill(1.0, 2),
    parameters=GrowthDemandExample.mixed_parameters(),
    organs=(
        Internode=(potential_dry_mass_g=0.02, construction_cost_gC_per_gDM=0.5),
        Leaf=(potential_dry_mass_g=0.01, construction_cost_gC_per_gDM=0.6),
    ),
)
(intentions=length(result.history), demand_gC=result.total_demand_gC,
 demand_by_organ_gC=result.demand_by_organ_gC,
 potential_event_seconds=result.potential_event_seconds)
```

These coefficients are illustrative, without calibration. One internode at
physical time 1 second requests `0.02 × 0.5 = 0.01` gC. Two leaves at 2 seconds
each request `0.01 × 0.6 = 0.006` gC, for a total of `0.022` gC. The history
retains each organ's identity, mass, cost and demand. Each organ symbol must have
an explicit configuration; an unconfigured symbol raises an error before the
batch is assigned to status.

This first example quotes demand and then grows normally. Enable the allocation
model below to fund or defer each organ. No dry mass is inferred from
FPA dimensions, and respiration is not calculated by this cost model.
The forcing rows use a fixed positive base duration. Different subdivisions
are compared in separate runs. `current_demand_gC` totals the current event's
organ demands and retains the last quote between calls; it is not a per-step
consumption flux. Sum the unique history records to inspect the total demand
quoted so far.

The composition declares `before_growth_calls` on the architecture application.
Just before a realized apical test creates its bearer phytomer and primary
organ, the application exposes one immutable [`GrowthIntent`](@ref) in its
transient `growth_intents` output and executes the declared model through a
hard call. The demand application reads this output through a compiled `One`
binding, with the same organ-based `AMAPSim.GROWTH_INTENT_CONTRACT`. The slot is
cleared afterward, including when the called model fails. Retained observations
must be copied. Use a direct binding at the same cadence: this transient slot
has no temporal history for interpolation, aggregation or previous-step inputs.

[`growth_intent_key`](@ref) uses the complete PlantSimEngine plant identity,
existing bud, event ID, organ symbol and local organ index. It needs no future
MTG organ ID. Multiple organ keys can share an event without merging their
demands. The example records each key once; re-evaluating it with unchanged
mass and cost does not add a second demand.

The current apical kernel creates one primary organ per event, at index 1;
`phytomer_rank` only locates its bearer on the axis. Organs on lateral axes
receive their own intentions when their growth events create them. Structural
containers, branch birth and initial runtime scaffolds are excluded. The
intention contains neither later branching decisions nor final dimensions.

The time producer and architecture consumer explicitly share
`AMAPSim.DEVELOPMENT_INCREMENT_CONTRACT`, enabled with
`development_increment_contract`. Omitting this option preserves existing
uncontracted drivers. Physical durations are explicit forcing values; the
runtime execution index remains distinct from seconds. The example's physical
event times use its constant rate and zero origin. This path uses per-plant
execution; the allocation extension below can defer each intended primary organ.

## Allocate each organ or defer it

Supply an explicit initial carbon reserve to enable the replaceable
`CarbonReserveAllocation` model. It funds each organ's whole quoted demand when
affordable, or retains that intention for a later execution. Refusing one organ
does not stop other existing buds from producing organs that can be funded.
New descendants still require their bearer organ to exist.

```@example growth-demand
using PlantSimEngine
limited = GrowthDemandExample.run_demo(
    rate_per_second=1.0,
    duration_seconds=fill(1.0, 3),
    parameters=GrowthDemandExample.mixed_parameters(),
    initial_reserve_gC=0.01,
    cumulative_carbon_supply_gC=[0.0, 0.0, 0.02],
    organs=(
        Internode=(potential_dry_mass_g=0.02, construction_cost_gC_per_gDM=0.5),
        Leaf=(potential_dry_mass_g=0.01, construction_cost_gC_per_gDM=0.6),
    ),
)
carbon = only(model_objects(limited.model; scale=:Plant)).status
(supplied_gC=0.01 + carbon.credited_carbon_supply_gC,
 spent_gC=carbon.spent_carbon_gC, remaining_gC=carbon.remaining_carbon_gC,
 organs_settled=length(carbon.allocation_history),
 refused_attempts=carbon.deferred_growth_count)
```

The initial `0.01` gC funds the internode. Both leaves wait at the second
execution; an explicit cumulative supply of `0.02` gC then funds them at the
third. The final balance is `0.03 = 0.022 + 0.008` gC. Supply is a cumulative
amount since the start, excluding the initial reserve; repeated calls within
one execution cannot credit it twice. The reserve updates at every execution,
including those without a growth event. These are illustrative inputs without a
photosynthesis, maintenance or respiration model.

The example composes the time producer, demand, allocation and architecture in
one `CompositeModel`. `before_growth_calls` obtains the demand, followed by the
optional `growth_allocation_call=One(...)`. This target returns exactly the
current organ's key, a boolean `realized`, and `allocated_gC`. A proposal never
debits the reserve. After the complete architecture event succeeds, the same
target settles `realized_growth_intents`; its unique ledger prevents a second
debit. The model checks conservation after each quote or settlement:

```math
C_{\mathrm{initial}} + C_{\mathrm{supplied}} =
C_{\mathrm{remaining}} + C_{\mathrm{spent}}.
```

An unfunded event stays in the canonical queue with its original identity. The
scheduler tries it at most once per outer execution, then moves on to other
buds. Canceled or pruned events lose their cached plans. The default rule uses
the event queue's priority and whole-organ funding; competing demands are not
yet optimized globally and organs receive no partial-size growth.

The architecture prepares and remembers the potential apical state once per
intention. Its draws are consumed once, even if that organ waits; retries reuse
the plan without new apical draws. The allocator uses no RNG. The abundant case
reproduces the historical topology, events, queue, bud states and random stream.
Under limitation, changing the order of actual creations can change subsequent
branching draws on the shared plant stream. Identical limited and abundant
stochastic trajectories are not guaranteed.

Scheduled `GrowthIntent.development_time` and MTG `BirthTime` retain their
original virtual developmental dates. The potential clock continues while an
organ waits, and resumed events can therefore appear out of date order in the
trace. `potential_event_seconds` maps those planned dates through the example's
constant rate. Use `deferred_growth_count` to count refused attempts, including
retries. The caller can inspect successive
outer executions to observe actual realization. A calendar-based scheduling
policy remains separate work.

A failure during actual materialization or settlement aborts that simulation:
partial topology changes cannot be automatically replayed. Both transient
intention slots are cleared, and further execution is rejected. This protects
against duplicate creation without claiming a general MTG rollback transaction.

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
event creates hierarchy nodes through PlantSimEngine, records its numerical
developmental attempt privately, and creates a `Phytomer` plus one product only
for a realized outcome. At child-axis initiation the model resolves
the [declared product](@ref product-symbols) using its initial physiological
age and the program's default `organ_symbol`. The growth event creates the
product and registers it with PlantSimEngine in one transaction. The same
stable bud is then reparented to that phytomere. The initial seed hierarchy
remains the collar/truncation container; the first event creates the first
simulated growth unit.

The current vertical slice supports deterministic and stochastic preformed and
neoformed cycles. It advances tests, creates the second zone on successful
neoformation entry, represents unrealized tests only in the private ledger,
closes cycles and growth units, updates vigor, schedules continuation, and
records one normalized trace row per processed event. The reference entry case
that ends a neoformed cycle without realizing a phytomere is represented
explicitly and leaves the bud on its preceding botanical bearer. Invalid
negative realized preformation counts are rejected before graph mutation. At a
growth-unit boundary, the
handler advances vigor and ends the axis without rescheduling when either its
initially parameterized maximum growth-unit count or maximum physiological age
has been reached. The axis and bud MTG states then become `"ended"`.

Each apical event maintains separate numerical-test and realized-phytomere
counts within the zone, growth unit, cycle, and axis. `DevelopmentSiteCount`
preserves failed and cycle-tail positions; `PhytomerCount` remains botanical.
The configured counting base and unit select the zero-based position passed to
the survival surface. A
failed survival draw ends the current growth unit, stops scheduling that bud,
and marks the axis and bud states `"dead"`; the trace distinguishes this path
with `mortality_position`, `mortality_death_position`, `survived`, and
`bud_died`. When a cycle closes and mortality uses developmental-test
positions, the handler records every remaining theoretical tail privately and
samples survival only through the first death. No false phytomere is created
and the bud is not moved by those unrealized tails.

A scalar seed creates independent plant streams by adding `plant_index - 1`.
A function or dictionary supplies explicit per-plant seeds instead. The seed,
RNG state, queues, and bud states remain private to each plant even when a
scene-level coordinator is used.

Immediate lateral production supports Markov and semi-Markov branching on
realized phytomeres. It applies the configured production window,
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
ends. It scans realized bearer phytomeres in the configured basal or apical order,
does not overwrite phytomeres that already produced an immediate branch, applies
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
or ends its unsprouted axis on the signed-law death sentinel. The
[zero-trial case](47-development-kernels.md#Initial-dormancy) with
probability one goes straight to the ordinary survival test.

When several cycles form a growth unit, a delayed scan may visit sites
from earlier cycles. A rank measured from either end of a cycle uses that
cycle’s own count of tests or realized phytomeres.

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

When a cross-plant model must observe or modify the scene between those events,
declare it as both an ordinary application and an explicit coordinator-owned
hard call:

```julia
modifier = ModelSpec(
    cross_plant_modifier;
    name=:cross_plant_modifier,
    on=One(scale=:Scene),
)
coupled_model = build_model(
    [topology, second];
    development_increment=0.25,
    applications=modifier,
    coordinate_plants=true,
    after_event_calls=(
        modify_scene=One(scale=:Scene, application=:cross_plant_modifier),
    ),
)
```

Each target named in `after_event_calls` is manual-call-only in the compiled
PlantSimEngine schedule. The coordinator invokes the targets in declaration
order after an event has updated its plant and the scene coordination trace,
then selects the next global event. The declared call names and their order are
fixed by the coordinator model, but a target may schedule a new plant event at
the current or a later developmental time. Scheduling before the most recently
processed global time is rejected before that event mutates the scene.

Ordinarily scheduled applications still observe architecture only at their
outer PlantSimEngine application boundary. `after_event_calls` is the explicit
exception for event-resolution coupling; it requires `coordinate_plants=true`
and a named tuple of PlantSimEngine call selectors. The scene status records
`after_event_call_count` in addition to `coordinated_events` and the exact
coordination trace.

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
