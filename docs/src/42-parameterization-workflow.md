# [Parameterization workflow for modelers](@id parameterization-workflow)

This guide is for biologist-modelers who derive, review, or revise an AMAPSim
species parameterization. It complements [Botanical concepts](@ref
botanical-concepts), which defines the modeled entities, and [Parameters and
legacy files](@ref parameters), which documents the parser and file contract.

## Keep the source file as evidence

Treat the version-2 `.fpa` file as a scientific input. Keep it under version
control with a short record of the species, population, measurement campaign,
fitting method, author, and intended AMAPSim version. AMAPSim records the file
path, SHA-256 hash, format, version, and plant name when it parses the file:

```julia
parameters = read_parameters("my_species.fpa")

parameters.source.path
parameters.source.sha256
parameters.source.plant_name
```

The normalized Julia objects are immutable. The current supported editing
workflow is therefore to revise a copy of the `.fpa` file, parse it again, and
review the resulting validation or scientific differences. This keeps the
positional legacy representation and the biological decision in the same
reviewable artifact. A future parameter editor should build on this contract
rather than mutating a running simulation invisibly.

## Work from botanical groups, not record numbers

Use named groups during analysis:

| Question | Normalized path |
| --- | --- |
| How is the initial plant seeded? | `parameters.initialization` |
| How long can an axis live and where can it branch? | `parameters.axis.topology` |
| How does physiological age change? | `parameters.axis.differentiation` |
| How are growth units, cycles, and tests produced? | `parameters.axis.growth` |
| How are dimensions and directions computed? | `parameters.axis.geometry` |
| Which lateral-production systems exist? | `parameters.lateral_productions` |

Each lateral production retains its `name`, global parameters, branching-model
selection, and two production `zones`. Use
[`parameter_by_legacy_index`](@ref AMAPSim.parameter_by_legacy_index)
only when tracing a result back to the C++
reader, an old parameter document, or a precise source record.

Every retained curve and surface includes
[`ParameterProvenance`](@ref AMAPSim.ParameterProvenance): source
file, line, legacy index and name, scientific unit when known, conversion, and
raw line. Preserve that information in diagnostics instead of reporting only a
floating-point value. Review [Units and numerical conventions](@ref
parameter-units) before combining AMAPSim parameters with field measurements
or another model.

## Inspect curves before running a plant

Evaluate important laws on the complete biological domain before simulation.
The same public curve API can be used for a small reproducible diagnostic:

```@example parameterization-workflow
using AMAPSim
using AMAPSim.Modeling

rhythm = ParameterCurve(
    [0, 2, 4],
    [1.0, 0.75, 0.5];
    interpolation=LinearInterpolation,
)

[(age=age, value=valueat(rhythm, age)) for age in 0:4]
```

For an actual parameter set, inspect at least:

- initial and maximum physiological ages;
- maximum growth-unit and test counts;
- local growth rhythm and vigor residence laws;
- preformation, neoformation, mortality, and dormancy probabilities;
- immediate, delayed, traumatic, and reiterative branching controls;
- organ length, diameter, insertion, bending, and sympodial laws;
- every discontinuity introduced by previous-step interpolation;
- every coordinate conversion between one-based legacy positions and
  zero-based normalized positions.

Plotting these curves belongs in a downstream analysis or documentation
environment. AMAPSim deliberately does not depend on a plotting or table-frame
package for parameter inspection.

## Validate probabilities as processes

A valid value range is necessary but not sufficient. Check the biological
process implied by a sequence of probability curves and state transitions.
AMAPSim implements its small Markov and semi-Markov laws directly because their
state, residence stock, reset positions, draw order, and event priority are
part of the legacy compatibility contract. A generic Markov-chain dependency
would not remove that model-specific logic.

Use the pure sampling and transition functions in [`AMAPSim.Modeling`](@ref)
to test boundary cases before a whole-plant run. Pass an explicit RNG or seed,
and keep the seed with the parameter-file hash. Do not calibrate against one
lucky realization. Use replicated ensembles for stochastic criteria and
reserve independent plants or conditions for validation.

## Review a legacy revision

Treat the source FPA file as an immutable imported artifact:

```julia
original = read_parameters("my_species.fpa")
original.source.sha256
template = import_fpa(original; id=:my_species)
```

Compare normalized named parameters and provenance-aware diagnostics between
source revisions. AMAPSim.jl does not expose an FPA writer or promise
round-trip compatibility with historical software. Keep the source file and
its hash with the run record. For a new editable definition, migrate the
botanical meaning to the [native TOML format](@ref native-toml-exchange).

For every revision, record:

1. the input data and fitting method;
2. the old and new `.fpa` hashes;
3. the named parameters and biological hypotheses that changed;
4. deterministic curve or surface diagnostics;
5. seeds and replicate counts for stochastic tests;
6. structural and event metrics from [`summary_table`](@ref) and
   [`event_table`](@ref);
7. the known unsupported or unresolved features that affect interpretation.

## Current whole-plant boundary

The parser, pure laws, architecture model, MTG output, and geometry bridge can
already be exercised through the explicit workflow in [Getting started](@ref
getting-started). [`generate_plant`](@ref) now supplies the short vertical path
to a requested legacy developmental horizon. Matched-horizon legacy comparison
now executes for the authentic Rauh and Merisier cases. Rauh's common MTG
structure matches exactly at stage 14, while Merisier retains a higher-order
stochastic-branch residual at stage 20. Neither result establishes exact event,
RNG, or geometry parity, and Merisier still needs an agreed ensemble criterion.
Report the requested stage and any explicit `development_increment` values as
legacy-coordinate settings, not as calendar, thermal, physiological-age, or
calibrated phenological values.

Use MTG as the complete calibration and architectural-reconstruction
deliverable. It does not retain the event queue, RNG, private bud state, or
development-site ledger required to resume an identical live trajectory;
initialize those explicitly for a new run. Standalone OPF 2.0 is available
after geometry reconstruction when a materialized visual or
geometry-interchange artifact is useful; record its output hash and keep the
matching MTG. OPS scene bundles remain deferred, and an OPF mesh should not be
treated as a substitute for the numeric [`geometry_table`](@ref) or a passing
same-horizon legacy comparison.
