# [Contributing](@id contributing)

Normal package, test, documentation, and benchmark environments resolve
registered dependencies. The local AMAPSim checkout is the only source override
needed to work on this repository.

## Local development setup

From the repository root, instantiate and test the package:

```sh
julia --project=. -e 'using Pkg; Pkg.instantiate(); Pkg.test()'
```

To deliberately work on sibling packages, use `dev/setup.jl`. It validates
package names, UUIDs, and the reviewed commits in `dev/dependencies.toml` before
putting those checkouts in development mode. Set `AMAPSIM_DEV_ROOT` or a
package-specific variable such as `AMAPSIM_PLANTSIMENGINE_PATH` when needed.
The optional `--clone-missing` flag permits cloning only absent targets;
existing checkouts are never pulled, switched, or overwritten.
`AMAPSIM_ALLOW_UNPINNED_DEV=true` permits a diagnostic local experiment, whose
results must not be presented as registry-only CI or release evidence.

Codex-driven Julia work must use a Kaimon-controlled project session. The shell
commands on this page document the equivalent ordinary human workflow.

## Document a coffee calibration

When adding or changing a calibrated law, update the [Rubi
tutorial](@ref rubi-calibration) in the same change. Use the same
sequence for each decision.

1. Define the organ, response, units, cultivar, treatment, stage and
   independent sampling unit. Record exclusions and missing values.
2. Link every fixed value to the original table, figure, equation or
   versioned implementation. Label transfers and assumptions explicitly.
3. Plot observations with the previous law and the candidates. Give the
   fitting objective, weights, validation split and errors in field units.
4. Record the decision, the active default and the next independent test.
   Check its effect on the tree with the same seeds and other inputs.
5. Keep the aggregate, regeneration instructions and a numerical check
   beside the figure. Follow the [asset inventory](92-release-checklist.md).
   Update the gallery parameter record if its defaults change.

## Test environments

The package suite must not invoke Docker, `gaspp`, AMAPStudio, a private host
path, or the network. CairoMakie and Bonito are isolated in the extension tests:

```sh
julia --project=test/extensions -e 'using Pkg; Pkg.develop(PackageSpec(path=pwd())); Pkg.instantiate()'
julia --project=test/extensions test/extensions/runtests.jl
```

ArgParse and the command-line tests are isolated in `app/`:

```sh
julia --project=app -e 'using Pkg; Pkg.develop(PackageSpec(path=pwd())); Pkg.instantiate(); Pkg.test()'
```

The application must delegate to the public AMAPSim workflow and must not grow
a second event loop, geometry implementation, or output writer.

Build documentation from its own environment:

```sh
julia --project=docs -e 'using Pkg; Pkg.develop(PackageSpec(path=pwd())); Pkg.instantiate()'
julia --project=docs docs/make.jl
julia --project=docs docs/check_static_export.jl
```

The docs project accepts PlantSimEngine 0.16, PlantGeom 0.21.1 or later
in the 0.21 series, MultiScaleTreeGraph 0.16 or 0.17 and PlantMeteo 0.9
from General.
Use fresh manifests when checking registered resolution after a sibling
experiment.

The tracked docs preferences disable the optional Bonito and WGLMakie
precompile workloads affected by Bonito 5.1.1's stale HTTP server-field access.
The documentation tests still load both packages and execute the complete
interactive build. CI also omits only Reseau 1.3.4's expired bundled TLS
precompile fixture; runtime TLS remains enabled.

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
