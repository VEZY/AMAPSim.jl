# Coffee growth, geometry, and validation

The example keeps three responsibilities separate: AMAPSim generates events
and topology, PlantGeom reconstructs organ geometry, and the example adapter
interprets leaf dimensions and blade roll. Biological acceptance targets and
the evidence-based realism audit are maintained in the
[coffee architecture review](50-coffee-architecture-review.md).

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
reached primary branching at rank 23 or 24. The `0.78` primary probability,
`0.13` delayed-secondary probability, and PA3 dormancy law are evaluated as an ensemble against
the irrigated Rubi S3 means for primary axes and metamers, secondary axes and
metamers, leaves, and leaf area. Failures are reported; seeds are never
filtered to select an attractive plant.

| Thesis quantity | Rubi irrigated S3 mean (SE) | AMAPSim 20-seed mean |
|---|---:|---:|
| trunk metamers | 22.8 (0.6) | 24.0 |
| primary axes | 27.8 (0.7) | 27.85 |
| primary metamers | 242.4 (10.1) | 245.65 |
| developed secondary axes | 16.7 (3.3) | 12.8 |
| secondary metamers | 53.8 (5.6) | 45.0 |
| leaves | 638.0 (34.4) | 609.6 |
| leaf area | 1.56 m² (0.10) | 1.40 m² |

All ensemble means fall inside the corresponding two-sided 95% confidence
envelope computed from the thesis SE and `n = 10`. These are population-level
checks: they do not imply that the variation among 20 simulations reproduces
the observed biological variance.

The final horizon preserves an age gradient rather than assigning a different
internode length or growth rule by crown position. A primary is born in the
same AMAPSim event that emits its supporting trunk metamer. Every PA2 axis then
uses the same metamer interval and at-most-three-metamers-per-growth-unit law.
Canonical basal primaries contain six growth units and 18 total metamers; the
youngest apical primary has been initiated but has not emitted a metamer.
Every PA2 internode is still computed from the same `3.3 cm` parameter law. The resulting
primary profile has an RMSE of about `0.63` metamer against the thesis
relationship, which is checked only after simulation.

The S3 agreement is not extrapolated as an adult calibration. Instead, horizon
8 is a separate structural audit against the shipped PlantGeom Rubi specimen.
Seed `2026` produces `1,903` woody metamers and `2,139` active leaves, compared
with `1,853` and `2,179` in that specimen: differences of about `+2.7%` and
`-1.8%`. This agreement emerged after extending the same chronological growth
process and adding leaf lifespan together; it is not a fit to a population or
a calendar-age claim.

The retained foliage is now strongly age structured. From the oldest to newest
fifth, trunk retention is `0, 0, 0, 0.06, 0.81`, while primary retention rises
monotonically from `0.24` to `0.78`. Abscised leaf axes remain in the MTG: at
horizon 8 there are `3,732` realized leaf axes, of which `2,139` are active and
`1,593` are abscised.

Secondary axes are created only through delayed type-1 branching after a
primary growth unit completes. Each PA3 bud then samples an additional
`NegativeBinomial(2, 0.65)` dormancy from AMAPSim before extension. For seed
`2026`, 22 secondary axes are initiated, 15 have developed at least one
metamer by the final horizon, three sampled buds are still dormant, and four
newer buds have not yet reached their first scheduled dormancy event. They are
therefore proleptic PA3 axes, not decorative twigs attached after simulation.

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

Every one of the 633 developed leaves in the canonical final plant references
the same `RefMesh` object. Each leaf owns only its affine transformation and
therefore differs by position,
orientation, length, width, curvature depth, and maturity scale. This is both
simpler and more efficient than tessellating 633 nearly identical meshes.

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
        truncated(Normal(0.93, 0.06), 0.80, 1.06),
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

Angular deviations from exact opposition use a grouped realization, not two
independent organ draws. The coffee rule draws one bounded residual for each
complete primary pair, uses it symmetrically around the pair centre, and stores
the residual, centre, and realized azimuth on both axes:

```julia
pairs = coffee_primary_pair_distributions(
    opposition_residual=Uniform(deg2rad(-5), deg2rad(5)),
)
AMAPSim.realize_grouped_attributes!(
    primary_axes,
    pairs;
    seed=result.seed,
    stream=:coffee_primary_pairs,
)
```

Leaf lifespan is another ordinary `AttributeDistribution`. After realization,
`update_organ_states!` compares `BirthTime + Lifespan` with the requested
horizon. Active leaves receive geometry; abscised leaves keep their complete
MTG provenance but their stale geometry is cleared. Neither PlantGeom nor the
coffee adapter samples these quantities or decides whether a leaf is alive.

Both generic APIs live in AMAPSim. Another species can substitute any
compatible `Distributions.jl` law and another grouping key without rewriting a
coffee-specific random loop.

Each attribute receives its own derived substream. Adding a new distribution
therefore leaves already-declared trait realizations unchanged and cannot
consume the botanical event stream.

Topology variability also remains inside AMAPSim: branch-slot occurrence is
sampled by the branching kernels from the FPA probabilities, and the PA3
initial-dormancy kernel samples the secondary delay. The driver never calls
`rand`. The thesis standard errors are used only to validate ensemble
means; treating `SE` as a per-organ `Normal` standard deviation would inflate
or misstate biological variability.

The signed FPA dormancy selector makes alternative laws a parameter change,
not a new sampling loop:

| `test_dormancy_trial_count` | probability setting | AMAPSim law |
|---:|---:|---|
| positive | `0 ≤ p ≤ 1` | `Binomial(ceil(n), p)` |
| zero | `0 < p < 1` | geometric run of successes |
| negative | `0 < p ≤ 1` | `NegativeBinomial(-n, p)` |
| zero | `p = 0` | deterministic configured lag |

All of these laws are implemented with Distributions.jl and consume AMAPSim's
explicit botanical RNG. The coffee FPA applies the negative-binomial row only
to PA3; PA1, PA2, and PA4 retain zero initial dormancy.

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
| woody organs | 325 |
| leaf organs | 633 |
| merged vertices | 207,777 |
| merged triangles | 364,880 |
| height | 120.0 cm |
| crown width X / Y | 104.6 / 120.5 cm |
| merged surface area | 16,642.9 cm² |

The merged counts describe expanded scene geometry for validation and export;
they do not mean the canonical leaf was tessellated again during construction.

## Visual review

| Front | Side |
|:--:|:--:|
| ![Front orthographic review](coffee-assets/coffee-final-front.svg) | ![Side orthographic review](coffee-assets/coffee-final-side.svg) |

| Top | Perspective |
|:--:|:--:|
| ![Top orthographic review](coffee-assets/coffee-final-top.svg) | ![Perspective review](coffee-assets/coffee-final-perspective.png) |

These original SVGs are dependency-free projections of the realized organ
transforms. Leaf outlines use the canonical mesh boundary; wood uses the
validated base and tip coordinates. The OPF export retains the complete mesh
geometry for downstream inspection. The PNGs embedded on this page are direct
raster previews of those repository-owned SVGs, not externally sourced images.

### Late structural audit

| Front | Perspective |
|:--:|:--:|
| ![Late front review](coffee-assets/coffee-late-front.png) | ![Late perspective review](coffee-assets/coffee-late-perspective.png) |

These horizon-8 views are a diagnostic bridge to the shipped PlantGeom Rubi
specimen, not an adult-age reconstruction. They make the new retention pattern
visible: old trunk and basal branch zones are largely bare, while foliage is
concentrated on recent growth. The count agreement is encouraging, but the
remaining straight axes and simplistic diameter laws prevent a claim of visual
realism.

The plant is now a better architectural example, but it remains stylized rather
than field-realistic. Its opposite-decussate programme is softened by the
bounded pair residual but remains visible in top view, branch axes are straight,
and some leaves intersect because
the model does not yet include collision avoidance, gravitropic curvature,
light-directed reorientation, or branch bending. Those processes should be
added as AMAPSim traits or developmental rules before PlantGeom consumes their
realizations. The evidence review further shows that the canonical plant is too
tall and its constant-diameter trunk too thin for the Rubi S3 target, even
though aggregate branch length and leaf area are close.

## Automated acceptance gates

The example and package tests check:

- fixed-seed topology and thesis-targeted 20-seed ensemble means;
- primary birth in the supporting trunk-metamer event and one shared PA2
  emission rhythm;
- the measured primary metamer-position curve as an output-only validation;
- longer basal primaries through growth-unit count with at most three metamers
  per primary growth unit;
- delayed type-1 PA3 secondary branches borne by PA2 primaries, with sampled
  non-fatal initial dormancy and separate initiated/developed counts;
- `180° ± 5°` separation within complete primary pairs, with a shared residual
  and preserved pair centre; exact opposition within complete leaf pairs;
- `90°` rotation between successive primary branch pairs;
- one non-branching organ on each nature-2 leaf axis;
- finite positive wood and leaf geometry;
- tube geometry for wood and reference-mesh geometry for leaves;
- object identity of the shared leaf reference mesh;
- non-negative world-Z orientation of the rolled upper leaf surface;
- configured leaf-size bounds and positive mesh area; and
- idempotent geometry rebuilding after the example adapter is reapplied;
- explicit active/abscised leaf state with provenance retained and inactive
  geometry omitted; and
- horizon-8 wood and active-leaf totals plus increasing tipward leaf retention
  against the declared PlantGeom specimen envelope.

Performance ceilings are deliberately deferred until equivalent measurements
are collected in CI. The reviewed values above are structural and geometric
acceptance targets, not cross-machine timing claims.

## Outputs and reproducibility record

`main()` writes parameter, topology, geometry, final-organ, ensemble, and late
validation CSV tables; a run manifest; MTG and OPF plants; reviewed S3 and
horizon-8 SVG views; and an example record containing software versions,
late-structure metrics, and SHA-256 hashes. The generated
`examples/coffee/output` directory is ignored by Git.

The optional ArchimedLight coupling is deliberately deferred. It should be
added only after assigning distinct leaf and wood optical materials and
validating that absorbed radiation is attributed to leaf surfaces. It is not a
condition for accepting the architectural example.
