# Temporary goal: native plant-definition API on PlantSimEngine

Status: implementation goal to be given to a future agent. This file is temporary and should remain untracked unless the user explicitly asks to commit it.

Last source audit: 2026-08-21.

This goal consolidates the design discussion about axis categories, physiological age, reusable models, heterogeneous scenes, TOML exchange, the Bonito editor, and documentation. It also records a final verification against legacy AMAPSim, the current Julia port, and PlantSimEngine.

## Required working discipline

- Preserve all unrelated changes already present in the worktree. Never stage or commit the whole dirty tree indiscriminately.
- Use Kaimon for every Julia process, experiment, test run, package operation, and documentation build.
- Work in small, independently reviewable increments.
- Commit regularly: make at least one focused commit after each completed task below, and split a task further when it contains several logical changes.
- Before every commit, inspect the staged diff, run the relevant focused tests, and exclude unrelated files.
- Use descriptive commit messages. Suggested checkpoints are given for every task, but may be refined to match the actual change.
- Update public documentation in the same commit as a public API change, or in the immediately following documentation commit. A public API task is not complete while its documentation is missing.
- Keep this temporary goal file untracked while implementing unless the user explicitly requests otherwise.
- Do not claim completion from a timeout, an interrupted test, a local edit, or pending CI. Record the exact validation boundary.

## Final verified conclusion

The botanical interpretation discussed with the user is correct, with one terminology nuance:

1. In legacy AMAPSim, a child axis receives an initial physiological age when it is created. That value is not subsequently rewritten on the branch.
2. The apical meristem has a current physiological age that can differentiate during the life of the axis through the semi-Markov process.
3. Each growth unit records the physiological age at which it was produced. Consequently, one axis can contain growth units of different physiological ages without changing axis identity.
4. Branching first determines whether a child is emitted. When emission succeeds, the child initial physiological age is computed from the bearer context, including the bearer current physiological age and branching parameters, and the new branch and its apical bud receive the same initial value.
5. Death, abortion, dormancy, and activity are meristem or initiation-site states. They are not axis categories and must not be represented as category changes.
6. Legacy AMAPSim directly manipulates a numeric physiological age; it does not expose the proposed first-class, user-named `AxisCategory`. `AxisCategory` is therefore a native API abstraction that must preserve the verified legacy semantics rather than pretending to be an existing C++ concept.

The current AMAPSim.jl architecture-development code already follows the essential separation:

- the axis stores the physiological age used at its initialization;
- the apical-bud state stores evolving vigor/reference-age state;
- newly produced growth units store a physiological-age snapshot;
- a new lateral axis and its bud receive the same initialization physiological age;
- axis physiological age is not mutated during development.

The port to PlantSimEngine is feasible without adding a second simulation engine:

- `ModelSpec` already represents a named model application and its selector;
- `CompositeModelTemplate` already represents reusable applications shared by instances;
- `ObjectInstance` already represents a particular plant and supports per-instance model overrides;
- `Override` already supports an exceptional model replacement on one object;
- `CompositeModel` already supports several instances, including plants made from different templates;
- lifecycle operations already support adding organs while the simulation runs;
- graph-editor edits already return a validated, cache-invalidated `CompositeModel` rather than mutating the original model silently.

A Kaimon smoke test made a template with one named growth application, instantiated it, replaced that application with another model through `ObjectInstance(...; overrides=...)`, and verified that the mounted application uses the replacement model. The replacement is accepted only when the process/input-output contract is compatible.

### Important PlantSimEngine boundary

PlantSimEngine currently treats the application graph as immutable for the lifetime of one `Simulation`. Dynamic organ membership is supported; arbitrary addition, removal, or replacement of applications inside an already running simulation is not a public operation.

The native API must therefore distinguish two meanings of “change a model”:

- **configuration/editor change:** replace a model on a template, plant instance, or individual object, then compile or run the resulting `CompositeModel`; this is supported directly;
- **biological switching during a run:** use a pre-declared switching/controller model with stable inputs and outputs, or explicitly stop, rebuild, migrate state, and resume through a separately designed API.

Do not expose a misleading `set_model!` that appears to hot-swap arbitrary applications in a live `Simulation`.

## Source evidence reviewed

The implementation must retain links to the evidence in developer documentation or an architecture decision record.

### Legacy AMAPSim C++

- `thevitisnew/src/VitisModels/AmapSimMod/Include/BrancAMAP.h`: `phyAgeInit` is documented as the physiological age at branch birth.
- `thevitisnew/src/VitisModels/AmapSimMod/Src/BrancAMAP.cpp`: branch initialization assigns `phyAgeInit`; the audited development path does not mutate it later.
- `thevitisnew/src/VitisModels/AmapSimMod/Src/GrowthEngineAMAP.cpp`: the growth engine owns the changing reference physiological age and assigns a physiological-age value to each new growth unit.
- `thevitisnew/src/VitisModels/AmapSimMod/Src/RamifEngineAMAP.cpp`: child initial physiological age is computed from the bearer/branching context before the child branch and bud are initialized.
- `thevitisnew/src/VitisModels/AmapSimMod/Src/Bud.cpp`: bud activity/death/end/pruning state is distinct from the initial physiological age.

The AMAPSim botanical paper confirms that each bud has a current physiological age governed by a semi-Markov process, lateral axes start at a differentiation stage, and an axis may contain shoots of different physiological ages:

- [AMAPSim botanical concepts, Annals of Botany 2007](https://amapstudio.cirad.fr/_media/soft/amapsim/ann_bot_2007.pdf)
- [Official AMAPSim overview](https://amapstudio.cirad.fr/soft/amapsim/start)

### Current AMAPSim.jl

- `src/models/architecture_development.jl`: `ApicalBudState`, bud initialization, growth-unit creation, and lateral-axis creation.
- `src/development/kernels.jl`: `VigorState` and the transition of current reference physiological age.
- `src/topology/schema.jl`: initial root axis and apical-bud topology/state.

### PlantSimEngine

- `src/composite_model/registry_topology.jl`: `CompositeModelTemplate`, `ObjectInstance`, `Override`, and heterogeneous `CompositeModel` composition.
- `src/composite_model/selectors.jl`: validation of replacement-model contracts and mounting of overrides.
- `src/visualization/model_graph_editor_api.jl`: transactional graph edits, instance overrides, object overrides, and cache invalidation.
- `docs/src/step_by_step/model_switching.md`: documented model replacement patterns.
- `docs/src/dev/composite_model_design.md`: immutability of the application graph during a simulation and dynamic lifecycle scope.

## Binding design decisions

### One runtime, two authoring layers

AMAPSim.jl provides a botanical authoring layer. PlantSimEngine remains the only execution runtime.

The native API compiles as follows:

| Native authoring concept | PlantSimEngine target |
| --- | --- |
| `Apply` | `ModelSpec` |
| plant template | `CompositeModelTemplate` plus botanical initialization data |
| plant instance | `ObjectInstance` |
| exceptional organ model | `Override` |
| heterogeneous scene | `CompositeModel` |
| interactive editor operation | transactional construction of a new validated `CompositeModel` |

Do not duplicate PlantSimEngine scheduling, dependency resolution, hard calls, environment handling, multirate execution, lifecycle, or model-contract validation in AMAPSim.jl.

### Stable `AxisCategory`

`AxisCategory` is a reusable definition, not a transient state and not a topological rank.

Each category must have:

- a stable user-facing identifier, such as `:orthotropic`, `:plagiotropic`, or `:short_shoot`;
- a required `initial_physiological_age`;
- optional category parameters or reusable parameter profiles;
- zero or more model applications that target axes, their meristems, their growth units, or organs borne by them;
- optional documented tags only if tags acquire real selector/query semantics.

An axis instance receives exactly one category at creation, and that category remains unchanged for its lifetime. Its initial physiological age is derived from the selected category and also remains unchanged.

Do not provide built-in universal meanings for `Trunk`, `Primary`, `Secondary`, or similar coffee/tree-specific labels. Users may freely name categories, provided identifiers are unique within a plant template and stable when serialized. Examples may use botanical names, but those names must not change engine semantics.

Do not add `legacy_match` or another legacy concept to the public native API. Legacy mappings belong inside the FPA adapter.

### Separate four concepts explicitly

The public model and the MTG schema must make these concepts unambiguous:

| Entity | Field/concept | Evolution |
| --- | --- | --- |
| axis | `AxisCategory` | assigned once at birth, immutable |
| axis | `InitialPhysiologicalAge` | derived from category at birth, immutable |
| apical meristem | `CurrentPhysiologicalAge` | may differentiate over time |
| growth unit | `PhysiologicalAge` | snapshot at production, immutable |

Meristem `Status` is orthogonal and may evolve through values such as active, dormant, dead, aborted, or ended.

The existing legacy-compatible `PhysiologicalAge` attribute may need to remain readable during migration, but native code must not depend on an ambiguous field whose meaning changes with scale. If an alias is retained, document its scale-dependent legacy meaning and provide a deprecation/migration path.

### Child-axis initiation

The child initiation kernel is responsible for:

1. deciding whether an initiation site emits a living child;
2. selecting one category from the categories allowed by the bearer template and context;
3. initializing the child axis with that stable category and its associated initial physiological age;
4. initializing the child apical meristem with the same physiological age as its current starting value;
5. leaving no axis/category instance behind when initiation fails.

Its context may include bearer category, bearer meristem current physiological age, growth-unit physiological age, position, branching zone, environment, time, and stochastic state. Category selection is performed once per emitted axis. The bearer category does not change merely because it later emits another category.

Multiple categories may share the same initial physiological age. Physiological age is therefore not a globally unique category identifier.

### Applications and names

Keep the `applications` collection and an `Apply` constructor in the authoring API.

Do not use `function` as an argument or field name. It is a Julia keyword and it does not express a necessary domain concept here.

Every application must have a stable `name::Symbol` that:

- is unique within its compilation scope;
- identifies the replaceable model slot;
- is used by instance and object overrides;
- is persisted in TOML;
- follows Julia identifier conventions.

The name is operational, not merely informational. Free naming is allowed within those constraints. Optional tags or descriptions must remain separate metadata.

`Apply` should be a thin, botanical spelling over `ModelSpec`, preserving PlantSimEngine concepts such as model, target selector, inputs, calls, cadence, environment binding, and update policy rather than inventing parallel semantics.

### Selectors

Selectors must state which entity owns a property. Avoid ambiguous expressions such as `Meristems(category=:short_shoot)` that imply a meristem changes category.

Preferred conceptual forms are:

```julia
Axes(category=:short_shoot)
ApicalMeristems(bearer=Axes(category=:short_shoot))
GrowthUnits(axis=Axes(category=:short_shoot))
Leaves(axis=Axes(category=:short_shoot))
```

The final spelling can change after prototype validation, but the ownership semantics cannot.

### Model replacement

The same named application can use different models at four levels:

1. template default;
2. plant-instance override;
3. individual-object override;
4. pre-declared runtime switching model when biological state must select among algorithms during a run.

Replacement models must preserve the PlantSimEngine process and variable contract. Parameter-only changes should use a new immutable model value in the same slot rather than mutating a shared model object unexpectedly.

Examples must include carbon allocation, leaf growth, and orientation. Orientation is a model slot: static orientation, gravitropism, heliotropism, and biomechanics are possible implementations only when corresponding model packages actually provide and register them. The documentation must distinguish an available implementation from an extension point or proposed example.

### Heterogeneous scenes

A scene may contain several plants from one template and plants from completely different templates. Coffee-specific architecture, another species, and a non-plant scene object must be composable without sharing categories or model defaults accidentally.

Template definitions may share reusable model values and category profiles, but each plant instance owns its topology and dynamic state. An instance override must affect only that instance.

### Exchange format

FPA is import-only. Do not implement an FPA writer and do not promise round-trip or compatibility with legacy RAP/AMAPSim software.

The native exchange format is a versioned TOML document plus registered Julia model implementations:

- TOML stores declarative topology/template configuration, category definitions, application names, selectors, parameters, and model registry identifiers;
- a Julia script may use arbitrary code and unregistered models, but only registry-backed, serializable elements can be exported faithfully to TOML;
- TOML loading must never evaluate arbitrary Julia code;
- registry identifiers must be stable and versioned independently from display labels;
- unknown model identifiers, incompatible parameters, invalid selectors, duplicate application names, and unsupported schema versions must fail with actionable diagnostics.

Conceptual TOML shape:

```toml
schema_version = 1

[plant]
id = "coffee"

[[axis_categories]]
id = "short_shoot"
initial_physiological_age = 4

[[applications]]
name = "carbon_allocation"
model = "AMAPSimModels.ProportionalAllocation@1"
on = { entity = "plant" }
parameters = { reserve_fraction = 0.15 }

[[applications]]
name = "orientation"
model = "AMAPSimModels.StaticOrientation@1"
on = { entity = "axis", category = "short_shoot" }
parameters = { inclination_deg = 70.0 }
```

### Illustrative target API

This sketch communicates responsibilities; exact names and constructors must be validated before stabilization.

```julia
categories = (
    AxisCategory(
        :orthotropic;
        initial_physiological_age=1,
        applications=(
            Apply(
                :orientation,
                StaticOrientation(inclination=0.0);
                on=Axes(category=:orthotropic),
            ),
        ),
    ),
    AxisCategory(
        :short_shoot;
        initial_physiological_age=4,
        applications=(
            Apply(
                :orientation,
                Gravitropism(strength=0.35);
                on=Axes(category=:short_shoot),
            ),
        ),
    ),
)

coffee = PlantTemplate(
    :coffee;
    axis_categories=categories,
    initiation=CategoryInitiationModel(...),
    applications=(
        Apply(:carbon_allocation, DefaultAllocation(...); on=Plant()),
        Apply(:leaf_growth, DefaultLeafGrowth(...); on=Leaves()),
    ),
)

coffee_1 = PlantInstance(:coffee_1, coffee)
coffee_2 = PlantInstance(
    :coffee_2,
    coffee;
    overrides=(carbon_allocation=AlternativeAllocation(...),),
)

scene = SceneDefinition(
    plants=(coffee_1, coffee_2, PlantInstance(:shade_tree_1, shade_tree)),
)

model = compile(scene) # returns a PlantSimEngine.CompositeModel
simulation = run!(model)
```

The implementation must avoid a generic method name such as `compile` if it conflicts or creates type-piracy/ambiguity. A package-qualified or more specific final name may be preferable.

## Implementation tasks

### Task 0 — Establish the implementation baseline

- [ ] Record the AMAPSim.jl and PlantSimEngine commit SHAs, active branches, Julia version, and resolved dependency versions.
- [ ] Inventory the existing dirty worktree and identify files owned by other ongoing work. Do not modify or commit them.
- [ ] Run the smallest existing architecture-development and PlantSimEngine composition test sets through Kaimon to establish an honest baseline.
- [ ] Add a short implementation log section to this goal or a separate untracked log with commands, results, and unresolved failures.

Validation:

- baseline results distinguish pass, fail, skipped, timeout, and not run;
- `git diff --cached` contains no unrelated changes before the first implementation commit.

Commit checkpoint: no empty baseline commit. If baseline-only documentation is added, use `docs: record native API implementation baseline`.

### Task 1 — Add and document the native botanical vocabulary

- [ ] Add `AxisCategory` with a stable identifier and required `initial_physiological_age`.
- [ ] Define immutable category definitions separately from per-axis runtime state.
- [ ] Reject duplicate category identifiers and invalid physiological ages early.
- [ ] Decide and document how optional parameter profiles and tags behave; omit them from the first API if they have no operational semantics.
- [ ] Add docstrings and a concepts page defining category, initial physiological age, current meristem physiological age, growth-unit snapshot, and meristem status.
- [ ] Add tests proving that category identifiers are user-defined and that no universal trunk/primary/secondary mapping is assumed.

Validation:

- constructors accept at least two categories sharing a physiological age;
- invalid/duplicate definitions produce actionable errors;
- documentation examples run in the package test environment.

Commit checkpoint: `feat: add stable axis category definitions` followed, if needed, by `docs: explain axis categories and physiological age`.

### Task 2 — Make scale-specific physiological-age state explicit

- [ ] Add or expose explicit native fields for `InitialPhysiologicalAge` on axes and `CurrentPhysiologicalAge` on apical meristems.
- [ ] Preserve growth-unit physiological-age snapshots.
- [ ] Define a compatibility reader/migration for existing ambiguous `PhysiologicalAge` attributes without silently changing legacy outputs.
- [ ] Centralize initialization helpers so a new axis and its apical meristem cannot receive inconsistent starting ages.
- [ ] Ensure category and initial physiological age are written once and never mutated by development kernels.
- [ ] Add invariant checks useful in tests and editor validation.

Validation:

- a differentiating meristem changes current physiological age while its axis category and initial physiological age remain constant;
- successive growth units can record different physiological ages on the same axis;
- legacy fixtures still load with documented compatibility semantics.

Commit checkpoint: `refactor: separate axis and meristem physiological age`.

### Task 3 — Implement `Apply` and botanical selectors as a thin lowering layer

- [ ] Implement `Apply(name, model; on, ...)` without a `function` argument or field.
- [ ] Require stable, unique application names and document their use as override keys.
- [ ] Implement selectors that distinguish axis properties from bearer-axis properties.
- [ ] Lower every `Apply` deterministically to a PlantSimEngine `ModelSpec`.
- [ ] Reuse PlantSimEngine inputs, calls, cadence, environment, hard-call, and update declarations.
- [ ] Provide clear errors for selectors that cannot be represented by the compiled MTG/object registry.

Validation:

- lowering yields the intended `ModelSpec` name, model, target set, and contract;
- `ApicalMeristems(bearer=Axes(category=:short_shoot))` selects meristems by bearer category without assigning a category to the meristem;
- duplicate application names fail before simulation compilation.

Commit checkpoint: `feat: lower botanical applications to ModelSpec`.

### Task 4 — Compile reusable templates and heterogeneous scenes

- [ ] Add the final public equivalents of `PlantTemplate`, `PlantInstance`, and `SceneDefinition`.
- [ ] Compile a plant template to a `CompositeModelTemplate` plus initialization metadata.
- [ ] Compile a plant instance to `ObjectInstance` with its own topology and runtime state.
- [ ] Compile a scene to one `CompositeModel` containing multiple instances.
- [ ] Support several instances of one template and simultaneous instances of different templates.
- [ ] Verify that model objects are shared only where PlantSimEngine promises safe immutable sharing and that dynamic state is instance-local.

Validation:

- one scene contains two coffee plants with a shared template and one plant from a different template;
- a per-instance model override affects only its target plant;
- adding a new organ through lifecycle preserves instance ownership and selector membership.

Commit checkpoint: `feat: compile heterogeneous plant scenes`.

### Task 5 — Implement one-time child-category assignment

- [ ] Define the input/output contract of the category-initiation model.
- [ ] Pass bearer category, bearer current physiological age, position/zone, time/environment, and RNG context only when required by the selected model.
- [ ] Select the child category once, after successful initiation and before topology creation is finalized.
- [ ] Derive the child axis initial physiological age from the chosen category.
- [ ] Initialize the child apical meristem current physiological age from the same value.
- [ ] Keep initiation failure, abortion, death, and dormancy as explicit status outcomes rather than categories.
- [ ] Provide a faithful legacy adapter that reproduces numeric physiological-age selection by mapping results to adapter-owned neutral categories.

Validation:

- the same bearer can emit children of different categories as its current physiological age/context changes;
- an already emitted child never changes category;
- failed initiation creates no partial axis/category object;
- seeded legacy cases reproduce the current AMAPSim.jl topology and physiological-age traces.

Commit checkpoint: `feat: assign axis categories at child initiation`.

### Task 6 — Add a safe model registry and versioned TOML format

- [ ] Specify schema version 1 in a dedicated reference document.
- [ ] Add a registry that maps stable identifiers to constructors, parameter schemas, and supported versions.
- [ ] Serialize native templates, categories, applications, selectors, parameters, and instance overrides when every element is registry-backed.
- [ ] Deserialize without evaluating Julia code.
- [ ] Validate duplicate names, unknown identifiers, parameter types/ranges, selector forms, and schema versions.
- [ ] Give actionable diagnostics for script-only models that cannot be serialized.
- [ ] Add deterministic output ordering so files diff cleanly and can be shared between users.

Validation:

- a heterogeneous native scene round-trips through TOML with equivalent compiled applications and initialization data;
- malicious/arbitrary Julia text in TOML is treated as data and never evaluated;
- unknown or incompatible registry entries fail predictably;
- serialization is byte-stable for unchanged input where practical.

Commit checkpoint: `feat: add versioned native TOML exchange`.

### Task 7 — Isolate legacy FPA import

- [ ] Keep the existing FPA reader as an import adapter into the native definitions.
- [ ] Map legacy physiological ages and axis ranks to explicit, neutral adapter-owned categories unless the user supplies a mapping.
- [ ] Keep all legacy matching tables private to the adapter; do not expose `legacy_match` in the native API.
- [ ] Preserve source metadata/provenance so users can trace imported values.
- [ ] Emit warnings for information that cannot be represented faithfully.
- [ ] Do not implement FPA writing or promise FPA round-trip compatibility.

Validation:

- representative FPA fixtures import to valid native templates and reproduce current reference development outputs within documented tolerances;
- imported categories have stable identifiers and required initial physiological ages;
- the public native constructors contain no legacy-only fields.

Commit checkpoint: `refactor: adapt FPA imports to native templates`.

### Task 8 — Expose model replacement at honest scopes

- [ ] Provide ergonomic template-default, plant-instance, and individual-object replacement APIs backed by `ModelSpec`, `ObjectInstance.overrides`, and `Override`.
- [ ] Validate replacement process and variable contracts before running.
- [ ] Cover carbon allocation, leaf growth, and axis orientation in examples/tests.
- [ ] Define a pre-declared switching-model pattern for biological changes during a simulation.
- [ ] Decide separately whether stop/rebuild/state-migration is needed; do not smuggle it into a simple setter.
- [ ] Ensure editor replacements are transactional and return a new validated model definition.

Validation:

- two plants from one template use different carbon-allocation models;
- one exceptional organ uses a different leaf-growth or orientation model;
- an incompatible replacement fails with a contract error;
- a switching model changes algorithmic behavior while the compiled application graph remains stable;
- documentation clearly distinguishes configuration replacement from live biological switching.

Commit checkpoint: `feat: expose scoped plant model overrides` and, if implemented separately, `feat: add predeclared runtime model switching`.

### Task 9 — Connect the Bonito v5 editor to the native definitions

- [ ] Use Bonito v5 and the updated HTTP-compatible dependency set.
- [ ] Let the editor create/edit categories, initial physiological ages, applications, selectors, model parameters, plants, and heterogeneous scenes.
- [ ] Populate model choices from the registry; show unavailable extension points as unavailable rather than pretending implementations exist.
- [ ] Apply edits transactionally through PlantSimEngine graph-edit operations or equivalent validated reconstruction.
- [ ] Support loading and saving the versioned TOML format.
- [ ] Provide validation feedback next to the edited entity and retain unsaved-change/error state safely.
- [ ] Add an editor view that makes template defaults, instance overrides, and object overrides visually distinct.

Validation:

- a browser test creates two categories, changes a model on one plant, saves TOML, reloads it, and obtains an equivalent compiled scene;
- invalid categories, selectors, registry entries, and overrides are rejected without corrupting the current definition;
- the static editor/help export renders without a live Julia backend where promised.

Commit checkpoint: `feat: edit native plant templates with Bonito 5`.

### Task 10 — Build documentation with a real landing page

- [ ] Create a documentation landing page comparable in purpose—not copied in content—to the Bonito and Makie sites.
- [ ] Lead with what AMAPSim.jl does, a visual plant example, a short runnable native API example, and clear paths for new users, model authors, and legacy FPA users.
- [ ] Add a progressive quickstart from category definition to heterogeneous simulation.
- [ ] Add concept pages for axis category, physiological age at each scale, initiation, applications/selectors, templates/instances, and model replacement.
- [ ] Add a TOML schema/reference page and a registry/model-author guide.
- [ ] Add an explicit FPA import-only and compatibility-boundary page.
- [ ] Add interactive Bonito editor documentation plus a static fallback/export.
- [ ] Add end-to-end examples for static orientation, an environmental tropism or placeholder extension contract, carbon-allocation replacement, leaf-growth replacement, and heterogeneous scenes.
- [ ] Mark each model in examples as implemented, external, illustrative, or planned.
- [ ] Link relevant API docstrings and source pages; avoid duplicating a README as the entire site.

Validation:

- the documentation builds through Kaimon with no new warnings;
- all executable examples are tested;
- internal links and navigation work;
- the landing page renders correctly at desktop and narrow widths;
- static content remains useful when interactive Bonito elements are unavailable.

Commit checkpoint: make focused documentation commits throughout implementation, then finish with `docs: add native plant modeling guide and landing page`.

### Task 11 — Complete compatibility, validation, and handoff

- [ ] Run focused unit tests after each task and the full AMAPSim.jl suite at the end.
- [ ] Run the relevant PlantSimEngine suite against the dev dependency without modifying or committing PlantSimEngine unintentionally.
- [ ] Run documentation and Bonito browser/static-export tests.
- [ ] Add regression tests for stable category identity, meristem differentiation, heterogeneous scenes, overrides, TOML round-trip, and FPA import.
- [ ] Measure compilation/runtime/allocation regressions for representative small and branching scenes.
- [ ] Update changelog/release notes and migration documentation only when the actual public API is ready.
- [ ] Review every commit for scope and make the final handoff report evidence-based.

Validation:

- all required tests have recorded commands and terminal outcomes;
- no unrelated worktree changes are included in commits;
- documentation describes the shipped behavior, not planned behavior;
- the final commit history is a sequence of reviewable logical changes rather than one large commit.

Commit checkpoint: `test: validate native plant definition workflow`, with release documentation committed separately if appropriate.

## Definition of done

The goal is complete only when all of the following are true:

- an axis category is selected once at axis emission and never changes afterwards;
- every category has an initial physiological age;
- the apical meristem current physiological age may evolve independently;
- growth units retain production-time physiological-age snapshots;
- initiation/status outcomes are not encoded as categories;
- native definitions compile to PlantSimEngine rather than a second runtime;
- template, plant-instance, and object-level model replacements work with contract validation;
- runtime switching is implemented only through an honest pre-declared switch or an explicit migration workflow;
- heterogeneous scenes support different plant templates and model sets;
- native TOML exchange is versioned, deterministic, registry-backed, and does not evaluate code;
- FPA remains import-only and legacy mappings stay out of the public native API;
- the Bonito v5 editor edits the same native definitions and saves/loads TOML;
- the documentation has a genuine landing page, runnable guides, API/reference pages, and a static fallback;
- public examples never imply that gravitropism, heliotropism, biomechanics, or another model exists unless that implementation is actually available;
- implementation work was committed regularly in focused commits, with documentation kept in step with the API;
- final test, documentation-build, and performance results are reported with exact evidence boundaries.

## Explicit non-goals for this goal

- Writing FPA files or guaranteeing RAP/legacy AMAPSim round-trip compatibility.
- Adding coffee-specific trunk/primary/secondary semantics to the generic engine.
- Encoding arbitrary Julia code inside TOML.
- Reimplementing PlantSimEngine scheduling, dependencies, hard calls, lifecycle, or graph editing.
- Allowing an axis to change category during its lifetime.
- Claiming that all tropism or biomechanics model implementations already exist.
- Providing arbitrary hot-swapping of the application graph inside a running `Simulation`.
