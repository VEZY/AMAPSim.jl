# Ecosystem design-debt implementation log

This temporary log accompanies `TEMP_ECOSYSTEM_DESIGN_DEBT_GOAL.md`. It records
the exact repository state, scoped commits, and validation evidence for the
cross-package migration. A local commit is evidence of a reviewable increment,
not evidence that downstream packages, remote CI, or a release have passed.

## Baseline — 2026-08-26

No branch was changed. Every checkout was inspected before implementation. The
only pre-existing dirty file is `ArchimedLight/tmp.jl`; it is unrelated and must
remain untracked and untouched.

| Package | Branch | Baseline revision | Initial state |
|---|---|---|---|
| PlantSimEngine | `distributed-output-targets` | `c36b0b90` | clean |
| AMAPSim | `canonical-botanical-mtg` | `38866f3` | clean |
| ArchimedLight | `scene-distributed-outputs` | `da157b3` | untracked `tmp.jl` only |
| MultiScaleTreeGraph | `streaming-mtg-write` | `fd4edb5` | clean |
| PlantGeom | `source-owner-identity` | `44a4403` | clean |
| PlantMeteo | `main` | `02abe1e` | clean |
| PlantBiophysics | `scene-light-coupling` | `6d57b68` | clean |
| XPalm | `distributed-output-targets` | `bb41db7` | clean |

The AMAPSim checkout contains the temporary goal in the repository history. A
separate detached Codex worktree exists for PlantSimEngine; this implementation
does not modify it.

## Execution controls

- Julia inspection and execution use controllable Kaimon sessions.
- Sessions `91fe7111` and `8d3c179b` were used for the first cross-package and
  isolated ArchimedLight increments, respectively. Both were later shut down
  after their work completed or the shared session disconnected.
- Session `2d84d0cd` is the clean PlantSimEngine validation session subsequently
  handed to MultiScaleTreeGraph for its fresh-load compatibility gate.
- Focused PlantSimEngine test startup through the Kaimon test runner initially
  failed before Julia execution with an `EBADF` process-spawn error. This is an
  infrastructure failure and is not recorded as a test result; focused tests
  must be rerun through a working Kaimon-controlled path.
- Every implementation commit must be atomic, include its directly related
  tests or documentation, and be entered below. No push, merge, rebase, amend,
  squash, release, or history rewrite is authorized by this goal.
- PlantSimEngine's initializer increment is fixed at `5ccb49ac` after independent
  review and focused, full, documentation, frontend, and allocation gates.
  Downstream results obtained before that commit remain diagnostic evidence only;
  final acceptance gates name the fixed dependency revision explicitly.

## Increment ledger

| Date | Package | Commit | Contract or cleanup | Focused validation | Downstream validation |
|---|---|---|---|---|---|
| 2026-08-26 | AMAPSim | `f545330` | Activate goal and establish protected baseline | Markdown diff and `git diff --check` | not applicable |
| 2026-08-26 | AMAPSim | `5dc33a5`, `ee86948` | Record exact local commits, validation provenance, and unresolved gates without claiming publication or CI success | Markdown diff and scoped status inspection | not applicable |
| 2026-08-26 | MultiScaleTreeGraph | `3dc6aa6` | Make columnar attribute mutation row-local while preserving typed storage | Focused multi-row presence/mutation probes and full `test/runtests.jl` passed | downstream gates pending |
| 2026-08-26 | MultiScaleTreeGraph | `7c3bc54` | Isolate deprecated node constructors, `insert_node!`, and `type=` while removing accidental Base-name exports | compatibility entrypoints 12/12, export boundary 1/1, full suite 690/690 | PlantGeom row-presence and ownership gates passed; other downstream gates pending |
| 2026-08-26 | PlantSimEngine | `cdcc82e7` | Keep runtime `Status` identity in the model registry and remove canonical MTG injection | unified model/object API 742/742; graph editor 108/108; object/status identity, initialization, and distributed-output focused gates passed | AMAPSim, PlantGeom, PlantBiophysics, ArchimedLight, and XPalm pending |
| 2026-08-26 | PlantSimEngine | `b8fbfb21` | Expose allocation-free current execution-target identity through `object_id`, `model_object`, `model_status`, and `source_node` | registered-object identity 61/61 | AMAPSim and XPalm migration gates pending |
| 2026-08-26 | PlantSimEngine | `e6aae3b9` | Validate lightweight unit, basis, temporal, aggregation, and extent contracts during compilation | contract tests 27/27; public API boundary 611/611 | PlantBiophysics, ArchimedLight, and XPalm contract declarations pending |
| 2026-08-26 | PlantSimEngine | `e43da4c4` | Document the public `CallTarget` required by Documenter cross-references | full local-checkout docs build passed | not applicable |
| 2026-08-26 | PlantSimEngine | `5ccb49ac` | Add an explicit initializer call mode for newly registered objects while keeping the target application scheduled and its outputs canonically owned | initializer 131/131; graph view 220/220; graph editor 119/119; API 611/611; ordinary hard calls 92/92; frontend tests 15/15 | full suite with local MultiScaleTreeGraph 3091/3091; XPalm migration pending |
| 2026-08-26 | PlantGeom | `46b98db` | Isolate legacy reader compatibility and remove maintained `attr_type` plumbing | canonical/legacy OPF, GWA, OPS, and LegacyOPS focused probes passed | full PlantGeom and downstream gates pending |
| 2026-08-26 | PlantGeom | `173fa2a` | Adapt scene-ownership fixtures to canonical MTG collision checks | focused ownership file 110/110 | included in full PlantGeom 1132/1132 |
| 2026-08-26 | PlantGeom | `bbbe805` | Migrate PlantSimEngine growth, source-owner, tutorial, and archival-writer fixtures to registry-owned status | extension 54/54; simulation 54/54; source-owner map 139/139 | full PlantGeom 1132/1132 |
| 2026-08-26 | ArchimedLight | `edd99a6` | Replace string-valued pixel-hit stack mode with a typed policy | targeted policy tests, core-fast 275/275, Java fixture 15/15; hot policy helpers allocated 0 bytes | full suite had unrelated concurrent PSE/PlantGeom failures; rerun pending |
| 2026-08-26 | ArchimedLight | `850c2fb` | Remove the obsolete PlantGeom `attr_type` caller | exact OPF round trip and all `model_io` tests passed | full suite rerun pending |
| 2026-08-26 | PlantBiophysics | `1d855ad` | Declare retained models' environmental forcing requirements and add early diagnostics | static diff reviewed; Julia validation pending fresh session | PlantSimEngine/environment downstream gates pending |
| 2026-08-26 | PlantBiophysics | `faa2f36` | Remove the dead ARCHIMED parser/copier/no-op light types and keep one bounded FvCB spelling deprecation | repository-wide live-caller inventory empty; Julia validation pending | ArchimedLight remains the canonical YAML/light-coupling owner |
| 2026-08-26 | PlantBiophysics | `8f8d579` | Correct the maintained BeerShortwave documentation to provide `Ri_NIR_f` | Markdown diff reviewed; docs validation pending | not applicable |
| 2026-08-26 | AMAPSim | `25294b5` | Add an explicit, source-preserving and format-preserving plant-file migration boundary | migration 25/25; exact public API contains 56 names; `git diff --check` passed | full AMAPSim gate remains pending with the status-ownership migration |
| 2026-08-26 | AMAPSim | `c5c6355` | Require reviewed, exact source transitions in benchmark comparisons and bind provenance hashes to the parsed byte snapshots | benchmark harness 132/132; comparator transition cases 71/71 | comparative performance reports remain pending after downstream migrations |
| 2026-08-26 | AMAPSim | `6eeb469` | Keep PlantSimEngine runtime status exclusively in the model registry, reject polluted MTG inputs, and migrate maintained identity callers to `model_status` and `source_node` | status ownership 20/20; exact union of 36 test files 6541/6541; fresh docs child rendered 41 pages and validated 43 Bonito states | validated against local PlantSimEngine `5ccb49ac` and MultiScaleTreeGraph `7c3bc54`; ecophysiology radiation-basis migration remains a separate downstream increment |

## Compatibility registry

Retained compatibility mechanisms will be moved to permanent package
documentation. Until then, record each disposition here before removing or
retaining a path.

| Package / entrypoint | Historical producer or caller | Canonical replacement | Class | Retention evidence and test | Warning | Earliest removal / permanent reason | Migration |
|---|---|---|---|---|---|---|---|
| PlantSimEngine `objects_from_mtg(...; status=...)` | Explicit import of a graph whose runtime status is deliberately supplied by the caller | Canonical models initialize and own status in the `CompositeModel` registry | explicit import boundary, not a default compatibility path | identity and MTG adapter focused tests at `cdcc82e7` | none; opt-in keyword | retain while explicit imports are useful; never restore implicit `:plantsimengine_status` lookup | pass a deliberate `status=node -> ...` accessor, then use `model_status` at runtime |
| PlantGeom `read_opf(...; attr_type=...)` | Pre-columnar OPF callers | `read_opf(path; ...)` | public API deprecation | one isolated deprecation test at `46b98db`; no maintained callers remain | Julia deprecation warning | remove at the declared breaking boundary documented by PlantGeom | remove `attr_type`; the reader selects canonical storage |
| PlantGeom `LegacyOPS.materialize_scene_boundary!` | Historical OPS visualization requiring a root quadrangle | Geometry-free canonical `:Scene` returned by `read_ops` | external-format visualization adapter | focused canonical and legacy OPS tests at `46b98db` | explicit namespace, no implicit warning | retain while historical visualization is supported | call the named `LegacyOPS` helper after canonical import |
| ArchimedLight direct string `pixel_hit_stack_mode` | Historical YAML/options callers | `PixelHitStackPolicy` parsed once by `read_options` | public input deprecation | policy and option tests at `edd99a6` | accepted only through the 0.1 compatibility boundary | remove direct string construction in 0.2 | use the typed policy; historical YAML remains normalized by the reader |
| MultiScaleTreeGraph named `Node` constructors, `insert_node!`, and `descendants`/`ancestors type=` | Pre-0.16 Julia callers | canonical positional constructors, `insert_parent!`/`insert_child!`, and inferred typed columns | public API deprecation | isolated compatibility tests 12/12 at `7c3bc54`; no maintained ecosystem callers | one warning at the outer entrypoint | remove in MultiScaleTreeGraph 0.17 | update construction/insertion calls and omit `type=` |
| PlantBiophysics `Fvcb_net_assimiliation` | Historical misspelled public symbol | `Fvcb_net_assimilation` | public API deprecation | retained as the sole C4 shim at `faa2f36`; Julia validation pending | Julia deprecation warning | remove after the v0.20 compatibility cycle | rename calls to `Fvcb_net_assimilation` |
| PlantMeteo weather metadata `use` | Historical ARCHIMED input files | Preserve the scalar or collection as raw provenance metadata; canonical forcing is resolved from actual columns | external-file provenance, not runtime behavior | workspace search found no maintained runtime consumer; ArchimedLight's former parser and validator form an orphaned call island | none; metadata is inert | retain raw metadata while the weather format preserves arbitrary metadata; do not recreate behavioral parsing | update files to explicit forcing columns; treat `use` as provenance only |
| AMAPSim and PlantGeom serializer denylist for `plantsimengine_status` | Raw or externally supplied topologies that may still contain the obsolete runtime attribute | Registry-owned PlantSimEngine status plus `model_status` and `source_node` | archival contamination barrier | raw topology writers operate outside model compilation, so suppressing this key prevents accidental persistence; maintained runtime callers no longer read or write it | none; writer sanitization is explicit | retain while raw topology export remains supported | remove the attribute during import or regeneration; never use it for runtime identity |
| ArchimedLight Java directions and regression fixtures | Historical Java ARCHIMED parity corpus | Canonical Julia light execution plus a separate parity configuration | executable scientific regression boundary | maintained release/parity fixtures exercise the Java oracle; ordinary `LightOptions` should not carry the parity-only fields | explicit parity-only API to be introduced | retain while parity is a release requirement | invoke the parity harness, not ordinary scientific workflows |
| XPalm v0.6.1 trajectory reference | Published/released XPalm behavior | Current typed applications and explicit coupling contracts | permanent scientific regression oracle | exact 4160-step reference trajectory remains the required migration gate | none; named regression fixture | permanent unless a scientifically reviewed reference version supersedes it | run the reference regression after every lifecycle or coupling migration |
| AMAPSim schema-v0.1 plant files | Earlier native MTG/OPF files supported by the explicit reader | `migrate_plant(source, destination)` normalizes once into a separate current-schema file of the same format | external-file migration boundary | migration 25/25 at `25294b5`, including source preservation, aliases, future-schema rejection, MTG normalization, and OPF geometry bounds | none; explicit operation | retain while schema v0.1 remains a supported import | migrate MTG to MTG or OPF to OPF; use `read_plant`, `build_geometry!`, and `write_plant` for a deliberate format conversion |

## Validation ledger

Use `passed`, `failed`, `infrastructure failure`, or `not run`; never infer a
pass from compilation, a local commit, or another package's suite.

| Date | Package / workflow | Revision(s) | Gate | Result | Evidence / notes |
|---|---|---|---|---|---|
| 2026-08-26 | PlantSimEngine | `c36b0b90` | focused test runner startup | infrastructure failure | Kaimon runner failed before Julia start with `EBADF`; zero tests executed |
| 2026-08-26 | MultiScaleTreeGraph | `3dc6aa6` | focused row-presence probe and full `test/runtests.jl` | passed | local pop affected only its bound row; sibling value survived; post-growth absence and serialization/mutation suites passed |
| 2026-08-26 | MultiScaleTreeGraph | `3dc6aa6`, `7c3bc54` | fresh-load full suite | passed | 690/690, including columnar backend 101/101 and compatibility boundaries 13/13; docs build not established because the Kaimon session disconnected during Documenter load |
| 2026-08-26 | PlantSimEngine | `cdcc82e7` | unified model/object API | passed | 742/742 assertions through Kaimon |
| 2026-08-26 | PlantSimEngine | `cdcc82e7` | graph-editor extension | passed | clean rerun passed 108/108 after one earlier session disconnected following the first 14/14 testset |
| 2026-08-26 | PlantSimEngine | `cdcc82e7` | object/status identity, status initialization, and distributed-output declarations | passed | exact-status reverse lookup, distinct empty statuses, status replacement, lifecycle removal, initialization, and output declarations passed focused Kaimon gates |
| 2026-08-26 | PlantSimEngine | `cdcc82e7`, `b8fbfb21`, `e6aae3b9` | full suite with local MultiScaleTreeGraph `3dc6aa6`, `7c3bc54` | passed | 2937/2937 in 14m53.9s through an ordinary-stdio Kaimon-controlled child; exact local dependency path recorded in `/tmp/pse_full_local_mtg.log` |
| 2026-08-26 | PlantSimEngine | `e43da4c4` with local MultiScaleTreeGraph | full Documenter build | passed | doctests, cross-references, checks, indices, and HTML rendering passed; `/tmp/pse_docs_local_retry.log` |
| 2026-08-26 | PlantSimEngine | `5ccb49ac` with local MultiScaleTreeGraph `7c3bc54` | focused initializer, graph, editor, API, hard-call, full package, frontend, and fresh docs gates | passed | initializer 131/131; graph 220/220; editor 119/119; API 611/611; hard calls 92/92; full 3091/3091 in 17m10.7s; frontend 15/15 plus typecheck/build; docs exit 0 in 3m42s; durable logs `/tmp/pse-initializer-{full-suite,docs-build,hard-calls-ordinary-stdio}.log` |
| 2026-08-26 | PlantGeom | `46b98db` | canonical and compatibility reader probes | passed | OPF 7 nodes, legacy `attr_type` 7 nodes, GWA 1 mesh, OPS 6 children, LegacyOPS 5 meshes; full suite pending |
| 2026-08-26 | PlantGeom | `46b98db`, `173fa2a`, `bbbe805` | full package suite | passed | 1132/1132 in 124.9s, including the explicit legacy OPF writer boundary; exact new tutorial registry block separately passed identity/no-attribute probes |
| 2026-08-26 | PlantGeom | `bbbe805` | full Documenter build | failed | retained Kaimon logs later identified missing `LegacyOPS` docstrings and PlotlyJS/WebIO loading against an incompatible JSON major; the original warm-session build is not a valid final gate, and a fresh build remains required after the scoped docs fix |
| 2026-08-26 | ArchimedLight | `edd99a6`, `850c2fb`, pre-`cdcc82e7` PSE | clean package suite | failed | 1082 passed; 8 PSE-extension errors came from the then-unfixed empty-`Status` identity contract and one doctest hit the existing PlantGeom radiative-area 0.0 error; rerun against committed dependencies is required |
| 2026-08-26 | AMAPSim | `ee86948` plus uncommitted A2 migration and changing local PSE | architecture, coffee, and all A2-touched test-file chunks | passed, provisional only | architecture 1638/1638, coffee 1678/1678, touched files 756/756; these runs used a changing dependency tree and therefore do not replace the required final 36-file union and docs gate |
| 2026-08-26 | PlantSimEngine | `e43da4c4` plus uncommitted initializer candidate, local MTG `7c3bc54` | ordinary hard-call regression file | passed, provisional only | 92/92 through an ordinary-stdio Kaimon child; the captured-stdio path separately exposed only the known Kaimon redirect artifact; final focused/full/docs gates remain pending independent review |
| 2026-08-26 | AMAPSim | `25294b5` with local PlantSimEngine `5ccb49ac` and MultiScaleTreeGraph `7c3bc54` | plant-file migration and public API | passed | migration 25/25; exact 56-name user API includes `migrate_plant` and excludes it from `Modeling`; OPF oracle checks embedded geometry and mesh bounds |
| 2026-08-26 | AMAPSim | `25294b5` plus the unrelated dirty coffee workflow | full quality/docs wrappers | failed | quality reached 297 passes and Documenter rendered all 41 pages before both hit the already-stale coffee driver asset hash; this is not acceptance evidence for the broader dirty tree and is not caused by the migration increment |
| 2026-08-26 | AMAPSim | `c5c6355` with local PlantSimEngine `5ccb49ac` and MultiScaleTreeGraph `7c3bc54` | benchmark report and comparison harness | passed | 132/132, including deterministic workload metadata 47/47, lazy coffee declarations 14/14, and reviewed transition/comparability checks 71/71 |
| 2026-08-26 | AMAPSim | `6eeb469` with local PlantSimEngine `5ccb49ac` and MultiScaleTreeGraph `7c3bc54` | final status-ownership package union and fresh documentation build | passed | all 36 `test/test-*.jl` files passed 6541/6541 through Kaimon session `1ddf821f`; a fresh ordinary-stdio child rendered 41 pages and validated 43 Bonito states, with durable docs log `/private/tmp/amapsim_a2_docs_fresh.log` |

## Resolved boundary decisions

- Runtime object identity belongs exclusively to the PlantSimEngine registry.
  Explicit status accessors remain valid import inputs, but an MTG attribute is
  neither a cache nor a second source of truth.
- The obsolete `plantsimengine_status` key remains in raw-topology writer
  deny-lists. This is archival sanitation, not runtime backward compatibility.
- PlantMeteo preserves historical `use` metadata exactly as read. It must not
  tokenize the value or rename tokens after column transforms. ArchimedLight's
  former meteo-`use` parser and validator have no maintained runtime caller and
  are deletion candidates; `InterceptionModel.use` is a separate model-library
  selection boundary and is unaffected.
- The first workflow/provenance vertical slice belongs inside the AMAPSim coffee
  example. PlantSimEngine continues to own compilation, execution, and output
  capture; package-specific builders remain with their scientific package. A
  shared workflow package is deferred until at least XPalm and the
  ArchimedLight–PlantBiophysics workflow prove the same interface.
- PlantGeom documentation should expose `LegacyOPS` in API autodocs and replace
  the PlotlyJS/WebIO backend with Plots' built-in `plotly()` backend. This keeps
  interactive HTML while removing the JSON-version conflict with
  PlantSimEngine 0.15. The change still requires a truly fresh docs build.

## Performance ledger

| Date | Path | Baseline revision | Candidate revision | Timing / allocations | Result |
|---|---|---|---|---|---|
| pending | MTG row mutation and topology growth | `fd4edb5` | — | — | not run |
| 2026-08-26 | PlantSimEngine exact status lookup | `c36b0b90` | `cdcc82e7` | warmed reverse lookup: 0 allocations | passed allocation guard; comparative timing and organ-creation benchmark still pending |
| 2026-08-26 | PlantSimEngine newborn initializer binding | `e43da4c4` | `5ccb49ac` | 32/256/1024 pending additions: 1.333/2.333/2.709 µs and 544/544/544 bytes; no cached callee object IDs or execution batches | allocation stayed constant; full model refresh and one-step runtime scaled with the legitimate scheduled object count; `/tmp/pse-initializer-scale-probe.log` |
| pending | AMAPSim representative workflow | `38866f3` | — | — | not run |
| pending | XPalm representative workflow | `bb41db7` | — | — | not run |

## Open decisions and blockers

- PlantSimEngine's scheduled-newborn initializer is fixed at `5ccb49ac` after
  independent review and focused/full/docs/frontend/performance gates. Migrate
  XPalm's duplicated maintenance-respiration initializer and rerun its exact
  v0.6.1 trajectory before treating the ecosystem lifecycle work as accepted.
- Validate and commit the downstream XPalm, PlantBiophysics, PlantGeom,
  PlantMeteo, and ArchimedLight working-tree migrations against their fixed
  dependency revisions. AMAPSim's status-ownership migration is fixed at
  `6eeb469`; its radiation-basis example remains a separate downstream gate.
- A reusable package-neutral workflow owner remains deferred until the
  example-local vertical slice and a second package workflow establish a common
  contract.
