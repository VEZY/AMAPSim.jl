# Temporary goal: remove self-created design debt from the plant-model ecosystem

Status: local implementation and validation accepted on 2026-08-27. No release,
push, merge, or remote-CI claim is part of this closeout. Exact evidence is
recorded in `TEMP_ECOSYSTEM_DESIGN_DEBT_IMPLEMENTATION_LOG.md`; archival or
removal of these temporary files remains a separate cleanup action.

This file is intentionally temporary. It should be used to drive a dedicated,
evidence-based implementation effort across PlantSimEngine, AMAPSim,
ArchimedLight, MultiScaleTreeGraph, PlantGeom, PlantMeteo, PlantBiophysics, and
XPalm. Update its decision and evidence tables while working, then remove or
archive it once the accepted APIs, migrations, tests, and documentation have
replaced it.

The source audit behind this goal was performed on 2026-08-25 across different
feature branches. AMAPSim had substantial uncommitted work and ArchimedLight had
an unrelated untracked file. Those states are context, not a safe implementation
baseline. Reinspect every checkout, branch, worktree, dependency revision, and
dirty file before changing anything. Never change branch in a shared checkout or
overwrite unrelated work; use isolated worktrees when changes cannot safely stay
on the checkout already provided for the task.

## User scope corrections — 2026-08-26

The following decisions override any broader refactoring proposal elsewhere in
this file and any conflicting design note in the implementation log:

- **Model variable names remain independent of object scale across the
  ecosystem.** In XPalm, PlantBiophysics, ArchimedLight, and other model packages,
  a variable such as `aPPFD` keeps the same name on Ground, Scene, Plant, Leaf,
  or another scale when it still represents the same scientific quantity. The
  selected object and the dimensional contract carry the spatial meaning; do
  not repeat `ground`, `plant`, `leaf`, or another scale in the variable name
  merely to encode where it is stored. Distinct names remain necessary for
  distinct quantities that coexist on the same object.
- **XPalm keeps its YAML-backed parameter dictionaries.** They are the intended
  user-facing and runtime interface because their nested organization is easy to
  inspect and edit. Keep shared normalization and validation, but do not replace
  the dictionaries with typed runtime parameter structs.
- **AMAPSim's historical C++ implementation remains the semantic authority.**
  Before removing, renaming, or merging botanical state, trace its role in the
  C++ source and retained fixtures. In particular, do not assume that multiple
  physiological-age fields are redundant merely because their names overlap.
  Before reopening the already-created schema-v0.3 migration, determine from the
  existing commit, tests, and implementation evidence whether this comparison
  has already been completed. Explain in plain language what the schema changed
  and do not repeat or extend the work without a demonstrated unresolved gap.
- **ArchimedLight keeps its current public API, while the original correction
  streams continue.** Cancel the proposed C5 structural redesign: do not regroup
  `LightOptions`, move its fields, create a new public parity/options API, change
  public names or constructors, or reorganize the user YAML format. This does not
  cancel the already identified weather, radiation, PlantSimEngine-status,
  dimensional-contract, or PlantGeom-compatibility corrections when they can be
  made behind the existing API. Preserve the current dirty checkout.
- **The AMAPSim coffee example may still be simplified**, provided the split is
  organizational only and preserves the historical C++ behavior, numerical
  results, botanical events, and validation evidence.
- **The historical OPS scene rectangle is a plotting overlay, not scientific
  plant geometry.** Keep it out of the MTG and construct it temporarily from the
  scene extent only when visualization requests it. A real radiative soil remains
  an explicit scientific `Ground` object.

## Goal

Make the eight packages simpler to reason about and safer to compose by removing
self-created compatibility burdens, separating runtime state from scientific
data, strengthening cross-package contracts, migrating maintained examples and
workflows to the current APIs, and isolating genuine historical compatibility at
explicit import or parity boundaries.

The completed ecosystem should have these properties:

1. an operation that appears local to one MTG node is local to that node;
2. PlantSimEngine owns runtime object and status identity without requiring
   serializable MTG attributes to contain runtime objects;
3. model contracts declare every environmental input and enough dimensional
   meaning to prevent incompatible connections, while allowing the same variable
   name to be reused naturally at different object scales;
4. maintained package code, tests, documentation, and examples use the current
   APIs rather than exercising obsolete keywords for convenience;
5. archival FPA, OPF, OPS, ARCHIMED YAML, and Java-parity support is converted
   once at a named compatibility boundary and does not shape the ordinary
   runtime API;
6. crop- and species-specific biology remains in AMAPSim, XPalm, or explicit
   profiles rather than leaking into generic infrastructure; and
7. long scientific workflows have explicit scenario and provenance structure
   instead of accumulating as multi-thousand-line example scripts.

Success means simpler ownership and fewer special cases while preserving the
accepted scientific, botanical, numerical, lifecycle, topology, geometry, and
serialization behavior. It does not mean deleting every old reader or making
historical parity impossible.

## Operating principles

### Preserve science; remove accidental complexity

A branch for young fronds, failed developmental sites, dormancy, organ creation,
or Java numerical parity is not automatically slop. Retain special behavior when
it represents a named, tested biological or numerical contract. Remove or
redesign behavior that exists only because two package boundaries are unclear,
an old tutorial was not migrated, or runtime data was stored in a scientific
container for convenience.

### One canonical representation

For each concept, designate one canonical in-memory representation and one
owner. Historical names and formats may be accepted by adapters, but ordinary
runtime code must not maintain two writable sources of truth.

### Convert once at boundaries

Legacy readers must parse and normalize into canonical structures before the
simulation begins. Writers emit the canonical representation unless a caller
explicitly requests a named legacy export. Compatibility logic must not be
distributed through model kernels, geometry construction, status management,
and serializers.

### Migrate maintained callers before preserving shims

Update all maintained package tests, examples, tutorials, and downstream
callers to the current API first. Keep only a small, explicit compatibility test
for each supported deprecation. A deprecation without a removal release or exit
criterion is unfinished work.

### Evidence before removal

Before deleting a compatibility path, inventory its repository callers,
documented users, fixtures, and external-format role. Distinguish:

- a maintained caller that should be migrated;
- an archival reader that should be isolated;
- a public compatibility promise that needs a deprecation period; and
- dead or unreachable code that can be removed immediately.

### Commit regularly and atomically

Commit completed work frequently instead of accumulating one large
cross-package diff. Each commit must represent one coherent, reviewable change
with its directly related tests and documentation. Prefer separate commits in
the package that owns the changed contract, followed by explicit downstream
migration commits in the affected packages.

Before every commit:

- inspect the complete diff and current repository status;
- stage only files changed for the current goal and never absorb unrelated dirty
  work already present in the checkout;
- run the focused validation appropriate to that increment;
- use a commit message that names the contract, migration, or cleanup performed;
  and
- record the commit hash and validation evidence in this goal or its associated
  implementation log.

Do not wait for all workstreams to finish before committing. Conversely, do not
create checkpoint commits containing knowingly broken code merely to reduce the
working-tree diff. A local commit is not evidence of downstream validation and
does not authorize pushing, merging, rebasing, amending, squashing, publishing a
release, or rewriting shared history unless the user explicitly requests that
separate action.

## Required work

### Workstream A: correct dangerous core semantics

#### A1. Make MTG attribute mutation semantics honest

Current evidence: `Base.pop!(::ColumnarAttrs, key, default)` obtains the bound
row's value and then drops the entire column from the symbol bucket. A focused
Julia probe showed that popping `:x` from one `:Leaf` also removed `:x` from a
second `:Leaf`. Bound `empty!` has the same schema-wide character, and
`copy(::Node)` returns the original object.

Required result:

- define and document separate row-local and schema-wide operations;
- make `pop!(node, key)`, `delete!(node, key)`, and `empty!(node_attributes(node))`
  either genuinely local or explicitly unsupported with a precise error;
- keep `drop_column!(root, symbol, key)` as the explicit schema-wide operation;
- replace `copy(node) = node` with an honest copy contract or reject it in favor
  of explicit subtree cloning;
- test multiple nodes sharing one columnar bucket, missing values, serialization,
  append/merge, and mutation after topology growth; and
- run MultiScaleTreeGraph plus AMAPSim, PlantGeom, PlantSimEngine, and XPalm
  downstream tests that exercise columnar attributes.

Do not silently switch every column to `Any`. Preserve columnar performance and
type stability; use an explicit row-presence representation if local absence is
required.

#### A2. Remove runtime `Status` objects from canonical MTG attributes

Current evidence: PlantSimEngine reads `:plantsimengine_status` by default when
adapting an MTG and writes the new `Status` back to the node during `add_organ!`.
The status contains the node, producing a cyclic ownership structure. PlantGeom
and AMAPSim serializers explicitly exclude the attribute, while XPalm rebuilds,
reattaches, and directly mutates it.

Required result:

- make PlantSimEngine's object registry the canonical owner of
  `node <-> ObjectId <-> Object <-> Status` identity;
- provide stable public lookup needed by organogenesis, geometry, hard calls,
  diagnostics, and downstream models;
- stop injecting runtime status into MTG attributes on the canonical path;
- migrate XPalm, AMAPSim, PlantGeom, and tests away from direct
  `node[:plantsimengine_status]` access;
- remove runtime readers and ordinary workflow knowledge of the obsolete MTG
  attribute; retain a narrowly tested writer deny-list only where raw external
  topologies can still carry it, and document that boundary as archival
  contamination sanitation rather than runtime compatibility;
- preserve an explicit opt-in adapter for persisted legacy graphs only if a real
  supported input requires it; and
- test initial adaptation, newly created organs, removed organs, copied or
  renumbered scenes, continuation/restart, distributed outputs, temporal inputs,
  geometry reconstruction, and serialization.

The migration must preserve mutable-object lifecycle behavior and must not turn
node traversal or status lookup into a repeated global search.

#### A3. Narrow exception handling at package boundaries

Replace catch-all attribute lookups such as PlantSimEngine's `_mtg_attribute`
with direct `get`/`haskey` behavior or narrowly caught missing-key exceptions.
Unexpected storage, corruption, or user-code errors must remain visible.

### Workstream B: make model coupling contracts complete

#### B1. Declare environmental inputs

PlantSimEngine already defines `environment_inputs_`, but its default is empty.
PlantBiophysics and XPalm models currently read fields such as `T`, `Wind`, `Rh`,
`P`, `Cₐ`, `VPD`, `Ri_PAR_f`, and `Ri_NIR_f` without package-local declarations.

Required result:

- add an accurate `environment_inputs_` contract to every model that reads the
  active environment;
- make compilation and diagnostics report missing or incompatible forcing before
  numerical execution;
- add contract tests in PlantBiophysics, XPalm, ArchimedLight integrations, and
  representative PlantSimEngine compositions; and
- document the difference between status inputs, environmental inputs,
  constants, hard-call inputs, and distributed outputs.

Do not infer contracts from arbitrary Julia syntax at runtime. Prefer explicit,
reviewable declarations and package-level contract tests.

#### B2. Add dimensional and basis metadata to coupling contracts

Current question to verify: XPalm computes light at scene or ground scale and a
separate model converts or partitions it to plant scale, including the effect of
plant density or scene area. Documentation and comments may mix daily quantities
and per-second fluxes. This must be checked against the actual formulas, input
data, and maintained regression before declaring a mismatch.

Required result:

- preserve the name `aPPFD` across object scales; do not rename it to forms such
  as `absorbed_par_ground` or `absorbed_par_plant` merely to repeat information
  already carried by the selected Ground, Scene, or Plant object;
- verify and document the exact unit, spatial basis, temporal meaning, and
  density/area conversion at every stage of XPalm's Beer → scene/plant
  partitioning → RUE/FTSW chain before changing a formula;
- define lightweight contract metadata for unit, basis, and temporal semantics;
- validate producer-consumer compatibility during PlantSimEngine compilation,
  allowing two applications to use the same variable name with contracts suited
  to their respective object scales;
- keep runtime payloads numeric when desired; the solution must not require
  `Unitful` values in every hot-loop operation; and
- cover PlantBiophysics and ArchimedLight light outputs as well as XPalm's scene,
  plant, and assimilation consumers.

If the evidence shows that `aPPFD` itself is scientifically incorrect for all of
these quantities, record that evidence and request a separate naming decision.
Do not introduce a scale-suffixed naming scheme as an automatic fix.

The metadata design must remain extensible to extensive versus intensive
variables, accumulated quantities, rates, means, and per-object or per-ground
area values.

### Workstream C: remove or isolate compatibility slop

#### C1. MultiScaleTreeGraph

- inventory deprecated named `Node` constructors, `insert_node!`, and the
  deprecated `type` keyword;
- migrate all maintained callers;
- define a removal version for retained deprecations;
- stop exporting Base names such as `print`, `show`, `length`, `iterate`,
  `append!`, `names`, and `==` unless an export is demonstrably required; and
- document the collision rules between node fields and attribute/property access.

#### C2. PlantGeom

- remove all maintained uses of the ignored `attr_type` keyword from package
  tests, examples, documentation, and downstream ArchimedLight callers;
- remove the unused recursive `attr_type` plumbing immediately;
- keep at most one outer deprecation boundary for the documented transition,
  then remove it at the declared version;
- update the growth tutorial that still names the removed `ModelMapping` API;
- replace error-only pseudo-deprecations such as `refmesh_to_mesh!` with a proper
  deprecation or remove them;
- keep the canonical result of `read_ops(path)` free of a materialized scene
  rectangle;
- support an ordinary plotting option such as
  `viz(scene; show_scene_boundary=true)` that derives a temporary boundary from
  the scene extent without mutating `scene`; prefer an outline rather than a
  filled rectangle when a scientific ground mesh may already be visible;
- if exact historical appearance or custom plotting needs it, expose a pure
  helper such as `scene_boundary_mesh(scene)` whose returned mesh exists only in
  plotting memory;
- guarantee with tests that the plotting overlay adds no MTG node or `:geometry`
  attribute, does not change `scene_version`, is never serialized or consumed by
  ArchimedLight, and cannot affect organ or surface counts;
- use the current name `show_scene_boundary`, not a `legacy_*` option, because
  displaying an extent remains useful even though the old storage mechanism was
  historical; and
- inventory maintained callers of `LegacyOPS.materialize_scene_boundary!`; if
  none genuinely needs to mutate the MTG, remove that mutating helper and migrate
  visualization callers to the pure plotting boundary.

Do not remove OPF, GWA, or OPS support merely because the files are old. These
are external interchange formats; normalize them into one canonical scene. A
real radiative soil is separate from the visualization overlay and must be an
explicit `Ground` geometry in the scientific scenario.

#### C3. PlantMeteo

- delete the explicitly unused `transform_and_select.jl` implementation and its
  disabled test, unless a current caller and completed replacement plan are
  demonstrated;
- preserve the unused historical weather metadata key `use` exactly as raw
  provenance and delete behavioral parsing of it unless a maintained runtime
  caller is demonstrated; do not confuse this weather metadata with the
  behavioral `InterceptionModel.use` model-library selector;
- make `Atmosphere` strict and predictable: do not combine unreachable percent
  conversion, warning-only invalid values, and earlier throwing defaults;
- replace `Inf` as a generic marker for absent radiation with an explicit
  absence/requirement representation at the appropriate boundary; and
- provide explicit import normalization for percent humidity or legacy pressure
  conventions when needed, recording what was changed.

#### C4. PlantBiophysics

- inventory real callers of the historical ARCHIMED YAML `read_model` parser;
- move supported compatibility into an extension or dedicated adapter, then
  delete the core parser if no current public workflow needs it;
- remove the parser's mutation of input dictionaries and order-sensitive
  `is_model` check while it remains supported;
- replace the unimplemented `Translucent` MTG-array copier with declared
  ArchimedLight-to-PlantSimEngine coupling;
- deprecate or remove `LightIgnore` if omission of a light application expresses
  the canonical behavior;
- remove duplicate exports, resolve the `OpticalProperties` name collision, and
  introduce the correctly spelled `Fvcb_net_assimilation` before removing the
  exported misspelling; and
- add all environmental contracts required by the retained models.

#### C5. ArchimedLight

- keep the current ArchimedLight public API, public names, constructors,
  `LightOptions` organization, and YAML layout unchanged; the existing user
  feedback and API stability take precedence over the proposed structural
  cleanup;
- continue the original backward-compatible correction streams: surface strict
  PlantMeteo errors instead of hiding them behind a broad fallback; preserve
  weather `use` only as inert provenance while leaving `InterceptionModel.use`
  behavioral; make `Ra_SW_f` consistently mean PAR plus NIR; preserve correct
  radiative-mesh-to-botanical-leaf area conversion in the PlantBiophysics
  coupling; keep runtime status in PlantSimEngine rather than canonical MTG
  attributes; and finish the obsolete PlantGeom-caller migration;
- add or retain the unit, area-basis, coupling, regression, and documentation
  checks needed to prove those corrections without requiring users to learn a
  new API;
- keep the Java regression and parity harness because it is valuable validation,
  but do not introduce a new public `Parity.Options` interface as part of this
  goal;
- do not move Java, debug, meteo-selection, backend, or output fields into new
  public option types, and do not add property-forwarding shims for a refactor
  that is no longer requested;
- preserve unrelated dirty work, especially untracked `tmp.jl`, and inspect each
  existing ArchimedLight dirty stream before staging it as a backward-compatible
  correction.

#### C6. AMAPSim

- treat the retained C++ AMAPSim source and its scientific fixtures as the
  authority for developmental semantics, field meanings, update order, and
  compatibility behavior;
- decide and document whether the development site ledger or canonical semantic
  counters are the single authority for attempted, realized, failed, and
  cycle-tail sites;
- review the existing `LegacyTestCount` and physiological-age changes against the
  C++ source before any further removal or rename; overlapping age fields may
  encode scale-specific, initial, current, or provenance meanings and must not be
  treated as duplicates without evidence;
- first inspect the existing schema-v0.3 commit, tests, and recorded review to
  determine whether comparison with the C++ meanings has already been completed;
  explain the result in plain language, do not repeat completed work, and do not
  automatically revert or extend the migration without a demonstrated gap;
- keep schema-v0.1 and FPA compatibility behind explicit normalization, following
  the existing `read_plant(...; normalize_legacy=true)` pattern;
- provide a migration command or function that rewrites supported old native
  files to the current schema;
- keep historical `Nature` and production-profile interpretation in species or
  import adapters rather than generic botanical identity; and
- split the coffee example into a small teaching entrypoint, a coffee profile,
  reusable trait/geometry operations, validation oracles, and report/render
  code. Do not move coffee-specific biology into generic AMAPSim core.

If failed or unrealized developmental positions are scientifically necessary,
retain them under a canonical semantic name. Do not discard them merely because
their current field name contains `Legacy`.

#### C7. XPalm

- remove machine-specific absolute `[sources]` paths from the package, test, and
  documentation projects;
- retain the nested parameter dictionaries and YAML interface as the canonical
  user-facing and runtime representation; keep their existing logical grouping;
- centralize loading, normalization, unit checks, defaults, and validation so the
  dictionaries remain predictable, without converting them to typed runtime
  parameter structs;
- migrate all direct `:plantsimengine_status` reads and writes to PlantSimEngine
  object/status APIs and declared model connections;
- replace `_InitialMaintenanceRespiration`, which exists to reproduce v0.6.1
  scheduling for newly created organs, with one explicit and reusable lifecycle
  semantic for object creation/initialization;
- verify Beer/light-partitioning units and density/area conversions against
  PlantBiophysics and the new dimensional contracts while retaining the same
  variable name at different object scales; and
- simplify `model_applications` through validated builders or declarative groups
  only where that improves readability without hiding or changing the resulting
  PlantSimEngine graph.

Do not remove a lifecycle distinction until old-release numerical behavior and
the intended scientific creation-step semantics have both been recorded and
tested.

### Workstream D: simplify scientific workflows

The audit found application-level concepts repeatedly implemented in long
scripts: scenario configuration, observations, parameter provenance, output
selection, validation, rendering, comparisons, and run records.

Required result for this goal:

- inventory these responsibilities in the AMAPSim coffee workflow, XPalm's
  application builder, and at least one ArchimedLight/PlantBiophysics workflow;
- define a package-neutral design for `Scenario`, `ObservationSet`,
  `ParameterSet`, `RunRecord`, output requests, provenance, and evaluation/KPI
  definitions;
- keep PlantSimEngine focused on compilation and execution rather than making it
  own species parameters, observations, reports, or optimization;
- demonstrate the proposed boundary by reducing one maintained workflow to a
  short, readable driver without losing inspectability or provenance; and
- record whether the reusable layer belongs in an existing package or a separate
  package.

Creating a new workflow or optimization package is not automatically authorized
by this goal. Produce the evidence-backed design and one minimal vertical slice
inside the safest existing boundary; make a separate explicit goal before
creating and publishing a new package.

## Migration policy

Every compatibility mechanism retained by the implementation must appear in a
small registry with:

- package and public entrypoint;
- historical producer or caller;
- canonical replacement;
- whether it is an external format, public API deprecation, parity mechanism, or
  dead internal path;
- tests that justify retaining it;
- warning behavior;
- earliest removal version or reason it must remain indefinitely; and
- migration instructions for maintained files and tutorials.

An old tutorial inside one of these repositories is not a justification for an
indefinite compatibility layer. Update the tutorial. An external archival format
with real data may justify a reader, but the reader must normalize before runtime.

## Execution order

1. **Reopen and baseline.** Record current branches, worktrees, dirty files,
   dependency revisions, focused tests, and representative workflows. Protect all
   unrelated changes.
2. **Fix MTG mutation semantics.** This is an API correctness defect and may
   invalidate assumptions in every downstream package.
3. **Move PlantSimEngine status ownership.** Introduce the registry API and
   migrate packages incrementally, retaining a temporary explicit adapter only
   where required.
4. **Complete environment and dimensional contracts.** Verify XPalm's light
   units and scale conversions before adding compiler validation. Preserve shared
   variable names across object scales and encode the meaning in contracts.
5. **Remove cheap confirmed slop.** Delete dead files, absolute paths, duplicated
   exports, stale tutorial references, and maintained uses of ignored keywords.
6. **Isolate historical adapters.** Move FPA/ARCHIMED/Java/OPS compatibility
   without weakening regression evidence.
7. **Simplify representative workflows.** Extract application/profile/reporting
   responsibilities and validate the proposed scenario boundary.
8. **Run downstream and acceptance gates.** Only then remove temporary adapters
   and update this file with final evidence.

Do not combine all repositories into one unreviewable change. Keep commits and
validation attributable to one contract migration or package responsibility at
a time.

## Acceptance criteria

### Correctness

- node-local MTG deletion cannot affect another node unless an explicit
  schema-wide operation is called;
- canonical MTGs contain no runtime `PlantSimEngine.Status` objects;
- new and removed organs preserve object identity, scheduling, temporal state,
  distributed outputs, and geometry ownership;
- every retained model that reads the environment declares those fields;
- PlantSimEngine rejects incompatible `aPPFD` unit/basis/time connections before
  execution while allowing the same `aPPFD` name on different object scales;
- displaying an OPS scene boundary neither mutates nor versions the canonical
  scene and cannot enter serialization, radiative computation, or scientific
  surface and organ counts; and
- canonical readers and writers round-trip accepted scientific state without
  runtime caches or cyclic references.

### Compatibility

- maintained tutorials, examples, package tests, and downstream code use only
  current APIs;
- every retained legacy path is named, isolated, tested, and registered with an
  exit rule;
- AMAPSim schema-v0.1/FPA, PlantGeom interchange, and ArchimedLight Java parity
  remain available at their explicit boundaries; and
- compatibility removal is accompanied by migration documentation or a
  converter for supported stored files.

### Scientific behavior

- accepted topology, organ identity, lifecycle, and event-order oracles remain
  unchanged unless a reviewed defect correction explicitly changes them;
- accepted light, geometry, meteorology, photosynthesis, energy-balance, and
  XPalm regression outputs remain within predeclared tolerances;
- any changed result has a causal explanation and a new reviewed oracle, not a
  silently regenerated fixture; and
- species-specific assumptions remain documented with provenance and do not
  become generic defaults.

### Performance

- compare representative cold and warm paths before and after the MTG and status
  migrations;
- measure organ creation, lifecycle refresh, status lookup, serialization, and
  one representative full XPalm and AMAPSim workflow;
- do not accept hidden full-tree searches, per-step schema rebuilding, or broad
  `Any` storage to make the design simpler; and
- report timing and allocation regressions honestly even when semantic tests pass.

### Workflow quality

- the selected representative workflow has a short driver whose inputs,
  parameters, topology, applications, environment, outputs, and provenance can
  be inspected separately;
- an ordinary user does not need to know serializer exclusions, Java parity
  switches, MTG storage buckets, or PlantSimEngine runtime-attribute names; and
- generated outputs record enough package, parameter, input, and code provenance
  to reproduce the run.

## Validation matrix

At minimum, run focused and then full tests for every modified package. Run the
following downstream gates after changes to shared contracts:

| Changed contract | Required downstream validation |
|---|---|
| MultiScaleTreeGraph attributes | MultiScaleTreeGraph, PlantGeom, PlantSimEngine, AMAPSim, XPalm |
| PlantSimEngine MTG/status lifecycle | PlantSimEngine, AMAPSim, PlantGeom extensions, PlantBiophysics, ArchimedLight integration, XPalm |
| Environment declarations or sampling | PlantSimEngine, PlantMeteo, PlantBiophysics, ArchimedLight, XPalm |
| Variable units/bases | PlantSimEngine contract tests, PlantBiophysics light/energy tests, ArchimedLight publication tests, XPalm Beer/RUE/FTSW and full-cycle regression |
| Geometry/import compatibility | MultiScaleTreeGraph, PlantGeom OPF/GWA/OPS tests, AMAPSim MTG/OPF round trips, ArchimedLight scene fixtures |
| AMAPSim legacy normalization | focused schema/ledger/organ tests, coffee workflow, serialization and continuation tests |

All Julia execution, testing, debugging, package operations, and performance
measurement must use controllable Kaimon sessions. Long validations need durable
logs or progress reporting. A timeout, missing session, local uncommitted edit,
or pending remote CI is not a successful result.

## Deliverables

1. code and tests implementing the accepted contract changes;
2. a compatibility registry with dispositions and removal criteria;
3. migration notes for users and maintained stored files;
4. updated current tutorials and examples;
5. a workflow/scenario architecture note plus one minimal vertical slice;
6. focused and full test evidence, including downstream package revisions;
7. performance comparisons for the affected hot paths;
8. a final report separating repository-validated results, local-only results,
   proposed follow-ups, and unresolved scientific or release decisions; and
9. removal or archival of this temporary goal after its accepted content is
   represented in permanent documentation, issues, and code.

## Non-goals

- deleting real archival input support merely because it is old;
- weakening or deleting ArchimedLight's Java parity fixtures;
- changing biological behavior solely to make model code uniform;
- merging the eight packages into one package;
- making PlantSimEngine own crop parameters, observations, reports, or
  optimization;
- introducing Unitful values into every numerical hot loop as the only possible
  dimensional solution;
- preserving obsolete tutorials unchanged;
- silently changing scientific fixtures to make tests pass;
- publishing releases, merging branches, or claiming remote CI success without
  the corresponding external actions and evidence; or
- disturbing unrelated work already present in any checkout.

## Completion definition

This goal is complete only when the dangerous semantics are corrected, runtime
and scientific ownership are separated, cross-package contracts prevent the
identified invalid connections, maintained callers use the canonical APIs,
retained compatibility is isolated and justified, one workflow demonstrates the
simpler target design, and the required downstream correctness and performance
evidence is recorded.

Completing only the cleanup items, writing only an architectural proposal, or
passing one package's tests is not completion.
