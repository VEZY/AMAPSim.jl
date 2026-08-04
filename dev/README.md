# AMAPSim development environments

AMAPSim uses three separate dependency contracts:

- the package environment contains AMAPSim's direct dependencies;
- this `dev/` environment adds integration-only packages such as PlantMeteo;
- `test/` participates in the package workspace and owns test-only dependencies;
- `docs/` is deliberately isolated because Bonito 5 requires Julia 1.11 and
  HTTP 2, while the current PlantSimEngine and PlantMeteo development branches
  support Julia 1.10 and require HTTP 1.

The selected sibling branches and commits are recorded in
`dependencies.toml`. The setup script develops existing local checkouts but
never clones, pulls, or switches them:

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

Codex-driven Julia sessions are started through Kaimon. The shell commands
above document the ordinary human setup path and are not a workaround for the
Kaimon workflow.

Build the documentation from its independent environment with Julia 1.11 or
newer:

```sh
julia --project=docs -e 'using Pkg; Pkg.instantiate(); include("docs/make.jl")'
```

Bonito is therefore installed only for documentation and never becomes an
AMAPSim runtime dependency.
