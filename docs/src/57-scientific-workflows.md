# Scientific workflow boundary

A scientific workflow needs more than a model call. It also needs named inputs,
parameter provenance, observations or an explicit reason for their absence,
requested outputs, acceptance checks, and a portable run record. These concerns
do not belong in PlantSimEngine's compiler, and coffee-specific biology does not
belong in a generic workflow package.

The coffee example therefore contains the first small vertical slice in
[`examples/coffee/workflow.jl`](https://github.com/VEZY/AMAPSim.jl/blob/main/examples/coffee/workflow.jl).
Its types are example-local while the boundary is evaluated:

| Concept | Responsibility |
|---|---|
| `Scenario` | Input files, topology and application builders, explicit environment absence, seeds, horizon, and real `OutputRequest` values |
| `ParameterSet` | A named package resolver, exact source-file hashes, and declarations copied from the versioned provenance ledger |
| `ObservationSet` | Empirical or reference values, or `nothing` with an explicit reason |
| `EvaluationDefinition` | Named observations, explicit criteria, and one executable check |
| `RunRecord` | Resolved declarations, file hashes, exact clean package revisions, evaluation results, and persisted artifact references |

Runtime parameter objects are re-resolved through `coffee_parameters` only after
the source hashes and ledger declarations have been checked. They are not
accepted as user-supplied values or serialized into provenance.

The live `GeneratedPlant`, MTG, model registry, and runtime `Status` objects stay
in `WorkflowRun.snapshot`. They are deliberately absent from `RunRecord`, so
the provenance file does not become another runtime cache. Unknown Julia values
are rejected during record serialization instead of being converted to opaque
strings.

## What is evaluated

The default workflow declares two checks separately from their implementation:

| Evaluation | Evidence | Declared criterion |
|---|---|---|
| `rubi_s3_architecture` | Pérez-Molina (2018), irrigated S3 means, standard errors, and sample size | At developmental horizon 3, the source-hashed `validate_architecture` oracle must pass and every declared metric from the exact 20-seed ensemble `2026:2045`, including trunk basal area, must remain within the two-sided 95% Student-t confidence envelope; `df` is derived from the observed sample size |
| `geometry_invariants` | No empirical observation set | The source-hashed `validate_geometry` oracle must pass; idempotence is disabled here because the full coffee workflow already owns that more expensive check |

The observation names are resolved before a callback runs. Missing names fail,
and the observed values are passed into the evaluation. The values are not
decorative metadata. Each evaluation name is also bound to one registered
callback and the hash of the source file that defines it; replacing the callback
without changing the declaration is rejected.
The observed `days_after_planting` is retained but explicitly excluded because
AMAPSim developmental horizons have no calendar-time mapping. Existing detailed
architecture and geometry invariants remain owned by named functions in
`coffee_validation.jl`; each criterion records that source file's hash rather
than silently copying a second set of thresholds.

A three-seed smoke run is useful for exercising execution and persistence, but
it is not the declared Rubi population evaluation. That evaluation rejects any
seed list other than the fixed 20-seed ensemble rather than changing the
observed degrees of freedom or widening the empirical tolerance.

## Short driver

`run.jl` remains the stable full-example entry point, but its implementation is
split by responsibility: `coffee_profile.jl` declares targets and parameter
distributions, `coffee_traits_geometry.jl` realizes traits and geometry,
`coffee_validation.jl` owns metrics and scientific checks, and
`coffee_report.jl` writes tables, SVGs, and provenance. `run.jl` loads those
files in that order and orchestrates `main`; no model formula, seed, threshold,
or execution order is changed. The maintained short driver only declares and
runs the workflow:

```julia
include("workflow.jl")
using .CoffeeScientificWorkflow

workflow = default_coffee_workflow()
run = run_coffee_workflow(
    workflow;
    record_path="output/coffee-workflow-record.toml",
)
```

The scenario requests `development_time` with PlantSimEngine's own
`OutputRequest`; the workflow layer does not implement a second output-retention
system. The retained rows are written to a sibling `*-outputs.toml` artifact.
The run record stores its relative path, byte size, content hash, and per-output
sample count. AMAPSim still owns the parameter parser, topology, applications,
geometry, and scientific checks. PlantGeom still owns geometry reconstruction.

By default, the driver refuses a missing output path, a dirty package checkout,
or a package without an exact Git revision. A diagnostic run may opt in with
`allow_unreproducible=true`; its `RunRecord` is then marked non-reproducible and
records the reason plus hashes of the tracked diff and untracked files. Package
Project and Manifest files, the example environment, Julia version, platform,
thread count, seeds, output request clock/context, and source files are recorded.
The active Manifest must also carry the current Project resolve hash; a stale
environment is not labelled reproducible merely because both files exist.

This small record complements the full coffee record written by `run.jl`; it
does not replace it. The full record remains the owner of rendered SVG/MTG/OPF
artifacts, comparison horizons, and the complete publication example. Its
schema-3 `driver_sha256` field remains the compatibility hash of `run.jl`, while
`source_files` distinguishes the ten-line entry point, workflow, aggregator,
profile, trait/geometry, validation, and report sources.

## Cross-package responsibility inventory

The boundary was compared with two maintained workflows before keeping it local:

| Workflow | Scenario and parameters | Observations/evaluation | Engine outputs | Rendering and record state |
|---|---|---|---|---|
| AMAPSim coffee | `examples/coffee/coffee_profile.jl`, `input/coffee_demo.fpa`, and `input/parameter_provenance.toml`; `run.jl` remains the aggregator | Rubi S3 targets in the profile and validation functions in `coffee_validation.jl`; this page makes their names and tolerances explicit | PlantSimEngine `OutputRequest`, passed through `grow_coffee` to `generate_plant` | `coffee_report.jl` with AMAPSim/PlantGeom rendering; the existing schema-3 coffee record plus this small workflow record |
| XPalm | Applications in `src/model_definition.jl`, scenario construction in `test/reference_regression_helpers.jl`, and the VPalm parameter loaders | The 4,160-step reference regression in `test/test-reference-regression.jl`; no reusable observation-set or run-record type | PlantSimEngine execution plus output construction in `src/run.jl` | No shared scientific `RunRecord` boundary yet; inventory checked after XPalm commits `e49c631` and `d76c168` |
| ArchimedLight–PlantBiophysics leaf coupling | `PlantBiophysics/test/integration/test-archimedlight-scene-coupling.jl`; coupling schema in `ArchimedLight/ext/ArchimedLightPlantSimEngineExt.jl` | Executable parity/invariant assertions, but deliberately no empirical observations | PlantSimEngine retention currently requested as `outputs=:all`; ArchimedLight owns light outputs and PlantBiophysics owns physiology composition | PlantGeom/ArchimedLight own rendering primitives; no shared run record yet; inventory checked from PlantBiophysics `8f8d579` and ArchimedLight `850c2fb` before their pending radiation-contract increments |

This inventory is why the implementation is not package API yet. The concepts
recur, but parameter shapes, evidence, evaluations, and rendering needs have not
yet demonstrated one stable implementation. A reusable package should be
considered only after a second maintained workflow adopts the same record shape
without hiding its scientific configuration.
