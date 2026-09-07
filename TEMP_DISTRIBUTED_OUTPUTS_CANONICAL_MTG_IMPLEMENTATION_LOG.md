# Distributed outputs and canonical MTG implementation log

Status: active, temporary, and intentionally untracked.

Goal: implement `TEMP_DISTRIBUTED_OUTPUTS_CANONICAL_MTG_PLAN.md`.

This log records current-state evidence, commands, focused validations,
performance measurements, branches, commits, and unresolved failures. A test
timeout or interrupted command is not a pass.

## 2026-08-23 — Task 0 baseline audit

### Repository state before implementation

| Repository | Branch | HEAD | Upstream state | Worktree state |
| --- | --- | --- | --- | --- |
| AMAPSim.jl | `main` | `498015f29796289115e359e7dcf9346765026a23` | `origin/main`, ahead 48 | Only the five existing/new `TEMP_*.md` files are untracked. |
| PlantSimEngine | `multi-plants` | `676be76887d63cd3f5e4e0f79d02766168abf3b0` | exactly aligned with `origin/multi-plants` | clean |
| PlantGeom | `plantsimengine-multi-plant` | `fe5380bbfca8caef8c481120699392c0a6f8e651` | exactly aligned with upstream | clean |
| ArchimedLight | `main` | `72402a91250443412465b27653a96fca68f7e3ae` | exactly aligned with `origin/main` | unrelated `tmp.jl` is untracked and must be preserved |
| PlantBiophysics | `multi-plant` | `dbd04e0e9c4de4e061272aaa3885b5be0b9b51d3` | exactly aligned with upstream | clean |
| XPalm | `multi-plant` | `192e43f766150072376bea8910936f85511121ed` | exactly aligned with upstream | clean |
| MultiScaleTreeGraph | `master` | `fe0c875c3d503c35219283188ad5eb60d2d0e4f5` | exactly aligned with `origin/master` | clean |

Existing additional worktrees were recorded and must not be modified:

- PlantSimEngine: `/Users/rvezy/.codex/worktrees/eb9f/PlantSimEngine`, detached
  at `0bf138c7b4faade56adf6e2b7fbebd78e709c1b8`;
- ArchimedLight: `/private/tmp/ArchimedLight-gpu-remove-raycore`, branch
  `gpu-remove-raycore`, plus two detached Codex worktrees.

### Kaimon environments

- PlantSimEngine root session `090aae88`: PlantSimEngine 0.15.0, project
  `/Users/rvezy/Documents/dev/PlantSimEngine`, Revise active.
- PlantSimEngine test session `cb962ad3`: project
  `/Users/rvezy/Documents/dev/PlantSimEngine/test`, local PlantSimEngine 0.15.0,
  Revise active.
- PlantSimEngine benchmark session `9d45f1ab`: project
  `/Users/rvezy/Documents/dev/PlantSimEngine/benchmark`, local PlantSimEngine,
  PlantBiophysics, and XPalm, Revise active.
- AMAPSim session `6be13f8b`: AMAPSim 0.1.0 with local developed
  MultiScaleTreeGraph 0.15.5, PlantGeom 0.19.2, and PlantSimEngine 0.15.0.
- XPalm session `8dc9b630`: XPalm 0.6.1 with local developed PlantGeom 0.19.2
  and PlantSimEngine 0.15.0.
- PlantBiophysics session `a8e08cf9`: PlantBiophysics 0.18.0 with local
  developed PlantSimEngine 0.15.0.
- The attempted parallel startup of dedicated PlantGeom, ArchimedLight, and
  MultiScaleTreeGraph sessions did not establish three new sessions: PlantGeom
  hit a startup timeout, ArchimedLight reported an existing session, and the
  MultiScaleTreeGraph approval prompt expired. These are not validation results.

The PlantSimEngine audit reports Julia 1.12.1, Apple M3 arm64, 10 Julia threads,
and 38,654,705,664 bytes of RAM for the current Kaimon environment. All
comparative performance measurements must retain the same environment or record
the difference explicitly.

### Focused PlantSimEngine functional baseline

Executed through Kaimon session `cb962ad3` by passing one focused file to
`test/runtests.jl`:

| Test file | Result | Time |
| --- | ---: | ---: |
| `test-model-binding-inference.jl` | 16/16 passed | 11.9 s |
| `test-model-output-boundaries.jl` | 36/36 passed | 12.1 s |

An earlier attempt from the root PlantSimEngine Kaimon session failed before
tests because the root project does not contain the test-only `Aqua` dependency.
The test-project session is the correct runner; the failed attempt is not a test
failure in PlantSimEngine.

### PlantSimEngine execution baselines

Measurements used BenchmarkTools in Kaimon session `9d45f1ab`. Values below are
medians from the current clean HEAD and are local machine baselines, not portable
absolute performance requirements.

#### Immutable 256-leaf scenario, 48 continued steps

Setup: `setup_immutable_scenario_benchmark(nleaves=256, output_policy=...)`.
Execution: `benchmark_immutable_scenario_steps(simulation, 48)`, one evaluation
per sample, 15 samples.

| Output policy | Median | Memory | Allocations |
| --- | ---: | ---: | ---: |
| `:none` | 1,226,750 ns | 37,952 B | 1,324 |
| `:requests` | 1,332,208 ns | 894,016 B | 2,348 |
| `:all` | 1,297,334 ns | 894,048 B | 2,348 |

An immediately preceding 20-sample `:none` run measured 1,265,833.5 ns with
the same 37,952 B and 1,324 allocations, providing a first indication of local
timing noise.

#### Lifecycle: register one leaf and continue one step

Setup: `setup_lifecycle_hard_call_benchmark(usage=:zero,
performance=false)`. Execution: `benchmark_lifecycle_event`, one evaluation per
sample, 15 samples.

| Existing objects | Median | Memory | Allocations |
| ---: | ---: | ---: | ---: |
| 32 | 99,416 ns | 40,880 B | 757 |
| 5,000 | 586,334 ns | 996,320 B | 10,792 |

#### Raw carrier sequential sum

The benchmark used an inbounds scalar loop over 1,000 and 100,000 values. The
homogeneous carrier held `RefValue{Float64}`. The deliberately heterogeneous
fallback held `RefValue{Any}` and therefore measures the current boxed fallback,
not an optimized homogeneous workload.

| Carrier | Elements | Median | Memory | Allocations |
| --- | ---: | ---: | ---: | ---: |
| `RefVector{Float64}` | 1,000 | 633.6 ns | 0 B | 0 |
| `RefVector{Float64}` | 100,000 | 66,479.5 ns | 0 B | 0 |
| `ObjectRefVector` fallback | 1,000 | 12,958 ns | 16,000 B | 1,000 |
| `ObjectRefVector` fallback | 100,000 | 1,428,667 ns | 1,600,000 B | 100,000 |

The identity-aware homogeneous path must preserve the zero-allocation behavior
and remain within benchmark noise of `RefVector` iteration. The existing boxed
heterogeneous fallback is recorded separately and must not be used to justify a
regression in the homogeneous path.

#### Benchmark-local identity-aware wrapper prototype

A benchmark-only `AbstractVector` wrapper holding the existing `RefVector` and
the compiler-owned object-ID vector measured:

| Elements | Median | Memory | Allocations | Difference from immediately preceding `RefVector` median |
| ---: | ---: | ---: | ---: | ---: |
| 1,000 | 646.2 ns | 0 B | 0 | approximately +2.0% |
| 100,000 | 67,667 ns | 0 B | 0 | approximately +1.8% |

This supports an opt-in/contextual wrapper prototype, but the timings are a
small local sample and do not by themselves stabilize the API or prove a
regression budget.

#### Benchmark-local compiled output assignment prototype

Result-to-destination permutations were built outside the measured hot loop.
The assignments below mutate existing destination `RefVector` values and make
no allocations:

| Assignment | Elements | Median | Memory | Allocations |
| --- | ---: | ---: | ---: | ---: |
| exact stable order | 1,000 | 291.9 ns | 0 B | 0 |
| precompiled reverse permutation | 1,000 | 416.0 ns | 0 B | 0 |
| exact stable order | 100,000 | 39,583.5 ns | 0 B | 0 |
| precompiled reverse permutation | 100,000 | 47,375 ns | 0 B | 0 |

The checked arbitrary-ID path is therefore expected to compile and validate a
permutation at construction or lifecycle time, while the model call performs a
single typed pass.

#### Reusable benchmark infrastructure validation

The first implementation slice adds a benchmark-only identity wrapper and
identified-output assignment workloads to PlantSimEngine. The targeted
`distributed output benchmark API smoke` test passed 14/14 assertions in 1.0 s
through Kaimon session `9d45f1ab`. It checks exact and permuted assignment,
unknown and duplicate IDs, dimension mismatches, shared identity/carrier
storage, and zero allocations for homogeneous sequential iteration and
assignment.

The complete benchmark suite was loaded with downstream suites disabled, and
all nine new benchmark keys were present. Fresh measurements from that reusable
suite were:

| Workload | Elements | Median | Memory | Allocations |
| --- | ---: | ---: | ---: | ---: |
| `RefVector` sequential sum | 1,000 | 708 ns | 0 B | 0 |
| identity wrapper sequential sum | 1,000 | 708 ns | 0 B | 0 |
| `RefVector` sequential sum | 100,000 | 97,479 ns | 0 B | 0 |
| identity wrapper sequential sum | 100,000 | 95,354 ns | 0 B | 0 |
| exact assignment | 1,000 | 334 ns | 0 B | 0 |
| precompiled reverse assignment | 1,000 | 541 ns | 0 B | 0 |
| exact assignment | 100,000 | 51,041.5 ns | 0 B | 0 |
| precompiled reverse assignment | 100,000 | 52,062.5 ns | 0 B | 0 |

The 1,000-element measurements used 100 samples and the 100,000-element
measurements used 40 samples. A BenchmarkTools warning noted that `run` is
defined in `Base` but not public because the measurement called
`BenchmarkTools.run` directly; it did not invalidate the trials.

### First-slice documentation validation

An in-process `include("make.jl")` from the PlantSimEngine docs Kaimon session
could not execute Documenter's doctest capture because `IOCapture` attempted to
redirect output to Kaimon's `_CaptureIO`. The failure was a
`Base.RedirectStdStream(::KaimonGate._CaptureIO)` method error, not a content or
doctest assertion failure. A separate ordinary-stdio Julia subprocess was then
started from the same Kaimon session. That complete Documenter build succeeded
in 3 min 24 s: doctests, template expansion, cross-references, document checks,
indices, HTML rendering, and the search index all completed. It emitted only
the repository's size-threshold warnings for the public API page, one large
HTML example representation, and the search index. The captured build log is
`/tmp/plantsimengine-docs-build.log`.

### Confirmed first implementation direction

- The dedicated PlantSimEngine branch `distributed-output-targets` was created
  from `676be768` in the main checkout without creating a new worktree.
- Add reusable distributed-output microbenchmarks and a design record before
  changing the runtime.
- Keep the existing `RefVector` status carrier unchanged initially. Expose an
  identity-aware compiled/context view only where identity is requested.
- Reuse `CompiledModelInputBinding.source_ids`, lifecycle-maintained selectors,
  typed execution batches, and current object-ID ordering.
- Keep ordinary local outputs bit-for-bit on their current path.
- Implement distributed output ownership as a new destination index keyed by
  `(destination_object_id, variable)`, with columnar runtime destinations.
- Do not reuse `CallTargets` as the public abstraction and do not create dummy
  leaf or internode applications.

### PlantSimEngine commits

Both commits are on branch `distributed-output-targets` and contain only files
belonging to this goal:

| Commit | Subject | Validation before commit |
| --- | --- | --- |
| `9115044b` | `docs: define distributed output ownership` | complete Documenter build succeeded through a Kaimon-launched Julia subprocess; staged diff check passed |
| `2b6ac846` | `benchmark: establish distributed output baselines` | targeted benchmark smoke passed 14/14; all nine suite entries loaded and were measured; staged diff check passed |

### Remaining Task 0 work

- [ ] Receive and record the PlantGeom/ArchimedLight/PlantBiophysics source and
      baseline audit.
- [ ] Receive and record the XPalm/VPalm/AMAPSim source and baseline audit.
- [ ] Establish focused AMAPSim, XPalm, PlantGeom, ArchimedLight, and
      PlantBiophysics functional baselines before modifying each package.
- [ ] Establish representative downstream performance baselines before their
      migrations.
- [ ] Create each feature branch immediately before the first substantial
      change in that repository.

## 2026-08-23 — Task 2 identity-aware compiled `Many`

### Implemented contract

- `BoundMany` is an opt-in `AbstractVector` obtained with
  `bound_input(context, :input_name)`; the ordinary `Status` field remains the
  existing `RefVector` or `ObjectRefVector`.
- The view shares the compiler-owned `source_ids` and the existing carrier. It
  supports positional vector operations and explicit `ObjectId` lookup without
  copying either side.
- Compiled status views create the wrapper once. Execution targets, hard-call
  targets, and their reusable `RunContext` receive the compiled view; no
  selector, dictionary, or ID copy is added to the steady model call.
- Lifecycle append, removal, and reparenting reuse producer-qualified views in
  place. A non-monotonic or otherwise general rebuild replaces the view and
  keeps identities aligned. Temporal carriers are rebound when a status view is
  reconstructed.
- Public construction rejects duplicate or unsorted identities, mismatched
  lengths, and mismatched axes. Public indexing retains bounds checks while
  allowing callers to propagate `@inbounds` into the carrier.
- The public symbol inventory and coupling guide document the opt-in contract
  and warn model authors not to cache a view across a lifecycle barrier.

### Focused validation

All Julia commands below were launched through Kaimon. The latest focused
identity test passed 68/68 in 31.1 s and covers homogeneous and heterogeneous
carriers, empty-to-typed selection, monotonic and non-monotonic insertion,
producer-qualified in-place append/removal/reparenting, temporal `Many`, hard
calls, diagnostics, bounds, ID lookup, and zero-allocation compiled access.

| Test | Result |
| --- | ---: |
| `test-model-bound-many.jl` | 68/68 passed |
| `test-model-api-stabilization.jl` | 611/611 passed |
| distributed-output benchmark smoke | 18/18 passed |
| `test-model-binding-inference.jl` | 16/16 passed |
| `test-model-hard-calls.jl` | 92/92 passed |
| `test-model-output-boundaries.jl` | 36/36 passed |
| `test-model-previous-timestep-views.jl` | 62/62 passed |
| `test-unified-model-object-api.jl` | 694/694 passed |

The first expanded identity test run passed 63 checks and errored because the
new temporal test did not provide the required initial `signals` value on the
scene. Adding that required `PreviousTimeStep` initial state fixed the test;
the failed attempt was a test-fixture error, not recorded as a package pass.

An attempted Kaimon formatting pass reported that JuliaFormatter was not
installed in the selected environment. No dependency was installed and no
formatting result is claimed; `git diff --check` is clean and formatting was
reviewed directly.

The first Task 2 Documenter build reached cross-reference validation, then
failed because the new `BoundMany` docstring linked `Many` with `@ref` although
`Many` has no Documenter-visible docstring. The link was changed to plain code
text and a complete rebuild was started. That failed build is not a
documentation pass.

### Candidate performance

Measurements used a fresh Kaimon-launched Julia subprocess in the same
benchmark project and machine as Task 0. Immutable and lifecycle workloads used
15 samples and one evaluation per sample. Raw 1,000- and 100,000-element carrier
workloads used 100 and 40 samples respectively.

| Workload | Baseline median | Candidate median | Candidate memory / allocations | Interpretation |
| --- | ---: | ---: | ---: | --- |
| immutable `:none` | 1,226,750 ns | 1,254,916 ns | 37,952 B / 1,324 | +2.30%; within the previously observed 1,265,833.5 ns local-noise run, with identical allocations |
| immutable `:requests` | 1,332,208 ns | 1,312,584 ns | 894,016 B / 2,348 | -1.47%, identical allocations |
| immutable `:all` | 1,297,334 ns | 1,312,708 ns | 894,048 B / 2,348 | +1.19%, identical allocations |
| lifecycle, 32 existing | 99,416 ns | 77,875 ns | 40,976 B / 759 | faster timing; +96 B and +2 allocations at the lifecycle barrier |
| lifecycle, 5,000 existing | 586,334 ns | 525,833 ns | 996,416 B / 10,794 | faster timing; +96 B and +2 allocations at the lifecycle barrier |

Within the same candidate process, homogeneous sequential iteration was
allocation-free and measured identically at 1,000 elements (667 ns for both
`RefVector` and `BoundMany`). At 100,000 elements it measured 86,000 ns for
`RefVector` and 77,333.5 ns for `BoundMany`, a difference attributable to local
measurement noise rather than added wrapper work. The heterogeneous fallback
kept exactly the existing boxing allocations and measured +2.6% at 1,000
elements and +1.1% at 100,000 elements for the wrapper.

These results show no steady-state allocation regression and no reproducible
common-path slowdown. The two small lifecycle allocations occur only while
topology changes and are recorded for later lifecycle optimization rather than
hidden.

The first context-access microbenchmark returned an impossible 0.001 ns because
LLVM constant-folded a known context and result. That number was discarded.
The reusable benchmark was replaced by a paired full model execution: 100
continued steps over a 1,000-value `Many`, comparing the ordinary
`status.signals` kernel with a kernel obtaining `bound_input(context,
:signals)`. Both paths used 38,400 B and 600 allocations for the existing
simulation machinery. An initial 15-sample run measured 91,167 ns versus
93,458 ns (+2.51%). Two 50-sample repetitions with reversed measurement order
measured, respectively, 91,437.5 versus 90,666.5 ns (-0.84%) and 91,542 versus
93,500 ns (+2.14%). The direction changed with order and the combined result is
within local noise; no reproducible slowdown above the 2% investigation gate
was established. The focused benchmark smoke now passes 19/19.

### Pending before the Task 2 commit

- [x] Complete the latest Documenter build after adding the public API pages:
      the second complete build passed in 3 min 38 s with only the existing
      generated-size warnings.
- [x] Replace the constant-folded lookup with the paired full-kernel benchmark
      and repeat it in both measurement orders.
- [x] Inspect the staged implementation diff and commit the coherent runtime
      slice as `6e7350d0` (`feat: expose identities for compiled many bindings`).
- [x] Commit the benchmark slice as `657980da`
      (`benchmark: cover compiled many identity access`) after the 19/19 smoke
      and paired measurements.
- [x] Commit the documentation slice as `ef1436b1`
      (`docs: explain identity-aware many inputs`) after the complete
      Documenter build.

PlantSimEngine is clean at `ef1436b1` on `distributed-output-targets` after
these commits. Task 2 is complete; Task 3 can begin without carrying an
uncommitted runtime diff.

## 2026-08-23 — Task 3 compiled distributed output destinations

### Implemented compiler contract

- `ModelSpec(...; outputs_to=...)` accepts named `OutputTo` declarations with
  structural selectors, explicit `Required(T)` or `Default(value)` destination
  variables, and currently only `coverage=:exact`.
- The scenario plan compiles destination selectors and matchers once. Each
  resolved binding records the application, execution object, selected
  destination IDs, declarations, reference-backed columns, coverage, and
  lifecycle generation.
- Writer ownership is indexed by `(destination_object_id, variable)` and
  includes both ordinary local outputs and distributed destinations.
  Ambiguous writers are rejected unless existing `Updates(...; after=...)`
  semantics order distinct applications. Overlap within the same application
  is always rejected.
- All predictable declaration validation (writer ownership, manual-call-only
  plans, destination status representation, and required variables) runs
  before destination initialization. Existing values are never overwritten;
  only missing `Default` variables are added.
- Applications without `outputs_to` use dedicated zero-size plan/runtime
  singleton markers. No execution kernel or runtime target was changed in this
  task.
- Active distributed-output scenarios conservatively use a complete
  lifecycle recompile for now. The scene-wide binding cache uses a stable
  `Vector{Any}` shell so a `Simulation` keeps the same compiled type when an
  empty carrier becomes concrete or a new execution object adds a binding.
  Concrete output bindings will be attached to execution targets in the
  subsequent hot-path task.
- `Diagnostics.explain_output_bindings` separates execution objects from
  destinations, and `Diagnostics.explain_writers` reports local versus
  distributed ownership.

### Review findings and corrections

An independent read-only review found three pre-commit defects that the first
compiler-only tests missed:

1. `Tuple`-typed global destination bindings changed the concrete
   `CompiledCompositeModel` type after organogenesis and could not be stored
   back into `Simulation.compiled`.
2. A later destination with a non-`Status` value could fail after an earlier
   destination had already received defaults.
3. A manual-call-only application with zero current targets escaped the
   temporary distributed-output restriction.

All three were fixed before commit. The reviewer reran the original failing
`run! -> register_object! -> continue!` scenario through Kaimon and confirmed
`same_type=true`, one refreshed binding, and the new value `0.0`. The only
recorded non-blocking boundary is that a user-defined value whose `deepcopy`
itself throws is not covered by a transactional rollback guarantee.

### Functional validation

All Julia validation was launched through Kaimon-owned sessions or child Julia
processes started from those sessions.

| Test | Result |
| --- | ---: |
| `test-model-output-destination-declarations.jl` | 71/71 passed |
| `test-model-api-stabilization.jl` | 611/611 passed |
| `test-model-output-boundaries.jl` | 36/36 passed |
| `test-model-graph-view.jl` | 181/181 passed |
| `test-unified-model-object-api.jl` | 694/694 passed |
| distributed-output benchmark smoke | 24/24 passed |

The dedicated tests cover one scene, several plants, several execution
objects, empty destinations, default and required variables, homogeneous
columns, direct reference mutation, writer diagnostics, local/distributed
collisions, `Updates`, overlapping destination groups, lifecycle addition in a
live `Simulation`, a newly added Plant execution target, invalid status
preflight, and a manual-call-only plan with zero current targets.

### Performance validation

The Task 2 immutable/lifecycle/carrier benchmark was rerun unchanged after the
Task 3 compiler integration. The three immutable paths retained exactly the
same memory and allocation counts as Task 2:

| Workload | Task 3 median | Memory / allocations | Comparison |
| --- | ---: | ---: | --- |
| immutable `:none` | 1,258,167 ns | 37,952 B / 1,324 | +0.26% from the Task 2 candidate median |
| immutable `:requests` | 1,293,250 ns | 894,016 B / 2,348 | -1.47% |
| immutable `:all` | 1,281,333 ns | 894,048 B / 2,348 | -2.39% |
| lifecycle, 32 existing | 60,125 ns | 40,976 B / 759 | allocations unchanged; timing faster/noisy |
| lifecycle, 5,000 existing | 513,250 ns | 996,416 B / 10,794 | allocations unchanged; timing faster/noisy |

The paired 1,000-value, 100-step input benchmark also retained identical
38,400 B / 600 allocations for ordinary status and `BoundMany`; medians were
93,167 ns and 88,583 ns respectively. No reproducible execution regression
above the 2% investigation threshold was observed.

New Task 3 barrier benchmarks used 20 samples and one evaluation per sample:

| Workload | Objects | Median | Memory / allocations |
| --- | ---: | ---: | ---: |
| compile, no `outputs_to` | 1,000 | 104,041.5 ns | 23,056 B / 389 |
| compile active destination | 1,000 | 1,565,770.5 ns | 1,486,688 B / 34,819 |
| lifecycle add with active destination | 1,001 | 1,297,625 ns | 1,466,240 B / 31,905 |

The additional active cost occurs only at compilation or a lifecycle barrier;
no selector resolution, destination dictionary construction, or column rebuild
was added to a steady model invocation.

### PlantSimEngine Task 3 commits

| Commit | Subject | Validation before commit |
| --- | --- | --- |
| `5e59a73e` | `feat: compile cross-object output targets` | dedicated 71/71; API 611/611; output boundaries 36/36; graph view 181/181; unified API 694/694; independent review cleared |
| `070497e2` | `benchmark: cover distributed output compilation` | benchmark smoke 24/24; compilation/lifecycle and unchanged immutable measurements recorded |

The complete Documenter build passed in 3 min 31 s. The public API inventory,
`ModelSpec` documentation, coupling guide, diagnostics, and design record were
then committed separately:

| Commit | Subject | Validation before commit |
| --- | --- | --- |
| `7f802fd6` | `docs: describe distributed output destinations` | complete Documenter build passed in 3 min 31 s; `git diff --check` clean |

Task 3 is complete. Kernel access, automatic scheduling, history retention,
and final-state integration intentionally remain Task 4 rather than being
claimed by this compiler-only tranche.

## Task 0 ecosystem audit update — 2026-08-23

These audits were read-only. They establish repository state and concrete
migration points; they do not constitute test or benchmark evidence.

### PlantGeom, ArchimedLight, and PlantBiophysics

- PlantGeom was clean on `plantsimengine-multi-plant` at
  `fe5380bbfca8caef8c481120699392c0a6f8e651` (package 0.19.2).
- ArchimedLight `main` was at
  `72402a91250443412465b27653a96fca68f7e3ae`. Its untracked `tmp.jl` belongs
  to the user and must be preserved. Because that repository has several
  worktrees, implementation must not begin in the main checkout without a
  fresh worktree/branch audit and must still obey the user's no-new-worktree
  requirement.
- PlantBiophysics was clean on `multi-plant` at
  `dbd04e0e9c4de4e061272aaa3885b5be0b9b51d3`.
- The PlantGeom Kaimon session reported Julia 1.12.1 on Apple M3, but the audit
  did not complete a package test, benchmark, or exhaustive public-API
  inventory.

The remaining Task 0 work is to record the exact PlantGeom source-identity
contract, the actual ArchimedLight tabular result schema and aggregation
granularity, its current PlantSimEngine extension, the precise leaf inputs and
units expected by PlantBiophysics, and reproducible functional/performance
baselines. The scientific boundary remains: one scene light calculation, no
artificial per-organ light models; identity-keyed publication must distinguish
the botanical owner from scene elements and numerical mesh elements; area
aggregation is variable-specific, and PlantGeom's botanical area must remain
distinct from radiative discretization area.

### XPalm and VPalm

- XPalm was clean on `multi-plant`, tracking its remote, at
  `192e43f766150072376bea8910936f85511121ed`, with PlantGeom 0.19.2 and
  PlantSimEngine 0.15.0 in development mode.
- XPalm's carbon allocation and reserve models currently mutate parallel
  `Many` carriers positionally. Allocation, reserve filling/withdrawal, and
  plant-level bookkeeping duplicates are therefore concrete Task 9 migration
  targets once Tasks 3–5 stabilize identity-keyed outputs. Previous and
  current reserve values must remain semantically distinct.
- VPalm currently represents
  `Plant -> Stem -> Phytomer -> Internode -> Leaf`, with `Petiole`, `Rachis`,
  `Leaflet`, and geometric segments below the leaf. Canonical normalization
  must map `Stem` to `Axis`, attach `Leaf` to `Phytomer`, preserve optional
  botanical suborgans, avoid copying VPalm scale numbers, and aggregate
  submesh or leaflet radiation to the stable physiological `Leaf` consumed by
  PlantBiophysics.

No XPalm test or benchmark was run during this audit. Before Task 9, baselines
must cover carbon allocation, reserve operations, dynamic organ creation,
bounded whole-scenario behavior, and the agreed regression suite.

### AMAPSim repository and canonical-topology gap

- The Git repository is `AMAPSim.jl`, not its parent directory. It was on
  `main` at `498015f29796289115e359e7dcf9346765026a23`, 48 local commits ahead
  of `origin/main`, with no tracked modifications and the temporary planning
  files untracked and preserved.
- The native API, TOML format, scoped overrides, model replacement and
  metadata, Bonito editor, landing page, coffee tutorial, and functional
  light/photosynthesis/allocation tutorial already exist in committed work.
  Tasks 10–18 must migrate and extend those foundations rather than build
  competing APIs or documentation.
- The canonical topology is not implemented yet: `TestSite` still cannot be
  renamed mechanically to `Phytomer`; failed tests and cycle tails require a
  private developmental ledger. `Nature == 2` still means a generic simple
  immediate organ, not universally a leaf. The coffee mapping is a validated
  narrower case. A true canonical `Phytomer`, native `Leaf` materialization,
  VPalm normalizer, and importer-level immediate-organ mapping remain open.

Before Tasks 10–16, create a dedicated branch in the existing AMAPSim checkout
(no new worktree), preserve all temporary files, and record coffee native/FPA
topology, event order, geometry, TOML/editor/tutorial, timing, allocation, and
memory baselines. Task 0 therefore remains open even though repository and
migration audits are now recorded.

## PlantSimEngine Task 4 — scheduling, lifecycle, retention, and graph diagnostics

Task 4 was committed on `distributed-output-targets` as:

| Commit | Subject | Validation before commit |
| --- | --- | --- |
| `55f4db08` | `feat: schedule and retain distributed outputs` | focused runtime/declaration/binding/output/temporal tests 268/268; graph tests 208/208; API stabilization 611/611; unified API 694/694; independent correctness and performance reviews cleared |

The compiler now infers leaf consumers from scene- or plant-scale distributed
writers, resolves validated `Updates` chains to their final canonical writer,
and restricts an explicitly filtered `Many(...; application=.../process=...)`
to objects actually owned by that producer. This applies to ordinary and
temporal consumers, including `PreviousTimeStep`, `Integrate`, multirate
execution, initially empty selections, and disjoint multi-writer scenes.

Per-destination histories retain the existing key
`(producing_application_id, destination_object_id, variable)`. Requests,
`:all`, temporal dependency buffers, final state, and diagnostics now agree on
the organ status values. Addition, reparenting, and removal rebuild membership,
references, ownership, request targets, and streams at lifecycle barriers while
preserving private `:stream_only` state, temporal state, and already recorded
history. Active distributed scenarios still use a conservative full recompile
at a lifecycle barrier; incremental refresh remains a later optimization and
must not be claimed yet.

The non-strict model-graph compiler now uses the same output plans, input plans,
hard-call ownership, writer chains, and plan-level schedule edges as strict
compilation. Resolved graph edges point from a destination organ to the actual
scene or plant execution object rather than to a fictitious per-organ writer.

### Task 4 performance evidence

Measurements used Kaimon session `9d45f1ab`, Julia 1.12.1, Apple M3 aarch64,
10 Julia threads and 10 GC threads, the `benchmark` project, explicit warm-up,
`BenchmarkTools`, 20 samples and one evaluation per sample unless noted. Setup
and simulation construction were outside steady-state measurements.

Ordinary models retained exactly their Task 3 allocations. Median time changes
were +1.05% for `outputs=:none`, -0.13% for requested outputs, and -1.25% for
`:all`, all below the 2% investigation threshold. For 1,000 destinations,
compile without `outputs_to` was 89.667 microseconds / 23,056 B / 389
allocations; active compile was 1.662 ms / 1,487,584 B / 34,811 allocations;
and an add lifecycle refresh was 1.331 ms / 1,467,280 B / 31,898 allocations.
The apparent wall-clock deltas against the older Task 3 run were noisy; a
contemporary isolated comparison measured the Task 4 distributed phase 1.21%
faster, with +752 B and +8 compilation-only allocations.

Two investigated regressions were removed before commit:

- the global destination index now reuses an already sorted single binding and
  copies/sorts only when several bindings must actually be merged, removing
  about 1,039 allocations and 74 kB for 1,000 destinations; and
- output-stream initialization now distinguishes local application views from
  distributed destination statuses in constant time, eliminating an O(n^2)
  membership scan and reducing initialization of 1,000 retained streams from
  1.077 ms to 0.582 ms.

For a homogeneous scene writer, 1,000 leaves and 100 steps, steady medians were
0.936 ms with `outputs=:none` and 1.940 ms with `outputs=:all`. Retaining the
two output columns cost approximately 5.02 ns, 33.46 B, and 0.04 allocation per
output sample. The heterogeneous `ObjectRefVector` fallback was much slower
(21.60 ms none; 26.69 ms all, with substantial allocations) and should not be
used for intensive homogeneous scientific fields. No selector resolution, ID
copy, table construction, or hash lookup occurs in the homogeneous per-step
assignment/publication loop.

Task 4 is complete. The temporary direct access to compiler-owned destination
columns inside its probe model is intentionally replaced by the public,
columnar `OutputTargets` and `assign_outputs!` API in Task 5.

## PlantSimEngine Task 5 — keyed bulk output assignment

Task 5 was recorded on `distributed-output-targets` as three focused commits:

| Commit | Subject | Validation before commit |
| --- | --- | --- |
| `da6001ec` | `feat: add keyed output assignment` | final focused output-target tests 152/152; unified API regression 694/694 before the final internal heterogeneous-validation micro-optimization; benchmark and independent source reviews cleared |
| `840c31de` | `benchmark: cover distributed output execution` | cold benchmark smoke 56/56; exact, permuted, multi-column, heterogeneous, lifecycle, sparse-internal, and ordinary-path measurements recorded |
| `ab8df2eb` | `docs: document keyed output assignment` | Markdown and 11 Julia blocks parsed; complete Documenter build passed in 3 min 29 s |

`OutputTargets` is now a concrete per-execution-target view obtained with
`output_targets(context, :group)`. It exposes aligned IDs through
`object_ids(targets)` and destination carriers explicitly through
`targets.columns.<variable>`. `assign_outputs!` accepts either a
Tables.jl-compatible identified table or stable `ids` plus a `NamedTuple` of
columns. Coverage is exact; unknown, duplicate, extra, missing, incompatible,
and unsafe aliased results fail before status mutation. The result permutation
is cached by identity of an immutable ID carrier and is invalidated with the
output target at lifecycle refresh.

The implementation preserves the empty `NoCompiledDistributedOutputs` path
for ordinary applications. Homogeneous destinations use concrete
`RefVector{T}` columns. A true heterogeneous `ObjectRefVector` remains a
correct but explicitly non-intensive fallback; a final dispatch optimization
reduced its checked public path from roughly 35--38 times the direct loop to
1.68--1.87 times while preserving atomic conversion validation.

### Task 5 performance evidence and boundary

Authoritative final measurements used Julia 1.12.1 on Apple M3 in a freshly
restarted Kaimon benchmark session, with no concurrent Julia work. The cold
smoke passed 56/56. For 10,000 homogeneous destinations, one-column table and
lower-level assignments took about 10.54 microseconds versus 10.92 microseconds
for the direct loop, with zero bytes and zero allocations. Two-column
assignment took 18.63 microseconds versus 18.67 microseconds direct; the public
composition currently has a constant 32 B / 2 allocations per call, not a
per-destination cost. Exact and permuted one-column paths remained within
approximately -3.1% to +1.9% of the direct loop at 10,000 destinations.

For 10,000 genuinely heterogeneous destinations, checked assignment took
255.65 microseconds / 320,000 B / 20,000 allocations versus 149.63
microseconds / 160,000 B / 10,000 allocations for direct `ObjectRefVector`
mutation. This cost comes from the second conversion-validation pass required
for atomicity; the cached ID mapping and alias checks remain allocation-free.
High-volume scientific variables should therefore keep one concrete type per
destination group.

Ordinary-path allocations were strictly unchanged. Contemporary medians were
+0.70% for compilation without `outputs_to`, -0.27% for the ordinary Status
Many scenario, and -0.075% for the immutable scenario. The historical
BoundMany gate was +3.60% in time with identical allocations; the current
BoundMany case was still 1.23% faster than its Status control, and no Task 5
dispatch is present in this `NoCompiledDistributedOutputs` path. A requested
same-machine A/B against archived pre-Task-5 commit `55f4db08` could not be
completed because both Kaimon starts of the extracted benchmark environment
stalled during instantiation. This gate is therefore recorded as not causally
proven rather than claimed below 2%, and should be replayed on the stable CI
benchmark machine.

Task 5 is complete. PlantSimEngine is clean at `ab8df2eb`; Task 6 moves to
PlantGeom source ownership without changing the integer scene/raster identity
path.

## PlantSimEngine Task 6 prerequisite — stable source-object resolution

The PlantSimEngine prerequisite for compiling PlantGeom source owners was
committed on `distributed-output-targets` as:

| Commit | Subject | Validation before commit |
| --- | --- | --- |
| `55530eb5` | `feat: resolve registered source object identities` | focused identity tests 44/44; hard-call tests 92/92; unified model/object API 694/694; complete Documenter build; two independent correctness/performance reviews cleared |

The public `object_id(model, source)` API now resolves registered `ObjectId`,
`Object`, `Status`, MTG-node, and raw-ID carriers against the live registry.
`RunContext` and `Simulation` delegate to the same model-level contract. For an
MTG-backed model, the `id=` accessor is evaluated at adaptation or
organogenesis and the exact `Node -> ObjectId` association is retained in a
bidirectional adapter index. Attribute mutation, MTG relabelling, copied trees,
and duplicate raw node ids can therefore no longer redirect a source node to a
different runtime object. Removal clears both directions, and a later physical
node may safely reuse the removed `ObjectId` without reviving the old node.

`add_organ!` now validates its parent through this exact identity mapping before
advancing the MTG id counter or mutating either tree or registry. A copied or
foreign parent is rejected atomically. A `Status` instance registered on more
than one object is explicitly ambiguous for MTG and non-MTG models alike.
Hard-call node resolution uses the same retained mapping.

The first implementation accidentally built both identity maps inside the
standalone `objects_from_mtg` projection and immediately discarded them. A
review benchmark on 1,001 nodes measured +14.5% time and +90.8% allocations.
The final implementation statically separates a lightweight
`MTGObjectAccessors` projection from the tracked `MTGObjectAdapter` used only by
`CompositeModel(mtg)`. The final standalone path allocated exactly the same
295,040 B as the no-map reference and, against a faithful previous-HEAD proxy
that also computed `max_id`, improved from 466.9 to 429.8 microseconds while
removing 43,920 B. Warm registered-node lookup remains allocation-free.

PlantSimEngine is clean at `55530eb5`.

## PlantGeom Task 6 — durable scene source ownership

The PlantGeom ownership tranche was committed on `source-owner-identity` as:

| Commit | Subject | Validation before commit |
| --- | --- | --- |
| `9153bc8` | `feat: preserve source object ownership in scenes` | ownership 110/110; procedural geometry 72/72; scene placement 33/33; independent correctness and performance reviews cleared |
| `ca7e7ad` | `benchmark: cover scene source ownership` | focused six-case benchmark smoke; cold preparation, refresh, and scene-assembly measurements recorded |

`SourceOwnerKey(source_instance_id, source_node_id)` now gives each materialized
scene component a botanical owner independent of scene-node relabelling,
traversal order, and mesh-face order. Each insertion receives a fresh source
instance namespace, so copies of the same topology cannot collide. A retained
`source_owner` resolver supports compound organs such as several leaflet meshes
owned by one `Leaf`, including organs created after the initial insertion.

Ownership stamps are private scene-MTG attributes and are excluded from OPF.
Their validation is transactional: cross-instance reparenting, collision
rebasing, invalid retained resolvers, relabelling, and instance-counter overflow
are rejected before node ids, namespaces, or stamps are mutated. Reparenting
within one source instance remains valid. Duplicate source-instance namespaces
are rebased as complete roots, and an already foreign stamp cannot be hidden by
that rebase. A geometry attached directly to the `Scene` container is rejected
rather than silently omitted.

Scene compilation now carries ownership through the same traversal that
collects geometry jobs. It no longer performs a recursive MTG lookup per
geometry. Heterogeneous job sorting keeps the geometry sequence, mesh, node id,
and element count aligned. `SceneNodeData` remains an 80-byte concrete record;
the face-to-node raster path still uses integer scene-node ids only.

### PlantGeom ownership performance evidence and boundary

For 1,000 one-face organs, the realistic default `prepare_scene` path improved
from 3.391 to 2.042 ms on first preparation (-39.8%) and from 3.204 to 1.710 ms
on refresh (-46.6%). Default `make_scene` improved slightly from 7.549 to
7.458 ms (-1.2%). The deliberately minimal cold path with area, barycentre, and
source-topology summaries disabled increased from 0.967 to 1.085 ms (+12.2%)
while allocating fewer bytes; it pays once to create 1,000 durable node-local
ownership stamps. Its refresh improved from 0.921 to 0.872 ms (-5.3%). A
minimal full `make_scene` increased by 0.94 ms for 1,000 organs. This remaining
cold-only cost was investigated through phase measurements, typed attribute
access, `Val`-specialized summary paths, and transform hoisting. A root-level
registry was rejected because it weakened copy, reparent, and lifetime
semantics; there is no ownership lookup or allocation in the radiative
per-face/per-step loop.

The new documentation page parses successfully. The complete PlantGeom docs
build reached Documenter checks but is not green in the current docs
environment: the existing `PlantGeomPlantSimEngineExt` resolves a
PlantSimEngine version without `CompositeModel`, and an existing growth example
then calls `emit_phytomer!` through the obsolete `GraphSimulation` signature.
These failures are outside the ownership page and are recorded rather than
misreported as a successful build.

## PlantGeom Task 6 — explicit scene units

The units tranche was committed on the same PlantGeom branch as:

| Commit | Subject | Validation before commit |
| --- | --- | --- |
| `31d735e` | `feat: define explicit scene units` | units and organogenesis 53/53; ownership, placement, and procedural-geometry regressions passed; zero method ambiguities; independent review cleared |
| `aeef195` | `benchmark: cover scene unit conversion` | default, explicit-same-unit, and cm-to-m benchmark smoke and interleaved A/B measurements |

`SceneUnits(length=...)` records a scene length unit without wrapping vertices,
areas, or barycentres in Unitful quantities. `SceneGeometry{MTG,Mesh,T}` keeps
its existing type-parameter arity and historical six-argument constructors;
historical `SceneBuilder` constructors likewise default to metres. Public
`scene_length_unit` and `scene_area_unit` accessors expose the boundary.

`prepare_scene(...; units=...)` is metadata-only and `_refresh_scene!`
preserves the exact unit. `add_object!` and `add_plant!` accept
`geometry_length_unit`; they compute and validate one scalar conversion before
traversal, then apply `placement o unit conversion o existing geometry`.
Placement translations and domains are already in the scene unit. The default
and same-unit paths add no transformation layer. `transform_mesh!` now also
handles `ExtrudedTubeGeometry`, fixing the pre-existing omission for placement
as well as unit conversion.

Conversion is deliberately one-shot. Geometry created later inside an already
assembled scene must be expressed directly in the scene unit; replaying the
original conversion at refresh would double-scale existing organs. OPF's
default reader already converts historical centimetres to numeric metres, GWA
keeps raw coordinates, and scene-unit metadata is not serialized by OPF/GWA/OPS.
These boundaries and the required explicit conversions are documented.

### PlantGeom units performance evidence and boundary

For 1,000 one-face organs and 31 interleaved samples, the current default path
measured 5.607 ms / 5,811,248 B / 96,379 allocations, versus 6.816 ms /
6,346,736 B / 105,847 allocations for the faithful previous-path proxy and
6.232 ms / 6,338,832 B / 105,353 allocations in the recorded `ca7e7ad`
benchmark. The common path therefore improved. Explicitly declaring the same
unit was +1.64% over 51 samples with exactly identical bytes and allocations.
Actual cm-to-m conversion took 7.587 ms / 6,746,032 B / 112,836 allocations;
this is the explicit, one-time cost of attaching 1,000 conversion transforms.
Unitful itself allocated 32 B once per converted object and is never consulted
inside the organ traversal or scientific timestep loop.

The full PlantGeom suite passed all tests up to the existing PSE integration
test, which still references removed `PlantSimEngine.AppliesTo` and then
errors. The complete docs build had independently exposed the same stale
integration boundary. These are being migrated in a separate compatibility
commit; they are not claimed as green for `31d735e`.

PlantGeom is clean at `aeef195`. The next Task 6 tranche compiles
`SourceOwnerKey -> ObjectId` in the existing PlantGeom PlantSimEngine extension;
no additional PlantSimEngine core change is required.

## PlantGeom Task 6 — current PlantSimEngine integration and owner map

The stale PlantSimEngine example and OPS scene-root boundary were repaired in
separate commits on `source-owner-identity`:

| Commit | Subject | Validation before commit |
| --- | --- | --- |
| `2f6440e` | `docs: update PlantSimEngine growth workflow` | focused runtime example passed; targeted Documenter HTML build of the Growth API pages passed |
| `7b35960` | `fix: keep OPS scene roots geometry-free` | focused OPS/source-ownership regressions passed |

The compiled source-owner mapping was then committed as:

| Commit | Subject | Validation before commit |
| --- | --- | --- |
| `445161b` | `feat: compile scene owners to model objects` | source-owner map 49/49; scene ownership 110/110; allocation-free warm lookup and freshness checks |
| `d0fffac` | `benchmark: cover source-owner model mapping` | 1k/10k smoke; allocation-free lookup and freshness; `git diff --check` clean |

`compile_source_owner_map(scene, runtime)` now resolves each unique
`SourceOwnerKey` through PlantSimEngine's registered `object_id` contract and
returns a read-only compiled map. The default form uses the exact roots retained
inside the assembled scene. Explicit `source_roots` and `object_resolver`
variants support copied/assembled scenes without ever assuming that a source
node integer is itself a PlantSimEngine `ObjectId`. Compilation is
transactional and rejects dirty lifecycle state, missing or foreign nodes,
ambiguous roots, and a model or scene revision change during resolution.

Freshness is an O(1) comparison of scene/model identity, scene version, model
revision, and the PlantSimEngine dirty-binding flag. A stale map is replaced at
a lifecycle barrier rather than mutated in place. Multiple mesh components may
share one source owner, and several source-owner keys may intentionally resolve
to one runtime object; aggregation remains the responsibility of the radiative
adapter.

For three components per owner, compiled-map construction measured 0.369 ms at
1,000 owners and 7.072 ms at 10,000 owners when the runtime model used the exact
assembled scene. The explicit-root path measured 0.603 and 9.975 ms; a complete
invalidate-and-rebuild barrier measured 0.624 and 9.563 ms. At 10,000 owners,
compiled lookup measured 7.38 ns and the freshness check 26.7 ns, both with
zero allocation. All allocated work remains at compilation or a lifecycle
barrier. PlantGeom is clean at `d0fffac`.

## ArchimedLight Task 7 — stable component and owner-keyed results

The first ArchimedLight tranche was committed on `scene-distributed-outputs`
as:

| Commit | Subject | Validation before commit |
| --- | --- | --- |
| `b9a817f` | `feat: key light results by source object` | component values 127/127 in a fresh Kaimon session; broader focused groups 198/198 and 287/287; inferred, allocation-free buffer refill after warm-up; independent review cleared |

Every prepared attributed scene now snapshots immutable
`LightComponentMetadata`: scene-node id, PlantGeom `SourceOwnerKey`, and the
positive finite radiative mesh area used by the light solver. The snapshot is
shared by all steps for that scene generation and remains valid after a later
`update_scene!`. Historical manually constructed scenes remain executable with
`component_metadata = nothing`; they fail only if an identity-aware publication
is requested. Non-metre PlantGeom scenes are rejected before radiative
preparation because ArchimedLight's numerical contract is metres.

`component_values` is a typed Tables-compatible column table at component or
source-owner level. It exposes all incident and absorbed PAR/NIR initial/total
flux and quantity metrics, the explicit `radiative_mesh_area`, and the derived
scientific variables `Ra_SW_f = Ra_PAR_f + Ra_NIR_f` and
`aPPFD = Ra_PAR_f * J_to_umol`. Quantity metrics are summed during owner
aggregation; flux densities are weighted by radiative mesh area. The public
compiled aggregation plan copies and wraps its identity/mapping arrays as
read-only and validates them before any `@inbounds` kernel can use them.

`component_values!` supports a reusable buffer, validates its whole schema and
generation before the first mutation, rejects aliased or read-only custom
columns, and refills the stable case without allocation. The previous CSV
helper remains available for compatibility. The OPS import path also assigns
unique runtime scene ids before dense relabelling while retaining historical
`source_topology_id`, so two assembled instances with identical raw source ids
no longer collide.

The package's isolated test/Aqua environment still resolves the registry
PlantGeom release rather than the local SourceOwnerKey implementation; that
environment therefore cannot yet precompile this tranche. Fresh local-source
Kaimon validation is green, but a full release-environment suite is deliberately
not claimed until dependency revisions are published or explicitly resolved.
The next tranche is the single-scene PlantSimEngine model and its keyed
publication to leaf statuses; no per-organ copy model will be introduced.

The component-output benchmark was committed separately as
`584011d benchmark: cover keyed light component outputs`. Its stable refill is
allocation-free for both 1,000 components / 250 owners and 10,000 components /
2,500 owners. The 10,000-component median was 1.08–1.12 ms, with minima of
0.877–0.884 ms; owner-map compilation took 0.185 ms only at the topology
barrier. Rebuilding the same table on every call allocated 369,792 B in 54
allocations and was not faster: refill was equivalent at the minimum and
2.5–5.9% faster at the median. The benchmark deliberately separates the raw
16-dictionary read lower bound, which performs neither keyed aggregation nor
18-column publication and is not treated as a regression baseline.

## PlantGeom exact-owner correction for raw assembled scenes

PlantGeom commit `26373fe` (`fix: resolve only stamped scene owner nodes`)
closes an exact-scene ambiguity discovered by the ArchimedLight/PSE integration.
An unstamped assembly wrapper can have a current scene-local node id equal to a
descendant's retained source id; it is not, however, an exact source-owner
anchor. The PSE extension now considers only nodes carrying an explicit
`_SceneSourceOwnership` provenance stamp, validates that stamp against the
source-root namespace, and constructs `SourceOwnerKey` from the retained
source identity rather than from scene-local ids.

The focused regression covers a raw mesh inserted as a `Leaf`: the wrapper and
leaf collide numerically on id `2`, yet `SourceOwnerKey(1, 2)` resolves only to
the registered leaf object. Cascaded ownership remains supported (for example,
a leaflet owned by a leaf whose own geometry is owned by the plant). Fresh
Kaimon validation passed 165/165 assertions across scene ownership and
source-owner mapping; `git diff --check` was clean before commit.

## PlantSimEngine wide-output performance correction

ArchimedLight's seven-column coupling schema exposed a generic allocation in
PlantSimEngine's cross-column alias preflight. The recursive tuple validator
crossed the compiler's practical inference limit for wider schemas and
allocated on every otherwise stable identified assignment. Commit `6f8dcdd5`
(`perf: eliminate wide output alias allocations`) replaces that recursion with
a generated, statically unrolled cross-product while retaining the full
source-by-destination alias check, safe exact self-assignment, and cold-path
atomic error diagnostics.

The complete OutputTargets API file passed 160/160 assertions. New exact and
permuted guards require zero allocation after warm-up for both seven and
nineteen columns. Commit `f4930fe5` (`benchmark: cover wide identified output
assignment`) adds end-to-end 1,000-destination benchmarks for those two schema
widths. Their complete `continue!` steps retained only the pre-existing PSE
framework cost (384 bytes in six allocations) for one, seven, and nineteen
columns alike; the identified assignment itself remained allocation-free.
Measured medians were 0.875 microseconds for one column, 9.291 microseconds for
seven, and 24.771 microseconds for nineteen, including 1,000 destination writes
per column and scheduler overhead.

## PlantGeom owner-map boxing correction

PlantGeom commit `a7dc58a` (`perf: avoid boxing compiled owner maps`) changes
the private compiled source-owner map to pointer semantics while retaining its
read-only public dictionary API. The immutable wrapper had been boxed when an
ArchimedLight scene kernel retrieved it from a concretely cached execution
plan; this cost 64 bytes per stable light step even though lookup and freshness
were otherwise allocation-free. A fresh Kaimon process reran the focused scene
ownership and source-owner map suites without error, including their zero-
allocation warm lookup and freshness guards. PlantGeom is clean at `a7dc58a`.

## ArchimedLight Task 7 — one scene writer with distributed organ outputs

The scene-scale PlantSimEngine integration is committed on
`scene-distributed-outputs` as:

| Commit | Subject | Validation before commit |
| --- | --- | --- |
| `b9904a0` | `feat: publish scene light outputs to organs` | fresh local-source Kaimon validation; stable adapter allocation exactly equal to `run_light(...); nothing` for both seven- and nineteen-column schemas; independent review cleared |
| `5035b59` | `test: validate dynamic light output targets` | 105/105 focused integration assertions in a fresh Kaimon process using PSE `f4930fe5` and PlantGeom `a7dc58a` |
| `379d458` | `docs: explain scene light output coupling` | all Julia blocks in the new guide and corrected output page parsed; full Documenter build not claimed because the docs session start was interrupted |
| `1f85186` | `benchmark: cover scene light output publication` | 42 benchmarkables loaded, including 16 PSE cases; 760 steady/lifecycle samples completed without error |

`ArchimedLightModel` is a scene-scale PlantSimEngine kernel. Its caller keeps
the application name, execution selector, cadence, and `outputs_to`
declaration in the ordinary `ModelSpec`. The `:coupling` schema publishes seven
organ-owned columns (`Ri_PAR_f`, `Ri_NIR_f`, `Ra_PAR_f`, `Ra_NIR_f`,
`Ra_SW_f`, `aPPFD`, and `radiative_mesh_area`); `:full` publishes nineteen.
`Ra_SW_f` is derived as PAR plus NIR, `aPPFD` from absorbed PAR, and
`radiative_mesh_area` remains explicitly distinct from botanical area.
`sky_fraction` is deliberately absent because ArchimedLight's current
zero-to-one sky-view metric has not been shown equivalent to Monteith's
two-face zero-to-two factor.

The extension maps PlantGeom source owners to registered destination
`ObjectId`s once per stable scene generation, filters ground and other
non-target components from publication without removing them from the solver,
coalesces several components or source keys by target, and uses exact
`assign_outputs!` publication. Flux densities are radiative-area weighted and
quantities are summed. A selected target without mapped radiative geometry is
rejected before solver execution and before any status mutation. Target order,
MTG traversal order, and raw node integers carry no semantics.

Forcing is a canonical same-cadence `SkyState` boundary: azimuth and elevation
in degrees, non-negative PAR/NIR irradiance, a direct fraction in `[0,1]`, and
the positive fixed step duration supplied by PlantSimEngine. Scene or runtime
revisions trigger only lifecycle-path recompilation. A same-object scene-
version change without a provider is rejected because invalidating a light
cache does not rebuild geometry; an unrelated runtime revision may be
acknowledged by a provider returning the unchanged scene without destroying the
radiative cache. One mutable kernel cannot be shared by two CompositeModels or
two execution Scene objects.

The final hot cache is concrete and holds no `Any`-typed runtime plan. In a
fresh restart, a one-triangle stable step allocated 17,344 bytes for direct
`run_light(...); nothing` and exactly 17,344 bytes through the complete PSE
adapter in both coupling and full schemas. The adapter therefore adds zero
bytes per stable step beyond the light solver. On this deliberately tiny
fixture it added about 0.5 microseconds for seven columns and 1.3 microseconds
for nineteen.

The committed benchmark now covers 1, 100, and 1,000 illuminated leaves. The
coupling and full kernels allocate exactly the same number of bytes as the
direct light solve at every size, and publication alone is allocation-free.
For 1/100/1,000 leaves, direct medians were 3.688/26.417/382.625 microseconds,
the seven-column kernel 3.959/31.667/405.438 microseconds, and the nineteen-
column kernel 5.458/33.021/426.250 microseconds. The fixed publication work is
therefore visible against this deliberately cheap no-scattering solver and is
not described as a sub-two-percent CPU result. It replaces an external copy or
join rather than adding work to a direct solver with identical semantics; the
downstream PlantBiophysics comparison is the relevant end-to-end gate. Public
`continue!` adds the existing fixed PSE framework cost of 528 bytes in six
allocations, independent of leaf count and schema width. A 100-to-101 leaf
lifecycle refresh took a 1.552 ms median, invoked the scene provider exactly
once, rebuilt 101 destinations, and illuminated the new leaf.

## AMAPSim Task 10 — developmental-site and nature-2 characterization

Commit `1ab6b94` (`test: characterize developmental sites and immediate
organs`) records the pre-canonical migration boundary. Hermetic synthetic
fixtures cover realized, failed, and cycle-tail tests plus immediate, delayed,
and traumatic branching. The assertions retain event order, direct bearer
axis/internode identities, whorl and geometry inputs, and bud placement. The
focused file passed 146/146 assertions: 46 developmental-site, 82 branching,
and 18 nature-2/coffee checks.

The characterization exposed and fixes a pre-existing materialization defect:
cycle-tail counters had already been added to the state before the main
`TestSite` and realized `Internode` were created. That made the main site share
or skip the tail rank and could give the internode the final post-tail
`OrganIndex`. Main growth-unit, cycle, and axis ranks are now derived by
subtracting the planned tail count; tail ranks start immediately afterwards.
The complete architecture-model suite passed 488/488 after the correction,
and the pure development kernels passed 106/106.

The historical scope is deliberately conservative. Source inspection shows
that numeric nature 2 is `SimpleImmediateOrgan`, cannot branch, may be pending
with zero realized internodes, and has an explicit legacy geometry path for
more than one internode. A synthetic coffee-derived variant confirmed counts
of 0, 2, and 3 internodes without child axes. The unchanged validated coffee
profile is narrower: at horizon one its 20 nature-2 axes comprise six pending
and fourteen one-internode axes, with no child axis. Therefore only that
declared profile supports a one-realized-production-to-one-`Leaf` importer
rule; no global nature-2-to-leaf conversion is accepted.

## PlantBiophysics Task 8 — direct scene-light coupling

PlantBiophysics branch `scene-light-coupling` records the downstream coupling
in two focused commits:

| Commit | Subject | Validation before commit |
| --- | --- | --- |
| `b7a4158` | `test: couple scene light to leaf biophysics` | 133/133 focused integration assertions through Kaimon; independent final review cleared identity, template, lifecycle, and history invariants |
| `6d57b68` | `docs: explain scene light coupling` | Markdown parsing and `git diff --check` clean; scientific shortwave and sky-view contracts reviewed independently |

One scene-scale ArchimedLight writer now feeds ordinary leaf FvCB and the
Monteith to FvCB to Medlyn hard-call chain through PlantSimEngine's distributed
outputs. The test deliberately reverses source-owner order relative to target
`ObjectId` order, so a positional implementation cannot pass. It asserts
`Ra_SW_f = Ra_PAR_f + Ra_NIR_f`, `aPPFD = 4.57 * Ra_PAR_f`, and keeps
`sky_fraction` as explicit scenario state in the Monteith two-face range
`[0,2]`; ArchimedLight does not publish that scientifically distinct variable.

The dynamic case mounts two genuinely different FvCB parameterizations through
two `CompositeModelTemplate`/`ObjectInstance` pairs. After two light steps it
rebuilds the radiative scene with a third leaf, registers that leaf in the
second instance, and continues once. The provider is invoked exactly once, the
new leaf receives light, assimilation, and stomatal conductance in that same
step, and its three retained histories begin only at its appearance time.

Against the prior keyed manual copy reference, five 100-step comparisons gave
distributed/manual time ratios from 0.823 to 0.872 (median about 0.864) and
stable allocations of 19,408 versus 22,160 bytes. The distributed path was
therefore about 13.6% faster in this fixture and added no performance
regression. No PlantBiophysics source, package project, or manifest change was
needed; the integration suite remains explicit and opt-in against the sibling
development packages.

## AMAPSim Task 11 — private developmental ledger

Commit `bbc2cc9` (`refactor: separate developmental tests from botanical
topology`) adds one private, inline `DevelopmentSiteRecord{T}` per numerical
developmental test. It records event and bearer provenance, zone and rank
context, the realized/failed/cycle-tail outcome, an optional legacy TestSite
identity, and an optional realized-organ identity. The type and its enum are
intentionally absent from `AMAPSim.Modeling.API`: the ledger is private
correspondence state, not a second public topology or scheduler.

One compact typed batch is computed and fully rank-validated from developmental
state and plan before any MTG mutation. The same batch drives legacy TestSite
attributes and the ledger, so records no longer read or require a public
TestSite. It correctly handles a stop at neoformed-zone entry with no main test
and preformed cycle-tail fills. The optional legacy identity can be `nothing`;
a realized outcome still requires a realized object. Main tests precede their
tails deterministically, and `event_trace` is pushed before ledger records so
every `trace_index` already exists.

Mutable branching state was deliberately removed from the immutable record.
Delayed and traumatic scans may decide it during a later event, so copying its
creation-time value would become stale. Legacy TestSite state remains the
compatibility authority until that branching provenance receives a separate
append-only migration before TestSites are removed.

Fresh Kaimon validation passed 90/90 ledger assertions, 146/146 legacy-site
characterization assertions, 106/106 pure development-kernel assertions, and
488/488 architecture-model assertions. Coverage includes node-free record
construction, exact Float32/Float64 ledgers, context ancestry, no-main tails,
strict positive ranks, impossible tail counts, and a realized main followed by
a tail whose `OrganIndex` and all ranks remain consecutive.

The first implementation exceeded the budget on a 4,000-site workload: 411.19
ms versus a 399.23 ms no-append proxy (+3.00%), with +2.28% memory and +1.71%
allocations. That triggered the node-independent batch refactor rather than an
exception to the gate. The final record is 176 bytes and the retained payload
for exactly 4,000 records is 704,000 bytes. Final on/off medians were 368.49
versus 367.14 ms (+0.37%), 210.54 versus 208.38 MB (+1.04%), and 3,735,050
versus 3,731,449 allocations (+0.10%). Compared with the pre-refactor
no-append proxy, the final enabled path was faster and only +0.45% in memory;
that proxy is explicitly not claimed as a checked-out `1ab6b94` A/B, but it
uses the same generator, fixture, machine, and Kaimon workflow and makes the
resolved >2% finding visible.

## AMAPSim Task 12 — canonical realized phytomer topology

Task 12 is committed on `canonical-botanical-mtg` as two bisectable changes:

| Commit | Subject | Scope |
| --- | --- | --- |
| `b3a7f5a` | `feat: introduce canonical phytomer topology` | schema v0.2, normalization and validation, developmental materialization, geometry, native templates, MTG/OPF/tables/manifests, fixture v3 migration, tests, and exact dependency pins |
| `d77f2c9` | `docs: explain canonical phytomer topology` | canonical botany, legacy/import boundaries, I/O and ID compaction, validation evidence, release ledgers, and the revised botanical map |

Successful numerical tests now materialize one real `Phytomer` with sibling
`Internode` and `Bud` organs. Failed tests and cycle-tail records remain in the
private developmental ledger and never masquerade as botanical nodes. Separate
contiguous botanical ranks and legacy developmental-test ranks preserve both
native selectors and historical correspondence. Schema v0.2 accepts optional
intermediate hierarchy slots, validates canonical ownership and ranks, and has
an explicit v0.1/TestSite normalization boundary.

Sparse MTG output initially exceeded the strict two-percent performance gate.
The resolution was not a waiver: MultiScaleTreeGraph commits `e7f4ecd2`
(`fix: invalidate traversal caches after topology changes`) and `51bf756a`
(`perf: streamline columnar MTG I/O`) add cache-safe traversal, typed summary
and writer paths, a faster parser, and opt-in preorder-aligned feature
overrides. AMAPSim now remaps only its five topology-local reference columns at
serialization time, leaving `SourceNodeID` and `EventID` in their own
namespaces and never mutating or copying the source topology. Final P5/P4
ratios were 0.94/1.00/1.00 for dense 1k, 0.99/1.00/1.00 for dense 10k,
0.25/0.35/0.31 for sparse 1k, 0.27/0.34/0.31 for sparse 10k, and
0.62/0.60/0.46 for branching (time/memory/allocations); all outputs, round
trips, and source signatures were exact. MTSG passed 630/630 tests.

PlantGeom commit `db5cb8e` (`Deprecate misleading phytomer emission API`)
promotes `emit_internode_leaf!` as the truthful low-level component API while
keeping `emit_phytomer!` as a deprecation wrapper in core and PlantSimEngine
paths. Focused, compatibility, depwarn, doctest, and full gates passed,
including 958/958 full-suite assertions. Its isolated performance ratios were
at most 1.0000. ArchimedLight commit `da157b3` updates the interactive tutorial;
all 14 dependent blocks and a mono-page Documenter build passed against the
committed PlantGeom source.

The final AMAPSim gate used Julia 1.12.1 and a hash-pinned inventory of 198
unique TestItemRunner items in 35 files. Ten disjoint Kaimon batches passed
3,421/3,421 assertions with zero failures, errors, or broken tests in a summed
54m41.986s; the 13 reference-fixture items contributed 457/457 assertions.
The complete documentation build then passed for 41 pages and 43 Bonito states,
followed by the independent static-export check. Fixture, parameter, expected,
asset, workflow, dependency, and source guards remained stable throughout.
No repository was pushed, and all six `TEMP_*` planning/log files remain
deliberately untracked.

## 2026-08-24 Task 13 reconciliation — native developmental organ symbols

### Authority, interrupted work, and preserved checkout

The complete revised plan was reread from
`TEMP_DISTRIBUTED_OUTPUTS_CANONICAL_MTG_PLAN.md`; its SHA-256 is
`597c206e1fda84dda5154d9460572b70fae5f0afac5c0cdc76c8fe869fa8cc4c`.
The section `Authoritative 2026-08-24 native-organ design change` supersedes
the example-owned, post-simulation coffee Leaf materializer as the canonical
Task 13 strategy. This reconciliation entry is deliberately recorded before
rewriting or deleting any implementation.

The cancelled Task 13 ABBA under
`/private/tmp/amapsim-task13-ab.4a5dGr` is historical evidence only. Its first
baseline and first candidate legs completed; the second candidate leg was
cancelled and terminated; the final baseline leg and comparison never ran.
Fresh process inspection found no command containing that bundle path, runner,
or launcher, and Kaimon had no running evaluation. The AMAPSim session
`181b8f1d` remained connected and idle. The incomplete ABBA is therefore not a
performance result and will not be resumed for the changed architecture.

The repository remained on `canonical-botanical-mtg` at
`d77f2c9cf4b771ed7921f9bb668c223c54a4b6e8`. No reset, checkout, branch change,
stage, commit, or Julia execution occurred during this audit. The preserved
tracked diff contained 32 files, 3,440 insertions and 324 deletions, with
binary-diff SHA-256
`bb1a45d77d508791182af7fe255500391bfe759a54a762d7f0f250d1ab418900`.
All six pre-existing untracked `TEMP_*` files remained present. The clean
sibling revisions remained MultiScaleTreeGraph `fd4edb5287649b91684b63377a89a36a6675925d`,
PlantGeom `44a44036c761d32ab4e9a3d5711fb4e6eee12feb`, PlantSimEngine
`e3568c0898aa33d76b0a9f24a0f185f015dee419`, and PlantMeteo
`b6bc3cfc257fa7806559e806b08223b2b1ea2b02`.

The previous targeted results — 807/807 core assertions, 269/269 coffee and
benchmark assertions, the ecophysiology horizon-one smoke, MTSG 638/638, and
PlantGeom 971/971 — describe the preserved post-hoc implementation only. They
remain useful regression oracles but do not validate direct developmental Leaf
emission.

### Current execution path and ownership decision

The audited ordinary path is:

```text
LateralProductionParameters (no product declaration yet)
  -> immediate / delayed / cycle-delayed / traumatic branch plan
  -> _initialize_lateral_bud_state
  -> ApicalBudState (no product declaration yet)
  -> ordinary scheduled apical event
  -> _materialize_apical_test!
  -> emit_internode! with :Internode hard-coded
  -> PlantSimEngine registration in the same topology transaction
```

`LateralProductionParameters` is therefore the smallest existing normalized
developmental-program object that can own `organ_symbol`. Its compatible
constructor will default to `:Internode`. `_initialize_lateral_bud_state` will
copy that declaration once into `ApicalBudState`; the initial/root state will
use the same compatibility default. The event queue, event time, branch plan,
random draws, whorl slots, axis and Bud symbols, and scheduling order will not
consult or change the declaration. Only the realized product-node boundary
will consume it.

This is botanical identity only. It will not choose a prototype, dimensions,
physiology, lifecycle, multiplicity, arrangement, or subordinate topology.
The present `internode` local/result spelling and several internode counters
also require a later explicit split between genuinely internode-specific
behavior and generic realized-product provenance; they must not silently make
every new symbol behave like wood.

Both selected types are exported through `AMAPSim.Modeling`. Adding a field
must therefore preserve the historical four-argument
`LateralProductionParameters` constructor and the previous positional
`ApicalBudState{T}` construction by forwarding them to `:Internode`; the new
declaration is opt-in and cannot turn a source-compatible extension into a
silent API break. The four lateral planners must pass the selected program's
symbol without moving any initialization or sampling call. `deepcopy` and the
existing child-state registry then carry it without a per-event lookup.

The first generic emission slice must also guard three neighboring assumptions:
`_update_axis_dimensions!` remains Internode-only; a non-Internode product is
not eligible as the woody bearer required by immediate/delayed/traumatic
branching; and the canonical direct-product validator is separated from the
legacy-import rule that intentionally requires an Internode. A Flower or Leaf
may be an ordinary realized product, but symbol choice alone must never make it
wood or a branch bearer.

### Retained unchanged

The following parts of the current Task 13 diff are generic or independently
correct and are retained:

- collection of real `Leaf` nodes in the canonical validation context;
- PlantSimEngine's one-node/one-status identity contract and the assertions
  that a registered status refers to the exact MTG node;
- imported `OrganState`, `OrganKind`, and `GeometryPrototype` string-to-Symbol
  normalization;
- output rows identified by `organ_id`, `organ_symbol`, and `organ_index`, Leaf
  counts in summaries, and separate Internode/Leaf manifest counts;
- OPF retention of an inactive native Leaf without geometry, plus rejection of
  an inactive organ that still carries geometry;
- generic geometry-coordinate and measure validation and the rule that a native
  Leaf owns its own geometry, dimensions, source identity, and lifecycle;
- per-cell geometry cleanup for `ColumnarAttrs`, including frame, light-vector,
  insertion, and bending fields, which prevents cross-plant column deletion;
- the conditional refresh of `PrimaryGrowthDiameter` during continued axis
  development;
- `Many(scale=:Leaf)`, `model_objects(...; scale=:Leaf)`, and the direct
  PlantBiophysics/light selection boundary without `Nature`, `OrganKind`, or
  coffee-profile knowledge;
- generic benchmark/provenance infrastructure, direct-dependency reporting,
  OPF removal of `plantsimengine_status`, the MTSG subtree-merge correction,
  and every unrelated Task 12 or cross-package change.

The strongest retained regression cases are the autonomous-Leaf output-table
fixture, the Leaf-aware manifest fixture, the inactive-Leaf OPF round trip, the
primary-diameter continuation test, and the ecophysiology selectors. They are
kept even while their surrounding coffee fixtures are rewritten.

### Retained contract, adapted implementation

The following behaviors remain requirements but currently obtain them through
the superseded adapter and must be reimplemented against the directly emitted
product:

- Leaf geometry ownership and `SourceNodeID`: the direct Leaf becomes both the
  source product and geometry owner; no `PlacementInternodeID` lookup is needed;
- lifecycle registration: the ordinary developmental transaction, not an
  example post-pass, must create the Leaf status and dirty bindings exactly
  once;
- canonical validation: keep a realized product under its authoritative
  `Phytomer`, at organ scale, with valid link/state/prototype, but do not impose
  `WhorlSlot == OrganIndex == index` merely because the symbol is `Leaf`;
- canonical Phytomer validation: the current rule requiring exactly one direct
  `Internode` must become one realized product of the declared symbol, while the
  legacy importer retains its explicit historical Internode rule;
- geometry reconstruction: traverse realized products by explicit supported
  symbol, select the prototype from that symbol/configuration, and use the
  product itself as owner; never infer Leaf identity from `Axis.Nature`;
- inactive geometry cleanup, geometry tables, manifests, and OPF validation:
  preserve their organ-aware behavior while removing adapter suppression and
  placement IDs;
- secondary growth: Leaf demand must be attributed through its ordinary
  developmental axis/bearer provenance without double-count logic for a
  duplicated placement Internode;
- coffee variability: retain the 652 declared-program/axis targets and named
  random substreams, map the 643 realized products by their owning
  developmental axis, and retain the nine pending cases without manufacturing
  nodes;
- coffee dimensions, timing, state, prototypes, outputs, continuation, and
  docs: target direct `Leaf` products while keeping the old counts and affine
  geometry signatures as temporary parity oracles;
- benchmark workloads: replace post-hoc materialization and artificial dirty
  binding-refresh cases with ordinary development, native-product geometry,
  and real lifecycle refresh costs.

The audit found two important false positives in the old description of
generic support. Active geometry reconstruction still enumerates only
`Internode` nodes and reaches Leaf ownership through the coffee adapter map;
there is no current `build_geometry!` proof for an active direct-event Leaf.
Likewise, PSE Leaf registration is proved only in the materializer. Both proofs
must move into the ordinary event path.

### Superseded after replacement and parity

The following code and contracts are superseded, but remain physically present
until their direct replacements pass the corresponding parity tests:

- `_coffee_leaf_materialization_attributes`,
  `_validate_existing_coffee_leaf!`, `_sync_coffee_leaf_attributes!`,
  `_materialize_coffee_leaves!`, and `materialize_coffee_leaves!`;
- the call to `materialize_coffee_leaves!` from `grow_coffee`;
- `PlacementAxisID`, `PlacementInternodeID`, and `PlacementProfileIndex` as a
  canonical coffee identity/placement contract;
- `_canonical_leaf_reference` and the coffee/profile-3/Nature-2 half of
  `_canonical_leaf_adapter_map`;
- `_geometry_leaf_adapter_map`, `_clear_leaf_adapter_geometry!`, and the
  placement-owner branch of `_geometry_attribute_copy`;
- special adapter suppression and `placement_*_id` publication in
  `geometry_table`, special adapter handling in OPF/MTG remapping, and
  `_pipe_model_native_leaf_adapter_ids`;
- materializer idempotence/transaction tests, placement-reference round trips,
  `leaf_adapter_*` metrics, and `coffee_leaf/materialization` plus its
  artificially prepared binding-refresh benchmark;
- documentation that presents a private Nature-2 Axis/Internode pair as the
  canonical geometric adapter for a separately added Leaf.

The old post-pass call graph is retained here as the deletion checklist:

```text
grow_coffee
  -> realize_coffee_variability! on Nature-2/profile-3 axes
  -> materialize_coffee_leaves!
       -> profile and adapter-axis filtering
       -> one adapter Internode lookup
       -> derived Leaf attributes and lifecycle
       -> PlantSimEngine.add_organ! under a different bearer Phytomer
       -> scene bump and binding refresh
  -> adapter-aware dimensions / state / pipe / geometry / outputs
```

### Replacement and deletion gate

The safe order is fixed as follows:

1. Add the compatible program declaration and child-state propagation, with
   isolated tests for explicit `:Internode`, `:Leaf`, `:Flower`, and an omitted
   declaration defaulting to `:Internode`; keep the materializer untouched.
2. Add one generic realized-product transaction, configure the validated coffee
   foliar program explicitly as `:Leaf`, and prove unchanged event times,
   random streams, branch decisions, Phytomer parents, and PSE identities.
3. Remove only the `grow_coffee` call to the post-pass, leaving its definitions
   available as temporary oracles. Prove H1 and H3 counts (20/14/6 and
   652/643/9), H1-to-H3 continuation, dimensions, timing, lifecycle, and exact
   normalized biological signatures.
4. Convert geometry, secondary growth, tables, manifests, MTG/OPF, and the
   ecophysiology smoke to the direct product; prove affine/mesh/output and
   round-trip parity.
5. Freeze a new architecture-appropriate baseline and pass the strict
   sequential A/B performance gates. The cancelled materializer-based ABBA is
   not reusable.
6. Only then delete the post-hoc functions, `Placement*` contract, coffee core
   validator, adapter cleanup/exclusions, obsolete tests, benchmarks, and
   narrative; run focused, full, documentation, and static-export gates.

No global `Nature == 2` mapping is introduced at any step. Known coffee
identity comes from an explicit program declaration; unresolved imported
programs remain on the `:Internode` compatibility path until Task 15 supplies a
conservative species/import mapping.

### Checkpoint — developmental declaration and planner propagation

The first revised-design slice is implemented without touching the retained
coffee materializer:

- `LateralProductionParameters.organ_symbol` is normalized from `Symbol` or
  string and defaults to `:Internode` through the historical four-argument
  constructor;
- `ApicalBudState.organ_symbol` is copied once into each lateral child state;
- the immediate, delayed, cycle-delayed, and traumatic planners all pass the
  selected lateral program's declaration at their existing initialization
  boundary, without moving a sampling call;
- the initial/root bud remains on the `:Internode` compatibility default;
- both historical 36-argument `ApicalBudState{T}` and inferred
  `ApicalBudState(...)` constructors are preserved, including conversions;
  the new explicit 37-argument forms retain their declared symbol.

Fresh focused evidence was produced by a Julia 1.12.1 child controlled from
the idle Kaimon session `3ce70678` (the dedicated AMAP session could not be
admitted while the Kaimon registry was saturated). The authoritative v3 run
selected exactly two TestItemRunner items and passed **556/556** assertions,
zero failures, errors, or broken tests, in 3 min 12.2 s:

- `Full synthetic version-2 file parses and round-trips`: 25/25;
- `Lateral child state preserves the declared organ symbol without changing
  draws`: 531/531.

The latter executes paired `:Internode`/`:Leaf` models through each of the four
real planners, identifies child states from the planner-specific trace field,
requires those IDs to equal the complete new-state set, compares every other
state field, queue and trace, and checks the next RNG draw. Durable log:
`/private/tmp/amapsim-task13-organ-symbol-focused-v3.log`.

Two earlier attempts are not promoted: v1 stopped after 336 passes on a
test-only missing `MultiScaleTreeGraph.node_id` import; v2 passed 548/548 but
did not yet prove which planner produced each child. No ABBA or benchmark was
run for this slice.

### Checkpoint — ordinary native-product emission and canonical product rule

The second revised-design slice now consumes the declaration at the ordinary
developmental transaction, while leaving every coffee post-pass definition and
call in place for later parity:

- `_materialize_apical_test!` creates the exact same direct child of the
  realized `Phytomer`, with the same `/` link, organ scale, index, ID order,
  dimensions, insertion attributes, sympodial provenance, PSE registration and
  single scene-version bump, but passes `state.organ_symbol` to the generic
  `PlantSimEngine.add_organ!` boundary instead of calling the hard-coded
  `emit_internode!` wrapper;
- `_update_axis_dimensions!` locates the product by its declared symbol and
  applies the same existing dimension law. The live event and ended-axis
  refresh pass the state declaration; historical callers retain the
  `:Internode` default;
- immediate branches retain an explicit woody-bearer requirement and now fail
  clearly if the current product is not an `Internode`, rather than treating a
  `Leaf` or `Flower` as one. The other three delayed bearer scans remain
  explicitly Internode-only pending their capability tests;
- the developmental ledger uses the generic product ID. Event traces add
  `organ_id` and `organ_symbol`; the old `internode_id` is retained as a
  compatibility field and is empty for non-Internode products;
- canonical validation is separated from legacy import validation. Canonical
  `Phytomer` nodes require exactly one ordinary direct botanical product at the
  organ scale with `/`, MTG index 1, `OrganIndex=1`, and no runtime-scaffold
  identity, regardless of whether its symbol is `Internode`, `Leaf`, `Flower`
  or another botanical symbol;
- `_validate_import_phytomer_structure` remains unchanged and strictly
  requires the historical Internode. A lateral Axis bearer also still requires
  exactly one direct Internode;
- a native direct Leaf needs no coffee `WhorlSlot` or placement references.
  During the transition, old adapter-backed Leaves with a complete Placement
  pair remain outside the direct-product count and keep their old stricter
  validation.

Fresh focused evidence was again produced by a Julia 1.12.1 child controlled
from Kaimon session `3ce70678`. The first five-item run is deliberately kept as
red evidence: **1042/1044** passed and two comparisons failed because the
columnar `Internode` bucket exposes `RuntimeScaffold => nothing` while the
`Leaf` and `Flower` buckets omit that column. All four other items were green:
47/47 topology, 25/25 parameters and 80/80 ledger assertions. Durable log:
`/private/tmp/amapsim-task13-native-organ-emission-focused-v1.log`.

The corrected oracle compares only actual non-null developmental values and
separately rejects a true runtime scaffold. The authoritative rerun then passed
**910/910** assertions, zero failures, errors, or broken tests, in 2 min 57.3 s
(`Lateral child state preserves the declared organ symbol without changing
draws`: 910/910). It executes exactly two outer steps (`0.5 -> 1.0`) for
`:Internode`, `:Leaf`, and `:Flower`, and proves identical product/Phytomer IDs,
attributes, queue, ledger, next random draw and state fields other than the
declared symbol. It also proves the exact PSE node/status/object identity and
the organ-aware trace. Durable log:
`/private/tmp/amapsim-task13-native-organ-emission-focused-v2.log`.

The PSE registration proof is deliberately not described as live status-field
synchronization: `add_organ!` creates a fixed-field status from the initial
attributes, while later dimension maturation mutates the MTG node. This is the
pre-existing Internode behavior and remains a separate lifecycle/schema
decision before the coffee profile is switched.

### Checkpoint — direct-Leaf geometry without botanical inference

The geometry reconstruction now accepts an ordinary direct `Leaf` as an
explicit geometric source and owner while retaining the former placement
adapter only as a transition fallback:

- axis products are collected by their real MTG symbols (`Internode` or
  `Leaf`), activity and owner axis; a Leaf carrying the complete historical
  Placement pair is excluded from the direct path and resolved by the legacy
  adapter map;
- geometry identity is derived per product owner. An Internode remains wood;
  a Leaf remains leaf. `Nature == 2` no longer selects leaf identity or the
  Leaf prototype;
- a Leaf prototype is used only when explicitly supplied by the caller. A
  direct Leaf without one keeps its botanical identity but uses the existing
  Internode/tube geometry fallback;
- dimensions, `SourceNodeID`, geometry ownership, frames and bending values
  are written back to the direct Leaf itself. The existing adapter path still
  uses its Internode for placement and its Leaf for ownership;
- a mixed direct-Leaf and adapter-backed Leaf source on the same axis is
  rejected explicitly during the transition;
- uses of `Nature` that select an existing mechanical bending law remain
  unchanged: `organ_symbol` does not implicitly choose mechanics.

Fresh focused evidence came from a Julia 1.12.1 child controlled by Kaimon
session `3ce70678`. All five selected items passed **1080/1080** assertions,
zero failures, errors, or broken tests, in 4 min 27.3 s:

- canonical native-product validation: 34/34;
- ordinary symbol propagation/emission parity: 910/910;
- legacy adapter geometry, direct developmental Leaf geometry without Nature
  inference, and Plant-scoped cleanup: 136/136.

The controller reported a stale Revise cache-file warning after the child had
finished, but the fresh child precompiled AMAPSim successfully and its complete
test summary is authoritative. Durable log:
`/private/tmp/amapsim-task13-direct-leaf-geometry-focused-v1.log`.

This checkpoint does not yet switch the coffee profile. The example-owned
materializer and Placement validation remain present until direct-event coffee
counts, traits, lifecycle, secondary growth, geometry and serialization have
parity evidence.

### Checkpoint — explicit coffee foliar-program mapping

The published FPA parser remains a strict compatibility reader: all three
coffee lateral productions still normalize to `organ_symbol=:Internode` when
read directly. The example now has a separate `coffee_parameters` adapter that
validates profile 3 by both index and the exact name `Opposite leaf pairs`,
reconstructs only that immutable production with `organ_symbol=:Leaf`, and
reuses the source, initialization, axis parameters, legacy index, other two
production objects, branching models, zones and global parameters unchanged.
No identity is inferred from `Nature`.

This adapter is not yet used by `grow_coffee`; that switch remains gated on
native-product provenance and lifecycle preparation. The first focused Kaimon
child passed the dedicated mapping item **18/18**, zero failures, errors, or
broken tests, in 17.5 s. Its later provenance-gate rerun passed **19/19** after
adding the explicit rejection of an already-declared incompatible symbol. The
tests prove the raw compatibility symbols, exact single-profile rewrite,
retained object identities, source hash/path, strict profile-name validation
and idempotent `:Leaf` boundary. Initial durable log:
`/private/tmp/amapsim-task13-coffee-parameter-map-focused-v1.log`.

### Checkpoint — symbol-independent product provenance and placement update

The ordinary event now copies the provenance already known by its owning Axis
into the same PSE creation transaction for every product symbol:

- `BirthTime`, `PhysiologicalAge`, `LateralProductionIndex`, `WhorlSlot`,
  `WhorlSize` and all available `Bearer*` identifiers/ranks come from the Axis;
- `EmissionTime` is the realized event/Phytomer time;
- `OrganIndex` and the MTG index remain 1 independently of `WhorlSlot`;
- neither Placement reference is invented;
- the lateral-insertion maturation step finds the first product using the
  selected program's declared symbol, with `:Internode` retained only as the
  compatibility fallback for an Axis lacking a production index.

Because these values exist at `add_organ!`, the initial PSE Status contains the
same provenance and points to the same MTG product. Traits and lifecycle values
computed after simulation remain MTG-authoritative: PlantSimEngine has no safe
public operation for extending the fixed field set of a live Status. Later
coffee synchronization may update only fields already present; downstream
physiology rebuilds its model from the enriched MTG.

A fresh three-item Kaimon child passed **1050/1050** assertions, zero failures,
errors, or broken tests, in 4 min 36.6 s:

- coffee parameter mapping and incompatible-symbol guard: 19/19;
- `Internode`/`Leaf`/`Flower` event, provenance, Status, ledger, queue and RNG
  parity: 1027/1027;
- historical live insertion-angle maturation: 4/4.

Durable log:
`/private/tmp/amapsim-task13-native-product-provenance-focused-v1.log`.

### Checkpoint — direct-Leaf pipe-model demand

Secondary growth now counts a direct Leaf on its non-woody developmental Axis
without consulting `Nature`, a coffee profile, `OrganKind` or Placement
references. The demand is attached to the existing woody bearer position via
the Axis `BearerAxisID` and `BearerAxisInternodeIndex` provenance. Only active
Leaves are included when requested, and malformed parent/scale or negative
demand is rejected before wood attributes are committed.

The historical paths remain distinct and unchanged: a sibling native Leaf is
still counted at its woody Phytomer, an adapter-backed Leaf remains the demand
authority while its placement Internode is suppressed, and an old placement
Internode without a Leaf remains the compatibility fallback. Owner-Axis
filtering prevents descendant products from being counted twice.

A fresh focused Kaimon child passed all three paths **35/35** assertions, zero
failures, errors, or broken tests, in 10.0 s: legacy adapter 13/13,
adapter-backed native Leaf 11/11, and direct developmental Leaf 11/11. Durable
log: `/private/tmp/amapsim-task13-direct-leaf-pipe-focused-v1.log`.

### Checkpoint — native coffee H1 developmental event parity

Coffee selection is now split explicitly between the developmental program and
the temporary compatibility adapter. `_coffee_leaf_program_axes` selects only
`LateralProductionIndex == 3` and validates the declared opposite-pair
arrangement (`WhorlSlot` 1/2 and `WhorlSize=2`) without using `Nature`.
`_coffee_axis_direct_leaf_products` finds at most one ordinary Leaf owned by
each such Axis. `_coffee_leaves` dispatches on the profile declaration:
`:Leaf` consumes those direct products, whereas `:Internode` continues to use
the Placement-backed fallback.

The production switch is proved independently of the example pipeline by
generating the same H1 plant twice from the raw and mapped parameters. A fresh
Kaimon child passed **1113/1113** assertions, zero failures, errors, or broken
tests, in 2 min 10.8 s:

- explicit parameter mapping: 19/19;
- raw-versus-direct H1 event parity: 1094/1094.

The direct result has exactly 20 program Axes, 14 native Leaves and 6 pending
Axes. Every Leaf has the same ID as the corresponding compatibility Internode,
is the `/` organ-scale product with `index == OrganIndex == 1`, retains the
Axis Whorl provenance separately, has no Placement references, and is the node
owned by exactly one registered PSE Leaf object/Status. The complete event
trace (apart from the intentional symbol and `internode_id` compatibility
field), queued events and next RNG draw equal the raw run. Durable log:
`/private/tmp/amapsim-task13-coffee-direct-h1-focused-v1.log`.

`grow_coffee` and the old materializer call remain unchanged at this checkpoint.

### Checkpoint — direct coffee trait, lifecycle and pipe finalization at H1

The six stochastic leaf traits continue to be sampled on all 20 profile-3
Axes, including the six pending Axes, in the same sorted order and named
substreams as the compatibility run. For `organ_symbol=:Leaf`, the realized
values are then copied to the 14 already-created direct Leaves without another
draw. This preserves the RNG assignment while keeping the MTG product as the
post-simulation trait authority.

The temporary `_materialize_coffee_leaves!` now dispatches before its legacy
body. With a direct Leaf profile it validates topology, program/whorl/bearer
provenance and exact PSE object/Status identity, then returns without adding an
object, changing an ID, bumping the scene, revising the model, invalidating the
binding cache or refreshing bindings. With the raw `:Internode` profile, the
old implementation remains unchanged as a parity oracle.

Coffee attribute synchronization now always validates the Status identity but
updates a Status field only when that field was present at the developmental
creation event. Leaf dimensions therefore stay synchronized in the live model;
late stochastic traits, `Lifespan` and `OrganState` remain authoritative on the
MTG and will be present when a downstream model is rebuilt from it. Trait,
dimension and lifecycle mutations invalidate PlantGeom only when values really
change.

The first focused run passed **1718** assertions and then errored because the
test used `==` on radial NamedTuples containing `missing`; Julia correctly
returned `missing`, not a Boolean. No production exception or numerical
mismatch occurred. Durable red log:
`/private/tmp/amapsim-task13-coffee-direct-h1-finalization-focused-v1.log`.

The corrected structural oracle uses `isequal`. The exact rerun passed
**1719/1719** assertions, zero failures, errors, or broken tests, in 2 min
37.7 s. It proves raw/direct equality of all six sampled traits on the Axes,
projection to every realized Leaf, the strict materializer no-op, dimensions,
lifecycle values and complete pipe-model metrics. Durable authoritative log:
`/private/tmp/amapsim-task13-coffee-direct-h1-finalization-focused-v2.log`.

`grow_coffee` itself still uses the raw parameters at this checkpoint; geometry
and H3/continuation parity remain required before removing the old call.

### Checkpoint — H1 geometry ownership and adapter/direct parity

The H1 raw and direct pipelines now reconstruct with the same explicit coffee
Leaf prototype after identical trait, dimension, lifecycle and pipe-model
finalization. Geometry is compared by applying each transformation to four
non-coplanar probe points, keyed by the owning developmental Axis rather than
the superseded post-hoc Leaf ID.

The first geometry run passed all transformation, prototype, organ-kind and
table assertions, but failed 28 expectations because `SourceNodeID` was set on
the temporary geometry view and not copied back to either of the 14 raw or 14
direct Leaf owners. This was a real retained-provenance omission rather than an
adapter/direct mismatch. Red evidence: **1833/1861** passed, 28 failed, zero
errors, in 3 min 3.6 s. Durable log:
`/private/tmp/amapsim-task13-coffee-direct-h1-geometry-focused-v1.log`.

The write-back now copies `SourceNodeID` from the view to every geometry owner;
for both paths it is the actual Leaf ID. The exact H1 item plus the focused
generic direct-Leaf geometry item then passed **1881/1881** assertions, zero
failures, errors, or broken tests, in 5 min 7.6 s. This includes identical
probe-point transformations for all 14 Leaves, explicit Leaf prototypes,
Leaf-owned geometry/source provenance, and direct table rows with no Placement
IDs. Durable authoritative log:
`/private/tmp/amapsim-task13-coffee-direct-h1-geometry-focused-v2.log`.

The old adapter remains implemented only for the raw parity oracle. The next
gate is the actual `grow_coffee` switch followed by H3 and continuation parity.

### Checkpoint — canonical coffee H3 emits native Leaves directly

`grow_coffee` now reads the explicit coffee parameter mapping, whose three
developmental programs declare `[:Internode, :Internode, :Leaf]`. The retained
materializer call is still present at this transition checkpoint, but its
direct-Leaf branch is a strict validation-only no-op; it neither creates nor
refreshes anything.

The first H3 run was cancelled at the Kaimon parent after a static reviewer
identified a bad test call to the compatibility-only adapter selector. Its
external child did not support cooperative cancellation and therefore reached
its natural end: **17/18** assertions passed, with the sole error being the
expected `ArgumentError` from `_coffee_leaf_adapter_axes` on a direct `:Leaf`
profile. This result is intentionally non-authoritative. Durable red log:
`/private/tmp/amapsim-task13-coffee-direct-h3-focused-v1.log`.

The corrected oracle checks the absence of Placement-backed Leaves rather than
calling the forbidden selector. A fresh isolated Kaimon child then passed
**24/24** assertions, zero failures, errors or broken tests, in 3 min 17.0 s.
It proves 652 profile-3 program Axes, 643 direct native Leaves, nine pending
Axes, zero Placement values anywhere in the topology, one matching PSE Leaf
object/Status per product, active lifecycle state, synchronized event-time
dimensions, the historical 1.4539297915681935 m² estimated leaf area, and the
same supported demand at the trunk. Durable authoritative log:
`/private/tmp/amapsim-task13-coffee-direct-h3-focused-v2.log` (SHA-256
`4bf31a5227d3f7be086abff8867b332e4e5b2062cd919004f51707fb760bd6ff`).

The next gate is direct H1→H3 continuation parity, followed by the direct OPF
round trip. The raw post-hoc materializer remains intact only as a separate
compatibility oracle until those gates pass.

### Checkpoint — direct H1→H3 continuation parity

The first continuation run exposed a real lifecycle-boundary bug after one
successful assertion. Once an H1 run has projected late Leaf traits into the
columnar MTG, Leaves created by later H2/H3 events see those bucket columns with
row value `nothing`; their initial PSE Status therefore contains `Ref{Nothing}`
for the late fields. The old `hasproperty` guard then attempted to assign a
`Float64` into that immutable reference type. Durable red log:
`/private/tmp/amapsim-task13-coffee-direct-continuation-focused-v1.log`
(SHA-256
`030d0a682c911475cabf4892144db2b513b851169bfc716a4500b7d87ee12390`).

Coffee Status synchronization is now deliberately limited to concrete existing
fields whose runtime type accepts the new value. Event-time provenance and
dimensions remain synchronized; late stochastic traits and lifecycle values
remain authoritative in the MTG when the Status captured `nothing`. No Status,
object or registry entry is replaced, and downstream applications still rebuild
complete Status objects from the MTG.

The exact continuation rerun passed **9/9** high-level assertions, zero
failures, errors or broken tests, in 3 min 56.4 s. It proves that the 14 H1
native Leaf IDs survive the advance, the continued graph reaches exactly 652
program Axes / 643 Leaves / nine pending products, and normalized program
traits, Leaf provenance/lifecycle/dimensions, four-point geometry transforms,
complete architecture metrics and event history equal a fresh direct H3 run.
Durable authoritative log:
`/private/tmp/amapsim-task13-coffee-direct-continuation-focused-v2.log`
(SHA-256
`6a933150687d24bdfecac712e8c7949f134c08a37c775606dc15ce807e936da3`).

This replacement oracle supersedes the old adapter/Placement-based continuation
block. The raw materializer itself remains untouched for its separate atomic
fallback tests until the direct OPF/output gate is green.

### Checkpoint — direct native-Leaf OPF round trip

A focused H1 OPF test now writes and reads the direct developmental graph rather
than an adapter-backed surrogate. The restored topology preserves all 14 Leaf
IDs, their owning Axis IDs, `Phytomer -> Leaf` component parentage,
`index == OrganIndex == 1`, separate opposite-pair Whorl slots, bearer/timing
provenance, active lifecycle state, source-owner identity and four-point
geometry transforms. No Placement field is present, and runtime PSE Status
objects remain attached to the live source only; none is serialized.

The fresh isolated Kaimon child passed **6/6** high-level assertions, zero
failures, errors or broken tests, in 3 min 10.6 s. Durable log:
`/private/tmp/amapsim-task13-coffee-direct-opf-focused-v1.log` (SHA-256
`76fee948901486f9ca3658cd16472b7b12e5542c1af9e5bbb9c00207cbb2ef68`).

This is the replacement for the old coffee OPF oracle that dereferenced
`PlacementAxisID` and `PlacementInternodeID`. The generic adapter fixtures stay
available separately until the compatibility materializer is removed.

### Checkpoint — effective developmental-program provenance in run manifests

The parameter-source section of each run manifest now records the ordered
effective lateral productions as
`lateral_production_index`, `name`, and `organ_symbol`, in addition to the
unchanged source path, format, version and SHA-256. This is intentionally an
execution-mapping record: the legacy FPA remains read-only and does not claim to
serialize `organ_symbol`.

The focused oracle constructs two normalized parameter sets with the same
source identity and SHA but different effective botanical declarations. It
proves that the raw source metadata stays equal, the changed program is
reported as `Leaf`, the remaining programs retain their order and declarations,
and the complete parameter-source section round-trips through TOML.

The isolated Kaimon child passed **98/98** assertions, zero failures, errors or
broken tests, in 1 min 53.2 s. Durable log:
`/private/tmp/amapsim-task13-effective-program-manifest-focused-v1.log`
(SHA-256
`faa59776ccb01629b22d00fb55f3f1095c1df9859fef97ba771812dc91646edd`).
The long-lived parent session separately warned that Revise could not open one
obsolete compiled-cache file; the fresh child precompiled AMAPSim successfully
and produced the green result above.

### Checkpoint — core Placement adapter removed

The direct-Leaf replacement gates were complete, so the temporary Placement
contract has now been removed from core topology, geometry, secondary growth,
tables, MTG serialization and OPF validation. A canonical Leaf is validated as
the single ordinary product of its Phytomer; it is simultaneously the geometry
source and owner. No `Nature == 2` identity inference remains. MTG remapping
continues to cover the genuine Bearer, InitializationBearer and Bending
references, while `OrganState`, `OrganKind` and `GeometryPrototype` keep their
String-to-Symbol import normalization.

The direct geometry tests retain explicit Leaf prototype, tube fallback,
inactive cleanup and multi-plant scope oracles. Secondary growth retains the
compatible Internode demand path and the direct Leaf demand path without a
sibling adapter. Geometry rows no longer expose Placement columns. Their
`axis_internode_index` is the organ's local rank, whereas
`bearer_axis_internode_index` is uniformly read from the owning Axis and is
`nothing` on a root axis.

An initial focused run passed **435/435**, but a static reviewer then found that
the Internode table branch still reported its local rank as bearer rank. That
green was retained only as pre-correction diagnostic evidence. After fixing the
semantics and adding a discriminator with local rank 2 versus bearer rank 1, a
fresh isolated Kaimon child passed **436/436** assertions, zero failures, errors
or broken tests, in 4 min 09.1 s. It covers direct geometry and cleanup,
secondary growth, snapshot/summary/geometry tables, generic canonical product
validation, sparse-ID MTG, inactive-Leaf OPF, effective lateral-production
provenance, and direct-Leaf manifest geometry. Durable authoritative log:
`/private/tmp/amapsim-task13-direct-core-adapter-removal-focused-v2.log`
(SHA-256
`c025e83b78277d771fe6bcda3798d1ea8a5b043542aa840dfa27b34bb2adf6dc`).

The long-lived Kaimon parent again warned about the same obsolete compiled
cache while revising; the child itself precompiled AMAPSim and produced the
green result above.

### Checkpoint — coffee materializer removed, H1 event parity retained

The example-owned post-simulation Leaf materializer and every Placement/adapter
helper have been deleted. Coffee consumers now require the validated third
lateral production to declare `organ_symbol=:Leaf`; every program Axis must
contain either no product yet or exactly one direct Leaf, and any residual
Internode is rejected rather than misclassified as pending. Trait projection,
dimension/lifecycle finalization, secondary growth and geometry consume the
already-created Leaf. The raw FPA remains only an event-level compatibility
oracle and still parses all three lateral productions as `:Internode`.

The coffee sidecar now records one explicit species/example mapping from raw
FPA production 3 (`Opposite leaf pairs`, compatibility default Internode) to
the effective Leaf symbol, with no inference from `Nature`. The parameter CSV
summary reports the effective declarations while retaining the same raw source
SHA in the run manifest.

The fresh H1 gate passed **1395/1395** assertions, zero failures, errors or
broken tests, in 2 min 58.5 s. It covers the mapping/sidecar/summary and the raw
versus native event schedule, queue, random stream, Axis traits and direct Leaf
PSE ownership without calling a post-pass materializer. Durable log:
`/private/tmp/amapsim-task13-coffee-direct-removal-h1-focused-v1.log`
(SHA-256
`f92ea7870204e409cb2b8875b218cd17047124da0a9edf68d97b2f7b5ce5d364`).

The H3, continuation and OPF results are recorded separately below; they were
not inferred from this H1 result.

### Checkpoint — direct coffee H3, continuation and OPF

The first direct-only H3 gate passed **42/42** assertions: 22 for the H3
topology, 14 for H1-to-H3 continuation against a fresh H3, and 6 for the OPF
round-trip. A separate standalone/idempotence gate passed **162/162**
assertions. These two runs closed the materializer-removal transition, but a
subsequent static review correctly found that the example guard still used an
active/non-scaffold Internode selector. It could therefore misclassify an
inactive or runtime-scaffold Internode as a pending Leaf product.

The guard now mirrors the canonical Phytomer product boundary: for every
Phytomer owned by the foliar program Axis it ignores only Bud and Axis
children, accepts zero products while pending, and otherwise requires exactly
one `Leaf` at organ scale with `/`, MTG index 1 and `OrganIndex == 1`. The
focused regression injects an inactive Internode, a runtime-scaffold Internode
and a Flower on three different realized foliar axes; all three are rejected.
The parameter summary was strengthened at the same time to report each
effective declaration by production index, name and symbol.

On that corrected snapshot, the mapping plus H3 gate passed **52/52**
assertions in 3 min 11.6 s. Durable log:
`/private/tmp/amapsim-task13-coffee-direct-product-guard-focused-v1.log`
(SHA-256
`77e0e6f4ad349fb77fcea5af5f59577f3229cf750caf9755f0ce09d4e1f0a06c`).
The continuation plus OPF gate then passed **20/20** assertions in 4 min 31.5
s on the same corrected snapshot. Durable log:
`/private/tmp/amapsim-task13-coffee-direct-guard-continuation-opf-v1.log`
(SHA-256
`36df9b8c8613761a24efea5619d3a0630efd28d0a9a57c16ffd586aa0a30f662`).

The earlier standalone/idempotence run remains useful diagnostic evidence for
the behavior unaffected by the guard: **162/162** in 5 min 29.5 s, log
`/private/tmp/amapsim-task13-coffee-direct-removal-standalone-idempotence-focused-v1.log`
(SHA-256
`bd5eb2ffec79a15ee3461074a04f4f5c0b9a2471d025c8a6b6f4545b5614458f`).
It is not represented as a post-guard full-package result; the final package
gate must rerun it on the final frozen source.

### Checkpoint — direct native-Leaf benchmark harness

The opt-in Task 13 benchmark group now exposes four direct-development cases:
`coffee_leaf/topology_growth`, `coffee_leaf/finalization`,
`coffee_leaf/geometry_construction`, and
`coffee_leaf/lifecycle_continuation`. The continuation case advances an H1
simulation to H3 through the ordinary lifecycle; no forced binding refresh,
post-pass materializer, Placement reference, or adapter counter remains. The
report records raw and effective organ declarations, program/Leaf/PSE identity,
binding and model-revision state, geometry ownership, areas, and transition
deltas. Coffee remains disabled and unloaded by default.

The report comparator now treats every parameter-provenance field except the
filesystem path as part of comparability. In particular, equal raw FPA hashes
with different effective `organ_symbol` mappings are rejected. Different local
paths remain portable. The benchmark README was updated to the four direct
cases.

The first focused run was correctly red: **67 passed, 1 failed, 1 errored**.
Julia 1.12 rejected a call into methods created by the lazy coffee `include`
from an older world, and the new error oracle omitted the normal
`ArgumentError:` prefix produced by `showerror`. No benchmark result from that
run is retained. The lazy boundary now retrieves included bindings and invokes
every coffee helper with `Base.invokelatest`; the oracle compares
`ArgumentError.msg` directly.

The fresh focused rerun passed **81/81** assertions, zero failures, errors or
broken tests, in 3 min 10.6 s. It covers the default smoke report, lazy opt-in
declarations and the strengthened comparator. Durable authoritative log:
`/private/tmp/amapsim-task13-benchmark-direct-focused-v2.log` (SHA-256
`6d44d5076ef100e2a4da956c91d4a2cbe72b6fbc7dd1d369773ed149b586110d`).

### Checkpoint — explicit Internode-bearing capability boundary

The immediate branch materializer already rejected a non-Internode realized
product explicitly, but delayed, cycle-delayed and traumatic planning still
used `only(... symbol == :Internode)`. A declared Leaf or Flower reaching those
capabilities therefore failed with an opaque empty-generator error. The three
planners now share an allocation-free resolver which inspects the ordinary
Phytomer product, requires exactly one product, and reports that the selected
branching capability requires an Internode while naming the actual symbol.
This does not infer behavior from `organ_symbol` or reinterpret a Leaf as a
woody bearer.

The fresh focused child passed **78/78** assertions, zero failures, errors or
broken tests, in 2 min 25.7 s: 9 new assertions for explicit Leaf rejection in
the three planners and 69 assertions from the existing Internode delayed,
cycle-delayed and traumatic baselines. Durable log:
`/private/tmp/amapsim-task13-internode-bearer-capability-focused-v1.log`
(SHA-256
`977b9eb997d14b884775d459f0542ae3b6a1c7b3e77c0d7e8317b3f53a513b4d`).
The parent Revise warning about the obsolete compiled-cache path is recorded
separately; the child precompiled AMAPSim and produced the result above.

### Checkpoint — native Leaf radiative ownership and distributed physiology

The first ecophysiology H1 smoke was correctly red even though ArchimedLight
returned 14 positive Leaf rows: all 14 PlantSimEngine Leaf statuses still held
zero area. Scene assembly had deep-copied and relabelled nodes, so the old
`source_topology_id` integer was not the botanical owner identity. The complete
`SourceOwnerKey(source_instance_id, source_node_id)` is the required contract;
neither the scene identifier nor `source_node_id` alone is globally sufficient.

A temporary manual implementation then compiled the full owner keys against
the actual physiology model, aggregated at owner level, staged every update
before mutation, and passed H1 with 14 native Leaves and total assimilated
carbon `0.023903318980856705` g. This was deliberately retained only as an
oracle while the official distributed path was introduced; it is not the
delivered architecture.

The final driver installs one scene-scale `ArchimedLightModel` with
`OutputTo(Many(scale=:Leaf, within=SceneScope()); coverage=:exact)`. Its
`source_roots` mapping uses the actual namespace observed in
`PlantGeom.source_owners(scene)` and the exact original registered plant root.
PlantSimEngine infers the order from data dependencies even though the light
application is declared last. `radiative_mesh_area` is consumed explicitly by
`LeafCarbonGain`; it remains a tutorial radiative-discretization assumption,
not canonical botanical Leaf area.

The first integrated parity attempt failed before executing the distributed
writer because the ignored ecophysiology Manifest lacked the current
`ArchimedLightPlantSimEngineExt` metadata. No numeric result was retained. Pkg
was run through Kaimon; it changed no Project dependency and added or removed no
package, but refreshed the Manifest to SHA-256
`519c61dca509a2346e7475a45e3f3f5264d909b91975e09843b48a947396a959`
and precompiled the extension. Pkg log:
`/private/tmp/amapsim-task13-ecophysiology-pkg-resolve.log` (SHA-256
`2a372a371abee13de013bb199a9e90f50c9e1e3642276cb964683968a6a1296f`).

The fresh integrated-versus-manual H1 rerun then passed exact per-Leaf
identity, radiative area, aPPFD, assimilation and carbon, plus all plant pools,
at `1e-12`. It also proved a current full-key owner map, exactly 14 native Leaf
targets, exercised scene/source relabelling, and no non-Leaf light destination.
Durable log:
`/private/tmp/amapsim-task13-ecophysiology-distributed-parity-v2.log`
(SHA-256
`35a6446eae8d871392e2102a04dac865b6c4158801b3dec1e33d9769b2bb8342`).

Only after that parity passed were the manual query/join/update functions
deleted. The final path also stopped pre-seeding `aPPFD` and
`radiative_mesh_area` in the MTG: the distributed `OutputTo` declaration owns
their `Default(0.0)` fields, while `Tₗ`, `Cₛ` and `Dₗ` remain explicit
atmospheric drivers. The fresh post-removal H1 smoke proved 14 topology/PSE
Leaf identities, all `14 × 7` distributed writer variables, schedule order
`archimed_light < photosynthesis < leaf_carbon_gain < carbon_allocation`, the
Medlyn manual-call boundary, exact producer bindings, no non-Leaf fields,
per-Leaf conversion and plant-pool conservation. Durable log:
`/private/tmp/amapsim-task13-ecophysiology-distributed-smoke-v1.log`
(SHA-256
`0eafa66afdfa9e6495b8e0de8c5504623c5639617fd9ed615a9b7da865a94330`),
runner SHA-256
`06a2ab168c0305df0c65eb360b183185312c71a1d399e5e285adeadb05e4145a`,
and driver SHA-256
`20eeed25834b67aaaaa600faff3c0bcfff653720fbae3947f24ea60db30fd96f`.

The first default-horizon H2 gate completed `run_example()` successfully but
then failed in its test oracle: `architecture_metrics` was called after the
physiology model had replaced developmental Bud statuses, so it correctly
reported that an apical Bud no longer carried the AMAPSim developmental state.
This was not classified as a distributed-output or H2 failure. The runner was
corrected to read the native Leaf/product counts directly from the topology at
that post-physiology boundary.

The fresh corrected H2 run passed with exactly 187 foliar-program Axes, 182
native active Leaves, five pending product-free Axes, 182 matching topology,
PlantSimEngine and output identities, and exact coverage of all 182 Leaf
objects. Every Leaf had positive radiative area, every non-Leaf remained free
of the distributed fields, the source-owner map was current, the inferred
schedule was correct, and carbon remained conserved. Fresh numeric tutorial
outputs were 182 Leaves, assimilated carbon
`0.21065506132748138` g, and mean aPPFD `618.0358921540959`. Durable log:
`/private/tmp/amapsim-task13-ecophysiology-distributed-h2-v2.log`
(SHA-256
`29ae61c10008cc92829baae0579ab52e5c9b0efccb39f92f739729dee4be5c07`),
runner SHA-256
`62836026afae71bd19955a574add9fb59a2f331ddf277f042fce7b25df33faac`.

### Checkpoint — upstream distributed-output primitives

The ecophysiology result above depends on three cross-package primitives, so
each was rerun against the live sibling checkouts rather than inferred from the
AMAPSim example alone. Environment repair steps and unrelated harness failures
are retained explicitly below; none is presented as a product result.

The ArchimedLight test environment initially resolved an older registry
PlantGeom without `SourceOwnerKey`. Kaimon developed the live PlantGeom,
MultiScaleTreeGraph and PlantSimEngine checkouts together; the tracked Project
was unchanged and only the ignored test Manifest was refreshed. The focused
owner-level aggregation test then passed **37/37** assertions. Durable log:
`/private/tmp/amapsim-task13-archimed-owner-aggregation-v2.log` (SHA-256
`69fca06d210161128bb9b544bd3e9aa76b9311d683df3a790072c8d5a897ac5b`).
It covers grouping by the complete owner key, summed radiative areas and
quantities, and area-weighted flux densities.

The first PlantGeom runner included a broader fixture file and stopped after
66 unrelated assertions on a transactional test before reaching the requested
source-owner-map items. No result from that attempt was retained. A narrowed
runner copied only the five fixture constructors required by the target file;
the focused source-owner-map gate then passed **55/55** assertions across its
five test items. Durable log:
`/private/tmp/amapsim-task13-plantgeom-source-owner-map-v2.log` (SHA-256
`f6e5d0546aa90884a549e0b84ef5195c7a87bf9dcb14b03543eb7a92e0c01ccd`).

PlantBiophysics could not load its scene-coupling test from the ecophysiology
environment because `GeometryBasics` is not a direct dependency there. A
temporary explicit environment under `/private/tmp` was therefore resolved
from the six live local packages. Its first runner still lacked the imports
normally supplied by the upstream `runtests.jl`; after adding those imports to
the temporary runner, the four focused scene-coupling items passed **133/133**
assertions: 38 ordinary FvCB, 47 Monteith/FvCB/Medlyn hard-call chain, 18
distributed-versus-keyed reference, and 30 heterogeneous templates. Durable
log: `/private/tmp/amapsim-task13-plantbiophysics-scene-coupling-v3.log`
(SHA-256
`09ff48317b18698f0cc9bc071a2bd0b5fdbace97795f7db565d6615f43b2ff24`).

At this checkpoint, a read-only process scan found no command referencing the
obsolete Task 13 ABBA bundle or any `/private/tmp/amapsim-task13` Julia
project. Long-lived Kaimon sessions remained open and idle; they were not
terminated because they belong to the shared development environment.

### Checkpoint — maintained ecophysiology regression

The final distributed example was no longer left with only temporary smoke
runners. `examples/ecophysiology/test/runtests.jl` now provides a maintained H1
integration gate in the example's own dependency environment, and `Test` is a
direct standard-library dependency of that project. The regression covers the
absence of pre-seeded light outputs, native topology/PSE Leaf identity, a
current complete-key owner map, exact target coverage, inferred scheduling,
producer bindings, the full seven-variable writer schema, no non-Leaf light
fields, per-Leaf carbon conversion, and plant-pool conservation.

After the Project change, Kaimon resolved and instantiated the ignored example
Manifest without adding or removing a scientific dependency. Project SHA-256:
`f699d27ec0c8d012f9da5891fb378823d9a9e24e595d671cd1b27b2ffc81d35e`;
resolved Manifest SHA-256:
`54534e4f61fede22d038f21d4eccb8b94efca07863aa0afd16124fb72d6dee7d`;
Pkg log:
`/private/tmp/amapsim-task13-ecophysiology-test-project-resolve.log`
(SHA-256
`d005f98b9380049cc0370e86093a53cff31fee94d8a987e28a2b765e96e79f0e`).

Kaimon's generic `run_tests` launcher failed before spawning the child with
`IOError: ... bad file descriptor (EBADF)` and reported zero tests. This is
recorded as a harness failure, not a code result. The same `test/runtests.jl`
was then run in a fresh Julia child spawned from the Kaimon-controlled example
REPL, with a durable combined log and cooperative cancellation. It passed
**527/527** assertions, zero failures, errors or broken tests, in 3 min 44.0 s
(child wall time 235.2 s). Durable log:
`/private/tmp/amapsim-task13-ecophysiology-maintained-test-v1.log` (SHA-256
`77709b0ef44fbbc9fef16d847942e0bc1af0874c859cb5947e2de7df7bf98fce`);
test source SHA-256
`ad23b9e2c59a6eb691a99465b727340ffc6fe911026cb29f02511d9079ba3242`.

### Checkpoint — MultiScaleTreeGraph cross-store merge fix at committed SHA

The earlier MultiScaleTreeGraph full-suite logs predated the commit containing
the cross-store columnar subtree merge correction, so they were retained only
as pre-commit diagnostics. Two attempts to open a dedicated Kaimon session
expired at the UI approval boundary and created no process. The gate was then
run in a fresh Julia child spawned from the existing Kaimon-controlled AMAPSim
session, with explicit project path and durable output.

The checkout was clean on branch `streaming-mtg-write` at exact commit
`fd4edb5287649b91684b63377a89a36a6675925d`. Its complete package suite passed
**638/638** assertions, zero failures, errors or broken tests: read 74, helpers
44, node functions 73, columnar backend 60, descendants 34, ancestors 16,
mutation 78, deletion/pruning 21, conversion 6, writing 121, and caching 111.
Child wall time was 72.1 s. Durable log:
`/private/tmp/amapsim-task13-mtsg-fd4ed-full-v1.log` (SHA-256
`076f211b01afc77ed712b63e7a31302d1f847c02dc1cbd2312bde8e750657f7d`).

### Checkpoint — coffee record and standalone environment provenance

The coffee record now uses schema version 3 and records the effective lateral
production declarations, exact Project/Manifest and package versions, the Leaf
mesh and PlantGeom OPF source hashes, plus deterministic provenance for every
retained SVG. The camera names and radians, renderer contract, 820×900 vector
dimensions, developmental seed/horizon and SVG SHA-256 are explicit; no PNG
rasterization is claimed. The parameter sidecar now distinguishes the
PlantGeom structural comparison at horizon 5 (including the live 1,182-primary-
metamer target) from the separate horizon-8 continuation audit.

Two fresh named TestItemRunner children launched from the Kaimon-controlled
coffee session passed: **31/31** assertions for the validated programme mapping,
sidecar and summary, and **40/40** assertions for deterministic TOML-safe SVG
provenance. Durable logs and hashes:

- `/private/tmp/amapsim-task13-coffee-record-provenance-focused-v1.log`,
  `53621396bb1cc29c6d7c6e40d62517dd7e934a0655839f2a11af5e3f95438e99`;
- `/private/tmp/amapsim-task13-coffee-svg-provenance-focused-v1.log`,
  `6eabc97e1e34a42caa866775bc629c91c62a21b8197c655837287548d667ed4d`.

A final static review identified that `run.jl` imports PlantSimEngine directly
while the standalone coffee Project previously listed it only transitively.
PlantSimEngine is now an explicit dependency, source and compat entry. Kaimon
resolved and instantiated the tracked Manifest. The scientific resolution
succeeded; the enclosing evaluation was nevertheless reported failed after
resolution because the audit attempted `KaimonGate.stash(::Symbol, ...)` while
this server accepts a String key. The zero-output Pkg log is retained at
`/private/tmp/amapsim-task13-coffee-project-resolve-v1.log` (SHA-256
`0abbd3747195425fda544857e52dcc44664c4f1c2bc3394e5c0b97a783a3b9ca`).
Project SHA-256 is
`0600756fa942ef161ea228347290803a84427c61ecf98931c327cc2f16d3bf57`;
resolved Manifest SHA-256 is
`e3a584f11f27dd743d27f06cc64278c7ace0e7c8acea13118964abab09d38542`.

A fresh child using only `--project=examples/coffee` then loaded `run.jl`,
resolved PlantSimEngine from the exact local sibling, and confirmed the
effective `Internode / Internode / Leaf` mapping. The standalone preflight
passed; durable log:
`/private/tmp/amapsim-task13-coffee-standalone-preflight-v1.log` (SHA-256
`499fda806ec43bf2a1fe7a526106bac3bcf41e3f4b16f66de7785c6c00c8c9ec`).

### Checkpoint — complete direct-Leaf coffee record and documentation assets

The complete coffee example was rerun from the Kaimon-controlled standalone
coffee environment into a new staging directory rather than on top of the
ignored historical output bundle. It passed after 6 min 10 s and produced 24
recorded artifacts, including exactly 13 SVG renderings. The schema-3 record
reports the effective `Internode / Internode / Leaf` programme mapping, 643
native Leaves and nine pending foliar programme axes at horizon 3, the
PlantGeom structural comparison at horizon 5, and the separate continuation
audit at horizon 8. Durable evidence:

- runner: `/private/tmp/amapsim-task13-coffee-full-record-runner.jl`;
- staging directory: `/private/tmp/amapsim-task13-coffee-direct-assets-v1.SAmkEq`;
- log: `/private/tmp/amapsim-task13-coffee-full-record-v1.log`, SHA-256
  `021532a68b4cbf99fcd02ae2e03eec5332b6b7cec73462d64f481c8b4a3d18df`;
- generated record SHA-256:
  `1476191276f84dd9fe1fb9e7a9ec7b3d59058fb338a0dde67668054b6e458706`.

All 13 generated SVG files were inspected as rendered thumbnails from
`/private/tmp/amapsim-task13-coffee-svg-review.Dccya3`; no clipped, blank or
misoriented view was retained. Five publication PNGs were then freshly
rasterized from the reviewed SVG sources with macOS 26.5.2
`/usr/bin/qlmanage -t -s 1600` into
`/private/tmp/amapsim-task13-coffee-png-review.WNTNDh` and visually reviewed.
This is platform-specific publication provenance, not a claim of
byte-reproducible rasterization. Their SHA-256 digests are:

- comparison front:
  `3aaeb0f84fc911eb09efc502e74a68cd1d6bc7a5a3946be5129c6a57bdf16330`;
- comparison perspective:
  `888de39006ed0dd27a33eb135908312d13e7fe4df651df78986adcf1243d5910`;
- final perspective:
  `c738817157d1876a60d77143ae1bda3ccb75ce5f4b158d423912ce0707c32129`;
- PlantGeom reference front:
  `0170436f77ef259b5a83a0fea1c25ab17d4142c5e199869a7a6781e99e70e527`;
- PlantGeom reference perspective:
  `5edef5acf6fe06387e62298fa69eabb98dbca3b0401f3f31a5cffc34895d7137`.

The reviewed 13 SVGs, schema-3 record and five PNGs were promoted into
`docs/src/coffee-assets`. The two maintained authored explanatory SVGs were
preserved. Four tracked but unreferenced post-hoc-era views were removed with
`git rm` only after reference checks:
`coffee-late-front.svg`, `coffee-late-front.png`,
`coffee-late-perspective.svg`, and `coffee-late-perspective.png`. These
deletions remain recoverable through Git. No ignored example output and no
`TEMP_*` file was deleted or overwritten.

### Checkpoint — complete documentation-asset ledger

`docs/assets.toml` now uses schema 2 and governs the exact union of
`docs/src/assets` and `docs/src/coffee-assets`: 30 files total. The coffee
subset is exactly 13 generated SVGs, two authored explanatory SVGs, five
derived PNGs and one schema-3 generation record. Generated vectors are tied to
the record; authored diagrams are classified separately. Each PNG records its
registered SVG source and hash, the macOS 26.5.2 Quick Look invocation and
promoted `.svg.png` output name, and its reviewed 1600×1600 dimensions. The
ledger explicitly sets `reproducible = false` for these platform-specific
rasters.

The checker now enforces path confinement, the exact two-root file union,
license/provenance completeness, live hashes for the coffee driver,
Project/Manifest, Leaf mesh and the PlantGeom OPF resolved through the root
Manifest, the effective `Internode / Internode / Leaf` declaration, all 13
recorded SVG names/hashes/byte counts/cameras/renderers/dimensions, and all five
PNG source relationships and headers. The release checklist inventories all
30 hashes without changing still-pending full-suite, documentation or
benchmark claims. Final source hashes:

- `docs/assets.toml`:
  `65b614ae750be6b0e4545de04863c438f05d32ed9183fa0069fbc6790cb36ddc`;
- `docs/check_static_export.jl`:
  `6f5722e8dc8b0484bd8bef60b590a248b29f2dfbcc843f977e94fec1398e2438`;
- `test/test-quality.jl`:
  `fa5847caf5f7ca2a2228908ff16b7435660d5dcdeadff4cecfc2ae845b687db9`;
- `docs/src/92-release-checklist.md`:
  `ee1492b18b941d83472fbce84f6d082ea0fd9787afc3e1fb06112c4b4ab02d5f`.

All maintained coffee SVGs passed `xmllint`, and the five promoted PNG headers
were independently confirmed as 1600×1600. A direct Kaimon evaluation of
`check_documentation_asset_ledger` returned 30.

An attempted dedicated `test/` Kaimon session launched Julia PID 19890 but did
not join the MCP session registry before the 120 s startup timeout. That sole
orphan was terminated; the final process check shows it as defunct and doing no
work while it awaits reaping by its Kaimon parent. No existing shared Kaimon
session was touched.
The focused quality gate was therefore run in a fresh `--project=<root>` child
spawned from the already controlled coffee Kaimon session. Its first temporary
runner failed before selecting a test because this resolved TestItemRunner
accepts `filter` and `verbose`, but not `failfast`; the red harness log is
preserved at `/private/tmp/amapsim-task13-quality-ledger-v1.log` (SHA-256
`e16baaa0afb878b9af4b6835350dbb23a8b0da9a577977b3e7d465a40f38c774`).
After removing that unsupported keyword and then removing an invalid auxiliary
counter for the `nothing` return value, a provenance review used file times to
show that the PNG inputs were the generated staging SVGs, not the later copies
under `docs/src`. The five ledger/checklist commands and checker expectations
were corrected to the actual staging paths and the gate was repeated. The
definitive v4 child passed the
single `Package quality checks` item with **298/298** assertions, zero reported
failures, errors or broken tests, while discovering all **214** current
testitems. TestItemRunner time was 24.1 s and child wall time 28.1 s. Durable
log: `/private/tmp/amapsim-task13-quality-ledger-v4.log` (SHA-256
`80909d4636ab9f88c589b5087cceb307038ea520775b86676380edc7a32ec3d1`);
final temporary runner SHA-256
`e61260e14bf9598fb31390a4b2a90267fe1643c38ab92278b42e8321574e13ee`.

## 2026-08-25 — Task 13 candidate v3 accepted; optimization boundary closed

Rémi explicitly accepted candidate v3 and replaced the earlier strict
micro-comparator blocker. The accepted bounded trade-offs are geometry
construction at +653 allocations (+0.034%) and +3.67% allocated bytes, plus a
+6.27% median finalization time versus candidate A. The complete pipeline was
approximately 18.15% faster, with approximately 1.03 million fewer allocations
and only +0.12% allocated bytes.

These results are retained as directional, non-causal engineering evidence,
not as statistical proof that the candidate caused the observed differences.
No further production change is authorized solely to reach micro parity with
A. Performance may be reopened only for evidence of a real leak or a material
complete-pipeline regression.

At the moment of the decision, the implementation task still had one read-only
Kaimon profile running as evaluation `fd5b9fce`. It was deliberately left to
finish. The completed diagnostic found that candidate A's old foliar-product
collector used 10,614 allocations and 660,768 bytes, whereas the current native
view used 740 allocations and 101,920 bytes. This rules out the native view as
the source of the residual allocation/byte difference; it does not establish a
causal explanation for the whole benchmark. The old-A report is
`/private/tmp/amapsim-task13-old-a-selector-profile-v1.toml` (SHA-256
`ddbad651bd5863994284b0d34eb41cbae52787f359a28422184baccb8c3c7bc6`), and the
native-view report is
`/private/tmp/amapsim-task13-geometry-view-profile-v1.toml` (SHA-256
`1df1eadffb1e8e0ef464d51bac7be2a637fc3805aa8670ddf74c1cfc3fee23f7`). No new
optimization slice was opened. The source is frozen and work moves to the real
remaining blockers: PlantSimEngine reproducibility/pin/release, complete
validation on the frozen source, verified coffee record/assets regeneration,
and final documentation.
