# [Calibrating Rubi from leaves to wood](@id rubi-calibration)

How can a tree with the right leaf area and a realistic stem base produce
more than twice the observed wood mass? Follow one calibration from the
leaf blade to the whole tree. At each step, decide what to hold fixed,
what to fit and what measurement could change the decision.

We use ten irrigated *Coffea arabica* ‘Rubi’ trees harvested in Brazil at
352 days after planting (S3). We compare them with [20 simulations at
horizon 3](53-coffee-growth-and-geometry.md). We chose this horizon by
architectural stage. It does not predict the harvest date.

## Try the calibration

Start with the mean leaf area per tree in
[Pérez-Molina (2018), table 2](https://locus.ufv.br/bitstreams/be1cdf4c-2e3c-433c-9aae-e91ee0bbc71c/download#page=106).
You can repeat this fit from a checkout of AMAPSim.jl using the
`examples/ecophysiology` environment. No individual field files are needed.

```julia
using AMAPSim
include(joinpath(pkgdir(AMAPSim), "examples", "coffee", "calibration", "leaf_area.jl"))
fit = RubiLeaves.fit()
fit.scale
```

The 20 trees start at **1.574 m²** on average. Multiplying mature blade
lengths by **0.99519** and growing the same seeds again gives **1.560 m²**.
Try `RubiLeaves.fit(target_m2=1.4)` to see how the multiplier changes.
One mean can constrain one scale factor. It cannot tell us whether the
plant had too many leaves or whether each blade was too large.

The folder `examples/coffee/calibration` in your checkout
contains the six harvest means, a diameter exercise and the full replay.
The [original study](https://locus.ufv.br/bitstreams/be1cdf4c-2e3c-433c-9aae-e91ee0bbc71c/download#page=86)
describes the OPF reconstructions. The individual records needed for
tree-by-tree validation are separate from the published tables.

## 1. Define what each segment supports

Find a [primary branch on the tree](read-coffee.md). Put your finger
at its base. Follow that branch and every shoot it carries out to their
tips. Sum the blade areas along those paths. Skip the leaves on the main
stem and on the opposite branch. Now move your finger past a side shoot.
That shoot no longer contributes to the sum.

Try the calculation with three leaf blades, one on a side shoot.
For Rubi, [Pérez-Molina (2018), equation 1](https://locus.ufv.br/bitstreams/be1cdf4c-2e3c-433c-9aae-e91ee0bbc71c/download#page=85)
fitted one-sided area in cm² from blade length in cm. We **fix** this
published relationship. We would need paired lengths and areas to refit it.

```@example rubi_fit
blade_area(l) = 0.4616l + 0.3067l^2
main = [10.0, 8.0]
side = [12.0]
S = sum(blade_area, main) + sum(blade_area, side)
(; one_blade_cm2=blade_area(10.0), supported_cm2=S)
```

A 10 cm blade has an estimated area of 35.29 cm². Changing specific
leaf area (SLA, area per unit dry mass) changes its construction cost
without changing its area. We use **9.6 m²/kg** here, the [whole-tree
S3 mean](https://locus.ufv.br/bitstreams/be1cdf4c-2e3c-433c-9aae-e91ee0bbc71c/download#page=60).
The carbon example defaults to **10.9 m²/kg**. That value and the
**1.34 g glucose/g dry matter** held fixed in both calculations come
from approximate readings for sun-grown Catuaí in [Cavatte et al.
(2012), figures 1b and 3a](https://doi.org/10.1093/jxb/ers027).
See the [conversion to carbon](@ref rubi-blade-cost) before transferring
these traits to your cultivar.

```@raw html
<link rel="stylesheet" href="assets/rubi/plots.css">
<section class="rubi-plot" id="rubi-leaf" aria-label="Estimate blade area and carbon cost" hidden>
  <div class="r-controls"><label>Specific leaf area
    <select><option value="rubi">Rubi S3 · 9.6 m²/kg</option><option value="sun">Catuaí sun · 10.9 m²/kg</option></select>
  </label></div>
  <div class="r-plot"></div>
  <input type="range" min="0" max="16" step="0.1" value="10">
  <output></output>
  <div class="r-legend">Published Rubi curve. Move the slider, then change the dry mass conversion above.</div>
</section>
```

### [Follow one leaf to the root collar](@id rubi-pipe-path)

What happens when **one** blade grows from 10 to 30 cm²? Try it on
the secondary branch below. Follow the green path down to the base
of the main stem (the **root collar**). At each fork, the shoot above
the insertion and the other branches keep their original demand.

```@raw html
<section class="rubi-plot" id="rubi-pipe" aria-label="Follow one expanding blade to the root collar" hidden>
  <div class="r-controls"><label>Section rule
    <select><option value="linear">Proportional · p = 1</option><option value="gallery">Gallery · p ≈ 0.825</option><option value="floor">Rubi S3 · PA2 floor</option></select>
  </label></div>
  <div class="r-path">
    <svg viewBox="0 0 270 210" role="img" aria-label="The blade supplies two secondary, two primary and ten main-stem internodes. Grey extensions lie above the insertions.">
      <g fill="none" stroke-linecap="round" stroke-linejoin="round">
        <path stroke="currentColor" opacity=".27" stroke-width="4" d="M37 97V12 M37 97L10 81 M37 68L92 48 M37 140L10 123 M118 81L247 56 M159 37L193 4"/>
        <path stroke="var(--vp-c-brand-1)" stroke-width="6" d="M37 187V97L118 81L159 37"/>
        <path stroke="var(--vp-c-brand-1)" stroke-width="2" d="M159 37L176 37"/>
        <path stroke="var(--paper)" stroke-width="2" d="M37 187V97" stroke-dasharray="0 9"/>
      </g>
      <g fill="var(--paper)" stroke="var(--vp-c-brand-1)" stroke-width="2">
        <circle cx="37" cy="97" r="4"/><circle cx="77.5" cy="89" r="3"/>
        <circle cx="118" cy="81" r="4"/><circle cx="138.5" cy="59" r="3"/>
        <circle cx="159" cy="37" r="4"/><circle cx="37" cy="187" r="4"/>
      </g>
      <g transform="translate(176 37)">
        <g id="rubi-blade"><path fill="#409158" d="M0 0Q28 -26 76 -7Q40 15 0 0"/><path stroke="#daeac4" d="M0 0L70 -7"/></g>
      </g>
      <text x="169" y="85">2 secondary</text>
      <text x="65" y="113">2 primary</text>
      <text x="53" y="152">10 on the stem</text>
      <text x="52" y="191">Root collar</text>
    </svg>
    <div class="r-readings">
      <strong>Change at each axis base</strong>
      <div><span>Axis</span><span>Δ section</span><span>Δ diameter</span></div>
      <div id="rubi-pa3"></div><div id="rubi-pa2"></div><div id="rubi-pa1"></div>
    </div>
  </div>
  <input type="range" min="10" max="50" value="30" aria-label="Final area of this blade in square centimetres">
  <output></output>
  <div class="r-legend">One simulated blade, seed 2026, horizon 3. Other blades stay fixed. The drawing shows part of the tree and exaggerates node spacing.</div>
</section>
```

The 20 cm² increase reaches **14 of 311** woody internodes. Each receives
the same extra leaf area. AMAPSim sums the recorded areas from the tips
inwards, using `BearerAxisID` and `BearerAxisInternodeIndex` at every
insertion. Running the calculation twice with the same leaf sizes adds
nothing the second time.

With `demand_exponent=1` and a common coefficient `k`, the added wood
section is `k × 20` in consistent units. At a fork the foliage-dependent
section equals the sum from the continuing shoot, the lateral branches
and any local leaves. Each axis also has its own primary section, so
the **total** external sections need not balance. A fixed gain in section
adds less diameter to a thick stem than to a slender twig.

For this comparison we keep the gallery coefficient at 2.40004 cm²
of added section per m² of foliage in the proportional case. This anchors
both curves at 1 m². It isolates the exponent from the branch refit below.
The gallery uses a power below one, so the same blade adds less section
where more foliage is already supported. The Rubi S3 variant changes
only the primary branch (PA2) response.

The slider compares potential dimensions against the same starting tree.
During [carbon-limited expansion](@ref rubi-wood-cost), the funded blade
area drives demand and wood growth can lag behind its target.

## 2. Compare branch bases at equal leaf area

Measure the basal diameter of each primary branch (PA2) and retain the
tree identifier. In the OPF reconstructions we read the first metamer's
`Width` in cm, convert to mm, and sum the descendant leaves' `Area` in
cm². The [field protocol](https://locus.ufv.br/bitstreams/be1cdf4c-2e3c-433c-9aae-e91ee0bbc71c/download#page=85)
distinguishes basal diameters from the shapes used in reconstruction.

We set aside 41 of 278 primary branches at exactly 9 mm. The historical
importer uses this value for a missing branch base. A genuine 9 mm
branch could be among them. The 41 cases occur on four trees. **237
branch bases on ten trees** remain. The gallery starts every primary
branch at 4.5 mm, already wider than 88 of these bases.

### Which part of the law should change?

The [gallery pipe model](52-coffee-parameterization.md) adds wood
section to the primary section. Its coefficients came from two **stem**
references. Test that transfer to **branches** before changing wood density.
The [pipe model](https://pmc.ncbi.nlm.nih.gov/articles/PMC5906905/)
relates supported foliage to conducting area. We observe external diameter,
which also includes other tissues. A fitted exponent lets us test how
closely the total section follows the foliage.

Both candidate laws below use the same sum of leaf areas `S`. Three
small leaves and three large leaves count equally in a leaf count but
give different values of `S`. The simulation includes the recorded area
of inactive leaves and keeps existing wood. A single harvest only gives
us the foliage still present. We first fit that snapshot, then [reconstruct
leaf history](@ref rubi-leaf-history) and repeat the comparison.

Let `x = S / 100` with `S` in cm² and diameter `D` in mm. Section is
proportional to `D²`, so we can express both predictions in diameter units.

```@example rubi_fit
section_fit(s) = sqrt(1.45^2 + 10.379481 * (s / 100)^0.52700739)
diameter_fit(s) = max(1.45, 3.582806 * (s / 100)^0.22774755)
[(area=s, section_mm=section_fit(s), floor_mm=diameter_fit(s))
 for s in (0, 1, 100, 1000)]
```

- **Refitted section.** Keep the initial section and add a term that
  grows with foliage. Doubling the leaf area multiplies this extra
  section by about 1.44.
- **Diameter with floor.** Predict the whole diameter. Keep 1.45 mm until
  the prediction exceeds it, at about 1.88 cm² of foliage. At 100 cm²
  the result is 3.58 mm. Adding 1.45 mm again would count the base twice.

Why 1.45 mm? It was the smallest basal diameter among 14 branches
with two metamers. Their median was 3.39 mm. We chose the minimum as a
**starting hypothesis**. Three one-metamer branches were even thinner.
Only two of the 237 retained branches fall below the 1.88 cm² threshold.
The floor matters most at emergence. It cannot explain the improvement
on large branches.

```@raw html
<section class="rubi-plot" id="rubi-branch" aria-label="Compare branch diameter predictions" hidden>
  <div class="r-controls">
    <label class="r-first"><select aria-label="Solid curve" data-initial="section"></select></label>
    <label class="r-second"><select aria-label="Dashed curve" data-initial="gallery"></select></label>
    <label><input type="checkbox"> First 200 cm²</label>
  </div>
  <div class="r-score"></div>
  <div class="r-plot"></div>
  <input type="range" min="0" max="2500" value="100">
  <output></output>
  <div class="r-legend">Dots show group means. Vertical bars span the middle 50% of diameters. Tap the plot or move the slider.</div>
</section>
```

Compare **Refitted section** with **Diameter with floor**, then zoom
to the first 200 cm². The plotted curves use all ten trees. For display
we sorted branches by leaf area into groups of 12, with nine in the last
group. We fitted the individual branches before grouping.

### Predict a tree you left out

1. Set one tree aside with all its branches. On each remaining tree with
   `n` retained branches, weight each by `1/n` so every tree counts equally.
2. Fit the free coefficients by minimizing weighted squared errors in
   diameter. Leave the two gallery controls unchanged.
3. Predict the held-out branches. Repeat for all ten trees. Pool the
   squared errors with the same weights, then take the square root
   (RMSE). Check the 29 branches above 1,000 cm² separately.

| Candidate | RMSE (mm) | Above 1,000 cm² (mm) |
|:--|--:|--:|
| Gallery, original 4.5 mm base | 1.968 | 2.265 |
| Gallery thickening term alone | 0.913 | 1.186 |
| Proportional section, `D² = 1.45² + 4.0283x` | 0.886 | 1.145 |
| Refitted section | 0.550 | 0.723 |
| Diameter with floor | 0.552 | 0.734 |
| Bend plus linear term | 0.547 | 0.752 |

The last candidate lets the section rise quickly towards a diameter
of 4 mm, then continue growing. Its full fit is
`D² = 1.45² + (4² − 1.45²) S / (S + 49.0673) + 0.021556 S`.

**Decision.** Refit the primary branches separately. The three flexible
fits are close. The bend gives the lowest overall error. The refitted
section performs best on the larger branches and preserves a distinct
primary section. We test that formulation below. The existing
`:rubi_s3` experiment uses the diameter floor. The gallery keeps its
original law. We chose the floor, the bend and the candidate families
after seeing S3, so we still need another harvest to test the choice.

### Fit a curve from the plotted means

Open a Julia session in `examples/coffee/calibration` or in the extracted
standalone kit. The fit reads `branch_means.csv` and uses only Julia's
standard library.

```julia
include("grouped.jl")
models = RubiGrouped.fit()
models.section
```

To use your own observations, supply a CSV with the columns
`mean_area_cm2`, `mean_diameter_mm` and `branches`. Use one row per
group, or set `branches` to 1 for individual measurements.

```julia
my_models = RubiGrouped.fit("my_branches.csv")
```

This fits the three diameter laws to the **20 plotted groups**,
weighting each mean by the number of branches it represents. For the
added-section law you should get `D² = 1.45² + 10.6463 × (S / 100)^0.51655`.
The corresponding exponent on individual branches is 0.5270. Grouping
removes within-group variation and tree identity. Use the grouped fit to
explore the curve. Only the individual observations let us leave out
whole trees and reconstruct lost leaves.

### [How many leaves did the branch produce?](@id rubi-leaf-history)

Look at a bare node near the base of a shoot. A leaf may have fallen
after the plant built wood to support it. Counting only blades present at
harvest would miss that contribution. Counting every empty position as
a fallen leaf would also count positions that never produced a blade.

The ten S3 trees have **6,380 leaf positions** on 3,190 metamers.
Only **5,385** records have positive blade length and area. The other
995 have zero length and area. How can we estimate the history behind
those zeros?

Start by comparing the two ends of the **same branch**. Choose the 84
primary branches with at least 12 metamers. Each end contributes three
nodes with two potential leaves each. Near the base, only **167 of 504**
positions carry a blade (33%). Near the tip, **482 of 504** do (96%).
The tip has more leaves on 82 branches, the same number on one and fewer
on one. The position of a gap tells us something about its likely history.

Move the slider from the tip back towards the base. This plot includes
all 278 primary branches, even those with uncertain diameters. Only
seven reach rank 17. Each prediction uses the other nine trees.

```@raw html
<section class="rubi-plot" id="rubi-retention" aria-label="Leaf presence along Rubi primary branches" hidden>
  <div class="r-controls"><label class="r-first">Recorded</label><label class="r-second">Predicted from age</label></div>
  <div class="r-plot"></div>
  <input type="range" min="1" max="17" step="1" value="10">
  <output></output>
  <div class="r-legend">Rank 1 is the youngest node. At ranks 16 and 17 the model still predicts leaves where the survey found none.</div>
</section>
```

#### Reconstruct one leaf at a time

1. **Reconstruct timing.** Run the gallery with seeds 2026–2045 and
   record the appearance of each leaf and its supporting metamer. The
   gallery produces 12,290 leaves. Its shortest lifespan exceeds three
   horizons, so all are still present. Use these simulations for the
   timing of emergence and blade size.
2. **Match each field tree.** Keep its trunk, its primary branches and
   all their secondary shoots. For each metamer, look up the mean
   simulated timing and mature blade length distribution at the same
   branching order, axis size and rank. For missing sizes, interpolate
   along the nearest available axis size. A shoot can only start once
   its supporting metamer exists.
3. **Fit blade expansion.** Match each OPF record to its tree, axis
   and node. Use positive blades to fit how long expansion lasts and
   one area multiplier for each of the three branching orders. During
   expansion, length rises with developmental age, with a minimum of
   35% and a maximum of 100% of mature length. Apply the length-to-area
   equation from step 1 before averaging blade areas.
4. **Fit leaf retention.** Give each position a probability `q` of
   producing a blade. Once a leaf reaches age `b`, allow abscission
   (leaf fall). At age `a` its probability of survival is
   `s = exp(−rate × max(0, a − b))`. Fit `q`, `b` and separate rates
   for the stem and lateral shoots to predict blade presence, `q × s`.
   Use all 455 axes. Give each tree equal weight in the squared error.
5. **Account for missing leaves.** A visible leaf contributes its
   measured area once. At an empty position, the probability of a fallen
   leaf is `q × (1 − s) / (1 − q × s)`. Multiply that probability by the
   estimated mature area. Sum the contributions from each branch and
   its daughter shoots back to the branch base.

For example, consider an empty position on a lateral shoot. The full
fit gives `q = 0.967`. Expansion takes 0.491 horizon and loss can begin
at age 1.050 horizons. At age 0.5 the model attributes the gap to a leaf
that never emerged. At age 2 it assigns about a 96% chance to leaf fall.
The fitted rates are 10.80 per horizon on the stem and 1.78 on laterals.
These estimates apply to the reconstructed developmental clock.

```@raw html
<section class="rubi-plot" id="rubi-history" aria-label="Reconstructed Rubi leaf history" hidden>
  <div class="r-controls"><label class="r-first">Emitted to date</label><label class="r-second">Still present</label></div>
  <div class="r-plot"></div>
  <input type="range" min="0" max="3" step="0.125" value="3">
  <output></output>
  <div class="r-legend">The dot marks the S3 mean for positive blades. Earlier values reconstruct the same ten trees. Each step on the slider advances one eighth of a horizon.</div>
</section>
```

The average tree has **538.5 observed leaves**. The reconstruction adds
**77.4 likely losses**, giving **615.9 leaves emitted** by horizon 3.
It assigns the other 22.1 positions per tree to non-emergence. The lost
leaves add **0.306 m²** to the **1.562 m²** present, giving **1.868 m²**
of cumulative area per tree. The curve ends at the recorded standing
count by construction.

!!! note "What a single harvest can tell us"

    A zero could also be a missing observation. We cannot identify
    individual leaf fates or calendar dates from S3 alone. Look for leaf
    scars on older nodes and mark new leaves at the tip. Repeat the
    census to test the inferred timing and the size of lost leaves.

### Retest the diameter law

Leave out a whole tree **before fitting the foliage**. Keep its axis
structure. Predict which positions carry leaves before looking at its
foliage. Repeat for all ten trees. A Brier score averages the squared
difference between a probability and the observed presence (1) or
absence (0). Smaller scores mean better predictions.

| Predictor of blade presence | Brier score |
|:--|--:|
| Mean for each branching order | 0.1107 |
| Mean for each order and rank from the tip | 0.0659 |
| Simulated age and fitted survival | 0.0654 |

Age beats the order mean on every tree, but beats rank on only four.
Rank alone already captures much of the pattern. The simulation also
gives us a timeline for the lost blades. The errors in standing foliage
are 25.6 leaves and 0.239 m² per tree (RMSE).

Now refit the diameter law on the same nine trees. For the first two
rows below, reveal the omitted tree's recorded foliage. For the last
row, predict cumulative area from its architecture alone. All three
keep the omitted tree's diameters hidden. This is an internal check on
S3 using the same gallery reference throughout.

For both laws below, estimate the initial diameter as well as the
coefficient in each fold. This lets us compare foliage histories without
using the 1.45 mm minimum chosen from all ten trees.

| Foliage supported by each branch | Proportional section | Power on added section |
|:--|--:|--:|
| Recorded standing area | 0.667 mm | 0.552 mm |
| Standing area plus estimated losses | 0.707 mm | 0.555 mm |
| Entirely simulated area on the recorded architecture | 0.787 mm | 0.672 mm |

With the reconstructed history the full fit gives
`D² = 0.7233² + 12.2978 × (S / 100)^0.4421`, with `D` in mm and `S`
in cm². The intercept is an extrapolation. Fixing the starting diameter
at 1.45 mm gives 0.556 mm RMSE with the history and 0.550 mm with
standing foliage alone.

**Decision.** The estimated history changes the fitted exponent from
0.500 to 0.442. It improves diameter predictions on six of ten trees,
but the overall error rises slightly (0.552 to 0.555 mm).
Keep the history as a calibration experiment until another harvest or
leaf-scar counts can distinguish the alternatives. The wood mass
comparison below still uses the earlier diameter-floor experiment.

## 3. Find the excess stem length

Count the [main-stem metamers](50-coffee-architecture-review.md) before
changing their length. We found 228 internodes on ten stems, 21 to 25 per
tree. Their lengths sum to **75.54 cm** on average. The model gives every
tree 24 internodes of 4 cm, or **96 cm**. The sum follows the stem and
can differ from vertical height.

```@raw html
<section class="rubi-plot" id="rubi-trunk" aria-label="Compare the stem with field records" hidden>
  <div class="r-controls"><label>View
    <select><option value="base">Length from base</option><option value="apex">Length from tip</option><option value="taper">Diameter along stem</option></select>
  </label></div>
  <div class="r-plot"></div>
  <input type="range" min="1" max="23" value="2">
  <output></output>
  <div class="r-legend"></div>
</section>
```

- **From the base.** The first seven internodes total 15.67 cm versus
  28 cm simulated. They account for 60% of the excess. Ranks 8–20
  average 4.02 cm. Keep the 4 cm target there. The chart shows ranks
  with at least five trees, while the totals include every rank.
- **From the tip.** Rank 1 now means the last internode on each tree.
  Its median is 1.00 cm and its mean is 1.77 cm. Check whether these
  internodes have finished extending before assigning a shorter mature length.
- **Diameter along the stem.** The base averages 22.46 mm versus 22.88 mm
  simulated. The importer sets the last diameter to 5 mm and interpolates
  linearly by rank. We verified this rule on the ten stems. The chart
  follows each reconstructed segment along its length, so unequal lengths
  bend the average profile. Only the base provides a measured diameter.

**Decision.** Test short basal internodes and ongoing extension at the
tip separately. Uniform shortening would spoil the middle of the stem.
To fit the decrease in diameter along the stem (**taper**), measure
diameters at several known positions on the same trunk.

## 4. Check what changed at whole-tree scale

```@raw html
<section class="rubi-plot" id="rubi-mass" aria-label="Dry mass of stem and branches" hidden>
  <strong>Mean dry mass per tree · stem and branches</strong>
</section>
```

Run the [paired experiment](@ref rubi-branch-fit) with seeds 2026–2045.
Allow every organ to reach its potential dimensions. At the same wood
density, changing only PA2 diameters with `:rubi_s3` brings the mean
from **289.0 to 218.7 g**. Using a relationship fitted at branch bases
all the way to their tips is an additional assumption.

The next two bars are alternative **sensitivity calculations** starting
from 218.7 g. Cross each simulated tree with each observed length profile.
Keep its branch mass and stem diameters fixed. Redistributing the observed
total evenly over 24 internodes gives **189.0 g**. Preserving the observed
pattern along 24 equal intervals of relative rank gives **179.9 g**.
Shortening a thick basal segment saves more volume than shortening a thin
tip. These 200 combinations reuse ten trees and twenty simulations.

The [harvest mean](https://locus.ufv.br/bitstreams/be1cdf4c-2e3c-433c-9aae-e91ee0bbc71c/download#page=59)
was **108.8 g** for stem and branches together, excluding leaves.
Measure fresh volume and dry mass on the same axes before attributing
the remaining discrepancy to wood density.

## 5. Keep track of fixed values

A value held constant during a fit can still be uncertain. Record where
it came from and what would justify changing it.

| Input | Value used | Origin and decision |
|:--|:--|:--|
| Wood density | 0.608 g dry matter/cm³ | [Pereira et al. (2014), table I](https://doi.org/10.1590/0104776020142003833) measured mature Mundo Novo stems. We transfer that basic density to geometric volumes for the mass check. Young Rubi axes need their own measurements. |
| Wood carbon fraction | 0.4911 g C/g dry matter | [Marroquín Morales et al. (2024), table 4](https://doi.org/10.29312/remexca.v15i2.3315) report arabica trunk wood. Applying it to bark and branches is a working assumption. |
| Growth cost multiplier | 1.20 | [DynACof.jl, resprout wood](https://github.com/VEZY/DynACof.jl/blob/v1.0.0/src/coffee.jl#L68) provides a starting value for [wood construction](@ref rubi-wood-cost). This changes carbon demand, leaving the mass of a given volume unchanged. |
| Base temperature | 10 °C | [DynACof.jl, MinTT](https://github.com/VEZY/DynACof.jl/blob/v1.0.0/src/parameters_struct.jl#L116) concerns reproductive development. We try the threshold on air temperature for vegetative growth. |
| Thermal interval per stem metamer | 300 °C d | Illustrative. Estimate the [phyllochron](@ref rubi-thermal-time) from repeated counts and temperatures before predicting dates. |

See the [architectural parameter record](52-coffee-parameterization.md)
for the gallery defaults. The [regeneration notes](https://github.com/VEZY/AMAPSim.jl/blob/main/docs/README.md)
describe the tables and the fitting procedure. The public plots contain
group summaries. Refitting requires individual measurements.

```@raw html
<script type="module" src="assets/rubi/explore.mjs"></script>
```
