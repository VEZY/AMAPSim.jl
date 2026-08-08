# AMAPSim development environments

AMAPSim uses separate dependency contracts:

- the package environment contains AMAPSim's direct dependencies;
- this `dev/` environment adds any integration-only packages;
- `test/` participates in the package workspace and owns test-only dependencies;
- `test/extensions/` isolates the CairoMakie extension test from core tests;
- `app/` isolates ArgParse and the optional command-line application from the
  core package;
- `docs/` isolates Documenter, Bonito, and the developed sibling overrides
  required to build the current documentation graph.

The selected sibling branches and commits are recorded in
`dependencies.toml`. By default, the setup script develops existing local
checkouts but never clones, pulls, or switches them:

```sh
julia --project=. dev/setup.jl
```

The default checkout root is derived from the repository location. Override it
without committing machine-specific paths:

```sh
AMAPSIM_DEV_ROOT=/path/to/checkouts julia --project=. dev/setup.jl
```

An individual checkout can be overridden with a variable such as
`AMAPSIM_PLANTSIMENGINE_PATH`. Use `--core-only` to skip the separate
integration environment. PlantMeteo is part of the core developed set because
the selected PlantSimEngine revision depends on it directly. A commit mismatch
stops setup until the snapshot is reviewed and updated.
`AMAPSIM_ALLOW_UNPINNED_DEV=true` is reserved for an intentional local
experiment and must not be used as CI or release evidence.

Clean CI runners opt into provisioning only absent checkouts at the recorded
branch and commit:

```sh
julia --project=. dev/setup.jl --clone-missing --core-only
```

`--clone-missing` refuses to modify any existing target. The core, docs, and
extension jobs all call this same snapshot-driven setup before instantiation,
so their developed sibling revisions cannot drift independently.

Provision and test the separate command-line environment with the same pinned
sibling graph:

```sh
julia --project=. dev/setup.jl --clone-missing --core-only --app
julia --project=app -e 'using Pkg; Pkg.test()'
```

ArgParse is direct only in `app/Project.toml`; it does not enter AMAPSim's core
dependency graph.

Codex-driven Julia sessions are started through Kaimon. The shell commands
above document the ordinary human setup path and are not a workaround for the
Kaimon workflow.

Develop the pinned package revisions into the independent documentation
environment, build the Bonito site, and verify its static export:

```sh
julia --project=. dev/setup.jl --core-only --docs
julia --project=docs docs/make.jl
julia --project=docs docs/check_static_export.jl
```

Bonito and WGLMakie are documentation-only dependencies. They must never
become AMAPSim runtime dependencies. The setup uses `Pkg.develop` for
PlantSimEngine, PlantMeteo `main`, PlantGeom, and MultiScaleTreeGraph so a clean
docs resolver does not silently substitute older registered revisions. The
tracked docs preferences disable only the optional Bonito and WGLMakie
precompile workloads affected by Bonito 5.1.1's stale HTTP server-field access;
the complete documentation gate still loads both packages and executes the
interactive static export. CI also selects every non-TLS Reseau 1.3.4
precompile workload because that release's bundled TLS fixture certificate has
expired; this does not disable runtime TLS.
