# [Contributing](@id contributing)

AMAPSim is developed together with current branches of PlantSimEngine,
PlantGeom, MultiScaleTreeGraph, and PlantMeteo. The selected repositories,
branches, and reviewed commits are recorded in `dev/dependencies.toml`.

## Local development setup

Place the sibling repositories under one development root, then run:

```sh
julia --project=. dev/setup.jl
```

The setup validates package names, UUIDs, and recorded commits before putting
the siblings in development mode. It never clones, pulls, switches, or rewrites
an existing checkout. Set `AMAPSIM_DEV_ROOT` or a package-specific variable such
as `AMAPSIM_PLANTSIMENGINE_PATH` when the default layout does not apply.

`--clone-missing` is intended for clean CI runners. It clones only absent
targets and checks out the recorded commit in detached state; it refuses every
existing target. `AMAPSIM_ALLOW_UNPINNED_DEV=true` is for an intentional local
experiment and is not acceptable release or CI evidence.

Codex-driven Julia work must use a Kaimon-controlled project session. The shell
commands on this page document the equivalent ordinary human workflow and are
not a Kaimon bypass.

## Test environments

Run the hermetic package suite from the package project:

```sh
julia --project=. -e 'using Pkg; Pkg.test()'
```

It must not invoke Docker, `gaspp`, AMAPStudio, a private host path, or the
network. CairoMakie is isolated from the core package test path:

```sh
julia --project=test/extensions -e 'using Pkg; Pkg.instantiate()'
julia --project=test/extensions test/extensions/runtests.jl
```

ArgParse and the command-line tests are isolated in `app/`:

```sh
julia --project=. dev/setup.jl --core-only --app
julia --project=app -e 'using Pkg; Pkg.test()'
```

The application must delegate to the public AMAPSim workflow and must not grow
a second event loop, geometry implementation, or output writer.

Build documentation from its own environment:

```sh
julia --project=. dev/setup.jl --core-only --docs
julia --project=docs docs/make.jl
julia --project=docs docs/check_static_export.jl
```

`--docs` uses `Pkg.develop` to put the exact recorded PlantSimEngine,
PlantMeteo `main`, PlantGeom, and MultiScaleTreeGraph revisions into the docs
environment. The clean 2026-08-06 compatibility spike resolved Bonito 5.1.1,
Documenter 1.17.0, and HTTP 2.6.3, loaded AMAPSim with those local siblings,
and completed a minimal `Bonito.DocumenterBonito()` build. Bonito 5.1.1's
optional PrecompileTools workload still reads HTTP's removed `serve_task`
field, so the tracked docs preferences disable the Bonito and WGLMakie
workloads that exercise that server path; the clean documentation test still
loads both packages and executes the complete interactive build. Bonito
therefore lives only in `docs/Project.toml`; it is absent from the package
project, weak dependencies, and extension triggers.
Reseau 1.3.4's bundled TLS precompile certificate has also expired. CI sets
`RESEAU_PRECOMPILE_ONLY` to retain its event-loop, polling, socket, TCP, and
resolver workloads while omitting only that invalid TLS fixture; runtime TLS
and the package tests remain enabled.
The CI docs job uses Julia 1.11, builds the Bonito site, and checks that every
page uses a static session with local serialized state and resolvable local
assets. Future WGLMakie examples must follow the first deterministic scene on
[Interactive visualization](@ref interactive-visualization): keep inputs small
and reproducible, and provide a non-WebGL fallback from the same result. Makie
remains a weak dependency of AMAPSim.

## Legacy reference boundary

`reference/legacy/` is an opt-in capture testbed, not part of `Pkg.test()`.
Treat the historical executable, parameter datasets, and authentic outputs as
read-only reference material whose redistribution status may be private.

Never copy an output into package tests without a separate fixture-promotion
review. A promoted artifact needs the executable, command, seed, input, raw
output, canonicalization rule, and hashes recorded. Raw output remains
immutable; canonicalization creates a separate derived artifact. Do not update
an expected fixture merely to make a regression pass.

Small package fixtures live under `test/fixtures/` and are registered in its
hashed `index.toml`. Each self-contained bundle pins its manifest, input, and
expected output. The initial synthetic set is intentionally non-calibrated and
exercises exact unbranched, forced-immediate, forced-delayed, cycle-delayed,
traumatic, initial-dormancy, semi-Markov, progressive-pruning, unrealized-test,
death-followed-by-total-pruning, independent two-plant, and explicitly coupled
two-plant traces and topologies. The coupled case also pins the observations
and deterministic queue mutation made by a coordinator-owned after-event hard
call. Package tests validate and read these files but never rewrite them.
Follow `test/fixtures/README.md` when promoting a new synthetic or reviewed
private reference case.

Before proposing any fixture change, run:

```sh
julia --project=test test/fixture_integrity.jl check
```

The reusable core workflow takes a full fixture snapshot before the package
suite, verifies it afterward, and uploads the snapshot with the resolved core
environment for review. The command will not write a snapshot inside
`test/fixtures/`, so generated evidence cannot silently become fixture input.
The extension, CLI, documentation, and benchmark-smoke workflows use the same
`dev/record_environment.jl` report format, while the offline Python workflow
archives equivalent interpreter metadata. The benchmark artifact proves that
the harness ran against its recorded graph; it is not an approved baseline or
budget. Keep these artifacts alongside the workflow URLs when assembling a
release-candidate evidence table.

## Change discipline

- Keep parameter, RNG, topology, botanical, geometry, output, visualization,
  and fixture changes in reviewable commits.
- Include behavioral tests in the same commit as the implementation.
- Run `git diff --check`, inspect the staged diff, and stage explicit paths.
- Maintain the repository-root `ROADMAP.md` as the single active plan. The
  superseded temporary plans and logs have been consolidated into it and
  removed from the repository; do not recreate parallel task lists.
- Keep generated docs, local manifests, scratch plans, local traces, and
  operating-system files out of commits.
- Commit sibling-package changes in their own repositories and run their test
  suites before updating AMAPSim's recorded integration commit.
- Do not claim remote CI, reference parity, or documentation deployment from a
  local result.

## Public API and documentation

Public functions need docstrings, one maintained guide location, and a tested
example where practical. Keep the common user path short, but document legacy
coordinate conventions, unresolved units, RNG policy, output provenance, and
unsupported behavior explicitly. Update [Supported and deferred
features](@ref supported-and-deferred) whenever a compatibility boundary
changes. Update [Legacy command-line and plugin boundaries](@ref
legacy-boundaries) when adding an application option, extension hook, output
format, or independently validated replacement for an archived module. Never
describe a PlantSimEngine composition point as a completed plugin port.

Before preparing a tag, work through the [Release-readiness checklist](@ref
release-checklist). It records the immutable dependency, fixture, scientific
acceptance, benchmark, clean-installation, metadata, and deployment evidence
required for a release candidate.
