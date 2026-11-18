# AMAPSim with the shared PlantSimEngine executor

This recipe runs the maintained Branch46 and Merisier architecture, analytic
geometry and internode projection scenarios. It uses the real FPA files and
AMAPSim kernels, ordinary PSE `run!(model; steps=0)` and `step!`. The named
`AMAPSimValidationApp` is built with `PlantSimEngine.Compilation.compile` and
advances the same prepared `Simulation`.

An increment is a native developmental coordinate, not a day. These scenarios
cover architecture, geometry and the original internode consumers; the separate
coupled carbon/physiology scenarios keep their own ordinary tests.

## Environments

Use Julia 1.13 and a writable checkout. The build project is
`benchmark/juliac/Project.toml`; the named application is `app/Project.toml`.
Both explicitly select PSE
[`82ff9e6d`](https://github.com/VirtualPlantLab/PlantSimEngine.jl/commit/82ff9e6d79498ed406a5dc2f6eb386d900a9b86c)
and PlantGeom
[`1e005114`](https://github.com/VEZY/PlantGeom.jl/commit/1e00511430def53c2a24790f4a8b9a57aa39fac2).
The build project selects stock JuliaC 0.3.12. Keep generated manifests with each
run so the actual scientific versions are recorded. No engine or dependency
manifest is copied into this recipe.

Resolve each project in its own Kaimon session before loading the recipe:

```julia
import Pkg
Pkg.instantiate()
```

Check loaded package paths and use the same AMAPSim, PSE, PlantGeom and other
scientific versions in the application and comparison projects. A native build
also needs a supported C compiler and linker; Ubuntu with Clang is suitable.
AMAPSim's ordinary package compatibility is unchanged by this developer recipe.

## Ordinary controls and comparison

In the resolved build project's Kaimon session:

```julia
using AMAPSim
recipe = joinpath(pkgdir(AMAPSim), "benchmark", "juliac")
include(joinpath(recipe, "downstream_amapsim_checks.jl"))
DownstreamAMAPSimChecks.run_checks()
```

This covers Branch46 with one/four plants and no/all retention for 16 steps,
plus the stochastic one-plant Merisier case for eight steps: 77 checkpoints in
all. Independent fresh scenes check state and RNG ownership. The existing
scientific/C++ reference tests remain separate controls.

To compare two ordinary PSE revisions, use isolated Kaimon environments with the
same AMAPSim sources, FPA files and dependency versions. In each environment:

```julia
include(joinpath(recipe, "downstream_amapsim_records.jl"))
DownstreamAMAPSimRecords.write_ordinary_records("candidate.records";
    nplants=1, steps=16, outputs=:all, increment=.5, seed=1)
```

Use a separate `baseline.records` in the reference environment and compare the
complete files:

```sh
cmp baseline.records candidate.records
```

Records contain the initial and every-step native state, geometry/topology,
canonical status values/types, scientific RNG/events and retained samples in
chronological order. The writer publishes its destination only after the full
trajectory returns. It does not regenerate or weaken any scientific oracle.
Use the same explicit FPA path and configuration in both environments when
selecting Merisier or another maintained case.

## Prepare, compile and check the real application

`app/src/case.jl` contains explicit build-time data. The default is Branch46,
one plant, 16 increments of .5, seed 1 and all retained outputs. Changing a case
means changing this source before precompilation; it is not an environment flag.

`prepare.jl` reuses the host-only `NativePreparation` helper from the explicitly
pinned PSE source. Fresh real trajectories collect the actual input-binding,
status-view, environment and execution-batch types. Both collecting trajectories
must match the same 17 ordinary checkpoints byte for byte. The final payload is
a new step-zero scene, with the same object/status/reference identities around
schema installation. Missing application witnesses and uncollected manual calls
are rejected. Future organs are produced by the real model; none is fabricated.

The declared ID domain contains the real Symbol plant IDs and
`Tuple{Symbol,Symbol,Int}` organ IDs. It admits real future identities without
changing status-family permissions or reference classes. The shared runtime
keeps the ordinary public `register_object!` growth path. The internal registry
transaction is used only while the initial constructor is still assembling its
declarations, before its single preparation/finalization.

In the resolved build project's Kaimon session:

```julia
using JuliaC, PlantSimEngine
include(joinpath(recipe, "downstream_amapsim_build.jl"))
artifact = build_amapsim(destination=joinpath(mktempdir(), "bundle"))
include(joinpath(recipe, "downstream_amapsim_native_checks.jl"))
DownstreamAMAPSimNativeChecks.check_native(artifact.executable)
```

The checker compares all 17 native snapshots against a fresh ordinary scenario,
including values/types, identities, geometry, RNG and ordered retained samples.
Build and check one matching executable per authored case. The other four host
configurations are not qualified by the default native executable.

## Observed qualification and remaining boundary

On the explicitly pinned PSE `82ff9e6d`, the five ordinary scenarios passed 381
assertions across all 77 checkpoints against the unchanged main reference.
The real finite-owner preparation and its 17-step-zero-through-16 observations
passed 41 assertions. Canonical cells and object/status identities were retained.
These are host results, not native verifier results or performance measurements.

The stock safe build with these observed owners is still pending. Earlier native
attempts reached unresolved observer and open-owner calls and produced no usable
binary. The observer now uses the public `model_object`/`model_status` APIs,
concrete geometry branches and the same record values/order. The default case's
finite preparation has passed its host control; it still needs a complete safe
build and an actual `check_native` run. No native, relocation or speed result is
inferred from the 77+17 host checkpoints.

The snapshot format is `amap_shared_simulation_snapshot_v2`. Old RegistryPrograms
bridges, copied engine sources, typing patches and historical result artefacts
have been removed from the active recipe. Historical executor results do not
qualify this application or the selected PSE revision.
