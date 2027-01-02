# Part 2.1 — From coffee botany to AMAPSim parameters

The coffee example is intentionally small enough that every modelling choice
can remain visible. The preceding
[coffee architecture review](50-coffee-architecture-review.md) is the
biological evidence base; this page documents which parts were retained in the
current narrow scenario. Its complete input is
[`coffee_demo.fpa`](https://github.com/VEZY/AMAPSim.jl/blob/main/examples/coffee/input/coffee_demo.fpa),
and its machine-readable evidence ledger is
[`parameter_provenance.toml`](https://github.com/VEZY/AMAPSim.jl/blob/main/examples/coffee/input/parameter_provenance.toml).

This is the first implementation step in the [coffee tutorial
path](49-coffee-tutorial.md): each retained observation is assigned to an
AMAPSim entity, event, parameter, distribution, developmental-program
declaration, or explicit import mapping.

![Observation to AMAPSim geometry workflow](coffee-assets/coffee-observation-to-geometry.svg)

## Botanical programme retained

Coffee follows Roux's architectural model: an orthotropic trunk bears
plagiotropic axes with a clear axis dimorphism. A trunk node may bear two
sylleptic primary branches, and opposite-decussate organization rotates
successive pairs at right angles. These traits and the use of metamers in 3-D
coffee reconstruction are described by
[Matsunaga et al. (2016)](https://pmc.ncbi.nlm.nih.gov/articles/PMC5138180/).

The quantitative target comes from
[Pérez-Molina's 2018 doctoral thesis](https://locus.ufv.br/server/api/core/bitstreams/be1cdf4c-2e3c-433c-9aae-e91ee0bbc71c/content).
For irrigated Rubi plants at sampling stage S3 (352 days after planting,
`n = 10`), the reported means were 22.8 main-stem metamers, 27.8 primary axes
with 242.4 metamers, 16.7 secondary axes with 53.8 metamers, 638 leaf
positions and `1.56 m²` of leaf area. The S3 field files show that an
average of [538.5 positions carried a blade](@ref rubi-leaf-history).
Use this count when checking leaf retention. The standard errors in the
thesis describe uncertainty in the means. Sampling individual organs
requires a separate estimate of variation.

The example retains six observations:

- one continuously growing orthotropic trunk;
- opposite pairs of immediate plagiotropic primary branches;
- a `90°` sequence between successive pairs;
- sparse proleptic secondary branches on lignified primary metamers;
- simple opposite leaves justified by one-organ immediate productions and
  emitted as native `Leaf` nodes by their ordinary developmental events; and
- an ontogenetic primary-branch gradient: older basal axes have completed more
  growth units than younger apical axes.

Why are the lower primaries longer? In this example the branch starts
when the trunk produces metamer `i` (**syllepsis**). The first metamer
on the branch appears one PA2 interval later.

```math
t_{birth,i}=t_{emit,i}, \qquad
t_{\mathrm{first\ metamer},i}=t_{birth,i}+\Delta t_{B1}.
```

All PA2 axes share the same interval between metamer emissions (`Δt_B1`)
and the same internode dimensions. With three successful tests per growth
unit and no pause, a full unit takes three intervals. See the [counting
rule](50-coffee-architecture-review.md) for partially extended units.
The thesis polynomial checks the resulting profile across insertion ranks.

The [**phyllochron**](https://doi.org/10.1093/aob/mcy042) is the interval
between successive leaves becoming visible on a shoot. For coffee, record
each new pair as one event. To measure the **plastochron**, observe when
the apex initiates successive leaves, before they emerge. [Dauzat et al.
(2013, Fig. 2)](https://www.alice.cnptia.embrapa.br/alice/bitstream/doc/979008/1/buildingfoundations.pdf#page=2)
observed similar rates of metamer production in young primary branches
and the trunk. The model uses slightly different intervals for the two.

The first side-shoot candidate at trunk rank 7 is a transparent tuned boundary,
not a measurement extracted from the thesis. Branch inclination remains within
the coffee reconstruction envelope described by
[Rakocevic and Androcioli-Filho (2010)](https://coffeescience.ufla.br/index.php/Coffeescience/article/download/117/pdf/1339).

Mature coffee leaves are elliptic to elliptic-oblong and acuminate. The
example's `12 × 5 cm` blade lies within the ranges given by
[Kew Plants of the World Online](https://powo.science.kew.org/taxon/urn%3Alsid%3Aipni.org%3Anames%3A747038-1/general-information)
and [World Flora Online](https://www.worldfloraonline.org/taxon/wfo-0000910097).
The `3.3 cm` PA2 internode is inside the genotype-specific range reported by
[Rodrigues et al. (2016)](https://pubmed.ncbi.nlm.nih.gov/26909972/); it is not
treated as a universal coffee constant.
At horizon 5 the 40 PA1 internodes of `4.0 cm` give a `160.0 cm` trunk.
Include the foliage and the simulated plant reaches `160.56 cm`, compared
with `160.47 cm` for the shipped PlantGeom Rubi specimen.

## Axis and lateral-production mapping

| Observation | AMAPSim field or structure | Example value | Evidence class |
|---|---|---:|---|
| orthotropic main axis | initial PA and PA1 insertion | PA1, `0°` | derived |
| repeatable primary growth | maximum growth units and tests by PA | PA2/PA3: operational bound `64`, `3` metamers per unit | non-limiting implementation bound |
| opposite primary branches | nature-0 lateral count, probability, and phase | 2 slots, `0.78`, `180° ± 5°` | observed + tuned + authored residual |
| primary metamer gradient | common PA1/PA2 rhythms plus finite horizon | `mu(x)=-1+1.2x-0.01x²`, validation only | observed relationship |
| first primary tier | branch production start | rank `7` | tuned |
| primary-production capacity | branch production end | rank `160` | non-limiting 20-horizon bound |
| successive tiers | lateral phyllotaxy | `90°` | observed |
| PA2 initial insertion | bearer-relative AMAPSim attribute distribution | `Truncated(Normal(48°, 7.5°), 45°, 75°)` | shipped-specimen transforms |
| PA3 initial insertion | bearer-relative AMAPSim attribute distribution | `Truncated(Normal(60°, 3°), 52°, 68°)` | shipped-specimen transforms |
| post-insertion upturn | total angle sampled by PA, then distributed along the axis | PA2 around `7°`; PA3 around `1.5°` | specimen-informed proxy |
| proleptic secondary axes | delayed nature-0 lateral on PA2 | PA3, probability `0.13`, positions 2–3 per completed unit | observed pathway + tuned frequency |
| secondary dormancy | PA3 initial test-dormancy law | `NegativeBinomial(2, 0.65)` | observed family + tuned parameters |
| simple leaf organ | explicit product symbol on the validated third lateral program | raw FPA default `:Internode`; effective coffee mapping `organ_symbol=:Leaf` | implementation-derived mapping backed by the reviewed profile |
| opposite foliage | leaf count and phase | 2 slots, `180°` | observed + derived |
| incomplete foliage | leaf realization probability | `0.98` | authored |
| leaf longevity | explicit Leaf-lifespan trait and state | `Truncated(Normal(3.7, 0.45), 3.05, 5.0)` horizons | observed persistence + authored time mapping |
| woody radial growth | distal historical leaf-area demand | `A=A0+2.40004 L^0.82505` | derived two-point allometry |

![Principal finite targets by physiological age](coffee-assets/coffee-parameter-curves.svg)

The chart shows the settings in the FPA file. The coffee profile then
samples PA2 and PA3 insertion angles from the distributions above. A
`50°` setting in the chart can therefore give a `51.44°` median PA2
insertion in the horizon-5 rendering.

The third program retains its raw nature-2 and PA4 fields as import and
developmental provenance. Before simulation, `coffee_parameters` maps only its
declared product symbol to `:Leaf`; the source hash and all timing, probability,
growth, and topology parameters remain unchanged. Its configured `13 cm` is
interpreted as the native Leaf's complete length: a `12 cm` blade plus a `1 cm`
petiole region inside the shared mesh. Its configured width becomes blade width
rather than woody diameter. The realized Leaf owns those dimensions and its
lifecycle state directly.

`organ_symbol` declares botanical identity only. It does not choose the leaf
prototype, lifespan, physiology, pair arrangement, number of products, or any
geometry law. Those remain explicit and independently replaceable parts of the
coffee example.

## Evidence classes

The provenance sidecar assigns each retained non-neutral value one of these
roles:

- `observed`: reported for coffee by a cited source;
- `derived`: computed from an observation or explicit botanical rule;
- `authored`: a transparent choice needed to complete the example;
- `implementation-derived`: required by the version-2 state-machine mapping;
- `tuned`: selected against the declared structural and visual envelope.

No entry is classified as a calendar-time or physiological calibration. The S3
means constrain structure, while leaf expansion remains an example-owned
maturity scale because expansion and retention depend on crown position and
environment; see
[Rakocevic and Matsunaga (2018)](https://pmc.ncbi.nlm.nih.gov/articles/PMC6025198/).

The `3.3 cm` PA2 internode target and at-most-three-metamers-per-unit law are shared
across primary growth units. Basal branches become longer because they are born
earlier and complete more growth units before the requested horizon—not because
their growth units or internodes are stretched. In the canonical realization,
basal primaries have six growth units and 18 metamers, while the youngest
primary tier has been initiated but has not yet emitted a metamer. Against the
thesis equation, the per-axis metamer profile has an RMSE of about `0.63`
metamer.

The values `160` for PA1 test capacity and primary-production end, and `64`
for PA2/PA3 maximum growth-unit count, are explicit operational bounds. They
prevent the example from stopping within its documented 20-horizon domain;
they are not estimates of coffee meristem longevity or mature branch size.
The horizon-8 audit checks that no structural apex has reached those bounds.

Secondary branches have two delays. A bearer metamer must exist before its
axillary site can be eligible, and the version-2 delayed pathway scans that
site when its primary growth unit completes. The resulting PA3 bud then draws
an additional proleptic delay `D` inside AMAPSim. With `Δt_B2` denoting the
common PA3 metamer interval, the first secondary metamer is emitted at

```math
t_{first\ metamer,B2}=t_{eligible}+(1+D)\Delta t_{B2},
\qquad D\sim\operatorname{NegativeBinomial}(2,0.65).
```

The leading interval is the ordinary time to the first PA3 metamer; `D` is the
additional sampled dormancy. The distribution family follows
[Snoeck's coffee branching formulation](https://publications.cirad.fr/une_notice.php?dk=397695),
while its two illustrative parameters are tuned against
the Rubi S3 secondary-axis and metamer totals rather than claimed as measured
Rubi dormancy parameters.

## Secondary growth from supported foliage

The FPA diameters (`0.90`, `0.45`, and `0.28 cm` for PA1–PA3) are primary-
growth diameters, not fixed final cylinders. Before geometry reconstruction,
the example calls the generic AMAPSim pipe-model kernel:

```julia
AMAPSim.apply_pipe_model!(
    result;
    demand_attribute=:EstimatedLeafAreaCm2,
    demand_scale=1e-4,
    area_coefficient=2.400041799384522,
    demand_exponent=0.8250499944422907,
    woody_physiological_ages=(1, 2, 3),
    include_inactive_demand=true,
    irreversible=true,
)
```

For every woody internode, AMAPSim traverses bearer relationships and sums the
historical leaf area `L` that it supports. It then computes

```math
A=A_0+kL^p, \qquad d=\sqrt{4A/\pi}.
```

`A0` comes from the FPA primary diameter, `L` is converted from `cm²` to `m²`,
and `A` remains in `cm²`. Abscised leaves are included because their former
support contributed to irreversible wood formation; their geometry remains
absent. The two fitted constants reproduce the thesis S3 mean trunk basal area
and the basal diameter of the shipped PlantGeom Rubi specimen at their
respective leaf areas. This is a two-point working allometry, not a measured
coffee pipe-model exponent.

How well does that stem equation transfer to a primary branch?
[Compare the two-point fit with branch measurements](@ref rubi-calibration)
and see why the initial diameter matters most on short shoots.

The kernel is deterministic. If supported demand or coefficients should vary
between plants, realize those values first with AMAPSim's ordinary
`AttributeDistribution` or `GroupedAttributeDistribution` interface and a
`Distributions.jl` law; PlantGeom still only consumes stored diameters.

## Complete positional file, named ledger

The `.fpa` format remains positional so the importer can interpret the
historical version-2 contract. The sidecar supplies stable names, units,
meanings, and source IDs. Read the full file and retain its provenance with:

```julia
using AMAPSim

parameters = read_parameters("input/coffee_demo.fpa")
parameters.source.sha256
coffee_template = import_fpa(parameters; id=:coffee_demo)
```

FPA remains import-only. New editable and shareable definitions use the native
TOML format; no FPA output compatibility with RAP or historical AMAPSim is
promised.

## Replace distributions without rewriting the species model

The coffee driver exposes stochastic laws as configuration. Ordinary
`Distributions.jl` objects are passed to AMAPSim; the geometry layer never
draws them:

```julia
using Distributions: LogNormal, Normal, truncated

leaf_rules = coffee_leaf_trait_distributions(
    mature_length_scale=LogNormal(-0.08, 0.05),
    lifespan=truncated(Normal(4.0, 0.5), 3.0, 5.5),
)
pair_rules = coffee_primary_pair_distributions(
    opposition_residual=truncated(
        Normal(0, deg2rad(2)),
        deg2rad(-5),
        deg2rad(5),
    ),
)

snapshot = grow_coffee(
    8;
    leaf_trait_distributions=leaf_rules,
    primary_pair_distributions=pair_rules,
)
```

`AttributeDistribution` preserves the historical draw order by drawing once
per validated foliar-program axis. The example projects the realized traits to
the corresponding Leaf, which already exists as the event's native product,
without drawing again or changing topology.
`GroupedAttributeDistribution` draws one value per bearer-metamer group and
can transform it into several correlated attributes. The coffee pair rule uses
that one draw to preserve the pair centre and return both realized azimuths.
Named substreams keep botanical events, leaf traits, and pair residuals
reproducible and separate.

## Neutralized processes and scope

The file populates every version-2 record. It activates initial dormancy only
for PA3 secondary buds and deliberately neutralizes PA1, PA2, and PA4 dormancy,
dormancy aging, neoformation, polycyclism within growth units, nondifferentiation,
sympody, cycle-delayed and traumatic branching, pruning, and mortality. Normal
delayed type-1 branching remains active for proleptic PA3 axes. These are not
hidden defaults: the sidecar lists the neutral families and why they are
outside the short vegetative lesson.

Here “mortality” means woody-axis mortality. The foliar program's independent
Leaf-lifespan rule is active: AMAPSim samples it for the realized product,
updates `OrganState` from birth time and lifespan, retains abscised Leaves in
the MTG, and excludes them from the default geometry view. The `:Leaf` symbol
does not activate that lifecycle rule implicitly.

The example still omits tertiary plagiotropic branching, flowers, berries,
pruning, resource limitation, and yield. Adding any of them should be a new
model layer, not an unlabelled visual tweak. The evidence review still
identifies finer diameter-profile calibration, conditional leaf-angle
distributions, reproductive organs, and mechanical posture as priorities for
a field-realistic reconstruction. Long-term structural growth, irreversible
radial allometry, a first leaf-lifespan process, specimen-informed insertion,
and a small upward tropic proxy are now present. Branch age determines how
much structure and load can accumulate; it should not directly prescribe
downward sag when a biomechanical model will compute that posture.

## Controlled variants

Make a copy of the example directory before changing the positional input,
then update the copied provenance ledger with the reason for each change.

| Parameter to vary | Expected architectural effect | What must remain checked |
|---|---|---|
| primary-branch probability | frequency of complete, single, or absent pairs | two eligible slots and correct pair identity |
| pair opposition residual | separation near `180°`, for example within `±5°` | one grouped AMAPSim draw per pair, preserved pair centre, stored azimuths |
| PA2/PA3 insertion distributions | more upright or flatter crown | bearer-relative angle, PA identity, and named AMAPSim stream |
| PA2/PA3 upturn distributions | progressive upward curvature after attachment | first internode unchanged, stored total and per-internode increments, no claim of light-driven heliotropism |
| PA2 growth-unit rhythm or limit | number of completed units and crown taper | invariant three-metamers-per-unit and internode-length laws |
| PA2 internode length | length contributed by each metamer | published range or explicit authored status |
| PA3 delayed probability, rhythm, or dormancy law | secondary-axis count, activation time, and metamer total | proleptic pathway, PA2 bearer identity, and developed-versus-initiated counts |
| foliar-program length and width distributions (imported from PA4 fields) | leaf size and total area | AMAPSim attribute realization, direct Leaf ownership, and shared reference-mesh identity |
| foliar-program pitch and roll distributions | drooping or erect foliage and blade torsion | stored AMAPSim draws, dorsiventral upper surface, and leaf-elevation validation |
| explicit Leaf lifespan distribution | empty old wood and foliage concentrated toward active tips | birth time, explicit abscised state, and no lifecycle inference or random sampling in PlantGeom |
| pipe-model coefficient or exponent | trunk and branch diameter for a given supported leaf area | units, irreversibility, primary diameter, and basal-area validation |

Changing these values changes the realized plant while leaving the same
observation-to-parameter workflow. It does not convert the example into a
calibrated cultivar.
