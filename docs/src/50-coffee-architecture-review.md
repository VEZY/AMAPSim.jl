# Part 1 — Coffee architecture: evidence review and modelling brief

This page assembles the botanical and quantitative evidence needed to build a
*Coffea arabica* model in AMAPSim. It is deliberately separate from the
[worked simulation](51-coffee-example.md): the evidence is reviewed here,
then translated into AMAPSim parameters on the
[parameterization page](52-coffee-parameterization.md).

It is the observation-and-specification half of the [coffee tutorial
path](49-coffee-tutorial.md). Read it as a checklist for studying a new plant:
the expected output is a modelling brief with explicit evidence and validation
targets, not a parameter file assembled prematurely.

!!! warning "A reference for modelling, not a universal coffee parameter set"

    Coffee architecture varies with genotype, plant age, season, water and
    light availability, planting density, fruit load, and pruning. Values below
    retain their experimental context. A range measured across cultivars is not
    a probability distribution, a standard error is not organ-to-organ
    variability, and a rule used to reconstruct a static plant is not
    necessarily a developmental law.

## Scope and review method

This is a targeted narrative review, last searched on 19 August 2026. The
search followed recent coffee-architecture reviews and reconstruction papers
back to their primary botanical and quantitative sources, then added studies
on leaf geometry, branching, fruit-load feedback, and the Rubi experiment used
by this tutorial. Publisher pages, institutional repositories, PubMed, and
open full texts were searched in English, French, and Portuguese. Sources were
retained when their population, age, treatment, measurement definition, or
modelling status could be recovered.

The scope is the above-ground architecture of cultivated *C. arabica*. Roots,
flowers, berries, and pruning are summarized because they affect architecture,
but they are outside the current vegetative example. Evidence from
*C. canephora* is used only when it is the historical basis of a clearly
identified stochastic coffee model; it is never silently substituted for
Arabica data. This is not a systematic review or meta-analysis because the
available studies use different cultivars, axis-order conventions, climates,
ages, and management systems.

The synthesis agrees with the recent review by
[Rakočević (2025)](https://doi.org/10.1016/bs.abr.2024.03.003): coffee research
contains rich topology, static 3-D reconstructions, and stochastic meristem
models, but comparatively few datasets unite precise geometry and dynamic
development on the same plants.

## The architectural programme

### Roux's model and permanent axis dimorphism

Coffee follows Roux's architectural model: a continuously growing,
monopodial orthotropic trunk bears plagiotropic lateral axes. The distinction
is not merely an angle. Orthotropic and plagiotropic meristems have different,
persistent developmental identities. Classical grafting and cutting
experiments showed that a plagiotropic apex continues to produce a lateral
growth form even after propagation, whereas an orthotropic apex can recreate a
normal tree
([Carvalho, Krug, and Mendes 1950](https://doi.org/10.1590/S0006-87051950000600001)).

An AMAPSim coffee model therefore needs at least two physiological ages:

| Botanical identity | Principal role | Structures it may produce |
|---|---|---|
| orthotropic | trunk and replacement suckers | opposite leaves, sylleptic primary plagiotropic axes, dormant orthotropic series buds |
| plagiotropic | primary and higher-order branches | opposite leaves, proleptic higher-order plagiotropic axes, inflorescences |

Changing the insertion angle of one generic axis type is insufficient. Axis
identity must persist through topology, growth, geometry, and pruning.

### Order conventions

Coffee papers use two incompatible numbering systems. Some call the first
plagiotropic branch `B1` or a first-order branch; others count the trunk as the
first-order axis, making that same branch a second-order axis. This review uses
descriptive names wherever possible and maps them as follows:

| Structure | Thesis branch notation | Axis-order notation | Current AMAPSim PA |
|---|---|---|---|
| orthotropic trunk | main stem | order 1 | PA1 |
| primary plagiotropic branch | B1 | order 2 | PA2 |
| secondary plagiotropic branch | B2 | order 3 | PA3 |
| tertiary plagiotropic branch | B3 | order 4 | not represented |

Quoted “axis-order” results retain the source convention. A parameter should
never be transferred until this mapping has been checked.

### Metamers, paired phyllotaxy, and bud complexes

The vegetative building block is a metamer: one internode, its node, a pair of
opposite leaves, and their axillary structures. Successive pairs are
approximately decussate, giving a `90°` phase change between consecutive
metamers and `180°` between the two members of one pair.

On the trunk, the head-of-series buds normally form the two first-order
plagiotropic axes precociously. Additional series buds can remain dormant and
later form orthotropic suckers, especially after topping or damage. On a
plagiotropic axis, axillary buds can form higher-order plagiotropic axes or
inflorescences, but not orthotropic suckers. This axis-specific bud fate is
described consistently by
[DaMatta et al. (2007)](https://doi.org/10.1590/S1677-04202007000400014),
[Matsunaga et al. (2016)](https://doi.org/10.1186/s40064-016-3762-4), and the
original observations of
[Carvalho et al. (1950)](https://doi.org/10.1590/S0006-87051950000600001).

The paired organization is a topological constraint, not an instruction to
force every pair to survive. At a trunk node, two, one, or no primary branches
may be realized. The model should preserve the two potential slots and then
sample their fates.

### True decussate initiation, apparent dorsiventral foliage

Plagiotropic nodes also initiate organs in an orthogonal-decussate pattern.
Internode torsion and petiole reorientation subsequently make the foliage look
dorsiventral, with leaf blades displayed preferentially toward the light. This
explains why a literal cross-shaped crown is botanically recognizable but a
poor geometric endpoint. The topological phase should remain decussate while
the realized organ frames may rotate and bend
([Matsunaga et al. 2016](https://doi.org/10.1186/s40064-016-3762-4)).

## Development is principally chronological

### First primary branches

Classical seedling observations place the first plagiotropic buds most often
in the axils of the eighth to eleventh leaf pair, with exceptional genetic
delays reported as far as the 33rd pair
([Carvalho et al. 1950](https://doi.org/10.1590/S0006-87051950000600001)).
These ranks cannot be copied blindly into a parameter file: studies may count
cotyledons, true-leaf pairs, or developed trunk metamers from different
origins. The rank origin must be declared with the value.

### Sylleptic primary branches

A primary plagiotropic branch usually develops without a rest after
initiation (**syllepsis**). In the coffee model, trunk metamer `i` and
the primary axis it bears appear in the same event. The new axis still
needs time to produce its first metamer.

```math
t_{birth,i}=t_{emission\ of\ trunk\ metamer\ i}.
```

In this example every active primary axis produces one metamer per
interval `Δt_B1`, with no missed tests or pauses. At time `T` on or
after its birth, count the **metamers** first.

```math
N_{\mathrm{met},i}(T)=\left\lfloor
\frac{T-t_{birth,i}}{\Delta t_{B1}}
\right\rfloor .
```

Each complete model **growth unit** contains three metamers.

```math
N_{\mathrm{GU,complete},i}(T)=
\left\lfloor\frac{N_{\mathrm{met},i}(T)}{3}\right\rfloor .
```

In the [Rank panel](read-coffee.md), the branch at rank 8 has 17 metamers.
Five units are complete and two metamers belong to the sixth. Basal
branches have had more time to grow, even with the same internode length
and emission rhythm as branches near the tip. The near-linear relationship
between primary-branch metamers and trunk metamers formed above the insertion
point is the expected signature of this synchronization. In four planting
designs, first-production-year slopes ranged from `0.871` to `1.124`; by the
sixth or seventh production year they ranged from `0.705` to `0.956`, showing
that old branches can later slow or lose apical activity
([Matsunaga et al. 2016](https://doi.org/10.1186/s40064-016-3762-4)).

Thus, an empirical polynomial of branch length or metamer count against crown
rank is primarily a validation target. Using it directly to stretch or
truncate each branch would encode the consequence of age as a false
rank-dependent mechanism.

### Proleptic secondary and higher-order branches

In **prolepsis**, the lateral meristem rests before the branch extends.
Distinguish the appearance of the supporting node, the time the model
creates a secondary axis and the emergence of its first metamer. In the
[coffee parameterization](52-coffee-parameterization.md), AMAPSim checks
potential sites when the primary growth unit ends. A new secondary axis
can then wait additional intervals before its first growth test.

Snoeck's Arabica study formalized branch length as `N-X-z`, where `N-X` is the
developmental opportunity already created by topology and `z` is proleptic
dormancy. It also reported that secondary branches could occur from the fifth
storey, that their probability depended on both primary-node rank and storey,
and that fates were coupled between the two buds of a node and among
neighbouring nodes
([Snoeck 1993](https://publications.cirad.fr/une_notice.php?dk=397695)).

This has two modelling consequences:

1. a negative-binomial or another discrete dormancy distribution is a
   biologically defensible family, but its parameters are cultivar- and
   experiment-specific; and
2. independent Bernoulli draws at every possible secondary site are only a
   first approximation because observed occurrences have local dependence.

Arabica crowns can ultimately contain second- to fifth-order axes. Fourth- and
fifth-order axes were mainly observed after three to four years or in older
post-pruning production years, whereas third-order axes can occur throughout
the vertical profile
([Matsunaga et al. 2016](https://doi.org/10.1186/s40064-016-3762-4);
[Rakočević et al. 2018](https://doi.org/10.1093/aob/mcy011)). A young S3 plant
should therefore contain primary and some secondary axes, with tertiary axes
rare or absent; an adult model needs more orders and apex mortality.

## Quantitative evidence and its proper use

The table below separates a measured quantity from the modelling role it can
support. “Context” is part of every value.

| Trait or process | Estimate | Population and context | Appropriate AMAPSim use |
|---|---:|---|---|
| species habit | `2–7 m` tall | Flora description of *C. arabica* | broad plausibility only, not a cultivated-tree target ([Kew POWO](https://powo.science.kew.org/taxon/urn%3Alsid%3Aipni.org%3Anames%3A747038-1/general-information)) |
| unpruned Arabica height | commonly `5–8 m`; selected compact cultivars about `3–4 m` | synthesis across coffee types and management | cultivar and pruning envelope, never a young-plant rate ([Rakočević 2025](https://doi.org/10.1016/bs.abr.2024.03.003)) |
| first plagiotropic tier | usually leaf pairs `8–11`; exceptional genotype at `33` | classical seedling observations | distribution or cultivar setting after rank-origin alignment ([Carvalho et al. 1950](https://doi.org/10.1590/S0006-87051950000600001)) |
| primary synchronization | slope `0.871–1.124` in first production year; `0.705–0.956` in sixth/seventh | four density × planting-pattern combinations | output validation of shared rhythms and later axis slowing ([Matsunaga et al. 2016](https://doi.org/10.1186/s40064-016-3762-4)) |
| primary internode length | cultivar means `2.88–3.39 cm` | 16 Arabica genotypes in one high-density experiment | genotype-level distribution support, not the species range ([Rodrigues et al. 2016](https://doi.org/10.4238/gmr.15017724)) |
| primary insertion | young branches reported near `42–44°` from the trunk and become closer to horizontal with age and load | values synthesized in a 3-D coffee study | age- and load-dependent branch frame; do not force one angle on every tier ([Rakocevic and Androcioli-Filho 2010](https://coffeescience.ufla.br/index.php/Coffeescience/article/view/117)) |
| reconstructed insertion envelope | `80°` at the crown base to `35°` at the top, relative to trunk | authored ten-level rule for adult virtual plants | useful hypothesis and visual envelope, not a measured universal gradient (same source) |
| mature leaf blade | `7–18 × 3–7.5 cm`; `7–10` lateral vein pairs | taxonomic description; elliptic to oblong-elliptic, acuminate, sometimes undulate | geometry bounds and mesh morphology ([Kew POWO](https://powo.science.kew.org/taxon/urn%3Alsid%3Aipni.org%3Anames%3A747038-1/general-information)) |
| Rubi leaf-area allometry | `LA = 0.4616l + 0.3067l²`, `R² = 0.994` | measured leaf length `l` and area in cm for Rubi | deterministic area check conditional on sampled length ([Pérez-Molina 2018](https://locus.ufv.br/items/9c4f580d-c97a-4839-8cc3-85dba4d4d156)) |
| active-season phyllochron | about `315 °Cd leaf⁻¹` on first/second-order axes and `660 °Cd leaf⁻¹` on fourth/fifth-order axes | adult trees followed every 15–30 days for one year at two Brazilian sites | order- and season-conditioned emission rhythm ([Rakocevic and Matsunaga 2018](https://doi.org/10.1093/aob/mcy042)) |
| reduced-season phyllochron | about `30–40%` higher at one site and up to `300%` higher at the other for orders 2–4 | contrasting subtropical climates | environmental modifier; evidence against one universal calendar rhythm (same source) |
| leaf-angle distribution | Beta or ellipsoidal functions fit `1,559` leaves; whole crown mostly plagiophile | 15 2.6-year-old Castillo trees; profiles differed | crown-layer conditional distribution, not iid leaf noise ([Unigarro et al. 2017](https://revistas.unal.edu.co/index.php/agrocol/article/view/60063)) |
| branch extension maximum | about `2.2 mm d⁻¹` | defruited Arabica trees in one cited experiment | contextual upper-rate check only ([DaMatta et al. 2007](https://doi.org/10.1590/S1677-04202007000400014)) |
| root concentration | mainly top `0.30 m`, in a circle about `1.50 m` in diameter | literature synthesis; strongly age-, soil-, density-, and shade-dependent | first root-envelope hypothesis, outside the current example (same source) |

Several rows are not commensurable. For example, the taxonomic leaf range
describes the species, the internode interval contains cultivar means from one
trial, and the phyllochron values describe adult axes in thermal time. They
must not be pooled into one unlabelled “coffee variability” distribution.

For the [thermal time example](@ref rubi-thermal-time), count one metamer
per opposite leaf pair. [Rakočević and Matsunaga (2018)](https://doi.org/10.1093/aob/mcy042)
estimated the phyllochron from the rate of metamer appearance, using a
10.2 °C base. Keep that base with their estimates when comparing models.

### The Rubi time series used by this tutorial

The most coherent dataset for the current example is Pérez-Molina's field
experiment. Five-month-old seedlings of Rubi MG1192 and IAPAR 59 were planted
in December 2007 at `3.0 × 0.7 m` in full sun. Whole plants were destructively
sampled at six dates. S1 precedes treatment separation. S2–S6 give the
means for irrigated Rubi plants. Each harvest sampled a different set of
trees.

| Sampling | Days after planting | Trunk metamers | Primary axes | Primary metamers | Secondary axes | Secondary metamers | Reported leaf count | Leaf area |
|---|---:|---:|---:|---:|---:|---:|---:|---:|
| S1 | 156 | 12.9 | 8.5 | 27.3 | 0 | 0 | 64.8 | 0.22 m² |
| S2 | 262 | 16.6 | 16.1 | 89.2 | 0 | 0 | 187.7 | 0.58 m² |
| S3 | 352 | 22.8 | 27.8 | 242.4 | 16.7 | 53.8 | 638.0 | 1.56 m² |
| S4 | 524 | 30.7 | 45.5 | 630.8 | 63.3 | 298.2 | 1,650.2 | 7.78 m² |
| S5 | 640 | 35.7 | 54.3 | 797.4 | 85.7 | 451.1 | 1,850.3 | 7.44 m² |
| S6 | 800 | 42.0 | 69.9 | 1,248.7 | 103.9 | 753.4 | 2,250.0 | 8.25 m² |

At S3 (`n = 10`), the corresponding SE values were `0.6` trunk
metamers, `0.7` primary axes, `10.1` primary metamers, `3.3` secondary
axes, `5.6` secondary metamers, `34.4` leaf records, and `0.10 m²` leaf area.
These standard errors quantify uncertainty in the treatment means.
The S3 field files record two positions per metamer, including empty
positions. Across the ten trees, [5,385 of 6,380 positions carry a
blade](@ref rubi-leaf-history). Compare the model with 538.5 blades per
tree when assessing how much foliage is present at harvest.

The trajectory is more informative than S3 alone. Secondary branching becomes
substantial around `300 DAP`; leaf area then rises rapidly, but leaf number and
area do not increase monotonically because expansion, shedding, season, and
new branch orders interact. A model matching S3 counts but unable to approach
S1, S2, S4, S5, and S6 under one developmental programme is over-fitted to a
snapshot.

The thesis chapter containing these architectural results is formatted as a
manuscript within the thesis, but no corresponding journal publication was
located in this review. It is cited as a doctoral-thesis dataset, not presented
as a peer-reviewed article. Pérez-Molina did later co-author a relevant field
study showing that irrigation markedly reduced branch mortality in fruiting
trees under mild water deficit
([Almeida et al. 2021](https://doi.org/10.1093/treephys/tpaa116)).

## Geometry required for a realistic coffee tree

### Trunk and branch dimensions

Organ counts are not enough. The same Rubi S3 experiment supplies geometric
and aggregate length targets that expose important errors in a reconstruction:

| Rubi irrigated S3 quantity | Observed mean (SE) | What it constrains |
|---|---:|---|
| plant height | `0.75 (0.023) m` | trunk internode lengths and apical geometry |
| trunk basal area | `4.1 (0.35) cm²` | basal diameter and taper; equivalent circular diameter about `2.29 cm` |
| summed primary-axis length | `7.60 (0.38) m` | primary metamer count × internode length |
| summed secondary-axis length | `1.37 (0.29) m` | secondary occurrence, age, and internode length |
| total ramification length | `8.98 (0.52) m` | whole woody crown |

Diameter should taper within axes and scale with supported distal structure.
A constant cylinder diameter may pass topology tests while producing a young
plant with a visibly wire-like trunk. Branch curvature should also vary with
age, position, foliage, and fruit load. The ten-control-point Bézier curves in
[Rakocevic and Androcioli-Filho (2010)](https://coffeescience.ufla.br/index.php/Coffeescience/article/view/117)
demonstrate a useful geometric representation, but the exact control points
were reconstruction choices. A dynamic model should sample or compute
curvature traits, then validate the resulting silhouettes.

### Leaf shape and spatial display

A reusable leaf mesh is appropriate: realism does not require generating a
new topology for every leaf. One normalized mesh can be translated, rotated,
and anisotropically scaled while retaining individual AMAPSim attributes.
Coffee realism does require that the shared mesh represents:

- an elliptic to oblong-elliptic blade with an acuminate tip;
- a visible petiole and midrib frame;
- shallow transverse and longitudinal curvature;
- a sometimes undulate margin; and
- a distinct upper-surface normal so dorsiventral orientation is testable.

Size, pitch, roll, curvature, and maturity may vary, but their variation should
not be independent white noise. In adult trees, leaf phyllochron, expansion,
and lifespan depend on axis order and vertical position
([Rakocevic and Matsunaga 2018](https://doi.org/10.1093/aob/mcy042)). Across
four genotypes and water regimes, leaves on second- to fourth-order axes were
roughly plagiophile, first-order foliage was classified as extremophile, and
planophile distributions occurred in particular lower and newly formed crown
strata. The authors concluded that leaf and branch elevation responded more to
within-crown light and self-shading than to water availability alone
([Rakocevic et al. 2024](https://doi.org/10.1017/S0014479724000036)).

The correct hierarchy is therefore: topological pair identity first, then an
axis- and stratum-conditioned leaf frame, then a smaller organ-level residual.

### Leaf retention, mortality, and empty wood

Coffee is evergreen, not permanently foliated. Older leaves are shed; drought,
hot dry air, branch emergence at an axil, disease, and fruit load alter
retention. In the Rubi experiment, non-irrigated plants lost `41.4%` and
`43.0%` of their leaves after the first and second water stresses,
respectively, whereas irrigated trees also showed seasonal leaf drop. The
thesis states that water-stress leaf lifespan corresponded to “20
phyllochrons” and “28 days”; these two quantities are internally inconsistent,
so this review does **not** convert them into a leaf-lifespan parameter.

An independent controlled experiment gives a more defensible magnitude rather
than a Rubi-specific calibration: high-light *C. arabica* leaves abscised
`394 ± 14` days after full blade expansion, while tagged low-light leaves were
still apparently healthy at `420` days
([Cavatte et al. 2012](https://doi.org/10.1093/jxb/ers027)). This indicates a
leaf life of roughly one year under those conditions, not immediate loss from
every completed growth unit. The example translates that magnitude into
`Truncated(Normal(3.7, 0.45), 3.05, 5.0)` abstract horizons only as an authored
pedagogical law. It is explicitly not a Rubi calendar-time calibration; a
biological distribution must still be conditioned on light, axis order,
season, stress, and genotype.

The PlantGeom Rubi reconstruction illustrates where leaves occur. It
comes from the same research programme. Older wood often carries fewer
leaves, but the reconstruction alone cannot tell us why individual sites
are empty. From the basal to the apical fifth of primary axes, the fractions
of the two potential leaf positions that remain occupied are approximately
`0.27`, `0.36`, `0.49`, `0.76`, and `0.93`. The three basal fifths of the trunk
have no leaves, compared with `0.50` and `0.88` in the two apical fifths.

Realistic adult crowns must contain old, defoliated basal branch segments,
productive zones that move outward, occasional dead apices, and gaps. Fruit is
a strong sink: high load suppresses vegetative extension and increases the
risk of descending branch dieback
([DaMatta et al. 2007](https://doi.org/10.1590/S1677-04202007000400014);
[Almeida et al. 2021](https://doi.org/10.1093/treephys/tpaa116)). A uniformly
green branch from base to tip is appropriate only for a simplified young
vegetative stage.

## Reproductive and management architecture

Inflorescences originate from series buds in the axils of plagiotropic leaves.
The flora description reports `2–20` flowers per axil in `1–3`, exceptionally
up to `15`, fascicles; fruits are generally `1–2 × 0.9–1.1 cm`
([Kew POWO](https://powo.science.kew.org/taxon/urn%3Alsid%3Aipni.org%3Anames%3A747038-1/general-information)).
The Rubi thesis describes series buds that can support flowers over one or two
consecutive years, while later architectural work emphasizes that berry
distribution varies with branching order, vertical stratum, genotype, water
regime, and production year
([Rakočević et al. 2021](https://doi.org/10.1016/j.scienta.2021.109934);
[Rakočević et al. 2023](https://doi.org/10.3390/horticulturae9020215)).

Pruning changes the whole architectural state. Topping releases dormant
orthotropic series buds, replacement stems reiterate the trunk programme, and
old plagiotropic wood is removed or renewed. Flowers, fruits, source–sink
feedback, suckers, and pruning should therefore be added as explicit modules,
not as geometry attached after a vegetative simulation.

## From evidence to an AMAPSim specification

### Separate invariants, stochastic events, responses, and observations

| Evidence type | Coffee example | AMAPSim representation | Validation |
|---|---|---|---|
| structural invariant | orthotropic/plagiotropic identity; paired potential slots; decussate phase | physiological ages, lateral-production identities, bearer links, whorl slots | exact topology assertions |
| chronological rule | sylleptic primary birth; shared primary emission rhythm | event time and common PA2 development law | age gradient and metamer-position relationship |
| stochastic event | missing member of a pair; secondary occurrence; proleptic dormancy; apex death | AMAPSim-owned Bernoulli, count, survival, or waiting-time distributions | multi-seed frequencies and dependencies |
| conditional trait | internode length, branch elevation, leaf size and orientation | distribution conditioned on cultivar, axis order, age, stratum, or environment | marginal and conditional distributions |
| functional response | seasonal rhythm, fruit-load inhibition, drought-related abscission | environment- and state-dependent transition or parameter | time series under contrasted treatments |
| aggregate observation | total axes, metamers, length, leaves, area, height | no direct generator | posterior validation target |

This separation prevents a frequent error: turning every measured aggregate
into a direct parameter. Total primary length, for example, should emerge from
the number, birth date, metamer emission, internode length, and mortality of
primary axes.

### Variability must be owned by AMAPSim

All random realizations used to build the plant should be sampled by AMAPSim
from explicit `Distributions.jl` distributions and stored as plant attributes.
PlantGeom should consume those attributes without calling `rand`. A useful
hierarchy is:

1. **cultivar level:** compactness, first branching rank, base rhythms;
2. **plant level:** vigour and developmental phase shared across organs;
3. **axis level:** emission rhythm, internode scale, curvature, survival;
4. **growth-unit level:** seasonal or resource-dependent modulation;
5. **metamer and organ level:** smaller residual size and orientation effects.

The hierarchy matters. Sampling every leaf length independently from the full
species range would make an implausibly noisy plant. A plant-level vigour draw,
an axis-order effect, an age trajectory, and a narrow residual distribution
can reproduce both coherent individuals and population variability.

The distribution family should follow the variable:

| Variable | Candidate family | Important qualification |
|---|---|---|
| realization of a potential branch slot | `Bernoulli` or coupled categorical state | preserve two slots; allow within-node and neighbouring-node dependence |
| number of organs in a growth unit | `Binomial`, `Poisson`, or overdispersed count law | condition on PA and season; respect hard botanical limits |
| proleptic dormancy | `Geometric` or `NegativeBinomial` | discrete waiting time; zero may mean immediate activation or non-realization depending on the model |
| positive organ dimension | truncated `Normal`, `LogNormal`, or `Gamma` | parameterize from individual-level variance, not SE of a mean |
| bounded probability or scale | `Beta` or transformed distribution | condition on cultivar and developmental state |
| leaf inclination | empirical, `Beta`, or ellipsoidal angular law | condition on crown stratum and axis order |
| survival or abscission | discrete-time hazard or time-to-event distribution | depend on age, fruit load, drought, and disease where represented |
| departure from exact opposition | bounded symmetric angular distribution sampled once per pair | preserve pair identity and its mean phase; store both realized azimuths |

Different distributions should be replaceable at the configuration boundary.
Fixed seeds and named random streams are needed so adding one new trait does
not silently change all existing topology. Correlated biological effects need
an explicit shared latent variable or grouped sampler; reusing a seed is not a
correlation model.

### Parameterization order

A robust species workflow is:

1. define axis identities, metamers, potential lateral slots, and rank origins;
2. implement sylleptic and proleptic chronology without geometry;
3. recover relative time from insertion ranks and readable markers, then
   use dated evidence to fit emission rates and waiting times;
4. fit organ dimensions and taper, keeping cultivar and age effects separate;
5. add branch curvature and leaf frames while preserving topology;
6. fit retention, apex mortality, fruit load, and environmental responses;
7. validate held-out plants and stages with distributions, not one attractive
   seed.

## Reference scenario for the current tutorial

The worked example has a deliberately narrow biological identity:

| Item | Declared scenario |
|---|---|
| species and cultivar | *Coffea arabica* cv. Rubi MG1192 |
| establishment | five-month-old seedlings, planted in full sun at `3.0 × 0.7 m` |
| target population | irrigated treatment, S3, `352 DAP`, `n = 10` |
| represented structure | one orthotropic trunk, sylleptic primaries, proleptic secondaries, leaves |
| excluded processes | calendar and thermal-time calibration, tertiary axes, roots, flowers, berries, pruning, woody-axis mortality, resource limitation |
| calibration check | means over 20 fixed seeds compared with the S3 sample means |

The AMAPSim horizon is an integer developmental horizon, not `352` days. The
current mapping is structural only. Calling the result “Rubi at 352 DAP” would
overstate the calibration; it is better described as “an S3-targeted young
Rubi architecture.”

## Evidence-based review of the current 3-D plant

The current result is a useful **architectural diagram**, but not yet a
field-realistic coffee reconstruction. Its strongest features are the ones
already controlled by topology and chronology:

- the trunk/primary/secondary axis identities are explicit;
- primary branches are born with their supporting trunk metamer;
- basal branches are longer because they contain more growth units;
- opposite pair identity and successive `90°` phase are retained, with one
  bounded shared residual per complete primary pair;
- secondary axes are proleptic and their dormancy is sampled by AMAPSim;
- one leaf mesh is reused efficiently, with AMAPSim-owned size and orientation
  attributes;
- PA2 and PA3 insertion angles and their post-insertion upward change are
  sampled by AMAPSim from replaceable distributions fitted to the shipped
  Rubi geometry;
- leaf lifespan and abscission are explicit AMAPSim states, not geometry noise;
- the canonical tree has a similar total leaf area to the S3 mean, distributed
  across more blades. Summed secondary length is about `49%` below the S3 mean
  in this realization.

The quantitative geometry audit is less favourable:

| Quantity | Current seed 2026 | Rubi irrigated S3 | Assessment |
|---|---:|---:|---|
| height | `0.965 m` | `0.75 ± 0.023 m` | about `29%` above the S3 mean. The calendar age is still uncertain. |
| trunk basal diameter | `2.30 cm` after supported-leaf-area allometry | about `2.29 cm`, derived from `4.1 ± 0.35 cm²` basal area | realized basal area is `4.15 cm²` |
| summed primary length | about `8.42 m` (`255 × 3.3 cm`) | `7.60 ± 0.38 m` | somewhat high in the canonical seed |
| summed secondary length | about `0.70 m` (`32 × 2.2 cm`) | `1.37 ± 0.29 m` | low in this realization; acceptance uses the fixed ensemble |
| leaf area | about `1.59 m²` | `1.56 ± 0.10 m²` | close in aggregate |

The model can therefore have the right amount of branch and leaf material but
the wrong silhouette. In the revised render:

- at comparison horizon 5, PA2 insertion has a `51.44°` median for seed
  2026, against `50.00°` in the shipped Rubi specimen, and PA3 insertion is
  `60.01°` against `60.00°`;
- at the same horizon, the direction rises after insertion by `7.15°` in
  median on PA2 and `1.77°` on PA3, compared with specimen medians of `6.61°`
  and `1.08°`;
- the axes remain smoother and less mechanically heterogeneous than the
  reference because the current upturn is a distributed angle, not a load-
  dependent solution;
- the trunk now has load-dependent diameter and a base-to-tip gradient, but
  the `0.90 cm` primary-growth diameter still leaves the youngest trunk tip
  thicker than the `0.50 cm` tip of the shipped PlantGeom specimen;
- the young S3 plant remains fully foliated, while sampled lifespan removes
  leaves from old zones during continued growth;
- leaf pitch gives a median elevation of `-11.97°` at horizon 5, compared
  with `-10.67°` in the specimen, but is not yet conditioned on axis order,
  stratum, age, or light;
- torsion, collision response, asymmetric light response, and mechanical load
  remain absent; and
- crown width, branch insertion and upturn, diameter profile, and median leaf
  elevation are now acceptance targets, but full distributions and
  covariances are not.

The revised model now uses the same chronological process beyond S3 instead of
plateauing on the young plant. Comparison with PlantGeom is made at horizon
`5`, when both plants have 40 trunk metamers. AMAPSim has 55 primary axes and
936 primary metamers, compared with 66 and 1,182 in PlantGeom. More
importantly, the median primary length is `56.1 cm` versus `56.0 cm`, and the
maximum is `115.5 cm` versus `119.9 cm`. This is strong evidence that shared
growth-unit size plus chronological accumulation is the right minimal rule.

The remaining differences explain the visual mismatch. AMAPSim has 52
secondary axes and 380 secondary metamers versus 91 and 631; it therefore
lacks inner crown fill. It has 2,598 active leaves versus 2,179, with median
dimensions of `11.45 × 4.80 cm` versus `15.35 × 8.82 cm`. Despite the smaller
leaves, total leaf area reaches `8.53 m²`, about `9.4%` above the specimen's
`7.80 m²`. With `4.0 cm` PA1 internodes, the complete plant reaches
`160.56 cm` versus `160.47 cm` in the reference. Its X/Y crown widths are
`174.18/202.54 cm` versus `168.67/208.21 cm`. Similar outer dimensions can
hide large differences in the distribution of gaps within the crown.

At horizon 5 the simulated trunk measures `4.39 cm` at its base, about
`5.0%` above the PlantGeom value of `4.18 cm`. The largest relative
difference occurs near the tip (`0.91 cm` versus `0.50 cm`). Primary and
secondary branches are also too thick at their bases. Their median diameters
reach `0.85 cm` and `0.55 cm`, respectively, compared with `0.67 cm` and
`0.39 cm` in the specimen.

Horizon `8` is now a continuation test rather than a visual target. The same
seed reaches 64 trunk metamers, 91 primaries, 200 developed secondaries, and 5,207 woody
metamers; no PA1, PA2, or PA3 apex is ended. Horizon `9` increases all three
axis systems again. These totals are not adult calibration targets: they prove
that the earlier stop was operational, while exposing the need for future
biological meristem-longevity and growth-response rules.

### Small deviations from exact opposite pairs

Opposite-decussate organization should remain the invariant, but a rendered
plant need not use a mathematically exact `180°` separation for every realized
pair. The smallest useful stochastic extension preserves the centre of the
pair. For pair phase `φ`, draw one AMAPSim-owned residual
`δ ∼ Uniform(-5°, 5°)` and assign

```math
\alpha_1=\phi-90°-\delta/2, \qquad
\alpha_2=\phi+90°+\delta/2.
```

The realized separation is then `180° + δ`, without independently rotating
both members or shifting the pair as a whole. `δ` and the two realized
azimuths are persisted on the MTG; PlantGeom only consumes them. The
`±5°` bound is an authored naturalism tolerance, not a variance estimated from
the shipped reconstruction, whose opposite pairs are essentially exact.

### Insertion angle is not branch posture

The current audit does not justify a direct rule that lowers a branch merely
because it is old. Direct measurements of the shipped OPF transformations do,
however, distinguish initial insertion from a later change in direction. The
primary axes have a `50.0°` median insertion and gain `6.6°` of elevation from
their first to distal metamer; the corresponding secondary medians are
`60.0°` and `1.1°`. The example therefore samples these two quantities
separately and distributes a small positive reorientation after attachment.

This is a minimal specimen-informed tropic proxy, not true heliotropism: the
example has no incident-light direction. A later biomechanical model should
still compute the posture that follows from branch length, diameter and taper,
material properties, gravity, and foliage and fruit loads. The upward proxy
can then be replaced by a light-response model, while mechanical sag must not
be encoded a second time as an age-to-droop curve.

### Implemented minimal improvements and remaining priorities

The first revision deliberately adds seven reusable mechanisms:

1. **Continued chronological growth.** The trunk remains one growth unit with
   a shared emission rhythm and a larger metamer capacity; branch differences
   still emerge from birth time and common PA-specific rhythms.
2. **One leaf-lifespan process.** A replaceable `Distributions.jl` law is
   sampled by AMAPSim. Expired organs remain in topology and provenance, while
   geometry omits them.
3. **Grouped pair residuals.** One replaceable distribution is sampled per
   complete primary pair and applied symmetrically around its centre.
4. **A measured specimen comparison.** Counts, axis lengths, leaf dimensions,
   area, and bounding dimensions are extracted from the shipped OPF instead of
   copied into an untraceable visual judgement.
5. **Irreversible pipe-model radial growth.** Each woody internode accumulates
   historically supported leaf area through the topology. Its cross-sectional
   area is `A = A0 + k L^p`; AMAPSim stores the primary diameter, supported
   demand, realized area, and realized diameter before PlantGeom reconstruction.
6. **Separate axis insertion and upturn.** Replaceable PA2 and PA3
   `Distributions.jl` laws are sampled by AMAPSim and persisted before the
   geometry adapter distributes the stored upturn over the axis.
7. **Specimen-informed leaf pitch.** A replaceable AMAPSim distribution gives
   the foliage a slightly drooping median without changing the shared mesh.

The next evidence-driven priorities are:

1. **Calibrate distal diameter and resolve the S3 age mapping.** The
   horizon-5 plant reaches `160.56 cm`, within `0.1%` of the specimen.
   Keep the PA1 internode law and the supported-load allometry while
   calibrating the primary-growth tip diameter. The horizon-3 plant is
   about `29%` taller than the S3 mean. Resolve its calendar age before
   adjusting the PA1 length law across stages.
2. **Calibrate leaf size and survival jointly.** The comparison needs fewer
   but substantially broader and longer leaves. Preserve opposite pairs, then
   condition size, lifespan, inclination, and petiole torsion on PA, organ age,
   and crown stratum through replaceable AMAPSim distributions.
3. **Recover later secondary fill.** Keep the S3 probability calibration, but
   test an ontogenetic activation or dormancy response after S3 rather than
   increasing one constant probability for every stage.
4. **Couple mechanics for posture.** Supply insertion angle, tapered geometry,
   material properties, and leaf and fruit loads; let the mechanical model
   produce sag and curvature rather than adding an age-dependent droop law.
5. **Validate variability.** Compare multiple simulated plants with observed
   means, variances, covariances, and vertical profiles. The present thesis SE
   supports uncertainty on means, not calibration of within-plant noise.

Only then should flowers, berries, fruit-load feedback, suckers, and pruning
operate on the corrected vegetative architecture.

## Minimum validation dataset for a credible coffee reconstruction

Start with a [retrospective reading](read-coffee.md) of intact axes. A single
visit may reveal the order of growth units and branch relays. Record which
events were observed directly, inferred from marks or left unresolved.
For each plant, collect the variables relevant to the prediction.

- trunk height, basal diameter, and diameter along height;
- trunk metamer count and the rank origin used;
- potential and realized primary slots at each trunk metamer;
- attachment rank, best available age estimate, metamer count, total length,
  apical state, insertion angle and curvature of each primary axis,
- the same variables for higher-order axes, plus dormancy or first-observation
  interval;
- leaf presence, length, width, area, inclination, azimuth, and bearer rank;
- flowers and berries per node where reproductive architecture is modelled;
- cultivar, plant age, phenological stage, spacing, pruning history, water
  treatment, fruit load, and crown stratum; and
- dated markers, repeated observations or independent destructive samples
  across stages when validating rates or change over calendar time.

Validation should then proceed at four scales:

1. **event and topology:** bearer identities, paired slots, axis fates;
2. **axis:** age–metamer and age–length relationships, curvature, survival;
3. **plant:** height, crown dimensions, total woody length, leaf number and
   area;
4. **population:** distributions and covariance among traits over seeds,
   genotypes, stages, and treatments.

Orthographic front, side, and top renders remain valuable, but they diagnose
geometry rather than replace measurement.

## Known gaps

The evidence base remains incomplete for several parameters that strongly
affect visual realism:

- joint distributions of branch insertion, curvature, diameter, age, and load;
- diameter taper along trunk and each branching order in young Arabica;
- leaf azimuth, inclination, petiole angle, and blade curvature measured on the
  same mapped plant;
- covariance and spatial autocorrelation of leaf size and retention;
- cultivar-specific proleptic dormancy distributions expressed in explicit
  time or thermal time;
- dynamic coupling among local light, branch elevation, and leaf
  reorientation; and
- longitudinal datasets that combine topology, geometry, mortality, flowers,
  berries, and management.

These gaps should remain visible as authored or tuned parameters. A realistic
render is not evidence that an unmeasured process has been calibrated.

## Principal sources

- [Rakočević (2025), *Coffee plant architecture*](https://doi.org/10.1016/bs.abr.2024.03.003) — recent synthesis and research gaps.
- [Carvalho, Krug, and Mendes (1950), branch dimorphism in *C. arabica*](https://doi.org/10.1590/S0006-87051950000600001) — axis identity, bud fate, and first primary tiers.
- [DaMatta et al. (2007), ecophysiology of coffee growth and production](https://doi.org/10.1590/S1677-04202007000400014) — growth seasonality, roots, fruit-load feedback, and dieback.
- [Rakocevic and Androcioli-Filho (2010), lessons from a 3-D virtual coffee plant](https://coffeescience.ufla.br/index.php/Coffeescience/article/view/117) — branch inclination and curvature hypotheses.
- [Matsunaga et al. (2016), strategies to reconstruct Arabica plant structure](https://doi.org/10.1186/s40064-016-3762-4) — multiscale topology, synchronization, and reconstruction validation.
- [Rakocevic and Matsunaga (2018), leaf growth within adult coffee architecture](https://doi.org/10.1093/aob/mcy042) — order-, position-, season-, water-, and CO₂-dependent leaf dynamics.
- [Pérez-Molina (2018), doctoral thesis and Rubi/IAPAR 59 architectural dataset](https://locus.ufv.br/items/9c4f580d-c97a-4839-8cc3-85dba4d4d156) — the six-stage quantitative reference used here.
- [Snoeck (1993), secondary branching of five Arabica cultivars](https://publications.cirad.fr/une_notice.php?dk=397695) — prolepsis, dormancy, branching probability, and local coupling.
- [Rodrigues et al. (2016), biometry of high-density Arabica genotypes](https://doi.org/10.4238/gmr.15017724) — genotype-level internode and foliage measurements.
- [Unigarro et al. (2017), leaf-angle distributions in Castillo coffee](https://revistas.unal.edu.co/index.php/agrocol/article/view/60063) — measured canopy inclination distributions.
- [Almeida et al. (2021), irrigation, fruiting, branch growth, and mortality](https://doi.org/10.1093/treephys/tpaa116) — source–sink and water effects on branch persistence.
- [Rakočević et al. (2021), growth and berry distributions across four branching orders](https://doi.org/10.1016/j.scienta.2021.109934) — adult vertical and branching-order structure.
- [Rakočević et al. (2023), berry distribution among canopy strata](https://doi.org/10.3390/horticulturae9020215) — genotype and water-regime dependence of reproductive structure.
- [Rakocevic et al. (2024), drought, leaf distribution, and branching](https://doi.org/10.1017/S0014479724000036) — leaf and branch elevation by order and crown stratum.
- [Kew Plants of the World Online, *Coffea arabica*](https://powo.science.kew.org/taxon/urn%3Alsid%3Aipni.org%3Anames%3A747038-1/general-information) — taxonomic habit and organ morphology.
