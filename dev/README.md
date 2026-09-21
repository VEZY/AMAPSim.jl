# AMAPSim development environments

AMAPSim uses separate dependency contracts:

- the package environment contains AMAPSim's direct dependencies;
- `dev/` adds integration-only packages;
- `test/` participates in the package workspace and owns test-only dependencies;
- `test/extensions/` isolates the CairoMakie and Bonito extension tests;
- `app/` isolates ArgParse and the optional command-line application;
- `docs/` isolates Documenter, Bonito, and WGLMakie;
- `benchmark/` owns BenchmarkTools and the performance harness.

Normal installation and CI use registered PlantSimEngine 0.15, PlantGeom 0.20,
MultiScaleTreeGraph 0.16, and PlantMeteo 0.9. From the repository root:

```sh
julia --project=. -e 'using Pkg; Pkg.instantiate(); Pkg.test()'
julia --project=app -e 'using Pkg; Pkg.develop(PackageSpec(path=pwd())); Pkg.instantiate(); Pkg.test()'
julia --project=docs -e 'using Pkg; Pkg.develop(PackageSpec(path=pwd())); Pkg.instantiate()'
julia --project=docs docs/make.jl
julia --project=docs docs/check_static_export.jl
```

Only AMAPSim itself is developed in these auxiliary environments. The same
setup command applies to `test/extensions` and `benchmark`. ArgParse,
BenchmarkTools, and documentation/visualization dependencies remain outside
the core dependency graph.

## Optional sibling development

Use `dev/setup.jl` only when deliberately testing changes in several packages.
The selected sibling branches and reviewed commits are recorded in
`dependencies.toml`. The script validates names, UUIDs, and commits, then
develops the existing checkouts. It never pulls or switches an existing checkout:

```sh
AMAPSIM_DEV_ROOT=/path/to/checkouts julia --project=. dev/setup.jl
```

An individual checkout can be selected with a variable such as
`AMAPSIM_PLANTSIMENGINE_PATH`. `--core-only` skips the integration environment;
`--app`, `--docs`, and `--benchmark` also develop the selected siblings in those
environments. `--clone-missing` explicitly permits cloning absent checkouts at
the recorded commits and refuses to overwrite existing targets.

A commit mismatch stops setup until the snapshot is reviewed and updated.
`AMAPSIM_ALLOW_UNPINNED_DEV=true` is reserved for an intentional experiment;
its results do not establish registry-only release compatibility. Start with
fresh manifests when returning to registered dependencies so previous
`Pkg.develop` overrides cannot mask the installed versions.

Codex-driven Julia sessions are started through Kaimon. The shell commands
above document the ordinary human setup path and are not a workaround for the
Kaimon workflow.

## Documentation precompilation

The tracked docs preferences disable only the optional Bonito and WGLMakie
precompile workloads affected by Bonito 5.1.1's stale HTTP server-field access.
The complete documentation gate still loads both packages and executes the
interactive static export. CI also selects every non-TLS Reseau 1.3.4
precompile workload because that release's bundled TLS fixture certificate has
expired; this does not disable runtime TLS.
