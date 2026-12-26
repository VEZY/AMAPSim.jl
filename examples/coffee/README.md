# Rubi coffee architecture

This standalone example grows a *Coffea arabica* cv. Rubi plant from a complete
AMAPSim version-2 parameter file. Its final structural target is the irrigated
S3 treatment measured by Pérez-Molina (2018): 352 days after planting in the
experiment, with reported population means for trunk, primary and secondary
branch metamers, leaves, and leaf area. AMAPSim horizon 3 is tuned to those
structural summaries but is not asserted to equal 352 days.

[Reproduce the Rubi calibration](calibration/README.md) to fit leaf
size and branch diameter from summaries or to repeat the individual-tree
analysis with a local data artifact.

The generated topology contains an orthotropic PA1 trunk, opposite pairs of
immediate PA2 primary branches, proleptic PA3 secondary branches, and native
`Leaf` organs. The raw FPA reader preserves `:Internode` as the compatibility
default for all three lateral programs. The coffee profile explicitly maps only
the validated third program to `organ_symbol=:Leaf`; its nature-2 PA4 axes
remain developmental machinery and import provenance, not botanical identity
or alternative geometry owners. Basal primaries are longer because they
complete more three-metamer growth units, not because their growth units or
internodes are longer. Every PA2 branch uses the same emission rhythm and
begins when its supporting trunk metamer is emitted. PA3 buds use AMAPSim's
negative-binomial initial-dormancy law before they can extend. AMAPSim decides
when and where every organ occurs. Complete primary pairs also receive one
AMAPSim-owned
`Uniform(-5°, 5°)` opposition residual, applied symmetrically around their
unchanged pair centre. PA2 and PA3 axes receive separate, replaceable
AMAPSim distributions for their initial bearer-relative insertion and total
upward reorientation. The latter is spread over the internodes after the
attachment, so insertion and subsequent posture remain distinct. When a
profile-3 developmental test succeeds, its ordinary apical event creates a
`Phytomer` and one `Leaf` product through PlantSimEngine; a pending test creates
neither. The Leaf keeps the owning program axis and explicit woody-bearer,
whorl, timing, and production provenance without a later topology conversion.
Each leaf receives an AMAPSim-owned lifespan and pitch; the pitch distribution
gives the blade a slightly drooping median posture. Abscised leaves remain in
the MTG provenance but are omitted from geometry. During
geometry reconstruction, AMAPSim first applies irreversible pipe-model radial
growth from the native leaf area supported by each woody internode. The
realized diameters feed PlantGeom tubes while every active leaf instances the
same normalized reference mesh. Leaves differ only by translation, rotation,
and scale; the mesh is not tessellated separately for each leaf.

The primary metamer profile follows the measured irrigated-Rubi relationship
`mu(x) = -1 + 1.2x - 0.01x^2`, where `x` is the number of main-stem metamers
above the insertion node. This polynomial is a validation target, never a rule
that assigns branch length. The 20-seed ensemble is checked against the S3 means
and standard errors. The thesis SE values are validation uncertainty, not
biological standard deviations supplied to a distribution.

## Run it

Start a Kaimon-controlled Julia session with this directory as its project,
then evaluate:

```julia
include("run.jl")
main()
```

The full run generates original SVG projections for the three documented
developmental stages, validates the final topology and geometry, checks
reconstruction idempotence, evaluates the 20 fixed seeds `2026:2045`, and
compares horizon 5 with the shipped PlantGeom Rubi specimen at the same 40
trunk metamers. A separate horizon-8 audit verifies that PA1, PA2, and PA3
axes are still growing. The run exports MTG and OPF plants and renders both
the S3-targeted and PlantGeom-comparison views.

For a quicker check with three ensemble seeds and no rendering:

```julia
include("run.jl")
main(smoke=true, output_dir=mktempdir())
```

To inspect one plant without writing output files:

```julia
snapshot = grow_coffee()
validate_architecture(snapshot)
validate_geometry(snapshot)

comparison = grow_coffee(PLANTGEOM_COMPARISON_HORIZON)
validate_plantgeom_comparison(comparison)

continuation = grow_coffee(CONTINUATION_AUDIT_HORIZON; reconstruct_geometry=false)
validate_continuing_architecture(continuation, comparison)
```

For the short scenario/provenance driver, use:

```julia
include("driver.jl")
```

`workflow.jl` keeps the declared scenario, ledger-backed parameters,
observations, explicit evaluation criteria, PlantSimEngine output request, and
portable run record separate from the live plant and runtime registry. The
driver writes retained rows to a hashed sibling TOML artifact. It checks local
Git revisions and verifies installed registry packages against their Git tree
hashes. Changed or unidentified sources are refused by default; diagnostic
runs must opt in and are marked non-reproducible with the reason. The workflow types remain local to
this example until another maintained package proves the same boundary.

Generated files are written to `output/`, which is ignored by Git. Pass an
explicit `output_dir` to preserve several runs independently.

## Reproducibility and scope

- `input/coffee_demo.fpa` contains every AMAPSim version-2 field used by the
  example, including explicitly neutralized processes.
- `input/parameter_provenance.toml` classifies the retained values as observed,
  derived, authored, implementation-derived, or tuned and records the source
  URLs and access dates.
- `geometry/coffee_leaf_reference.jl` constructs the repository-owned original
  reference mesh once. Its petiole attaches at the origin, the midrib follows
  `+x`, blade width follows `y`, and the upper surface faces `+z`.
- `run.jl` is the stable aggregator and owns only imports, ordered source
  loading, full-run orchestration, and the script entry-point guard.
- `coffee_profile.jl` owns the canonical seed, thesis targets, parameter
  mapping, and replaceable distributions.
- `coffee_traits_geometry.jl` owns realized botanical traits, lifecycle state,
  radial growth, posture, and geometry reconstruction.
- `coffee_validation.jl` owns the scientific metrics, comparison targets, and
  acceptance oracles without changing their formulas or thresholds.
- `coffee_report.jl` owns CSV/SVG output and the schema-3 provenance record.
- `Project.toml` and `Manifest.toml` define the example environment with the
  local AMAPSim checkout and registered dependencies. The generation record
  identifies the exact resolved package sources and environment files.

Lengths at the AMAPSim and PlantGeom boundary are centimetres. The integer
developmental stages are abstract AMAPSim horizons and have no calendar-time
interpretation in this example. The driver contains no direct `rand` call:
botanical-event variability is handled by AMAPSim's branching kernels, while
leaf traits use `AMAPSim.AttributeDistribution` and paired angles use
`AMAPSim.GroupedAttributeDistribution`, both with ordinary Distributions.jl
objects and named streams. Axis insertion, tropic upturn, leaf pitch, and pair
opposition are therefore replaceable configurations rather than random draws
inside PlantGeom. The FPA dormancy selector exposes
deterministic, binomial, geometric, and negative-binomial delay families; the
coffee example selects `NegativeBinomial(2, 0.65)` for PA3 only.

The source thesis is [Pérez-Molina (2018), *Impacts of drought on
coffee*](https://locus.ufv.br/server/api/core/bitstreams/be1cdf4c-2e3c-433c-9aae-e91ee0bbc71c/content).

To substitute another statistical law, pass distributions through the helper
and keep sampling inside AMAPSim:

```julia
using Distributions: LogNormal

traits = coffee_leaf_trait_distributions(
    mature_length_scale=LogNormal(-0.002, 0.06),
)
snapshot = grow_coffee(; leaf_trait_distributions=traits)
```

Axis posture is configured through the same boundary:

```julia
using Distributions: Normal, truncated

posture = coffee_axis_posture_distributions(
    primary_insertion=truncated(
        Normal(deg2rad(50), deg2rad(5)),
        deg2rad(40),
        deg2rad(65),
    ),
    primary_upturn=truncated(
        Normal(deg2rad(7), deg2rad(3)),
        0,
        deg2rad(18),
    ),
)
snapshot = grow_coffee(; axis_posture_distributions=posture)
```

The upward term is an explicit minimal tropic proxy. It is not a response to a
simulated light direction and it does not replace the future biomechanical
calculation of gravity- and load-driven sag.

The same configuration boundary accepts another pair-level law without a new
sampling loop:

```julia
pairs = coffee_primary_pair_distributions(
    opposition_residual=truncated(
        Normal(0, deg2rad(2)),
        deg2rad(-5),
        deg2rad(5),
    ),
)
snapshot = grow_coffee(; primary_pair_distributions=pairs)
```
