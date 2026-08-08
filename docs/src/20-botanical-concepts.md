# [Botanical concepts](@id botanical-concepts)

AMAPSim represents plant architecture as the history of growing buds. Each bud
has a vigor state, traditionally called physiological age, that selects the
parameter surfaces used for apical growth, branching, aging, mortality, and
geometry. Physiological age is therefore a model state, not elapsed time and
not the chronological age of the whole plant.

## Physiological age and vigor

The legacy parameter files present physiological ages with one-based labels.
AMAPSim normalizes parameter coordinates and internal reference ages to
zero-based values, while MTG attributes intended for botanical inspection keep
the legacy-facing physiological-age label. Conversion is explicit at the
boundary; model equations do not mix both conventions silently.

[`VigorState`](@ref) stores the current reference age, the candidate age for a
later growth unit, and the remaining residence stock. A transition can retain
the current age or move toward an older reference axis. The model does not
allow spontaneous rejuvenation. Reiteration is recorded separately, because a
reiterated axis can repeat an architectural organization without changing the
meaning of its vigor state.

## Botanical hierarchy

The MTG keeps the following levels explicit:

```text
Scene / Plant / Axis / AnnualShoot / GrowthUnit / GrowthCycle / Zone / TestSite
                                                                    / Internode
                                                                    / Bud
```

- An **axis** is one continuous botanical axis with one active or terminated
  apical bud.
- An **annual shoot** is the current container for growth units. The name is
  inherited from the reference hierarchy and does not by itself assign a
  calendar year.
- A **growth unit** is a flush produced during one growth episode.
- A **growth cycle** is one preformed, or preformed-plus-neoformed, component
  of a growth unit.
- A **zone** distinguishes preformed and neoformed tests.
- A **test site** records every developmental test, including tests that do not
  realize an internode.
- An **internode** is the realized geometric organ for a successful test.
- A **bud** is the stable scheduled process target and is reparented as its
  axis grows.

Keeping unrealized test sites is important: mortality, branching, and geometry
may count test positions rather than only visible internodes.

When parameters initialize a plant, AMAPSim also retains the historical
truncated-node length and diameter on one internal internode marked
`RuntimeScaffold=true`. This node supports process initialization and preserves
parameter provenance, but it is not a developed internode: the legacy seed
contains a branch and bud, and its first `E` element appears only after the
first successful developmental test. Geometry reconstruction, coordinate
tables, geometry manifests, and the OPF geometry requirement therefore omit
the runtime scaffold. The parameter-free teaching constructor instead creates
an ordinary geometric seed internode.

## Apical development

At the start of a growth unit, AMAPSim selects the number of cycles, the
preformed test counts, and whether a neoformed zone is possible. Each due
apical event then advances one test outcome. A test may realize an internode,
remain unrealized, end its cycle without creating a site in the source-defined
neoformed entry case, or kill the bud through the survival law.

Growth-unit completion advances vigor and checks the configured growth-unit
and maximum-physiological-age limits. A dead or normally ended axis no longer
schedules apical growth; it enters the natural-pruning process on the same
private event queue.

## Lateral production

Lateral productions are parameterized independently and can activate several
source modes:

- **immediate** branches are tested as bearer internodes are realized;
- **delayed** branches are scanned over a completed growth unit;
- **cycle-delayed** branches are scanned at internal cycle boundaries;
- **traumatic** branches are evaluated after bearer death;
- **reiterative** behavior is represented through the child physiological age,
  nature, order, and persisted reiteration order.

Markov modes retain only the current categorical state. Semi-Markov modes also
retain a residence stock. Branch occurrence, the number of axillary positions,
child vigor, and initial rhythm are separate draws, which is why AMAPSim keeps
an explicit RNG and draw order per plant.

## Natural pruning

After death or normal completion, the first realized growth unit's reference
age selects the pruning lags and coefficient. Total pruning removes the whole
axis after the applicable lag. Progressive pruning visits the axis at unit
clock intervals: the coefficient's fractional part is the probability of
switching to total pruning; otherwise the terminal growth unit and every branch
borne within it are removed. Once no realized growth unit remains, the whole
axis is removed without another random draw.

Pruning removes the PlantSimEngine runtime objects, queued descendant events,
bud states, and MTG subtree together. These events use AMAPSim's legacy virtual
developmental coordinate; that coordinate is not a calendar, thermal-time,
physiological-age, or calibrated phenological unit.

## Topology and geometry remain separate

Botanical development first creates and annotates the MTG. PlantGeom then
reconstructs procedural internode geometry from length, diameter, phyllotaxy,
insertion, and supported sympodial attributes. This separation lets structural
simulation, validation, and MTG output remain available without Makie or a mesh
backend.
