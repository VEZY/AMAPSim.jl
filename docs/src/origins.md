# From architectural botany to a simulation

Stand under a tree and trace a single branch back to the trunk. Which
growing tip built each stretch of stem? Try the two histories in
[Read a coffee tree](read-coffee.md).

In **monopodial** growth the same tip continues the axis, even if it
pauses between flushes. In **sympodial** growth the tip stops, for example
when it flowers, and a lateral shoot takes over. Repeated relays can
produce a surprisingly straight stem. Look for the same pattern on several
undamaged shoots before deciding which rule to use.

## From the field sketch to an architectural model

An **architectural model** describes the combination of growth rhythm,
branching, axis differentiation and flowering position that organizes a plant.
The **architectural unit** describes how a particular species expresses that
strategy through a finite set of axis categories. When a shoot reproduces
all or part of that organization, botanists call it **reiteration**.
Compare axes of the same branching order at different positions and ages.
A vigorous replacement shoot and a short flowering shoot can share an order.

[Barthélémy & Caraglio (2007)](https://doi.org/10.1093/aob/mcl260)
explain how to combine observations at several organizational levels across
ontogeny. Compare their concepts with the [illustrated building blocks](20-botanical-concepts.md)
and [whole-plant development](30-architecture-and-ontogeny.md).

Coffee illustrates [Roux's model](https://greenlab.cirad.fr/GLUVED/html/P2_GLab/App/GLapp_study_001v0.pdf#page=2).
The upright trunk (**orthotropic axis**) bears spreading branches
(**plagiotropic axes**). Check their symmetry and what their buds can
produce. Bending a trunk sideways changes its direction without making
it a plagiotropic branch.

## How a bud acquires a future

Early AMAP work linked the appearance of a simulated tree to its sequence
of developmental events. See [de Reffye, Edelin, Françon, Jaeger & Puech
(1988)](https://doi.org/10.1145/378456.378505). In
[Barczi et al. (2008)](https://pmc.ncbi.nlm.nih.gov/articles/PMC2710271/),
the **reference axis** orders classes of meristem behaviour by physiological
age. This is a conceptual sequence. You cannot measure its length on the tree.

Consider a bud that produces long shoots, then several short shoots. Mark
the successive flushes. Separate the time between flushes from the number
of flushes spent in a state. The first informs rhythm, the second informs
residence in that state. A semi-Markov model can describe residence and the
next destination separately. An axillary bud may start at a different
physiological age from its bearer. See [bud events](45-stochastic-events.md)
and [axis categories](37-axis-categories.md).

## What the graph remembers

[Godin & Caraglio (1998)](https://doi.org/10.1006/jtbi.1997.0561)
formalized a multiscale representation of plant topology. On paper, mark
successive elements along a shoot, identify lateral attachments and bracket
the elements belonging to each larger unit. These observations answer three
different questions about succession, branching and decomposition.

In the Julia [MTG representation](50-topology.md), a branch attaches to a
physical bearer phytomer. Both axes have the same MTG scale. If the branch
appears at rank 6 of a short shoot borne at rank 11 of the trunk, record
both ranks. A failed developmental test can leave no visible phytomer, so
a test index and a measured rank can differ.

![How a bud event becomes an MTG and a geometric scene](assets/amapsim-botany-map.svg)

Follow [one event through the implementation](35-botany-in-amapsim.md)
or [start recording your own plant](field.md).
