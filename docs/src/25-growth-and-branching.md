# [How plants extend and branch](@id growth-and-branching)

A plant enlarges its architecture through two elementary processes:
**extension**, which adds new shoot units along an axis, and **branching**,
which activates additional meristems and creates new axes. The observed crown
results from the timing, position, and fate of these processes.

## Extension creates a sequence

Shoot **primary growth** originates near an apical meristem. It initiates new
metamers and elongates their internodes. **Secondary growth**, produced mainly
by lateral meristems such as the vascular cambium, increases stem diameter.
AMAPSim currently focuses on the primary architectural sequence and describes
internode diameters geometrically; it is not a mechanistic cambial-growth
model.

The **plastochron** is the interval between the initiation of successive
leaf primordia at a growing tip. The **phyllochron** measures the time
between successive visible leaf appearances. Keep these observations
separate from the simulation step. A step can cover several events.
In [Follow one axillary bud](read-coffee.md), look for the first
visible internode and compare it with the time when the axis starts.

![Continuous and rhythmic growth, preformation and neoformation, monopodial and sympodial growth, and three steps of immediate and delayed branching.](assets/growth-and-branching.svg)

*Figure 2. At bottom left, each red bar marks a tip that stopped growing.
At bottom right, follow the lowest bud from left to right in each series.
The first green internode appears at step 2 or 3. This example uses a
one-step rest, as in [the branching lab](branching-lab.md).*

### Continuous and rhythmic growth

With **continuous growth**, the axis produces and elongates organs without a
regularly expressed rest period. With **rhythmic growth**, extension alternates
with rest. Each uninterrupted flush produces a growth unit, and successive
units often remain visible through bud-scale scars or abrupt changes in organ
size.

These terms describe the expression of extension, not the lifetime of the
axis. An axis can grow rhythmically for many years and remain indeterminate.

### Determinate and indeterminate growth

Growth is **indeterminate** when the apical meristem retains its vegetative
capacity. It is **determinate** when the meristem irreversibly stops vegetative
extension, for example by flowering, dying, or becoming parenchymatized. A
lateral bud may then relay extension, producing a sympodial system.

### Preformation and neoformation

**Preformed** organs are initiated inside the bud before the growth flush that
elongates them. **Neoformed** organs are both initiated and elongated during
the same flush. A single growth unit may contain a preformed zone followed by a
neoformed zone.

The distinction concerns when organs are initiated, not whether they are
visible. It is especially useful when interpreting the number and distribution
of metamers within a growth unit.

### Monocyclic and polycyclic shoots

An annual shoot is **monocyclic** when it contains one growth unit and
**polycyclic** when it contains several successive growth units. Polycyclism
therefore concerns the number of extension flushes within a year; it is
independent of whether the axis is monopodial or sympodial.

## Branching creates new axes

In **lateral branching**, an axillary meristem develops beside a leaf on the
bearer axis. In **terminal branching**, the apex itself divides. Architectural
botany then uses several independent vocabularies to describe what happens:

| Question | Contrasting terms | Meaning |
| --- | --- | --- |
| Does the bearer apex continue? | Monopodial / sympodial | In a monopodial system the original apex continues; in a sympodial system one or more lateral meristems relay an ended apex |
| When does a lateral bud grow? | Immediate (sylleptic) / delayed (proleptic) | Immediate branches develop without an intervening rest period; delayed branches grow after dormancy or a rest phase |
| Where are branches concentrated along a shoot? | Acrotony / mesotony / basitony | Preferential development near the distal, middle, or basal part of the bearer |
| How are branches distributed over time and position? | Continuous / rhythmic / diffuse | Every potential site, distinct tiers or zones, or a more scattered distribution |
| How far is an axis from the main axis? | Branching order 0, 1, 2, … | A topological rank; order does not by itself define an axis category or physiological age |

These descriptors are combinable. For example, a tree may have rhythmic,
monopodial trunk growth, delayed lateral branches concentrated near the end of
each annual shoot, and short reproductive axes at higher branching orders.

## Bud fate is more than “branch or no branch”

At each potential site, an axillary meristem may:

- remain dormant;
- produce an immediate or delayed vegetative axis;
- become reproductive;
- abort or die;
- reactivate after damage;
- participate in reiteration of part of the plant architecture.

The succession of these fates creates recognizable **branching zones**. Modern
architectural studies still analyse such node-scale sequences. For example,
[Labadie *et al.* (2023)](https://doi.org/10.1093/jxb/erad097) combined monthly
node-scale observations, multiscale tree graphs, and Markov/semi-Markov models
to study branch crowns, stolons, dormant buds, and inflorescences in strawberry.

## Death and pruning are architectural processes

Axis death does not simply delete a line from a drawing. It changes which buds
can continue, which branches lose their bearer, and which axes may relay or
reiterate growth. Natural pruning may remove an entire axis or progressively
remove its terminal portions. A simulator must update topology, developmental
state, and scheduled events together.

## How AMAPSim names these processes

AMAPSim exposes branching mechanisms as event families:

- **immediate** branches are tested while bearer internodes are realized;
- **delayed** branches are evaluated over a completed growth unit;
- **cycle-delayed** branches are evaluated at internal cycle boundaries;
- **traumatic** branches are evaluated after bearer death;
- **reiterative** behavior records the nature and reiteration order of the
  resulting axis.

These are computational realizations of architectural concepts, with exact
behavior determined by the parameter file. Continue with [Architecture through
ontogeny](@ref architecture-and-ontogeny) before reading their implementation
details.
