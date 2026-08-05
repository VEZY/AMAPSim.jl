# AMAPSim development environments

AMAPSim uses separate dependency contracts:

- the package environment contains AMAPSim's direct dependencies;
- this `dev/` environment adds integration-only packages such as PlantMeteo;
- `test/` participates in the package workspace and owns test-only dependencies;
- `test/extensions/` isolates the CairoMakie extension test from core tests;
- `docs/` isolates Documenter and any future documentation-only renderer.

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
`AMAPSIM_PLANTSIMENGINE_PATH`. Use `--core-only` to skip the PlantMeteo
integration environment. A commit mismatch stops setup until the snapshot is
reviewed and updated. `AMAPSIM_ALLOW_UNPINNED_DEV=true` is reserved for an
intentional local experiment and must not be used as CI or release evidence.

Clean CI runners opt into provisioning only absent checkouts at the recorded
branch and commit:

```sh
julia --project=. dev/setup.jl --clone-missing --core-only
```

`--clone-missing` refuses to modify any existing target. The core, docs, and
extension jobs all call this same snapshot-driven setup before instantiation,
so their developed sibling revisions cannot drift independently.

Codex-driven Julia sessions are started through Kaimon. The shell commands
above document the ordinary human setup path and are not a workaround for the
Kaimon workflow.

Build the documentation from its independent environment:

```sh
julia --project=docs -e 'using Pkg; Pkg.instantiate(); include("docs/make.jl")'
```

The current backend is Documenter HTML. Bonito remains a documentation-only
candidate and is not installed while its HTTP 2 requirement conflicts with the
tested PlantSimEngine and PlantMeteo development branches. It must never become
an AMAPSim runtime dependency.
