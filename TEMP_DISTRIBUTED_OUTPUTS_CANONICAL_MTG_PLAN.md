# Temporary goal: distributed model outputs and a canonical botanical MTG

Status: active cross-package implementation goal, revised after the native-organ
design review of 2026-08-24. This file is temporary and should remain untracked
unless the user explicitly asks to commit it.

Last design and source audit: 2026-08-24.

This goal consolidates the discussions about ArchimedLight, PlantSimEngine,
PlantGeom, PlantBiophysics, AMAPSim, XPalm, and the VPalm architecture embedded
in XPalm. It deliberately separates verified current behavior, accepted design
decisions, unresolved botanical questions, and proposed APIs.

## Objective

Implement a generic, efficient mechanism through which a PlantSimEngine
application executed on one object can declare and assign outputs owned by
other objects. Use that mechanism first for:

1. one scene-scale ArchimedLight application writing light results into the
   statuses of simulated leaves and internodes;
2. ordinary leaf-scale PlantBiophysics models consuming those results through
   PlantSimEngine's normal dependency inference;
3. plant-scale XPalm allocation models writing allocation and reserve values to
   their destination organs; and
4. future whole-plant or scene models producing spatially distributed organ
   outputs without fake per-organ applications.

In parallel, migrate AMAPSim toward a clean, realized botanical MTG in which a
leaf is a real `Leaf` node and a phytomere is a real `Phytomer` node, while
preserving legacy AMAPSim developmental behavior in a private representation
and avoiding unsupported interpretations of historical FPA productions.

### Authoritative 2026-08-24 native-organ design change

This section supersedes the previous Task 13 strategy that first developed a
legacy-shaped structure and then materialized coffee leaves in an example-owned
post-processing pass. Do not continue extending that post-hoc materializer or
its production-specific validation in AMAPSim core.

The revised design keeps AMAPSim's existing developmental machinery. Each
developmental program that realizes botanical products declares the MTG symbol
of that product, in addition to its existing timing, probability, growth,
topology, and geometry parameters. The materialization path that currently
hard-codes `:Internode` must instead read the active program's declared
`organ_symbol` and create the same ordinary MultiScaleTreeGraph node through the
same PlantSimEngine lifecycle operation.

The product declaration has these invariants:

- `organ_symbol` is botanical identity only; it does not implicitly select a
  geometry, lifecycle, physiology model, arrangement, multiplicity, or growth
  law;
- the existing developmental event, realized `Phytomer`, MTG parent relation,
  attributes, status, random draws, and scheduling remain authoritative;
- surrounding developmental machinery such as an `Axis` or `Bud` is not renamed
  mechanically; the symbol applies to the realized botanical product node;
- `:Internode` is the compatibility default for existing programs unless a
  native definition or explicit import mapping declares another product;
- a mapped program may produce `:Leaf`, `:Flower`, `:Fruit`, `:Spine`, or another
  canonical symbol through the same node-creation path;
- a program with unresolved botanical meaning remains on the compatibility path
  rather than being guessed from numeric legacy attributes;
- a compound or segmented product needs an explicit subordinate developmental
  or sub-organ specification; a symbol alone must not collapse several
  historical products into one botanical organ.

This is a small materialization abstraction, not a second scheduler and not a
new Julia type hierarchy for organs. MultiScaleTreeGraph stores the node,
PlantSimEngine registers and schedules it, PlantGeom owns any declared geometry,
and downstream models select the resulting canonical symbol normally.

#### Reconciliation boundary for the current uncommitted Task 13 diff

Before further implementation, classify the existing uncommitted changes and
preserve them until that audit is recorded:

- retain the generic support for native `Leaf` nodes, PlantSimEngine lifecycle
  registration, Leaf-owned geometry, source ownership, organ-aware outputs,
  inactive-organ handling, light/physiology coupling, and relevant generic
  tests;
- adapt coffee dimensions, lifecycle, prototypes, fixtures, and documentation
  so they configure a developmental program whose `organ_symbol` is `:Leaf`;
- remove only after replacement and parity validation the post-simulation
  `_materialize_coffee_leaves!` path, the canonical validator's coffee-specific
  adapter rules, and output/secondary-growth dependencies on those rules;
- do not reset the checkout, delete `TEMP_*` files, or discard unrelated
  cross-package commits while performing this reconciliation.

#### Authoritative 2026-08-25 Task 13 performance acceptance

Rémi accepts the Task 13 candidate v3 and supersedes the earlier requirement
that its isolated micro-comparator reach strict parity with candidate A. The
following measured differences are accepted as bounded trade-offs:

- geometry construction: +653 allocations (+0.034%) and +3.67% allocated
  bytes;
- finalization: +6.27% median time versus A;
- complete pipeline: approximately 18.15% faster, approximately 1.03 million
  fewer allocations, and only +0.12% allocated bytes.

These v3 comparisons are directional and non-causal; they are not statistical
proof that the implementation change caused the observed differences. They are
nevertheless sufficient for the engineering acceptance decision. Do not modify
production code solely to recover micro-benchmark parity with A, and do not
start another optimization slice after the already-running read-only diagnostic
finishes. Record that diagnostic honestly, freeze the Task 13 source, and reopen
performance only if evidence reveals a real leak or a material regression in
the complete pipeline.

After the source freeze, the remaining blockers are, in order: reproducible
PlantSimEngine dependency provenance and pin/release availability; complete
validation on the frozen source; regeneration and verification of the coffee
record and documentation assets; and final documentation. Existing completed
evidence for any of these gates must be verified against the frozen source
rather than repeated merely because it predates this decision.

Execution performance is a hard requirement. The common execution path must
not acquire per-step selector resolution, ID copying, dictionary construction,
table materialization, or steady-state allocations. Any measurable regression
must be reported and justified; a material regression is not acceptable merely
to obtain a cleaner API.

## Relationship to existing AMAPSim plans and implemented work

This goal complements rather than replaces:

- `TEMP_IMPLEMENTATION_PLAN.md`, which records the legacy-to-Julia port and its
  release evidence;
- `TEMP_NATIVE_PLANT_API_PLAN.md`, which covers `AxisCategory`, explicit
  physiological ages, `Apply`, reusable templates, plant-instance and
  object-level model replacement, versioned TOML, heterogeneous scenes, and the
  Bonito editor; and
- `TEMP_COFFEE_DOCUMENTATION_EXAMPLE_GOAL.md`, which records the botanical and
  visual design of the coffee example.

At creation of this goal, AMAPSim already has committed native-authoring,
landing-page, coffee-tutorial, light-coupling, photosynthesis, and allocation
slices. Reinspect their current implementation and tests rather than redoing
them. This goal changes their topology and coupling foundations and must migrate
them without losing their existing user-facing behavior.

In particular, preserve these already accepted contracts:

- an axis receives one stable `AxisCategory` and initial physiological age;
- current meristem physiological age and status may evolve independently;
- named `Apply` applications lower to PlantSimEngine rather than creating a
  second runtime;
- model replacement remains available at template, plant-instance, and
  individual-object configuration scopes;
- arbitrary live application-graph mutation is not disguised as a simple
  `set_model!` operation;
- one scene can contain plants from different templates with independent models
  and states;
- TOML is the safe native exchange format and FPA remains import-only; and
- the existing Bonito landing page and tutorials should be updated, not replaced
  by competing parallel documentation.

## Required working discipline

- Reinspect the active branch, exact commit, dependency graph, Julia version,
  dirty worktree, and existing worktrees in every repository before changing
  it. Recorded revisions in this file are evidence from 2026-08-22, not a
  substitute for a fresh audit.
- Preserve unrelated work. Never stage or commit an entire dirty worktree
  indiscriminately.
- Do not create a new worktree unless the user explicitly asks for one.
- Create a dedicated feature branch before a substantial runtime, schema, or
  cross-package API change when the current branch is not already dedicated to
  that work. Do not switch a dirty checkout carrying unrelated changes; resolve
  its ownership first.
- Prefer one branch per affected repository. Suggested branch purposes are
  `distributed-output-targets` for PlantSimEngine,
  `source-object-identity` for PlantGeom/ArchimedLight integration, and
  `canonical-botanical-mtg` for AMAPSim. Exact names may follow repository
  conventions.
- Use Kaimon for every Julia process, experiment, package operation, test run,
  benchmark, and documentation build.
- Work in small, independently testable slices and commit regularly. Make a
  focused commit after each completed task or coherent subtask below.
- Before every commit, inspect the staged diff and run the smallest relevant
  tests and performance checks. Do not combine unrelated packages or concerns
  in one commit.
- Update public documentation with each public API change, or in the immediately
  following documentation commit. A public API task is incomplete while its
  documentation is absent.
- Keep this temporary goal file untracked while implementing unless the user
  explicitly requests otherwise.
- Never report a timeout, interrupted run, local edit, pending CI job, or
  unreviewed benchmark as a success.

## Verified current behavior

### PlantSimEngine identity and `Many`

- A `Many` binding is ordered by PlantSimEngine `ObjectId`, not by botanical or
  MTG traversal order.
- A newly created monotonic ID can be appended as a lifecycle optimization. A
  non-monotonic insertion can trigger a sorted reconstruction, so position must
  never acquire botanical meaning.
- `CompiledModelInputBinding` already holds an aligned `source_ids` vector and
  `RefVector` or `ObjectRefVector` carrier. The compiler therefore knows the
  identity of every value, but the ordinary model kernel receives only the
  carrier.
- `from_status=true` supplies live references but bypasses normal producer
  inference. Directly mutating these references does not make the application a
  declared writer for diagnostics, scheduling, or output retention.
- Current writer ownership and output retention assume that outputs belong to
  the objects on which the application itself runs.
- `CallTargets` describes actual called model applications and carries much more
  state than an output destination. Its internal selector and lifecycle
  machinery may be reused, but fake leaf or internode callees must not be
  introduced merely to publish light results.

Relevant source areas include:

- `PlantSimEngine/src/composite_model/selectors.jl`;
- `PlantSimEngine/src/composite_model/compilation.jl`;
- `PlantSimEngine/src/composite_model/RefVector.jl`; and
- `PlantSimEngine/src/composite_model/runtime_outputs.jl`.

### XPalm

The current XPalm allocation workflow uses aligned `Many` carriers for organ
demand, allocation, and reserves and mutates output carriers through
`from_status=true`. It does not currently pass a separate ID variable to the
allocation model. It works because the relevant selectors and compiled ordering
are aligned, not because position is a public identity contract.

Relevant source areas include:

- `XPalm/src/model_definition.jl`; and
- `XPalm/src/plant/carbon_allocation/carbon_allocation.jl`.

### AMAPSim legacy and current Julia topology

- The current Julia schema reserves distinct Scene, Plant, Axis, modular,
  `TestSite`, and organ scales, and already recognizes the `Leaf` symbol.
- Current development materialization nevertheless creates `Internode` nodes
  below `TestSite`; pseudo-foliar immediate organs are not yet exposed as
  canonical `Leaf` nodes.
- A legacy `TestSite` is a developmental test, not a phytomere. Both C++ and
  Julia can retain a test when no internode is realized, and Julia also creates
  cycle-tail sites. Renaming every `TestSite` to `Phytomer` would be
  botanically false.
- Legacy `Nature == 2` means `SimpleImmediateOrgan`, is not ramified, and is
  commonly rendered or counted as foliar. However, the legacy engine permits a
  nature-2 production with more than one internode. Therefore, one historical
  nature-2 internode cannot be converted universally into one leaf.
- The current coffee example is a narrower validated case: its nature-2 foliar
  productions are non-ramified and constrained to at most one internode.
- `PlantGeom.emit_phytomer!` currently emits an internode and a leaf but does
  not create an explicit `Phytomer` node. Do not rely on its name as evidence of
  a canonical phytomere topology.

Relevant source areas include:

- `AMAPSim.jl/src/topology/schema.jl`;
- `AMAPSim.jl/src/models/architecture_development.jl`;
- `thevitisnew/src/VitisModels/AmapSimMod/BrancAMAP.cpp`;
- `thevitisnew/src/VitisModels/AmapSimMod/GrowthEngineAMAP.cpp`;
- `thevitisnew/src/VitisModels/AmapSimMod/Include/BrancAMAP.h`;
- `thevitisnew/src/VitisPlugins/OutputMtgAmapsim/MtgAmapsimFormat.cpp`; and
- `thevitisnew/src/VitisPlugins/OutputForestry/OutputForestry.cpp`.

### VPalm topology embedded in XPalm

VPalm already distinguishes `Phytomer`, `Internode`, `Leaf`, `Petiole`,
`Rachis`, `Leaflet`, `PetioleSegment`, and `RachisSegment`. Its current tree
places the leaf below the internode, and some geometric scale relationships
should not be copied blindly into a canonical schema. Nevertheless, its
botanical decomposition is the required future interoperability case.

Relevant source areas include:

- `XPalm/src/vpalm/architecture/mtg_skeleton.jl`; and
- `XPalm/src/vpalm/instance/petiole.jl`, `rachis.jl`, and `leaflets.jl`.

## Accepted design decisions

### Ordinary PlantBiophysics coupling

PlantBiophysics photosynthesis, energy-balance, conductance, and related models
remain ordinary PlantSimEngine models applied to `Leaf`. No special adapter or
per-leaf light-copying model should be introduced.

ArchimedLight is one scene-scale application. It writes declared outputs such
as `Ri_PAR_f`, `Ra_PAR_f`, or `sky_fraction` into organ statuses. Once writer
ownership is declared, PlantSimEngine must infer and schedule leaf-scale
PlantBiophysics consumers normally. `from_status=true` plus a manual `after=`
may be used only as a short-lived prototype, never as the final public design.

Light results localized on an organ are organ status variables, not a
PlantSimEngine environment requiring `commit_environment!`.

### Two complementary PlantSimEngine concepts

Identity-aware inputs and cross-object outputs solve related but distinct
problems:

1. An identity-aware `Many` view, provisionally called `BoundMany`, exposes the
   `ObjectId` values already held by the compiled input binding.
2. A compiled distributed-output declaration makes another object the owner of
   a model output and integrates that ownership with scheduling, diagnostics,
   lifecycle, and output retention.

A parallel user-specified `Many` of IDs is not the target design. It duplicates
compiler knowledge, allows selectors to diverge, and treats identity as a
physiological variable.

### Proposed naming

Use explicit output-oriented names rather than the generic `write!`:

- `outputs_to` for the `ModelSpec` declaration;
- `OutputTo` for one declared destination group;
- `OutputTargets` for the compiled runtime view;
- `output_targets(context, name)` for runtime access; and
- `assign_outputs!` for validated, ID-keyed bulk assignment.

These names remain provisional until a focused API prototype and performance
comparison are reviewed. Avoid `publish!` if it conflicts with PlantSimEngine's
existing meaning of publishing accepted output streams.

### Scientific ownership of variables

- PlantGeom owns canonical source geometry and surface-area variables.
- ArchimedLight owns light-interception and absorption results.
- If ArchimedLight returns a surface measured from its radiative mesh, give it
  a distinct name such as `radiative_mesh_area` or `projected_area`, unless the
  workflow explicitly declares it as the canonical area producer.
- PlantBiophysics consumes the declared leaf variables and owns its own
  physiological outputs.
- PlantSimEngine owns execution, dependency inference, destination bindings,
  lifecycle refresh, diagnostics, and output retention; it must remain unaware
  of MTG and radiative-transfer semantics.

### Canonical botanical topology

The target ontology is:

```text
Scene
└── Plant
    └── Axis
        └── [AnnualShoot / GrowthUnit / GrowthCycle / Zone, when useful]
            └── Phytomer
                ├── Internode
                ├── Leaf
                │   ├── Petiole
                │   ├── Rachis
                │   └── Leaflet
                ├── Bud
                ├── Flower
                └── Fruit
```

`AnnualShoot`, `GrowthUnit`, `GrowthCycle`, and `Zone` remain optional botanical
or developmental levels. They must not be imposed on species for which they do
not make sense.

`Leaf` is the stable physiological organ. A simple leaf may carry geometry
directly. A compound leaf may contain `Petiole`, `Rachis`, `Leaflet`, and other
botanically meaningful sub-organs. Numerical segments are optional geometric or
biomechanical discretizations and are not automatically PlantSimEngine objects.

`AxisCategory`, initial physiological age, current meristem physiological age,
trunk/primary/secondary roles, and active/dormant/dead/aborted states remain
properties or states, not topology scales.

### Legacy normalization boundary

- FPA remains import-only. Do not add an FPA writer or promise legacy
  round-trip compatibility.
- Legacy developmental tests, including unrealized tests and cycle-tail
  records, belong in a private typed developmental ledger.
- A realized botanical structure may link back to its developmental record,
  but a numerical test is not automatically a public `Phytomer` node.
- If a model explicitly represents an initiated but aborted primordium, that
  botanical object may be materialized with an explicit status. The existence
  of a legacy test alone is insufficient evidence for doing so.
- Convert one nature-2 production to one `Leaf` only when the production or its
  import profile is known to be foliar. Never convert each nature-2 internode
  independently to a leaf.
- Preserve provenance such as source format, source production or node ID, and
  mapping decisions without exposing legacy conventions as native API concepts.

### Compatibility with the native authoring API

The canonical topology and distributed-output work must remain expressible
through the existing native authoring layer:

- `Apply` must forward any generic PlantSimEngine distributed-output
  declaration instead of reimplementing it in AMAPSim;
- plant templates and instances must be able to select different physiology,
  allocation, orientation, or biomechanics applications while sharing the same
  canonical botanical vocabulary;
- object- and instance-level overrides must continue to target stable named
  applications after topology migration;
- the native TOML schema must serialize only registry-backed output-target and
  selector declarations, never Julia code;
- schema migrations must preserve or explicitly transform stable application
  names, category identifiers, physiological-age fields, and source
  provenance; and
- the Bonito editor must manipulate validated definitions transactionally and
  distinguish template defaults from plant and object overrides.

## Package responsibilities and dependency boundaries

| Package | Responsibility in this goal |
| --- | --- |
| PlantSimEngine | Generic identity-aware bindings, distributed output ownership, scheduling, lifecycle, diagnostics, output retention, and fast assignment. No MTG or light semantics. |
| MultiScaleTreeGraph | Generic topology representation and only the reusable scale/schema primitives proven necessary. No AMAPSim-specific normalization. |
| PlantGeom | Geometry construction, units at scene boundaries, and opaque source-owner keys on geometric objects. No dependency on PlantBiophysics or ArchimedLight result semantics. |
| ArchimedLight | Scene-scale radiative calculation, identified component/organ result tables, variable-specific aggregation, and a PlantSimEngine extension using distributed outputs. |
| PlantBiophysics | Existing leaf-scale PlantSimEngine models and integration validation. It must not learn AMAPSim or ArchimedLight topology conventions. |
| AMAPSim | Botanical schema, development, FPA interpretation, canonical topology materialization, and provenance-preserving legacy normalization. |
| XPalm/VPalm | Downstream validation, migration of allocation outputs, and a compound-leaf topology interoperability case. |

Avoid dependency cycles. When PlantGeom core must remain PlantSimEngine-agnostic,
store an opaque source-owner key and resolve it to `ObjectId` in the relevant
package extension.

## Performance contract

### Baselines

Before implementation, record on the same machine and Julia version:

- compilation time and allocations for representative PlantSimEngine models
  with `One`, `Many`, lifecycle, and output retention;
- steady-state execution time and allocations for ordinary local outputs;
- sequential iteration over current `RefVector` and heterogeneous
  `ObjectRefVector` carriers;
- lifecycle insertion and removal for one organ and a batch of organs;
- a representative ArchimedLight scene calculation and result attachment;
- the current XPalm allocation kernel and an appropriate full-cycle or bounded
  scenario; and
- the relevant AMAPSim growth and geometry scenarios.

Store benchmark code and machine/environment metadata. Do not compare numbers
from different environments as if they were a regression test.

### Default budgets

- Models that do not use distributed outputs must have no statistically
  meaningful steady-state slowdown and no new steady-state allocations.
- Sequential `Many` iteration through an identity-aware wrapper must remain
  equivalent to the current carrier within benchmark noise. Investigate any
  median slowdown above 2%.
- Distributed-output execution after mappings are compiled should introduce no
  per-timestep selector resolution, ID-vector copy, hash-map construction, or
  table allocation.
- A representative end-to-end scenario should remain within 2% when practical
  and must not regress by more than 5% without explicit user review and a
  documented scientific or architectural justification.
- Lifecycle refresh may rebuild target indexes because topology changed, but
  that cost must occur only at the lifecycle barrier, be measured separately,
  and remain proportional to the affected binding rather than the entire scene
  whenever possible.
- `outputs=:none` must not pay for output-history retention.

These are initial engineering gates, not permission to accept a 2% or 5%
regression automatically. First investigate and remove the regression.

### Required fast paths

- Reuse compiler-owned `source_ids`; do not copy or independently resolve them
  in every model call.
- Keep columns concrete and type-stable.
- Build ID-to-position indexes and result-row permutations at compilation or a
  lifecycle barrier, then reuse them.
- Provide a fast path for results whose stable IDs and row order were already
  validated. Invalidate that plan when destination membership changes.
- Keep a checked path for arbitrary Tables.jl-compatible results, but do not
  force a `DataFrame` or row iterator into the hot path.
- Validate unknown, missing, and duplicate IDs before mutating destination
  statuses where possible, without imposing a full copy of all result columns.
- Benchmark both sequential bulk assignment and sparse/random ID assignment.

## Indicative PlantSimEngine API

The following sketch communicates the intended responsibilities. Exact syntax
must be prototyped and benchmarked before stabilization.

```julia
ModelSpec(
    ArchimedLightModel(...);
    name=:archimed_light,
    on=One(scale=:Scene),
    outputs_to=(
        organs=OutputTo(
            Many(
                scale=(:Leaf, :Internode),
                within=SceneScope(),
            ),
            vars=(
                :Ri_PAR_f,
                :Ra_PAR_f,
                :sky_fraction,
            ),
        ),
    ),
)
```

```julia
targets = output_targets(context, :organs)
assign_outputs!(targets, light_results; id=:object_id)
```

Conceptually, `OutputTargets` contains:

```text
destination_ids::Vector{ObjectId}
id_to_position::compiled index
columns::concrete NamedTuple of RefVector-compatible carriers
lifecycle generation or invalidation token
```

The compiler should eventually be able to represent ordinary local outputs as
implicit output bindings to `Self()`. This unification is desirable only if it
does not enlarge the first implementation unnecessarily or regress the common
local-output path.

## Identity and aggregation contract

Keep the following identities distinct:

```text
(source_topology_id, source_node_id)
                │
                ├── one source object may generate many scene elements
                ▼
         PlantGeom scene-element IDs
                │
                ├── ArchimedLight computes component results
                ▼
       owner key and aggregation policy
                │
                ▼
      PlantSimEngine destination ObjectId
```

Raw MTG node IDs are insufficient in a scene assembled from several source
topologies because IDs may collide. PlantGeom should preserve an opaque,
composite source-owner identity. A PlantSimEngine extension should compile its
mapping to destination `ObjectId` once and refresh it after relevant lifecycle
changes.

Aggregation is variable-specific:

- sum genuinely extensive quantities;
- use area-weighted aggregation only for variables for which that operation is
  scientifically defined;
- retain component-level outputs when no valid organ-level reduction exists;
- never infer a reducer only from a Julia numeric type; and
- record the target scale and aggregation rule in the model/result schema.

For a compound leaf, geometry may exist on leaflets or numerical segments while
photosynthesis runs on `Leaf`. Aggregate radiative results to the leaf before
assigning its outputs. If a future model explicitly runs at `Leaflet`, register
and target leaflets instead of redesigning the topology.

## Implementation tasks

### Task 0 — Establish clean baselines and branches

- [ ] Record exact branches, commits, Julia versions, resolved local
      dependencies, dirty files, and existing worktrees for every affected
      repository.
- [ ] Identify which current changes belong to this goal and which belong to
      other work.
- [ ] Establish the functional and performance baselines listed above through
      Kaimon.
- [ ] Record benchmark commands, warm-up method, sample counts, CPU information,
      output-retention policy, and raw results.
- [ ] Create dedicated feature branches where substantial changes are needed,
      without moving unrelated dirty work or creating a new worktree.
- [ ] Add or update an untracked implementation log that records validations,
      regressions, decisions, and commit SHAs.

Acceptance:

- Baseline tests and benchmarks are reproducible.
- Existing failures or noisy measurements are recorded honestly.
- Every modified repository has an explicit branch and ownership decision.

Commit checkpoint: no code commit is required for a purely local baseline. If
reusable benchmark infrastructure is added, commit it separately, for example
`benchmark: establish distributed-output baselines`.

### Task 1 — Specify output ownership and identity semantics

- [ ] Write a short PlantSimEngine design record defining execution targets,
      output destinations, writer ownership, identity, coverage, collisions,
      scheduling, retention, and lifecycle behavior.
- [ ] Compare `BoundMany`, a context-only ID accessor, and an unchanged
      `RefVector` using small API and dispatch prototypes.
- [ ] Confirm the public names for `outputs_to`, `OutputTo`, `OutputTargets`,
      `output_targets`, and `assign_outputs!`.
- [ ] Decide whether destination variables must already exist in status, are
      initialized from the output schema, or support both modes explicitly.
- [ ] Define `coverage=:exact` and any justified subset behavior, including the
      treatment of missing, abscised, non-geometrized, and filtered organs.
- [ ] Define duplicate-writer errors and keep reductions between independent
      writers out of scope unless separately designed.

Acceptance:

- The design can express a scene writer, a plant writer, and an ordinary local
  writer without fake applications.
- A model author never has to declare a second selector solely to obtain IDs.
- The proposed common path has a credible allocation-free implementation.

Suggested commit: `docs: define distributed output ownership`.

### Task 2 — Add an identity-aware compiled `Many` view

- [ ] Implement the smallest identity-aware view that reuses
      `CompiledModelInputBinding.source_ids` and the existing carrier.
- [ ] Preserve ordinary vector iteration, broadcasting, and scalar indexing.
- [ ] Provide an unambiguous ID accessor that cannot be confused with positional
      integer indexing.
- [ ] Support both homogeneous `RefVector` and heterogeneous
      `ObjectRefVector` carriers.
- [ ] Decide whether the first release exposes this view only through context or
      replaces the default `Many` carrier in a later major change.
- [ ] Add tests for stable IDs, empty selections, heterogeneous values,
      organogenesis, non-monotonic insertion, removal, and reparenting.
- [ ] Benchmark existing kernels and explicit dispatches on `RefVector` before
      changing the default carrier.

Acceptance:

- Values and identities cannot become misaligned during lifecycle refresh.
- Ordinary sequential kernels gain no steady-state allocations and remain
  within benchmark noise of the current `RefVector` path.

Suggested commit: `feat: expose identities for compiled many bindings`.

### Task 3 — Compile distributed output bindings

- [ ] Add a compiled output plan/binding containing application identity,
      execution-object identity, destination selector, destination IDs,
      declared variables, typed carriers, and lifecycle metadata.
- [ ] Reuse existing selector matchers and indexes rather than resolving public
      selectors inside `run!`.
- [ ] Build producer ownership by `(destination_object_id, variable)`.
- [ ] Reject ambiguous duplicate producers unless the existing `Updates`
      semantics explicitly and correctly cover the case.
- [ ] Keep ordinary local-output compilation unchanged or represent it as a
      zero-overhead implicit `Self()` binding.
- [ ] Add compiler diagnostics that show both the execution target and output
      destinations.
- [ ] Test one scene, several plants, several execution objects, empty
      destinations, and overlapping selectors.

Acceptance:

- A scene application is recognized as the writer of a leaf variable.
- A plant application is recognized as the writer of its organ variables.
- Models without `outputs_to` show no functional or performance change.

Suggested commit: `feat: compile cross-object output targets`.

### Task 4 — Integrate scheduling, lifecycle, diagnostics, and retention

- [ ] Infer consumer dependencies from distributed writer ownership, including
      a leaf-scale consumer of a scene-scale writer.
- [ ] Extend `explain_writers` and related diagnostics to name the distributed
      producer and destination.
- [ ] Extend output requests and retention so per-organ histories are recorded
      under the producing application and destination object.
- [ ] Refresh destination IDs, carriers, indexes, writer ownership, and output
      retention when organs are added, removed, or reparented.
- [ ] Ensure newly created statuses receive declared defaults before their
      first consumer executes.
- [ ] Preserve multirate semantics: retained values use the producer
      application's cadence, while consumers follow their own declared timing.
- [ ] Verify `outputs=:none`, bounded retention, and final-state inspection.

Acceptance:

- PlantBiophysics consumers require no `from_status=true` or manual `after=`.
- `outputs(simulation)` and final-state inspection agree on per-organ values.
- Lifecycle changes cannot leave stale refs, writers, or retention streams.

Suggested commit: `feat: schedule and retain distributed outputs`.

### Task 5 — Implement high-performance bulk assignment

- [ ] Implement `OutputTargets` as a concrete, columnar view sharing one ID
      vector and one compiled ID index across all output columns.
- [ ] Implement `assign_outputs!` for Tables.jl-compatible identified data.
- [ ] Add a lower-level fast path for already bound, stable result columns.
- [ ] Cache a result-row-to-destination permutation and invalidate it on
      lifecycle or result-identity changes.
- [ ] Validate unknown, duplicate, extra, and missing IDs with actionable
      errors.
- [ ] Avoid a per-value hash lookup when row order has already been validated.
- [ ] Benchmark exact-order, permuted-order, sparse, heterogeneous, and dynamic
      cases from small scenes to large organ populations.
- [ ] Compare direct status mutation, current `RefVector` broadcasting, and the
      new mechanism using both time and allocations.

Acceptance:

- The stable bulk path performs one typed pass over output values after mapping.
- There is no per-step selector resolution, ID copy, table materialization, or
  mapping allocation.
- Existing PlantSimEngine common-path benchmarks remain within the performance
  contract.

Suggested commits:

1. `feat: add keyed output assignment`;
2. `benchmark: cover distributed output execution`.

### Task 6 — Define PlantGeom source ownership and units

- [ ] Inventory current scene, mesh, MTG-copy, `source_topology_id`, and source
      node metadata in PlantGeom and ArchimedLight.
- [ ] Define one opaque source-owner key that remains unique in multi-plant and
      multi-topology scenes without importing PlantSimEngine into PlantGeom
      core.
- [ ] Preserve that owner through mesh instancing, decomposition, transforms,
      concatenation, and scene assembly.
- [ ] Distinguish botanical owners from scene elements and numerical mesh
      primitives.
- [ ] Keep coordinate and area units explicit at scene/result boundaries without
      placing Unitful quantities in performance-critical arrays by default.
- [ ] Provide extension-level compilation from source-owner keys to
      PlantSimEngine `ObjectId` values.
- [ ] Add tests for duplicated raw MTG node IDs in different plants, compound
      leaves, shared reference meshes, and transformed scenes.

Acceptance:

- Every simulated component can be mapped to its botanical owner without a
  second MTG traversal or positional convention.
- Multi-plant scenes cannot collide because two source MTGs reused the same raw
  node ID.

Suggested commit: `feat: preserve source object ownership in scenes`.

### Task 7 — Adapt ArchimedLight as one scene application

- [ ] Inventory and reuse the existing ArchimedLight table-output API.
- [ ] Ensure result rows or columns carry stable component or source-owner
      identities.
- [ ] Define the output schema and scientific owner for each retained variable,
      including the distinction between canonical area and radiative mesh or
      projected area.
- [ ] Define and test variable-specific aggregation from triangles, segments,
      or leaflets to `Leaf` and `Internode` targets.
- [ ] Implement one `ArchimedLightModel` application on `Scene` using
      `outputs_to` and `assign_outputs!`.
- [ ] Remove or avoid artificial `LeafLightModel` and
      `InternodeLightModel` bookkeeping models.
- [ ] Refresh scene-owner mappings after organogenesis without rebuilding them
      at every timestep.
- [ ] Test exact, filtered, non-geometrized, deleted, and newly created organs.
- [ ] Compare light results against the existing attachment/table path.

Acceptance:

- One ArchimedLight execution writes all declared organ light outputs.
- Row ordering has no semantic role.
- Per-organ outputs are visible to diagnostics, retention, and downstream
  models as outputs of `:archimed_light`.
- Performance remains within the recorded ArchimedLight and PlantSimEngine
  budgets.

Suggested commits:

1. `feat: key light results by source object`;
2. `feat: publish scene light outputs to organs`;
3. `test: validate dynamic light output targets`.

### Task 8 — Validate ordinary PlantBiophysics coupling

- [ ] Compose the scene-scale ArchimedLight application with existing
      PlantBiophysics leaf-scale energy-balance and photosynthesis models.
- [ ] Use ordinary PlantSimEngine input/output inference; do not add a bespoke
      PlantBiophysics adapter.
- [ ] Verify variable names, units, temporal meaning, and required forcing.
- [ ] Verify several leaves, several plants, heterogeneous plant templates, and
      organogenesis between light steps.
- [ ] Check final states, retained histories, diagnostics, and mass/energy
      plausibility.
- [ ] Benchmark the coupled scenario against the same light and physiology
      kernels connected through the previous/manual path.

Acceptance:

- PlantBiophysics models remain unchanged unless a genuine generic schema issue
  is found.
- The scheduler derives the light-to-physiology dependency automatically.
- No positional remapping or post-simulation table join is required.

Suggested commit: `test: couple scene light to leaf biophysics`.

### Task 9 — Migrate XPalm allocation and reserve outputs

- [ ] Characterize current positional assumptions in carbon allocation,
      reserve filling, and other whole-plant-to-organ writes.
- [ ] Express their destination groups using the generic distributed-output API.
- [ ] Remove duplicated ID or plant-level output vectors that exist only for
      bookkeeping after proving equivalent retained outputs.
- [ ] Preserve temporal semantics such as previous reserve versus current
      reserve.
- [ ] Test dynamic organ creation, several organ kinds, empty groups, and
      independent plants.
- [ ] Run focused XPalm tests and the agreed bounded or full-cycle regression.
- [ ] Compare runtime and allocations with the recorded pre-migration baseline.

Acceptance:

- XPalm allocation no longer relies on independently aligned selectors.
- Numerical results and lifecycle behavior remain unchanged within existing
  regression contracts.
- Performance remains within the strict end-to-end budget.

Suggested commit: `refactor: assign allocation outputs by object identity`.

### Task 10 — Characterize `TestSite` and nature-2 productions

- [ ] Add focused legacy and Julia characterization cases for realized tests,
      failed tests, cycle-tail tests, immediate branching, delayed branching,
      traumatic branching, and bearer relationships.
- [ ] Characterize nature-2 productions with zero, one, and several historical
      internodes using available source, FPA, MTG, OPF, and plugin evidence.
- [ ] Separate facts demonstrated by the legacy runtime from mappings proposed
      for a particular species or importer.
- [ ] Confirm the validated coffee foliar subset independently of general
      nature-2 semantics.
- [ ] Record all topology, ID, event-order, and geometry invariants that later
      migrations must preserve.

Acceptance:

- No canonical schema change begins without fixtures covering the legacy cases
  it could alter.
- Every nature-2 conversion rule states its evidence and scope.

Suggested commit: `test: characterize developmental sites and immediate organs`.

### Task 11 — Extract a private developmental ledger

- [ ] Define a typed `DevelopmentSiteRecord` or equivalent internal record for
      test index, time, cycle/zone context, outcome, provenance, and optional
      realized-object ID.
- [ ] Record failed, realized, and cycle-tail tests without requiring public MTG
      nodes.
- [ ] Preserve deterministic event ordering, counts, branching scans, and
      legacy correspondence metrics.
- [ ] Keep enough information to reproduce legacy reports and debug a generated
      phytomere or organ.
- [ ] Migrate internal code in small slices while leaving the public MTG
      unchanged initially.
- [ ] Benchmark growth and memory overhead, especially for long simulations
      with many failed tests.

Acceptance:

- Legacy developmental parity is preserved before any `TestSite` node is
  removed or retyped.
- The ledger does not become a second public topology or duplicate runtime
  scheduler state.

Suggested commit: `refactor: separate developmental tests from botanical topology`.

### Task 12 — Introduce real canonical `Phytomer` nodes

- [x] Specify canonical topology invariants and decide the stable spelling
      `Phytomer`; keep `Metamer` only as an importer alias if required.
- [x] Validate optional scale slots and skipped intermediate levels against
      MultiScaleTreeGraph before freezing numeric scales.
- [x] Create a real `Phytomer` only for the botanical structure justified by the
      developmental outcome.
- [x] Create sibling `Internode` and `Bud` nodes beneath the phytomere in this
      task, and fix the canonical organ-scale placement that the native `Leaf`
      implementation in Task 13 and conservative reproductive/immediate-organ
      mappings in Task 15 must reuse.
- [x] Add separate contiguous botanical rank and legacy developmental-test rank
      where both are required.
- [x] Migrate bearer references from historical test sites to realized
      phytomeres or organs without changing insertion geometry.
- [x] Review and, if needed, replace or rename the misleading
      `PlantGeom.emit_phytomer!` API.
- [x] Bump the AMAPSim schema version and provide an explicit migration or
      normalization boundary for older native MTGs.

Acceptance:

- Public selectors can target `Many(scale=:Phytomer)` with clear botanical
  meaning.
- Failed numerical tests do not masquerade as phytomeres.
- Branching, geometry, serialization, and legacy correspondence remain covered
  by focused regression tests.

Suggested commits:

1. `feat: add canonical phytomer topology`;
2. `refactor: attach realized organs to phytomers`;
3. `docs: define the canonical botanical schema`.

### Task 13 — Let developmental programs declare their realized organ symbol

- [ ] Audit the current Task 13 diff against the authoritative design change
      above and record every retained, adapted, and superseded part before
      deleting or rewriting code.
- [ ] Add an `organ_symbol` declaration to the normalized/native developmental
      program consumed when one developmental test realizes a botanical product.
      Preserve `:Internode` as the compatibility default.
- [ ] Propagate the declaration through the child developmental state or
      equivalent runtime state without changing event times, random draws,
      branching decisions, or scheduling order.
- [ ] Replace the hard-coded `emit_internode!` materialization boundary with one
      generic organ-node emission path that uses `organ_symbol`, retains the
      current realized `Phytomer` parent, and registers the node through
      PlantSimEngine in the same transaction.
- [ ] Keep symbol-independent attributes and provenance on the realized product;
      isolate genuinely internode-specific dimension, counter, pipe-model, and
      geometry behavior behind explicit symbol or capability checks.
- [ ] Configure the validated coffee foliar developmental program to emit
      `:Leaf` directly. Do not infer this identity in AMAPSim core.
- [ ] Remove the post-simulation coffee Leaf materializer and its placement-axis
      compatibility contract only after direct developmental emission preserves
      the reviewed counts, timing, placement, dimensions, lifecycle, geometry,
      and random stream.
- [ ] Update geometry reconstruction, tables, manifests, MTG/OPF serialization,
      selectors, secondary growth, and lifecycle registration to consume the
      realized node symbol rather than a later botanical reinterpretation.
- [ ] Make PlantBiophysics and light applications target `Many(scale=:Leaf)`
      without `OrganKind`, parameter-file, or adapter knowledge.
- [ ] Add focused generic cases in which otherwise comparable programs emit
      `:Internode`, `:Leaf`, and `:Flower`, plus a compatibility case with no
      explicit declaration.
- [ ] Benchmark topology growth, geometry construction, memory, and binding
      refresh before and after the migration.

Acceptance:

- Every simulated coffee leaf visible to users is created as a `Leaf` node by
  its developmental event, not materialized in a later example pass.
- The same materialization mechanism creates other declared organ symbols
  without species-specific branches in AMAPSim core.
- Downstream packages need no legacy pseudo-leaf convention.
- The migration does not silently change leaf count, placement, dimensions, or
  developmental timing.

Suggested commits:

1. `feat: emit declared organ symbols during development`;
2. `refactor: configure coffee development to emit leaves`;
3. `test: preserve coffee leaf development and geometry`.

### Task 14 — Support compound leaves and normalize VPalm

- [ ] Define optional native sub-organ symbols such as `Petiole`, `Rachis`,
      `Leaflet`, `Blade`, and `Sheath` without imposing them on simple leaves.
- [ ] Separate botanical sub-organs from `PetioleSegment`, `RachisSegment`, mesh
      patches, and other numerical discretizations.
- [ ] Decide which sub-organs are registered as PlantSimEngine objects only when
      a model targets them.
- [ ] Implement a VPalm-to-canonical-AMAPSim normalizer that preserves source
      IDs, units, ranks, geometry ownership, and provenance.
- [ ] Normalize `Stem` to an appropriate `Axis` role/category and reattach
      `Leaf` to `Phytomer` without flattening the compound leaf.
- [ ] Do not reproduce VPalm's current geometric scale inversions blindly.
- [ ] Preserve the botanical MTG when generating a merged geometry view for
      visualization or radiative transfer.
- [ ] Test PlantBiophysics at `Leaf`, optional light/physiology at `Leaflet`, and
      biomechanics on rachis or segments.

Acceptance:

- A VPalm compound leaf can enter the canonical scene without losing its
  botanical decomposition.
- Simple AMAPSim leaves pay no unnecessary sub-organ or model-runtime cost.

Suggested commits:

1. `feat: define optional compound leaf sub-organs`;
2. `feat: normalize vpalm topology for amapsim`.

### Task 15 — Map legacy programs to declared organ symbols conservatively

- [ ] Let the FPA/species adapter attach an explicit `organ_symbol` declaration
      to a normalized developmental program when botanical evidence establishes
      what each realized product represents.
- [ ] Supply known declarations through species/template profiles, starting with
      the validated coffee case; AMAPSim core must consume only the generic
      declaration.
- [ ] Require user input or retain the compatibility default when historical data
      do not establish botanical identity.
- [ ] Preserve one realized developmental product per realized historical test
      unless an explicit compound/sub-organ mapping justifies another topology.
- [ ] Preserve source format, source production, source node IDs, and mapping
      provenance without making them part of native organ identity.
- [ ] Keep all legacy interpretation private to the FPA/species adapter while
      allowing native programs to declare `organ_symbol` directly.
- [ ] Do not implement FPA writing.

Acceptance:

- Import never silently infers a botanical symbol from a numeric legacy
  category.
- Known programs emit canonical symbols during ordinary development; unresolved
  programs preserve compatible behavior with actionable diagnostics.

Suggested commit: `feat: map imported programs to canonical organ symbols`.

### Task 16 — Migrate the native API, TOML, and Bonito editor

- [ ] Extend `Apply` only as needed to lower generic PlantSimEngine
      distributed-output declarations without duplicating compiler semantics.
- [ ] Preserve named application replacement at template, plant-instance, and
      individual-object scopes after canonical topology changes.
- [ ] Verify that different plants can replace carbon allocation, leaf growth,
      orientation, and other model slots independently.
- [ ] Version and migrate the native TOML schema for canonical phytomeres,
      organs, optional sub-organs, output-target selectors, and provenance.
- [ ] Serialize only registered models, selectors, target declarations, and
      aggregation policies; reject script-only elements with actionable
      diagnostics.
- [ ] Update the Bonito editor to display canonical topology, developmental
      provenance, distributed output targets, and the distinction between
      template, instance, and object overrides.
- [ ] Keep editor operations transactional and rebuild a validated model rather
      than mutating a live simulation's application graph.
- [ ] Add TOML round-trip, schema-migration, heterogeneous-scene, model-override,
      editor validation, and static-export tests.
- [ ] Measure model construction, TOML loading, editor graph rebuild, and
      simulation compilation so convenience layers do not hide a runtime or
      compilation regression.

Acceptance:

- Existing native plant definitions have an explicit migration path.
- A user can configure different models for different plants without learning
  legacy FPA or pseudo-organ conventions.
- The authoring layer remains a thin lowering layer over PlantSimEngine.

Suggested commits:

1. `feat: migrate native definitions to canonical topology`;
2. `feat: serialize distributed output targets`;
3. `feat: edit canonical plant models in bonito`.

### Task 17 — Validate heterogeneous, dynamic end-to-end scenes

- [ ] Build a scene with several plants, including different plant templates
      and at least one compound-leaf topology.
- [ ] Grow new phytomeres and leaves between model steps.
- [ ] Rebuild or update PlantGeom geometry and source-owner mappings.
- [ ] Run one ArchimedLight scene application.
- [ ] Run PlantBiophysics on leaf targets and a plant-scale allocation model
      writing organ outputs.
- [ ] Verify identity, scheduling, status values, histories, diagnostics,
      removal/abscission behavior, and deterministic replay.
- [ ] Validate that raw node-ID collisions between source topologies do not
      corrupt outputs.
- [ ] Measure compilation, lifecycle refresh, steady-state runtime, allocations,
      memory, and retained-output cost.

Acceptance:

- No manual table join or positional mapping exists in the user workflow.
- Several distinct plant models coexist in one scene without sharing state or
  confusing output ownership.
- Performance satisfies the common-path and end-to-end budgets.

Suggested commit: `test: validate dynamic multi-plant functional coupling`.

### Task 18 — Documentation, tutorials, migration, and handoff

- [ ] Document distributed output ownership, identity-aware `Many`, coverage,
      lifecycle, diagnostics, and performance in PlantSimEngine.
- [ ] Document identified result tables, owner mapping, aggregation, units, and
      the scene-scale model in ArchimedLight.
- [ ] Document the canonical `Scene → Plant → Axis → Phytomer → Organ →
      Suborgan` schema and private developmental ledger in AMAPSim developer
      documentation.
- [ ] Document the FPA import-only boundary and the uncertainty around generic
      nature-2 productions.
- [ ] Update the existing AMAPSim landing page rather than creating another
      competing entry page.
- [ ] Update the existing coffee tutorial to explain observed architecture,
      canonical phytomeres and leaves, parameterization, geometry, and
      provenance.
- [ ] Update the existing AMAPSim–ArchimedLight tutorial to use one scene model
      and direct declared organ outputs.
- [ ] Update the existing functional tutorial so it progressively adds
      PlantBiophysics photosynthesis and then carbon allocation through ordinary
      PlantSimEngine coupling.
- [ ] Include runnable small examples early, static fallbacks for interactive
      Bonito/WGLMakie content, and explicit labels for measured, derived,
      authored, illustrative, and unvalidated values.
- [ ] Add a developer performance page recording benchmark workloads, budgets,
      results, and how to rerun them.
- [ ] Run package tests, cross-package integration tests, documentation builds,
      static-export checks, and the final benchmark matrix through Kaimon.
- [ ] Record exact passing and unresolved validation boundaries and review every
      commit before handoff.

Acceptance:

- A new user can follow architecture → geometry → light → leaf physiology →
  allocation without performing a manual conversion.
- A model author can understand how to declare outputs on other objects and how
  identity and lifecycle are handled.
- Documentation and examples do not claim support for unimplemented tropism,
  biomechanics, calibration, or legacy compatibility.

Suggested commits should remain package-local, for example:

- `docs: explain distributed output targets`;
- `docs: document canonical botanical topology`;
- `docs: couple light physiology and allocation`.

## Open decisions that must be resolved explicitly

- Does `BoundMany` become the default public carrier or remain an opt-in/context
  view for the first release?
- Are `outputs_to`, `OutputTo`, `OutputTargets`, and `assign_outputs!` the final
  names after prototype use?
- Should ordinary local outputs be represented internally as implicit `Self()`
  bindings in the first implementation or a later refactor?
- What exact coverage and missing-value policies are scientifically safe for
  non-geometrized, newly created, dead, or abscised organs?
- Which ArchimedLight outputs are extensive, intensive, projected, or
  component-level, and what aggregation is valid for each?
- Which package owns the canonical `area` variable in each supported workflow?
- What opaque source-owner key can PlantGeom preserve without depending on
  PlantSimEngine?
- Which numeric MTG scales should be reserved for optional modular, organ, and
  sub-organ levels after MultiScaleTreeGraph validation?
- When does an initiated but aborted botanical primordium deserve a public node
  rather than only a developmental-ledger record?
- What does each observed multi-internode nature-2 production represent
  botanically, and which mappings can be justified beyond coffee?
- Which developmental-program object owns `organ_symbol` in the normalized API,
  and how is it inherited or overridden when one lateral program initializes a
  child developmental state?
- Which behaviors are truly specific to `:Internode`, and which current
  internode-named counters and output paths are actually generic realized-organ
  behavior that should be renamed?
- Which VPalm sub-organ and discretization nodes should become PlantSimEngine
  objects rather than topology/geometry-only nodes?

Do not resolve these questions by convenience or by preserving an accidental
legacy representation. Use focused historical, botanical, API, and performance
evidence.

## Explicit non-goals

- No per-leaf or per-internode dummy light applications whose only job is to
  copy scene results.
- No reliance on `Many` position, MTG traversal order, or independently supplied
  ID vectors as the long-term public mapping contract.
- No per-step selector traversal, ID-map construction, or DataFrame allocation
  in performance-critical execution.
- No general-purpose reduction of several independent writers; design that
  separately if it becomes necessary.
- No treatment of light results as PlantSimEngine environment commits merely
  because they describe a local light environment.
- No requirement that every plant use `AnnualShoot`, `GrowthUnit`,
  `GrowthCycle`, or `Zone` nodes.
- No requirement that every geometric segment be a PlantSimEngine object.
- No global `Nature == 2` to `Leaf` heuristic.
- No post-simulation species-specific materializer as the canonical way to
  assign botanical identity to nodes produced during development.
- No implication that `organ_symbol` selects geometry, physiology, lifecycle,
  multiplicity, or arrangement by itself.
- No mechanical `TestSite` to `Phytomer` rename.
- No FPA writer or FPA round-trip promise.
- No AMAPSim-specific or ArchimedLight-specific semantics in PlantSimEngine.
- No cyclic package dependencies.
- No performance regression accepted without measurement, investigation,
  documentation, and explicit review.

## Definition of done

This goal is complete only when:

- [ ] PlantSimEngine exposes stable object identity without a user-declared
      parallel ID selector;
- [ ] distributed outputs have declared destination ownership, automatic
      scheduling, lifecycle refresh, diagnostics, and retention;
- [ ] the stable execution path adds no avoidable allocations or per-step
      mapping work and satisfies the recorded performance budgets;
- [ ] ArchimedLight runs once per scene and writes identified results directly
      to all targeted organ statuses;
- [ ] PlantBiophysics consumes leaf light variables through ordinary
      PlantSimEngine coupling;
- [ ] XPalm allocation uses the same generic distributed-output mechanism;
- [ ] AMAPSim distinguishes private developmental tests from canonical realized
      phytomeres;
- [ ] developmental programs declare the symbol of their realized botanical
      products, with compatibility preserved for programs without a declaration;
- [ ] the validated coffee path creates real `Leaf` nodes during its ordinary
      developmental events, without a post-simulation materializer;
- [ ] compound leaves can preserve `Petiole`, `Rachis`, and `Leaflet` topology;
- [ ] unknown nature-2 productions are not silently misclassified;
- [ ] the native `Apply`/template/instance/override API, versioned TOML, and
      Bonito editor support the migrated topology and output declarations;
- [ ] heterogeneous dynamic scenes pass functional, lifecycle, identity, and
      performance tests;
- [ ] maintained documentation and tutorials replace the relevant temporary
      design guidance;
- [ ] every affected repository has focused, reviewed commits on an appropriate
      branch; and
- [ ] the final handoff reports exact tests, benchmarks, commits, remaining
      uncertainties, and external CI status without overstating evidence.
