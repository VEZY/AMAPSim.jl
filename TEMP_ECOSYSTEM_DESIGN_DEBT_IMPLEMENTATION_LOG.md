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
- Session `91fe7111` is the cross-package development session with
  MultiScaleTreeGraph, PlantGeom, and PlantSimEngine developed into it.
- Session `8d3c179b` is used for the isolated ArchimedLight increment.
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
| 2026-08-26 | AMAPSim | pending | Activate goal and establish protected baseline | Markdown diff and `git diff --check` | not applicable |

## Compatibility registry

Retained compatibility mechanisms will be moved to permanent package
documentation. Until then, record each disposition here before removing or
retaining a path.

| Package / entrypoint | Historical producer or caller | Canonical replacement | Class | Retention evidence and test | Warning | Earliest removal / permanent reason | Migration |
|---|---|---|---|---|---|---|---|
| pending inventory | — | — | — | — | — | — | — |

## Validation ledger

Use `passed`, `failed`, `infrastructure failure`, or `not run`; never infer a
pass from compilation, a local commit, or another package's suite.

| Date | Package / workflow | Revision(s) | Gate | Result | Evidence / notes |
|---|---|---|---|---|---|
| 2026-08-26 | PlantSimEngine | `c36b0b90` | focused test runner startup | infrastructure failure | Kaimon runner failed before Julia start with `EBADF`; zero tests executed |

## Performance ledger

| Date | Path | Baseline revision | Candidate revision | Timing / allocations | Result |
|---|---|---|---|---|---|
| pending | MTG row mutation and topology growth | `fd4edb5` | — | — | not run |
| pending | PlantSimEngine status lookup and organ creation | `c36b0b90` | — | — | not run |
| pending | AMAPSim representative workflow | `38866f3` | — | — | not run |
| pending | XPalm representative workflow | `bb41db7` | — | — | not run |

## Open decisions and blockers

- Determine whether any supported persisted graph genuinely requires an
  explicit legacy `plantsimengine_status` import adapter. Maintained runtime
  callers do not by themselves justify retaining canonical MTG injection.
- Decide the permanent owner of package-neutral scenario and provenance types
  only after the workflow inventory and minimal vertical slice are validated.
