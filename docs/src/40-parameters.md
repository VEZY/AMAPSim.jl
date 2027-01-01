# [Parameters and legacy files](@id parameters)

AMAPSim version-2 parameter files are a read-only legacy input boundary. Each
record's meaning is defined by where it occurs in the file. AMAPSim.jl parses
the complete layout
into named botanical groups while retaining the original C++ index, source
line, raw values, coordinate convention, conversion factor, and source-file
hash.

## Read a parameter file

```julia
using AMAPSim

parameters = read_parameters("my_species.fpa")
```

!!! note "Maximum physiological age"
    When growth reads field 119 (`rtmaxetap`), it first evaluates the
    curve, then discards the fractional part and applies the upper limit
    of 9,999. For example, an interpolated value of 3.5 gives a limit of 3.
    `valueat` still returns 3.5. Importing the FPA preserves this convention.
    Recreating the points in a Julia `ParameterCurve` without the FPA
    provenance gives a continuous limit. See [the age test](@ref fpa-age-limit).

## [Name the products of a lateral program](@id product-symbols)

Start with the names in the FPA. In Rauh, three programs describe branches,
inflorescences and leaves. Reading the file alone keeps the historical
`:Internode` default for each one.

```@example product-names
using AMAPSim
file = joinpath(pkgdir(AMAPSim), "test", "fixtures", "native_originals", "mod_Rauh.fpa")
raw = read_parameters(file)
[(p.name, p.organ_symbol) for p in raw.lateral_productions]
```

Once you know what each program produces, give it a botanical identity.
The keys are exact, unique production names. A one-based production index
also works, for example `Dict(3 => :Leaf)` for this file.

```@example product-names
roles = Dict("feuille" => :Leaf, "inflo" => :Inflorescence)
typed = read_parameters(file; product_symbols=roles)
@assert raw.source.sha256 == typed.source.sha256 # hide
[(p.name, p.organ_symbol) for p in typed.lateral_productions]
```

You can keep those decisions in a separate TOML file. Here is the full
profile supplied in `examples/organs/rauh.toml`.

```toml
[productions.feuille]
organ_symbol = "Leaf"

[productions.inflo]
organ_symbol = "Inflorescence"
```

```@example product-names
profile = joinpath(pkgdir(AMAPSim), "examples", "organs", "rauh.toml")
tree = generate_plant(file; stage=2, seed=1, product_symbols=profile)
only(summary_table(tree)).leaf_count
```

Pass the same `product_symbols` argument to `import_fpa` when building a
template. Loading a profile is always explicit. Unknown names and ambiguous
matches raise an error. The source hash identifies the original FPA and
the [run manifest](@ref plant-input-output) records the effective declarations.
The historical `Nature` code describes development. Drawing numbers refer to
a local library. Neither uniquely identifies an organ.

### When a program has several outcomes

If observations distinguish products by **initial physiological age of the
child axis**, specify just those ages. This alternative for Rauh labels
only the `inflo` axes that start at physiological age 78.

```toml
[productions.inflo.by_initial_age]
78 = "Inflorescence"
```

The model resolves this one-based age once at branch initiation. It is
independent of the simulation horizon. Other ages use the program's
`organ_symbol`, which defaults to `Internode`. An axis that bears branches
needs internodes. Leave an uncertain program such as the wild cherry's
`rameaux_courts_et_fleurs` at its default until you can distinguish the
outcomes. The example in `examples/organs/merisier.toml` assigns only
`feuilles`.

Next, [inspect the nodes](@ref inspecting-products) or
[replace their shapes](meshes.md).

## Find a parameter

The common named paths are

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

The FPA reader stores the original angles in degrees and converts them to
radians for simulation using `π / 180`. This keeps a zero angle at zero and
a vertical straightening target at `π / 2`. Fields with undocumented units
remain marked `:unresolved` in the schema.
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

## Import into the native API

`import_fpa` adapts the parsed legacy parameters to a native `PlantTemplate`:

```julia
legacy_coffee = import_fpa(
    "coffee.fpa";
    id=:legacy_coffee,
)

scene = SceneDefinition(plants=(
    PlantInstance(:coffee_1, legacy_coffee; seed=42),
,))
model = compile_scene(scene)
```

An FPA file gives each axis a numeric physiological age. The adapter
provides neutral identifiers such as `:fpa_pa_1` on demand. A stop threshold
of 9999 costs no more storage than one of 9. A curve can also have a knot
before the first physiological age. The original coordinates stay in the law.

If field observations tell you which ages correspond to botanical
categories, supply the age at planting and the ages at which new axes start.
You can leave gaps between those ages. An undeclared child age raises an
error when the corresponding axis first appears.

```julia
mapped = import_fpa(
    "coffee.fpa";
    id=:coffee,
    category_mapping=Dict(
        1 => AxisCategory(:orthotropic; initial_physiological_age=1),
        2 => AxisCategory(:plagiotropic; initial_physiological_age=2),
        # Add the other ages at which this species initiates axes.
    ),
)
```

The mapping assigns names while preserving the original numerical laws.
The parsed `AMAPSimParameters` remains available as `mapped.parameters`, with
its source path, SHA-256 digest, raw records, units, and line provenance.
Legacy order, nature, bearer rank, and branching mechanism remain explicit
runtime axis attributes; they are not silently equated with a category.

AMAPSim.jl deliberately provides no public FPA writer. It cannot guarantee
round-trip compatibility with RAP or historical AMAPSim executables. Use the
[native TOML format](@ref native-toml-exchange) for new, editable, shareable
models.
