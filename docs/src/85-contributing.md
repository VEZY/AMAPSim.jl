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
julia --project=. test/runtests.jl
```

It must not invoke Docker, `gaspp`, AMAPStudio, a private host path, or the
network. CairoMakie is isolated from the core package test path:

```sh
julia --project=test/extensions test/extensions/runtests.jl
```

Build documentation from its own environment:

```sh
julia --project=. dev/setup.jl --core-only --docs
julia --project=docs docs/make.jl
julia --project=docs docs/check_static_export.jl
```

`--docs` uses `Pkg.develop` to put the exact recorded PlantSimEngine,
PlantMeteo `main`, PlantGeom, and MultiScaleTreeGraph revisions into the docs
environment. The clean 2026-08-06 compatibility spike resolved Bonito 5.1.1,
Documenter 1.17.0, and HTTP 2.6.1, loaded AMAPSim with those local siblings,
and completed a minimal `Bonito.DocumenterBonito()` build. Bonito therefore
lives only in `docs/Project.toml`; it is absent from the package project,
weak dependencies, and extension triggers. The CI docs job uses Julia 1.11,
builds the Bonito site, and checks that every page uses a static session with
local serialized state and resolvable local assets. Future WGLMakie examples
must also provide a deterministic non-WebGL fallback. Makie remains a weak
dependency of AMAPSim.

## Legacy reference boundary

`reference/legacy/` is an opt-in capture testbed, not part of `Pkg.test()`.
Treat the historical executable, parameter datasets, and authentic outputs as
read-only reference material whose redistribution status may be private.

Never copy an output into package tests without a separate fixture-promotion
review. A promoted artifact needs the executable, command, seed, input, raw
output, canonicalization rule, and hashes recorded. Raw output remains
immutable; canonicalization creates a separate derived artifact. Do not update
an expected fixture merely to make a regression pass.

## Change discipline

- Keep parameter, RNG, topology, botanical, geometry, output, visualization,
  and fixture changes in reviewable commits.
- Include behavioral tests in the same commit as the implementation.
- Run `git diff --check`, inspect the staged diff, and stage explicit paths.
- Keep `TEMP_IMPLEMENTATION_PLAN.md`, generated docs, manifests, local traces,
  and operating-system files out of commits.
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
changes.
