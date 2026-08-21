# [Parameters and legacy files](@id parameters)

AMAPSim version-2 parameter files are positional: the meaning of a record is
defined by where it occurs in the file. AMAPSim.jl parses the complete layout
into named botanical groups while retaining the original C++ index, source
line, raw values, coordinate convention, conversion factor, and source-file
hash.

## Read a parameter file

```julia
using AMAPSim

parameters = read_parameters("my_species.fpa")
```

The common named paths are:

```julia
parameters.initialization
parameters.axis.topology
parameters.axis.differentiation
parameters.axis.growth
parameters.axis.geometry
parameters.lateral_productions
```

For example, a curve or ragged surface is evaluated directly or with
`valueat`:

```julia
rhythm = parameters.axis.growth.local_growth_rhythm
rhythm(physiological_age)

survival = parameters.axis.topology.survival_probability
survival(physiological_age, position)
```

`LegacyParameterError` reports the source, line, named field, and validation
failure. Unsupported versions, missing records, invalid counts, non-finite
values, invalid interpolation modes, unsorted grids, probability values outside
`[0, 1]`, and trailing records are rejected.

The two sympodial probability curves are a documented source exception: their
magnitude must lie in `[0, 1]`, while a negative sign selects a planar
deviation mode. AMAPSim therefore validates and round-trips them in `[-1, 1]`
without treating the sign as negative probability mass.

## Coordinates and interpolation

Legacy `.fpa` coordinates are one-based and are converted with the same
truncate-then-subtract behavior as the reference C++ reader. The normalized
Julia positions and physiological ages are zero-based.

Programmatic construction and positional compatibility helpers belong to the
model-implementer namespace:

```julia
using AMAPSim.Modeling
```

`PreviousStep` returns the value at an exact knot and the preceding value
between knots. `LinearInterpolation` interpolates between irregularly spaced
knots. Both modes clamp below the first and above the last knot. A
`ParameterSurface` first evaluates its two potentially ragged positional
curves, then applies the outer physiological-age interpolation.

The historical angular conversion is retained as `0.0174533`, rather than
silently replacing it with a more precise degree conversion. Units that are
not established by the source code remain marked `:unresolved` in the schema.
See [Units and numerical conventions](@ref parameter-units) for the complete
centimetre, radian, physiological-age, development-time, and Unitful policy.

## Provenance and positional lookup

Use the published legacy index only for traceability or compatibility work:

```julia
legacy_curve = parameter_by_legacy_index(parameters, 11)
legacy_curve.provenance.legacy_name
legacy_curve.provenance.line
parameters.source.sha256
```

`legacy_parameter_schema()` returns the mapping for the six scalar records,
107 reference-axis records, ten lateral-production records, and all 55 records
in each production zone. Lateral indices follow the historical block formula
documented in the returned schema.

## Round-trip validation

`write_parameters` writes a canonical version-2 representation from the
retained raw coordinates and values:

```julia
write_parameters("canonical.fpa", parameters)
```

This writer exists to test and inspect parameter migrations. It does not imply
that formatting, comments, or unused text from an original file are preserved
byte for byte. Compare the normalized parsed representation, not textual
whitespace, for round-trip validation.
