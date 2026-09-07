# [Architecture through ontogeny](@id architecture-and-ontogeny)

Plant architecture is a developmental history. A seedling, a mature tree, and
an ageing individual are not merely scaled versions of one another: meristems
differentiate, axes acquire distinct roles, and parts of the architecture may
be repeated or replaced.

## Axes become differentiated

Axes can be grouped into **categories** when they share a stable combination of
morphological and functional traits. Useful descriptors include:

- **orthotropic** or **plagiotropic** orientation: predominantly vertical or
  horizontal growth;
- long or short growth units;
- monopodial or sympodial extension;
- continuous or rhythmic growth;
- immediate or delayed branching;
- determinate or indeterminate growth;
- vegetative, reproductive, exploratory, or support functions;
- phyllotaxy, organ form, lifespan, and branching order.

No single trait defines an axis category. Branching order is especially easy
to misuse: two axes of the same order can have different functions, while the
same category can sometimes occur at different orders.

## Architectural model and architectural unit

An **architectural model** describes a general growth strategy through a small
set of major traits, such as whether growth is determinate, whether branching
is terminal or lateral, how axes are oriented, and where sexuality occurs. The
classical models provide a comparative typology—not a complete species
description and not a software class hierarchy.

The **architectural unit** is the characteristic expression of that strategy
for a species. It specifies its finite sequence of axis categories and the
relative position, morphology, and function of each category. Complex crowns
can often be understood from a surprisingly small architectural unit repeated
through development.

![A plant developing through establishment, differentiated axis categories, and reiteration, with a separate gradient of meristem physiological age.](assets/architecture-ontogeny.svg)

*Figure 3. From the establishment of an architectural unit to its repetition
and differentiation. Original vector artwork generated for this manual. The
colors are categories of differentiation, not elapsed years.*

## Modules and reiteration

A **module** is the portion of a sympodial system produced by one meristem
before another meristem relays extension. A module therefore has a precise
developmental meaning; it is not any convenient chunk of a plant.

**Reiteration** duplicates all or part of the architectural unit. It may be:

- **total**, reproducing the whole architectural unit, or **partial**;
- part of normal crown establishment, often called adaptive or sequential
  reiteration;
- induced by damage or a major environmental change, often called traumatic
  reiteration.

A reiterated complex is not simply a high-order branch. Its organization
repeats an earlier architectural programme and can itself express the same
morphogenetic gradients.

## Three different ages

Architectural analysis distinguishes three clocks that are often conflated:

| Age | Question answered | Example |
| --- | --- | --- |
| Chronological or calendar age | When was this entity formed? | A shoot formed in spring 2025 |
| Ontogenetic age | How far has the whole organism progressed since germination or another origin? | The fourth year or fourth developmental cycle of the plant |
| Physiological age | How differentiated was the meristem when it produced this entity? | A vigorous long shoot versus a short, floriferous shoot on the same plant |

**Physiological age** is inferred from the combination of traits expressed by a
meristem's products. It is not the time since that meristem appeared. A young
plant can already contain physiologically differentiated lateral meristems,
and similar physiologically aged shoots can occur at different calendar dates.

This distinction is central to AMAPSim. Its reference axis assigns parameter
sets to a finite sequence of differentiation states. As a bud changes state,
the distributions controlling growth-unit composition, branching, geometry,
and mortality change with it.

!!! warning "Physiological age is not AMAPSim development time"
    AMAPSim also has a virtual developmental coordinate used to order bud
    events. That coordinate is not physiological age, chronological age,
    ontogenetic age, days, or thermal time. A future coupled model may define a
    mapping to physical time, but the current package does not invent one.

## Morphogenetic gradients and metamorphosis

The location and developmental context of a meristem influence the entities it
produces. Ordered changes along a parent axis, between branching orders, and
through whole-plant ontogeny form **morphogenetic gradients**. The progressive
or abrupt change from one differentiated expression to another is often
described as architectural **metamorphosis**.

AMAPSim approximates these gradients through physiological-age-indexed
parameter surfaces and stochastic state transitions. This is more informative
than assigning one fixed internode length or branching probability to the
entire plant, but it remains a model abstraction calibrated from observations.

## Endogenous programme and environmental expression

Architecture results from an interaction between endogenous developmental
processes and the environment. Light, water, temperature, mechanical stress,
and damage can change whether a potential structure is expressed. The goal of
architectural analysis is not to deny plasticity, but to distinguish the
underlying organization from its environmentally modulated expression.

That multilevel view remains current. [Laurans *et al.*
(2024)](https://doi.org/10.1016/j.tree.2023.11.011) argue that topological,
geometrical, and ontogenetic traits jointly capture whole-plant phenotype and
its function better than isolated organ traits. Functional–structural plant
models extend the same idea by coupling explicit architecture to processes
such as light interception, carbon allocation, hydraulics, or mechanics; see
[Louarn and Song (2020)](https://doi.org/10.1093/aob/mcaa143).

## Continue from botany to the package

The vocabulary above describes living plants. [Botany in AMAPSim](@ref
botany-in-amapsim) now makes the translation explicit: which entities become
MTG nodes, which processes become events, and which biological details are
currently outside the package boundary.
