# Part 2.3 — Coffee growth, geometry, and validation

The example keeps three responsibilities separate: AMAPSim generates events,
topology, sampled traits, and radial allometry; PlantGeom reconstructs organ
geometry; and an example-owned geometry helper interprets the dimensions and
blade roll already stored on each native Leaf.
Biological acceptance targets and the evidence-based realism audit are maintained in the
[coffee architecture review](50-coffee-architecture-review.md).
This step in the [coffee tutorial](49-coffee-tutorial.md) checks the
executable model against the modelling brief. Next, [calibrate Rubi
from leaves to wood](@ref rubi-calibration) to see how closely matching
leaf area can still leave a large error in wood mass.

!!! note "Numerical provenance"

    The values for seed `2026` come from the run with PlantGeom 0.21
    that generated the figures below. The [release checklist](92-release-checklist.md)
    documents the change from an earlier 601-leaf scenario to the current
    613-leaf plant. Since that run, AMAPSim has removed an artificial tilt
    on vertical axes. The new reconstruction keeps the 20-seed architecture
    summary unchanged. Individual coordinates and rendered SVGs can differ.
    Rebuild the geometry before repeating calculations that depend on organ
    positions.

## Deterministic replay and the fixed ensemble

In a fresh session with the [coffee example dependencies](@ref coffee-example-setup),
load the driver once. It defines the functions below and the seeds
`2026:2045`. Start with tree 2026, then compute the mean number of active
leaves per tree and the mean area per blade over all 20 trees.

```julia
using AMAPSim
include(joinpath(pkgdir(AMAPSim), "examples", "coffee", "run.jl"))

snapshot = grow_coffee(3; seed=2026)
validate_architecture(snapshot)
validate_geometry(snapshot; check_idempotence=true)

ensemble = ensemble_summary()
leaves = sum(row.active_leaf_count for row in ensemble)
area = sum(row.estimated_leaf_area_m2 for row in ensemble)
(leaves_per_tree=leaves / length(ensemble), cm2_per_blade=10_000 * area / leaves)
```

We compare ten irrigated Rubi trees harvested 352 days after planting
(S3) with all 20 simulated trees at horizon 3. We used the S3 means to
tune the example, so this comparison checks calibration. We matched
developmental stages without pairing individual trees. Parentheses
give the standard errors published in the thesis.

| Quantity per tree | Irrigated Rubi at S3 | AMAPSim at horizon 3 |
|---|---:|---:|
| trunk metamers | 22.8 (0.6) | 24.0 |
| primary axes | 27.8 (0.7) | 28.30 |
| primary metamers | 242.4 (10.1) | 244.70 |
| developed secondary axes | 16.7 (3.3) | 12.70 |
| secondary metamers | 53.8 (5.6) | 44.10 |
| potential leaf positions, two per metamer | 638.0 (34.4) | 625.6 |
| leaves present | 538.5 | 614.5 |
| leaf area | 1.562 m² (0.10) | 1.574 m² |

**How can total area agree when leaf counts differ?** We counted
[5,385 blades with positive area](@ref rubi-leaf-history) across ten
trees and 12,290 active leaves across 20 simulations. Dividing each
group's total area by its leaf count gives 29.0 cm² per measured
blade and 25.6 cm² per simulated blade. The simulations average 14%
more leaves per tree and 12% less area per blade. The two effects
nearly cancel, leaving a difference of just 0.8% in area per tree.

The largest contrast occurs on the trunk. At S3, 160 of the 456
potential positions carry a blade (35%). In the simulations, 943 of
960 positions carry a leaf (98%). All simulated leaves survive to
horizon 3. A zero in the field files could indicate loss, failure to
emerge or a missing observation.

The figures below show one of these plants, seed `2026`. Its 613 leaves
cover an estimated 1.59 m². Across the 20 seeds, leaf counts range from 422
to 752 and leaf area ranges from 1.00 to 1.94 m².

The 20-seed means pass the seven regression checks in
`ensemble_summary`, which use the 95% confidence intervals for the
published means. The leaf-count check still compares
`developed_leaf_count` with the 638 recorded positions. Passing it
cannot establish that the model reproduces leaf retention or the
variation among trees.

The final horizon preserves an age gradient rather than assigning a different
internode length or growth rule by crown position. A primary is born in the
same AMAPSim event that emits its supporting trunk metamer. Every PA2 axis then
uses the same metamer interval and at-most-three-metamers-per-growth-unit law.
Canonical basal primaries contain six growth units and 18 total metamers; the
youngest apical primary has been initiated but has not emitted a metamer.
Every PA2 internode is still computed from the same `3.3 cm` parameter law. The resulting
primary profile has an RMSE of about `0.63` metamer against the thesis
relationship, which is checked only after simulation.

The S3 agreement is not extrapolated as an adult calibration. Horizon 5 is the
direct structural and geometric comparison with the shipped PlantGeom Rubi
specimen because both plants have 40 trunk metamers. Horizon 8 is used only to
audit continuation: seed `2026` then has 64 trunk metamers, 91 primary axes,
200 developed secondary axes, and `5,207` woody metamers. All PA1, PA2, and PA3
apices remain open. Horizon 9 reaches 72 trunk metamers and increases the primary and
secondary metamer totals again, so horizon 8 is no longer an artificial
plateau.

Leaf lifespan remains active during that continuation. The executable audit
reports foliar-program axes, pending developmental tests, native Leaves, and
active or abscised Leaves separately. Expired Leaves stay in the MTG provenance
but are omitted from geometry; an unrealized test has neither a phytomere nor a
product node. The large later totals are not asserted to describe an adult
coffee plant: they show that biological stopping rules still need calibration
separately from the operational growth bounds.

Secondary axes are created only through delayed type-1 branching after a
primary growth unit completes. Each PA3 bud then samples an additional
`NegativeBinomial(2, 0.65)` dormancy from AMAPSim before extension. For seed
`2026`, 20 secondary axes are initiated, 11 have developed at least one
metamer by the final horizon, four sampled buds are still dormant, and five
newer buds have not yet reached their first scheduled dormancy event. They are
therefore proleptic PA3 axes, not decorative twigs attached after simulation.

## From one lateral rule to one leaf

The path for a leaf is:

1. the FPA reader preserves `:Internode` as the compatibility default and raw
   nature 2 as source data;
2. the coffee profile explicitly maps only lateral production 3 to
   `organ_symbol=:Leaf` before simulation;
3. that program exposes two immediate sites on PA1, PA2, and PA3 metamers, and
   AMAPSim records the woody bearer, rank, whorl slot, phase, PA, and birth time
   on each child program axis;
4. when the child's developmental test succeeds, its ordinary apical event
   creates a `Phytomer` and one scale-8 `Leaf` product in the same PlantSimEngine
   transaction; a pending test creates neither;
5. the product copies the program and woody-bearer provenance needed for
   insertion and reconstruction, and owns its dimensions, lifecycle state, and
   geometry directly; and
6. PlantGeom applies translation, rotation, length, width, and thickness to a
   normalized reference mesh owned by that Leaf.

The botanical source topology remains authoritative. Geometry reconstruction
does not create or reparent organs, and downstream selectors use `scale=:Leaf`
without knowing the historical nature code. The owning PA4 axis is ordinary
developmental machinery, not a second botanical Leaf or an auxiliary
geometry-owner contract.

## Why one mesh is enough

The repository-owned reference mesh contains 319 vertices and 560 triangles.
It is constructed once from control points with:

- the petiole attachment at the origin;
- the midrib along local `+x`;
- blade width along local `y`; and
- the upper surface toward local `+z`.

Every one of the 613 developed leaves in the canonical final plant references
the same `RefMesh` object. Each leaf owns only its affine transformation and
therefore differs by position,
orientation, length, width, curvature depth, and maturity scale. This is both
simpler and more efficient than tessellating 613 nearly identical meshes.

## Variability belongs to AMAPSim

The example declares ordinary Distributions.jl objects for mature leaf length
and width, curvature depth, pitch, roll, structural-axis insertion, and
post-insertion upturn. AMAPSim derives named random substreams from the plant
seed, samples one value per target axis, and persists the realizations as MTG
attributes. PlantGeom and the example's geometry helpers only consume those
stored values; neither draws random numbers or decides botanical identity.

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
coffee geometry helper samples these quantities or decides whether a leaf is
alive. The lifecycle rule is explicit and is not implied by `organ_symbol`.

Both generic APIs live in AMAPSim. Another species can substitute any
compatible `Distributions.jl` law and another grouping key without rewriting a
coffee-specific random loop.

Structural-axis posture uses the ordinary per-axis API as well. The default
coffee configuration separates the insertion frame from the later change in
direction:

```julia
posture = coffee_axis_posture_distributions(
    primary_insertion=truncated(
        Normal(deg2rad(48), deg2rad(7.5)),
        deg2rad(45),
        deg2rad(75),
    ),
    secondary_insertion=truncated(
        Normal(deg2rad(60), deg2rad(3)),
        deg2rad(52),
        deg2rad(68),
    ),
)

snapshot = grow_coffee(; axis_posture_distributions=posture)
```

AMAPSim stores the initial angle and one total upward-reorientation angle on
each PA2 and PA3 axis. The posture helper leaves the insertion internode
unchanged, distributes the total over the remaining internodes, and asks
PlantGeom to rebuild from the persisted insertion frames. This is deliberately
described as a tropic-upturn proxy: no light field or biomechanical load is
evaluated.

Each attribute receives its own derived substream. Adding a new distribution
therefore leaves already-declared trait realizations unchanged and cannot
consume the botanical event stream.

Topology variability also remains inside AMAPSim: branch-slot occurrence is
sampled by the branching kernels from the FPA probabilities, and the PA3
initial-dormancy kernel samples the secondary delay. The driver never calls
`rand`. The standard errors from the thesis describe uncertainty in
sample means. Using them to sample individual organs would misstate
biological variability.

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
offsets, the example geometry helper constructs a dorsiventral frame from world
`+Z` and applies those stored offsets. It does not sample. Translation, paired
identity, and scale are unchanged. This localized visual rule keeps
plagiotropic foliage readable without pretending that the example contains a
calibrated coffee leaf expansion or torsion model.

## Coordinate and unit contract

AMAPSim and PlantGeom use centimetres in this example. The mesh itself is
normalized; its affine transform restores organ dimensions. A downstream
functional model must convert centimetres explicitly if it expects metres.

At horizon 3 the [gallery](coffee.md) displays 924 organs for seed `2026`.
The geometry used to generate the views below has the following dimensions.

| Metric | Reviewed value |
|---|---:|
| woody organs | 311 |
| leaf organs | 613 |
| merged vertices | 201,145 |
| merged triangles | 353,232 |
| height | 96.46 cm |
| crown width X / Y | 84.75 / 105.31 cm |
| merged surface area | 18,351.4 cm² |

The merged counts describe the expanded scene used for validation and export.
Each leaf instance still uses the shared mesh. The merged surface includes
both wood and foliage. The separate leaf-area estimate of 1.59 m² uses the
Rubi length allometry.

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
geometry for downstream inspection. Open any figure in a new tab to zoom
in on a branch or inspect the base of the trunk.

### Comparison with the shipped PlantGeom Rubi specimen

The comparison uses horizon 5, where both structures contain 40 trunk
metamers. This avoids confusing developmental continuation with a change in
scale. The example generates both sets of SVGs and the measured comparison
CSV. Each view is framed to fit its own tree. Use the table to compare sizes.

| View | AMAPSim horizon 5 | PlantGeom Rubi specimen |
|---|:--:|:--:|
| Front | ![AMAPSim coffee at horizon 5, front](coffee-assets/coffee-comparison-front.svg) | ![PlantGeom Rubi coffee, front](coffee-assets/coffee-plantgeom-reference-front.svg) |
| Perspective | ![AMAPSim coffee at horizon 5, perspective](coffee-assets/coffee-comparison-perspective.svg) | ![PlantGeom Rubi coffee, perspective](coffee-assets/coffee-plantgeom-reference-perspective.svg) |

Differences use unrounded values, with the PlantGeom specimen as the
reference for percentages.

| Metric | AMAPSim | PlantGeom | Difference |
|---|---:|---:|---:|
| trunk metamers | 40 | 40 | 0% |
| primary axes | 55 | 66 | -16.7% |
| primary metamers | 936 | 1,182 | -20.8% |
| median primary metamers per axis | 17 | 18 | -5.6% |
| median primary length | 56.1 cm | 56.0 cm | +0.2% |
| maximum primary length | 115.5 cm | 119.9 cm | -3.7% |
| median primary basal diameter | 0.85 cm | 0.67 cm | +26.2% |
| median PA2 insertion | 51.44° | 50.00° | +1.44° |
| median PA2 upturn | 7.15° | 6.61° | +0.53° |
| secondary axes | 52 | 91 | -42.9% |
| secondary metamers | 380 | 631 | -39.8% |
| median secondary basal diameter | 0.55 cm | 0.39 cm | +41.5% |
| median PA3 insertion | 60.01° | 60.00° | +0.01° |
| median PA3 upturn | 1.77° | 1.08° | +0.69° |
| active leaf organs | 2,598 | 2,179 | +19.2% |
| total leaf area | 8.53 m² | 7.80 m² | +9.4% |
| median leaf length | 11.45 cm | 15.35 cm | -25.4% |
| median leaf width | 4.80 cm | 8.82 cm | -45.6% |
| median leaf elevation | -11.97° | -10.67° | -1.30° |
| trunk basal diameter | 4.39 cm | 4.18 cm | +5.0% |
| trunk apical diameter | 0.91 cm | 0.50 cm | +81.5% |
| height | 160.56 cm | 160.47 cm | +0.1% |
| crown width X / Y | 174.18 / 202.54 cm | 168.67 / 208.21 cm | +3.3% / -2.7% |

The strongest result is the primary-axis chronology. Median and maximum
primary lengths are already close without assigning longer growth units to
basal branches. Their size emerges from earlier birth and more completed
three-metamer units. The visual reconstruction is nevertheless not yet
field-realistic. Its conical crown, youngest trunk portion, and primary axes
remain somewhat too thick, while its leaves are too numerous but markedly
too small and narrow. Total leaf area is `9.4%` above the reference,
but there are `42.9%` fewer secondary axes and `39.8%` fewer secondary
metamers to fill the PlantGeom crown. Sampled insertion and a modest
upward turn now break the formerly rigid horizontal tiers, but they do not
replace load-dependent bending, torsion, or collision response.

The next changes should be made in this order:

1. **Calibrate distal diameter while retaining the current height.** The
   horizon-5 height is within `0.1%` of the reference. Keep the PA1
   internode law and calibrate the primary-growth tip diameter. The basal
   trunk diameter is `5.0%` above the reference. Check it again after
   adjusting the leaf area that drives radial growth.
2. **Calibrate leaf size and survival together.** Broaden and lengthen the
   shared leaf mesh through AMAPSim-owned size distributions, while increasing
   abscission or reducing realization so total leaf number and area remain
   coherent. Scaling the existing 2,598 leaves alone would strongly overshoot
   leaf area.
3. **Add later secondary activation.** Keep the branching probability
   fitted at S3 and test whether a change in activation or dormancy with
   age can supply more PA3 axes later. Raising the probability at every
   stage would also change the young plant.
4. **Couple biomechanics for posture.** Keep the AMAPSim-owned insertion and
   upward tropic proxy explicit, then let length, taper, gravity, foliage, and
   later fruit load bend older branches. The proxy should be disabled when a
   mechanistic light-response model replaces it; an authored basal-droop rule
   would duplicate the future mechanical model.
5. **Condition remaining variability.** Leaf inclination, petiole torsion,
   internode length, and pair residuals should use replaceable
   `Distributions.jl` laws indexed by PA, organ age, or crown stratum. AMAPSim
   samples and stores them; PlantGeom only realizes the resulting geometry.

Collision response, calibration of the light response, reproduction, and pruning can
follow those structural corrections. They are lower priority than correcting
scale, leaf allometry, secondary fill, and mechanical posture.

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
- `90°` rotation of the paired positions at consecutive trunk nodes,
  including nodes where one or both branches are missing;
- PA2 and PA3 insertion and post-insertion upturn within the envelopes measured
  from the shipped PlantGeom specimen;
- one native `Leaf` emitted by each realized profile-3 developmental event,
  none for a pending test, and no conversion of unrelated nature-2 programs;
- finite positive wood and leaf geometry;
- irreversible pipe-model radial growth, stored primary diameter and supported
  demand, monotone base-to-tip taper, and S3 basal area within the thesis
  confidence envelope;
- tube geometry for wood and reference-mesh geometry for leaves;
- object identity of the shared leaf reference mesh;
- non-negative world-Z orientation of the rolled upper leaf surface;
- a slightly negative median leaf elevation produced by stored AMAPSim pitch
  draws;
- configured leaf-size bounds and positive mesh area; and
- exactly one direct Leaf product and PlantSimEngine object per realized
  foliar-program phytomere, plus idempotent geometry rebuilding without later
  organ creation;
- explicit active/abscised leaf state with provenance retained and inactive
  geometry omitted; and
- direct extraction of counts, dimensions, area, and bounding dimensions from
  the shipped PlantGeom OPF;
- a horizon-5 comparison at equal trunk metamer count, including primary
  chronology and a declared basal-diameter specimen envelope; and
- continued increases in PA1, PA2, and PA3 structure after horizon 5, open
  structural apices at horizon 8, and a further increase at horizon 9.

Performance ceilings are deliberately deferred until equivalent measurements
are collected in CI. The reviewed values above are structural and geometric
acceptance targets, not cross-machine timing claims.

## Outputs and reproducibility record

`main()` writes parameter, topology, geometry, final-organ, ensemble,
PlantGeom-comparison, and continuation-audit CSV tables; a run manifest; MTG
and OPF plants; reviewed S3, comparison, and reference SVG views; and an
example record containing software versions, measured reference metrics,
continuation metrics, and SHA-256 hashes. The generated
`examples/coffee/output` directory is ignored by Git.

## [How a neighbour changes the next shoot](@id coffee-phototropism)

Put a taller Rubi 20 cm east of a young coffee tree. Follow the marked
shoot on the main stem (**orthotropic axis**). Does it turn west? Turn off
**Phototropism** and see whether the shoot still reaches the same height.
Then turn off **Light-dependent elongation** to restore its potential length.

```@raw html
<link rel="stylesheet" href="assets/coffee-light/viewer.css">
<section id="coffee-light" aria-label="Neighbour shade and shoot growth">
  <div class="cl-title"><strong>Rubi coffee</strong><span>Julia replay · seed 2026</span></div>
  <fieldset disabled>
    <legend>Growth experiment</legend>
    <div class="cl-options">
      <label>Older tree
        <select name="neighbour">
          <option value="east">20 cm east</option>
          <option value="alone">No neighbour</option>
          <option value="west">20 cm west</option>
        </select>
      </label>
      <label><input type="checkbox" name="turn" checked>Phototropism</label>
      <label><input type="checkbox" name="length" checked>Light-dependent elongation</label>
    </div>
    <div class="cl-scene">
      <canvas role="img" aria-label="The young coffee tree and its neighbour"></canvas>
      <canvas role="img" aria-label="Enlarged front view of the young main shoot"></canvas>
    </div>
    <div class="cl-slider">
      <label for="coffee-light-age">Young tree age <output for="coffee-light-age"></output></label>
      <input id="coffee-light-age" type="range" min="1" max="4" value="4" step="1">
    </div>
    <div class="cl-metrics" aria-live="polite">
      <span>PAR at tip<b data-value="par"></b></span>
      <span>Relative vigor<b data-value="vigor"></b></span>
      <span>New internode<b data-value="length"></b></span>
      <span>Shoot extension<b data-value="total"></b></span>
    </div>
    <div class="cl-light"></div>
  </fieldset>
  <div role="status">Loading recorded coffee trees…</div>
</section>
<script defer src="assets/coffee-light/viewer.js"></script>
```

The browser replays 12 simulations recorded with AMAPSim and ArchimedLight.
The dot marks the youngest internode's tip. The dashed line shows the
upright shoot at potential length. **Shoot extension** sums the lengths of
the new internodes along the shoot. **PAR at tip** is the light measured
just before the selected internode formed, summed over four sky sectors.

### Try the same experiment in Julia

Open a fresh Julia session with the `examples/ecophysiology` project active.

```julia
using AMAPSim
include(joinpath(pkgdir(AMAPSim), "examples", "ecophysiology", "coffee_phototropism.jl"))
import .CoffeePhototropism as C

east = C.run_example()
[(g.birth, sum(g.par), g.vigor, g.length_cm, g.tip_cm[1]) for g in C.leader(east)]
```

Each row gives the virtual age at emission, incident photosynthetically
active radiation (PAR) in W/m², relative vigor, internode length in cm and
the tip's eastward position in cm relative to the base. Keep the seed fixed
while moving the neighbour or turning off one response.

```julia
west = C.run_example(neighbour_x_m=-0.20)
alone = C.run_example(neighbour_x_m=nothing)
turn_only = C.run_example(elongation=false)
length_only = C.run_example(sensitivity=0.0)
control = C.run_example(sensitivity=0.0, elongation=false)
extension(run) = sum(g.length_cm for g in C.leader(run))
[(extension(r), last(C.leader(r)).tip_cm[1]) for r in
    (east, west, alone, turn_only, length_only, control)]
```

With the neighbour to the east, the four internodes add up to about
13.81 cm by age 1.5. The shoot tip lies 2.22 cm west of the base. With only
phototropism active, the same shoot extends 16 cm and ends 2.80 cm west.
Moving the neighbour keeps its crown orientation, so the two scenes need
not be mirror images.

### From light at a bud to the next shoot

1. **Measure before growth.** Both plants start each interval in one
   PlantGeom scene. ArchimedLight measures direct PAR on a horizontal
   2 cm square 5 mm above each active woody tip. The virtual sensors cast
   no shade. The four incoming sectors face east, west, north and south
   at 45° elevation, each with 100 W/m² in the open. Leaves and wood are
   opaque. Scattering and periodic boundaries are disabled.
2. **Turn the next internode (positive phototropism).** The mean sky
   direction weighted by incident PAR provides a signal perpendicular
   to the shoot after projection. Its magnitude times the sensitivity
   sets the rotation, capped at 0.2 rad. A new lateral keeps its insertion
   angle until its own bud has been sampled. Darkness gives zero turn.
3. **Scale the new internode (elongation).** The example uses a saturating
   response `I / (I + 200)` to total PAR `I`, divided by its value at
   400 W/m² and capped at one. This relative vigor is a local light index.
   The developmental age and the FPA vigor transitions stay unchanged.
   At 300 W/m² the index is 0.90. The internode retains
   `0.25 + 0.75 × 0.90 = 0.925` of its potential length, giving 3.70 cm
   for a 4 cm internode. The residual fraction in darkness is an explicit
   assumption. The MTG stores the fraction as `ElongationFactor` so each
   later maturation update uses the original potential for that stage.
4. **Measure again.** Every 1/16 virtual age unit the next scene includes
   both plants' new shoots and expanding leaves. Inspect
   `east.frames[1].measurements` and `east.frames[1].growth` by plant and
   bud ID. The young and older trees start at ages 1 and 2 respectively.

The optional example calls ArchimedLight directly. The response laws take
numbers and can be tested independently. Try a different half-saturation
irradiance while keeping the canopy and the sky at the start unchanged.

```julia
response(I) = C.EnvironmentResponses.shoot_response(I; half_saturation=100.0)
alternative = C.run_example(; response)
extension(alternative)
```

This experiment replaces the prescribed whole-axis upturn and keeps
Rubi's blade shape, expansion, pitch and roll. The two responses change
future shading. Birth times, organ counts and survival follow the original
development rules. The example uses direct PAR only. A red to far-red
ratio would require separate spectral inputs. Neither that ratio nor a
carbon balance can be inferred from these measurements. The coefficients
describe an illustrative response that still needs field calibration.

### Measure leaf absorption and bud exposure in one calculation

For a sky with both direct and diffuse radiation, use the same optional
project and growth laws. At each step ArchimedLight sees both trees,
including the wood that casts shadows. PlantSimEngine distributes the
results through two `OutputTo` selectors.

```julia
using AMAPSim
include(joinpath(pkgdir(AMAPSim), "examples", "ecophysiology", "coffee_light_model.jl"))
stand = CoffeeLightModel.run_example(; steps=4)
frame = first(stand.frames)
first(frame.leaves)         # plant, organ ID and aPPFD
bud = first(frame.measurements)
(bud.plant, bud.bud_id, bud.par_total, bud.light_vector)
```

Leaves receive absorbed photon flux density (`aPPFD`, μmol m⁻² s⁻¹).
Each bud has a transparent sensor just above the apex. Its first-order
incident PAR (`Ri_PAR_0_f`, W m⁻²) controls elongation. Its dimensionless
`light_vector` controls the turn. The vector points toward the visible sky,
with each direction weighted by the PAR power reaching the sensor. Opposing
horizontal components cancel. A dark sensor returns a zero vector.
The sensor reads the sky before either tree grows. The next calculation
uses the updated geometry.

The default sun is in the west. Move it east and compare the first new shoots.

```julia
morning = merge(CoffeeLightModel.DEFAULT_FORCING, (sun_azimuth_deg=90.0,))
other = CoffeeLightModel.run_example(; steps=4, forcing=morning)
leader = CoffeeLightModel.CoffeePhototropism.leader
[(first(leader(r)).heading, first(leader(r)).length_cm) for r in (stand, other)]
```

This example samples one hour of light per growth interval. It uses six
diffuse sky sectors and an explicit sun. The online replay above uses four
prescribed beams so that you can inspect each contribution separately.

To see how a change in shading can delay the next leaf, try
[two Rubi trees with separate carbon reserves](@ref rubi-carbon).
The buds still steer each shoot. Net carbon exchange now determines
which new organs each tree can afford. Then use
[thermal time](@ref rubi-thermal-time) to compare a year at 20 °C
and 25 °C and adjust the rhythm of each branch order.

### Try the same stand on a GPU

The Julia example uses CPU rasterization by default. To try the GPU on
Apple silicon, make the optional Metal.jl package available in your Julia
environment. Keep the same seed, sky and pixel size for both runs.

```julia
import ArchimedLight, Metal
Metal.functional() || error("A working Metal device is required")
device = Metal.MetalBackend()
gpu = ArchimedLight.RasterGPUBackend(;
    backend=device, max_hits_per_pixel=64, tile_face_capacity=128)
accelerated = CoffeeLightModel.run_example(; steps=4, interception_backend=gpu)
[(a.tip_cm, b.tip_cm) for (a, b) in zip(leader(stand), leader(accelerated))]
```

The GPU projects the triangles. ArchimedLight combines the directional
contributions on the CPU. Small rounding differences in projected area
can affect where the next internode grows and the shadows it casts.

To check the device and isolate these two effects, run the optional
comparison below. It first compares every leaf and bud on identical
scenes. It then lets the GPU readings drive a second stand for six
intervals, including two dark intervals, and compares each new internode
by plant and organ ID.

```julia
include(joinpath(pkgdir(AMAPSim), "examples", "ecophysiology", "test", "coffee_light_gpu.jl"))
CoffeeLightGPU.run_tests(device)
```
