# Coffee growth, geometry, and validation

The example keeps three responsibilities separate: AMAPSim generates events
and topology, PlantGeom reconstructs organ geometry, and the example adapter
interprets leaf dimensions and blade roll.

## Deterministic replay and the fixed ensemble

The canonical seed and the ensemble are public constants:

```julia
const CANONICAL_SEED = 2026
const ENSEMBLE_SEEDS = collect(2026:2045)

snapshot = grow_coffee(3; seed=CANONICAL_SEED)
validate_architecture(snapshot)
validate_geometry(snapshot; check_idempotence=true)

ensemble = ensemble_summary()
```

Across the 20 reviewed seeds, every plant retained 24 trunk internodes and
primary branching from rank 7 through rank 22. The `0.88` primary probability
and `0.125` delayed-secondary probability are evaluated as an ensemble against
the irrigated Rubi S3 means for primary axes and metamers, secondary axes and
metamers, leaves, and leaf area. Failures are reported; seeds are never
filtered to select an attractive plant.

| Thesis quantity | Rubi irrigated S3 mean (SE) | AMAPSim 20-seed mean |
|---|---:|---:|
| trunk metamers | 22.8 (0.6) | 24.0 |
| primary axes | 27.8 (0.7) | 28.1 |
| primary metamers | 242.4 (10.1) | 237.2 |
| secondary axes | 16.7 (3.3) | 16.3 |
| secondary metamers | 53.8 (5.6) | 56.05 |
| leaves | 638.0 (34.4) | 617.45 |
| leaf area | 1.56 m² (0.10) | 1.62 m² |

All ensemble means fall inside the corresponding two-sided 95% confidence
envelope computed from the thesis SE and `n = 10`. These are population-level
checks: they do not imply that the variation among 20 simulations reproduces
the observed biological variance.

The final horizon preserves an age gradient rather than assigning a different
internode length by crown position. Canonical basal primaries contain six
growth units and 16 total metamers; the youngest apical primary contains one
growth unit and one metamer. Each growth unit contains at most three metamers,
and every PA2 internode is still computed from the same `3.3 cm` parameter law.
The resulting primary profile has an RMSE of about `0.82` metamer against the
thesis relationship.

Secondary axes are created only through delayed type-1 branching after a
primary growth unit completes. They are therefore proleptic PA3 axes, not
decorative twigs attached after simulation.

## From one lateral rule to one leaf

The path for a leaf is:

1. the third lateral production exposes two immediate nature-2 sites on PA1,
   PA2, and PA3 metamers;
2. AMAPSim records bearer ID, bearer rank, whorl slot, phase, PA, and birth time;
3. the one-organ nature-2 axis realizes one source `:Internode`;
4. the geometry view classifies that source organ as `:Leaf` and selects
   `GeometryPrototype=:Leaf`;
5. PlantGeom applies the organ's translation, rotation, length, width, and
   thickness to a normalized reference mesh; and
6. the resulting geometry is copied back to the same source node with
   `OrganKind=:leaf` for tables and export.

The source topology remains authoritative. The temporary geometry view does
not invent leaves or re-parent organs.

## Why one mesh is enough

The repository-owned reference mesh contains 319 vertices and 560 triangles.
It is constructed once from control points with:

- the petiole attachment at the origin;
- the midrib along local `+x`;
- blade width along local `y`; and
- the upper surface toward local `+z`.

Every one of the 649 developed leaves in the canonical final plant references
the same `RefMesh` object. Each leaf owns only its affine transformation and
therefore differs by position,
orientation, length, width, curvature depth, and maturity scale. This is both
simpler and more efficient than tessellating 649 nearly identical meshes.

## Variability belongs to AMAPSim

The example declares ordinary Distributions.jl objects for mature leaf length
and width, curvature depth, pitch, and roll. AMAPSim derives a named random
substream from the plant seed, samples one value per leaf axis, and persists
the realizations as MTG attributes. PlantGeom and the example's orientation
adapter only consume those stored values; neither draws random numbers.

```julia
using Distributions: Normal, Uniform, truncated

rules = [
    AMAPSim.AttributeDistribution(
        :MatureLengthScale,
        truncated(Normal(1.0, 0.06), 0.85, 1.15),
    ),
    AMAPSim.AttributeDistribution(
        :LeafCurvatureScale,
        Uniform(0.75, 1.25),
    ),
]

AMAPSim.realize_attributes!(
    leaf_axes,
    rules;
    seed=result.seed,
    stream=:coffee_leaf_traits,
)
```

The example exposes the same idea as a replaceable configuration:

```julia
using Distributions: LogNormal

traits = coffee_leaf_trait_distributions(
    mature_length_scale=LogNormal(-0.002, 0.06),
)
snapshot = grow_coffee(; leaf_trait_distributions=traits)
```

The helper accepts any compatible `Distributions.jl` object for each trait;
the call site does not need a new sampling loop.

Each attribute receives its own derived substream. Adding a new distribution
therefore leaves already-declared trait realizations unchanged and cannot
consume the botanical event stream.

Topology variability also remains inside AMAPSim: branch-slot occurrence is
sampled by the branching kernels from the FPA probabilities. The driver never
calls `rand`. The thesis standard errors are used only to validate ensemble
means; treating `SE` as a per-organ `Normal` standard deviation would inflate
or misstate biological variability.

After AMAPSim fixes a leaf's initial midrib and stores its pitch and roll
offsets, the example adapter constructs a dorsiventral frame from world `+Z`
and applies those stored offsets. It does not sample. Translation, paired
identity, and scale are unchanged. This localized visual rule keeps
plagiotropic foliage readable without pretending that the example contains a
calibrated coffee leaf expansion or torsion model.

## Coordinate and unit contract

AMAPSim and PlantGeom use centimetres in this example. The mesh itself is
normalized; its affine transform restores organ dimensions. A downstream
functional model must convert centimetres explicitly if it expects metres.

The final canonical geometry has:

| Metric | Reviewed value |
|---|---:|
| woody organs | 331 |
| leaf organs | 649 |
| merged vertices | 212,989 |
| merged triangles | 374,032 |
| height | 120.0 cm |
| crown width X / Y | 101.7 / 108.2 cm |
| merged surface area | 18,073.7 cm² |

The merged counts describe expanded scene geometry for validation and export;
they do not mean the canonical leaf was tessellated again during construction.

## Visual review

| Front | Side |
|:--:|:--:|
| ![Front orthographic review](coffee-assets/coffee-final-front.svg) | ![Side orthographic review](coffee-assets/coffee-final-side.svg) |

| Top | Perspective |
|:--:|:--:|
| ![Top orthographic review](coffee-assets/coffee-final-top.svg) | ![Perspective review](coffee-assets/coffee-final-perspective.svg) |

These original SVGs are dependency-free projections of the realized organ
transforms. Leaf outlines use the canonical mesh boundary; wood uses the
validated base and tip coordinates. The OPF export retains the complete mesh
geometry for downstream inspection.

The plant is now a better architectural example, but it remains stylized rather
than field-realistic. Its strict opposite-decussate programme is visible as a
cross in top view, branch axes are straight, and some leaves intersect because
the model does not yet include collision avoidance, gravitropic curvature,
light-directed reorientation, or branch bending. Those processes should be
added as AMAPSim traits or developmental rules before PlantGeom consumes their
realizations.

## Automated acceptance gates

The example and package tests check:

- fixed-seed topology and thesis-targeted 20-seed ensemble means;
- the measured primary metamer-position curve;
- longer basal primaries through growth-unit count with at most three metamers
  per primary growth unit;
- delayed type-1 PA3 secondary branches borne by PA2 primaries;
- `180°` separation within complete branch and leaf pairs;
- `90°` rotation between successive primary branch pairs;
- one non-branching organ on each nature-2 leaf axis;
- finite positive wood and leaf geometry;
- tube geometry for wood and reference-mesh geometry for leaves;
- object identity of the shared leaf reference mesh;
- non-negative world-Z orientation of the rolled upper leaf surface;
- configured leaf-size bounds and positive mesh area; and
- idempotent geometry rebuilding after the example adapter is reapplied.

Performance ceilings are deliberately deferred until equivalent measurements
are collected in CI. The reviewed values above are structural and geometric
acceptance targets, not cross-machine timing claims.

## Outputs and reproducibility record

`main()` writes parameter, topology, geometry, final-organ, and ensemble CSV
tables; a run manifest; MTG and OPF plants; reviewed SVG views; and an example
record containing software versions and SHA-256 hashes. The generated
`examples/coffee/output` directory is ignored by Git.

The optional ArchimedLight coupling is deliberately deferred. It should be
added only after assigning distinct leaf and wood optical materials and
validating that absorbed radiation is attributed to leaf surfaces. It is not a
condition for accepting the architectural example.
