# AMAPSim development environments

## Historical FPA corpus audit

`audit_legacy_fpa.jl` reads an external parameter corpus without simulating or
modifying it. In a Kaimon session for this package, run:

```julia
using AMAPSim
include(joinpath(pkgdir(AMAPSim), "dev", "audit_legacy_fpa.jl"))
report = AMAPSimLegacyCorpusAudit.main([
    "/path/to/AmapSimTestFiles",
    "--output", "/path/outside/the/corpus/corpus-audit.toml",
])
report["summary"]
```

The deterministic TOML report records per-file hashes, parse failures with
source locations, legacy encoding fallback, and the `ParamFilesList` cases.
Several cases may legitimately reuse one FPA at different ages or seeds.
Resources are hashed inventory only; their content and references are not
validated by this tool. Reports use relative paths, refuse replacement unless
`--force` is explicit, and must be written outside the source corpus.

The [BASE-1/PAR-1 evidence](evidence/base1-par1-2026-10-19/README.md) records
the integrated dependency baseline and the first complete historical audit.

## Environment ownership

AMAPSim uses separate dependency contracts:

- the package environment contains AMAPSim's direct dependencies;
- `dev/` adds integration-only packages;
- `test/` participates in the package workspace and owns test-only dependencies;
- `test/extensions/` isolates the CairoMakie and Bonito extension tests;
- `app/` isolates ArgParse and the optional command-line application;
- `docs/` isolates Documenter, Bonito, and WGLMakie;
- `benchmark/` owns BenchmarkTools and the performance harness.

The root and documentation projects use PlantGeom 0.21 from General and pin
PlantSimEngine in `[sources]`. For the PR #247 integration, check the
PlantSimEngine revision in the active manifest. A compatible version number
alone cannot identify the changes to organ creation. In a separate Julia
environment only the active project's sources apply. From the repository root:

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
The selected sibling release tags and reviewed commits are recorded in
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

## Coffee environment and asset evidence in CI

The manual **Test** workflow accepts `mode=resolve-coffee` and
`mode=coffee-assets`; its default remains `tests`. The coffee modes also have
a dedicated **Coffee environment and asset evidence** workflow after merge.
Both run on Julia 1.12.1 and retain their evidence for 90 days.

Run `resolve-coffee` first when the committed coffee Manifest needs updating.
It resolves registered dependencies in an ephemeral checkout and uploads the
actual Project, Manifest and package tree hashes. Review and commit that
Manifest and the final development snapshot before selecting `coffee-assets`.
The resolver job never generates documentation assets.

Asset generation requires a clean committed environment and explicitly checks
the existing workflow source-reproducibility contract. It runs the complete
twenty-seed coffee scenario, the PlantGeom comparison and continuing-growth
audit, then compares the preserved scientific records and all thirteen SVG
hashes with the retained documentation baseline. Differences fail the job and
remain available for review; no expected result is rewritten automatically.

Download successful evidence before updating documentation records and their
hash ledger in a separate commit. Reuse retained PNGs only when their source
SVGs are unchanged. This Linux workflow does not recreate the historical
macOS Quick Look PNGs or deploy documentation.

## Documentation precompilation

The tracked docs preferences disable only the optional Bonito and WGLMakie
precompile workloads affected by Bonito 5.1.1's stale HTTP server-field access.
The complete documentation gate still loads both packages and executes the
interactive static export. CI also selects every non-TLS Reseau 1.3.4
precompile workload because that release's bundled TLS fixture certificate has
expired; this does not disable runtime TLS.
