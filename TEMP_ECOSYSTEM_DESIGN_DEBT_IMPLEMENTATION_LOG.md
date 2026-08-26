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

## Increment ledger

| Date | Package | Commit | Contract or cleanup | Focused validation | Downstream validation |
|---|---|---|---|---|---|
| 2026-08-26 | AMAPSim | `f545330` | Activate goal and establish protected baseline | Markdown diff and `git diff --check` | not applicable |
| 2026-08-26 | MultiScaleTreeGraph | `3dc6aa6` | Make columnar attribute mutation row-local while preserving typed storage | Focused multi-row presence/mutation probes and full `test/runtests.jl` passed | downstream gates pending |
| 2026-08-26 | PlantSimEngine | `cdcc82e7` | Keep runtime `Status` identity in the model registry and remove canonical MTG injection | unified model/object API 742/742; graph editor 108/108; object/status identity, initialization, and distributed-output focused gates passed | AMAPSim, PlantGeom, PlantBiophysics, ArchimedLight, and XPalm pending |
| 2026-08-26 | PlantGeom | `46b98db` | Isolate legacy reader compatibility and remove maintained `attr_type` plumbing | canonical/legacy OPF, GWA, OPS, and LegacyOPS focused probes passed | full PlantGeom and downstream gates pending |
| 2026-08-26 | ArchimedLight | `edd99a6` | Replace string-valued pixel-hit stack mode with a typed policy | targeted policy tests, core-fast 275/275, Java fixture 15/15; hot policy helpers allocated 0 bytes | full suite had unrelated concurrent PSE/PlantGeom failures; rerun pending |
| 2026-08-26 | ArchimedLight | `850c2fb` | Remove the obsolete PlantGeom `attr_type` caller | exact OPF round trip and all `model_io` tests passed | full suite rerun pending |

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

## Validation ledger

Use `passed`, `failed`, `infrastructure failure`, or `not run`; never infer a
pass from compilation, a local commit, or another package's suite.

| Date | Package / workflow | Revision(s) | Gate | Result | Evidence / notes |
|---|---|---|---|---|---|
| 2026-08-26 | PlantSimEngine | `c36b0b90` | focused test runner startup | infrastructure failure | Kaimon runner failed before Julia start with `EBADF`; zero tests executed |
| 2026-08-26 | MultiScaleTreeGraph | `3dc6aa6` | focused row-presence probe and full `test/runtests.jl` | passed | local pop affected only its bound row; sibling value survived; post-growth absence and serialization/mutation suites passed |
| 2026-08-26 | PlantSimEngine | `cdcc82e7` | unified model/object API | passed | 742/742 assertions through Kaimon |
| 2026-08-26 | PlantSimEngine | `cdcc82e7` | graph-editor extension | passed | clean rerun passed 108/108 after one earlier session disconnected following the first 14/14 testset |
| 2026-08-26 | PlantSimEngine | `cdcc82e7` | object/status identity, status initialization, and distributed-output declarations | passed | exact-status reverse lookup, distinct empty statuses, status replacement, lifecycle removal, initialization, and output declarations passed focused Kaimon gates |
| 2026-08-26 | PlantGeom | `46b98db` | canonical and compatibility reader probes | passed | OPF 7 nodes, legacy `attr_type` 7 nodes, GWA 1 mesh, OPS 6 children, LegacyOPS 5 meshes; full suite pending |
| 2026-08-26 | ArchimedLight | `edd99a6`, `850c2fb`, pre-`cdcc82e7` PSE | clean package suite | failed | 1082 passed; 8 PSE-extension errors came from the then-unfixed empty-`Status` identity contract and one doctest hit the existing PlantGeom radiative-area 0.0 error; rerun against committed dependencies is required |

## Performance ledger

| Date | Path | Baseline revision | Candidate revision | Timing / allocations | Result |
|---|---|---|---|---|---|
| pending | MTG row mutation and topology growth | `fd4edb5` | — | — | not run |
| 2026-08-26 | PlantSimEngine exact status lookup | `c36b0b90` | `cdcc82e7` | warmed reverse lookup: 0 allocations | passed allocation guard; comparative timing and organ-creation benchmark still pending |
| pending | AMAPSim representative workflow | `38866f3` | — | — | not run |
| pending | XPalm representative workflow | `bb41db7` | — | — | not run |

## Open decisions and blockers

- Determine whether any supported persisted graph genuinely requires an
  explicit legacy `plantsimengine_status` import adapter. Maintained runtime
  callers do not by themselves justify retaining canonical MTG injection.
- Decide the permanent owner of package-neutral scenario and provenance types
  only after the workflow inventory and minimal vertical slice are validated.
