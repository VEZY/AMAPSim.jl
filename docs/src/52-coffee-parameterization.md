# From coffee botany to AMAPSim parameters

The coffee example is intentionally small enough that every modelling choice
can remain visible. Its complete input is
[`coffee_demo.fpa`](https://github.com/VEZY/AMAPSim.jl/blob/main/examples/coffee/input/coffee_demo.fpa),
and its machine-readable evidence ledger is
[`parameter_provenance.toml`](https://github.com/VEZY/AMAPSim.jl/blob/main/examples/coffee/input/parameter_provenance.toml).

![Observation to AMAPSim geometry workflow](coffee-assets/coffee-observation-to-geometry.svg)

## Botanical programme retained

Coffee follows Roux's architectural model: an orthotropic trunk bears
plagiotropic axes with a clear axis dimorphism. A trunk node may bear two
sylleptic primary branches, and opposite-decussate organization rotates
successive pairs at right angles. These traits and the use of metamers in 3-D
coffee reconstruction are described by
[Matsunaga et al. (2016)](https://pmc.ncbi.nlm.nih.gov/articles/PMC5138180/).

The example retains four observations:

- one continuously growing orthotropic trunk;
- opposite pairs of immediate plagiotropic primary branches;
- a `90°` sequence between successive pairs; and
- simple opposite leaves represented as one-organ immediate axes.

The first side-shoot candidate is trunk rank 7, the midpoint of the reported
juvenile range used in the
[PROSEA coffee account](https://prosea.prota4u.org/view.aspx?id=91). Branch
inclination remains within the coffee reconstruction envelope described by
[Rakocevic and Androcioli-Filho (2010)](https://coffeescience.ufla.br/index.php/Coffeescience/article/download/117/pdf/1339).

Mature coffee leaves are elliptic to elliptic-oblong and acuminate. The
example's `12 × 5 cm` blade lies within the ranges given by
[Kew Plants of the World Online](https://powo.science.kew.org/taxon/urn%3Alsid%3Aipni.org%3Anames%3A747038-1/general-information)
and [World Flora Online](https://www.worldfloraonline.org/taxon/wfo-0000910097).
The `3.3 cm` PA2 internode is inside the genotype-specific range reported by
[Rodrigues et al. (2016)](https://pubmed.ncbi.nlm.nih.gov/26909972/); it is not
treated as a universal coffee constant.

## Axis and lateral-production mapping

| Observation | AMAPSim field or structure | Example value | Evidence class |
|---|---|---:|---|
| orthotropic main axis | initial PA and PA1 insertion | PA1, `0°` | derived |
| finite primary axis | maximum tests by PA | PA2: `12` | tuned |
| opposite primary branches | nature-0 lateral count and phase | 2 slots, `180°` | observed + derived |
| first primary tier | branch production start | rank `7` | derived |
| successive tiers | lateral phyllotaxy | `90°` | observed |
| simple leaf organ | nature-2 lateral path | PA3, one test | implementation-derived |
| opposite foliage | leaf count and phase | 2 slots, `180°` | observed + derived |
| incomplete foliage | leaf realization probability | `0.98` | authored |

![Principal finite targets by physiological age](coffee-assets/coffee-parameter-curves.svg)

PA3's configured `13 cm` is the complete one-organ leaf length: a `12 cm`
blade plus a `1 cm` petiole region inside the shared mesh. PA3's configured
width is interpreted as blade width rather than woody diameter.

## Evidence classes

The provenance sidecar assigns each retained non-neutral value one of these
roles:

- `observed`: reported for coffee by a cited source;
- `derived`: computed from an observation or explicit botanical rule;
- `authored`: a transparent choice needed to complete the example;
- `implementation-derived`: required by the version-2 state-machine mapping;
- `tuned`: selected against the declared structural and visual envelope.

No entry is classified as `calibrated`. Leaf expansion in particular is an
example-owned maturity scale, because expansion and retention depend on crown
position and environment; see
[Rakocevic and Matsunaga (2018)](https://pmc.ncbi.nlm.nih.gov/articles/PMC6025198/).

## Complete positional file, named ledger

The `.fpa` format remains positional so it can preserve the historical
version-2 contract. The sidecar supplies stable names, units, meanings, and
source IDs. Read and canonicalize the full file with:

```julia
using AMAPSim

parameters = read_parameters("input/coffee_demo.fpa")
buffer = IOBuffer()
write_parameters(buffer, parameters)
canonical = read_parameters(IOBuffer(String(take!(buffer))); source="coffee-canonical.fpa")
```

The example test checks that initialization and lateral-production identities
survive this round trip.

## Neutralized processes and scope

The file populates every version-2 record, but deliberately neutralizes
dormancy, neoformation, additional growth cycles, nondifferentiation,
sympody, delayed and traumatic branching, pruning, and mortality. These are
not hidden defaults: the sidecar lists the neutral families and why they are
outside the short vegetative lesson.

The first version also omits secondary plagiotropic branching, flowers,
berries, pruning, resource limitation, and yield. Adding any of them should be
a new model layer, not an unlabelled visual tweak.

## Controlled variants

Make a copy of the example directory before changing the positional input,
then update the copied provenance ledger with the reason for each change.

| Parameter to vary | Expected architectural effect | What must remain checked |
|---|---|---|
| branch probability below `1.0` | missing or single primary branches | two eligible slots and correct pair identity |
| PA2 insertion angle | more upright or flatter crown | AMAPSim angle convention and branch attachment |
| PA2 internode length | crown diameter | published range or explicit authored status |
| PA3 length and width | leaf size and total area | shared reference-mesh identity |

Changing these values changes the realized plant while leaving the same
observation-to-parameter workflow. It does not convert the example into a
calibrated cultivar.
