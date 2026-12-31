# [Units and numerical conventions](@id parameter-units)

AMAPSim preserves the units and conversions that are established by the
inspected legacy implementation. It does not attach a physical unit to values
whose interpretation is still unresolved.

## Normalized unit tags

Every parsed parameter retains a unit tag and conversion factor in its
[`ParameterProvenance`](@ref AMAPSim.ParameterProvenance). The
version-2 schema currently uses these tags:

| Unit tag | Normalized interpretation |
| --- | --- |
| `:legacy_length` | centimetres, stored as plain finite real values |
| `:radian` | radians after parsing; the source `.fpa` value is in degrees |
| `:probability` | dimensionless probability, normally in `[0, 1]` |
| `:ratio` | dimensionless ratio or coefficient |
| `:count` | discrete or count-like value; validation is field-specific |
| `:physiological_age` | ordinal bud-vigor state or change in that state, not elapsed time |
| `:development_time` | amount or position on the legacy virtual developmental coordinate; no physical unit is implied |
| `:position` | position in the source botanical counting convention |
| `:weight` | nonnegative relative transition weight |
| `:category`, `:direction`, `:identifier` | encoded discrete choices |
| `:unresolved` | no defensible unit has yet been established from the source contract |

Use
[`parameter_by_legacy_index`](@ref AMAPSim.parameter_by_legacy_index)
when auditing one record:

```julia
record = parameter_by_legacy_index(parameters, 11)
record.provenance.unit
record.provenance.conversion
record.source_values
record.values
```

The normalized named groups expose values ready for simulation. The retained
legacy-index view exposes the source and normalized values together with the
conversion evidence.

## Lengths and coordinates

The Vitis geometry contract declares internode length, bottom diameter, and top
diameter in centimetres. The legacy `gaspp` interface likewise documents plant
`-posx`, `-posy`, and `-posz` coordinates in centimetres. AMAPSim therefore
interprets all fields tagged `:legacy_length` as centimetres and passes their
numeric values to PlantGeom without rescaling.

Consequently:

- the MTG `Length`, `Width`, and derived base width are in centimetres;
- plant `X`, `Y`, and `Z` positions are in centimetres;
- [`geometry_table`](@ref) base and tip coordinates and geometric length are in
  centimetres;
- `geometry_table` direction components are dimensionless;
- legacy MTG `XX`, `YY`, `ZZ`, and `Dia` geometry-envelope fields are in
  centimetres.

The parser rejects non-finite and negative lengths where the biological field
requires a nonnegative value. It does not silently convert metres, millimetres,
or another user convention. Convert external measurements before constructing
or writing AMAPSim parameters.

## Angles

Version-2 `.fpa` angular fields are stored in degrees. The reader retains
the original values, multiplies them by `π / 180` and labels the converted
values `:radian`. It preserves zero and the sign of a small angle.

The historical factor `0.0174533` places a 90° straightening target slightly
beyond the vertical. That small difference can reverse the orientation of a
branch. Read the original FPA again to apply the updated conversion. Avoid
mixing old, already converted parameters and newly parsed angles.

All geometry reconstruction inputs and persisted realized angles are radians,
including insertion, phyllotaxy, sympodial, bending, straightening, and
world-axis rotations. Public pure geometry kernels likewise accept and return
radians unless their docstring states otherwise.

## Physiological age and development time

Physiological age is the automaton state representing bud vigor. It is an
ordinal model variable and must not be presented as years, days, or thermal
time. Counts and botanical positions are also model indices, even when the
legacy file stores them as floating-point curve values.

Values tagged `:development_time` belong to the internal event scheduler. The
current explicit `development_increment` advances that same internal
coordinate. [`advance_by!`](@ref) accepts an amount on it,
[`advance_to!`](@ref) accepts an absolute target, and [`generate_plant`](@ref)
uses a nonnegative integer `stage` as that target for legacy command-line
parity. Run manifests record the values as provenance. None of these APIs
converts them into calendar, thermal, physiological-age, or phenological units.

## Unresolved mechanical quantities

The legacy `rgyoung` or normalized `young_modulus` parameter remains tagged
`:unresolved`. The source bending equations use it with geometry and load
terms, but the inspected parameter and user documentation do not establish a
complete physical dimension contract. AMAPSim preserves its numeric behavior
without labelling the value as pascals or another modulus unit.

Do not calibrate or exchange this parameter as a physical Young modulus until
its dimensional convention has been established against primary parameter
documentation or a reviewed reference case.

## Why Unitful is not a core dependency

Unitful would help at application boundaries only after every physical
dimension and conversion is known. Adding it to the current core would not
create a physical unit for the legacy developmental coordinate or resolve the
mechanical modulus, and would complicate direct interpolation and
reference-number comparison.

The core therefore keeps validated scalar values plus explicit provenance
tags. A downstream data-import layer may use Unitful to convert measurements
to centimetres and radians before calling AMAPSim. A future generic adapter can
be added once it has a complete conversion contract and does not alter legacy
parity.
