# [Reading a plant: the botanical building blocks](@id botanical-concepts)

Plant architecture is not only the final silhouette of a plant. It describes
**what the plant is made of, how those parts are connected, and how that
organization changes during development**. This dynamic, multiscale view is
the foundation of architectural botany and of AMAPSim.

This page starts at the smallest visible shoot units. The next pages move from
these units to [growth and branching](@ref growth-and-branching), then to the
[whole-plant architectural programme](@ref architecture-and-ontogeny). The
final page in the sequence explains [how AMAPSim represents each concept](@ref
botany-in-amapsim).

## A stem is a succession of nodes and internodes

![A stem segment labelled with its apical meristem, terminal bud, nodes, internodes, leaves, and axillary buds.](assets/botanical-building-blocks.svg)

*Figure 1. Follow the three leaves up this shoot. Each orange bud sits
above the base of its own leaf. The bracket marks one metamer.*

Find the place where a leaf joins the stem. This short region of the stem
is a **node**. Look in the angle above the leaf base (the **leaf axil**)
for an **axillary bud**. If two leaves sit opposite each other at the
same level on a coffee stem, count one node with two leaf axils.

An **internode** is the portion of stem between two successive nodes. Its
length and orientation contribute directly to the visible geometry of an axis.
Short internodes make leaves or branches appear clustered. Long internodes
spread them apart.

A **metamer** (or **phytomer**) is one repeating unit of a shoot.
In the [coffee example](coffee.md), group the node with the internode
below it, the two leaves and their axillary structures. When comparing
field records, check which end of the internode each author assigned
to the node.

!!! warning "A node has two meanings in this manual"
    In botany, a *node* is the stem region where leaves and axillary buds are
    inserted. In a graph or Julia API, a *node* is a data record representing
    any entity: a plant, axis, growth unit, internode, or bud. When the meaning
    could be ambiguous, this manual says **botanical node** or **MTG node**.

## What is inside a bud?

A **meristem** is a population of dividing, incompletely differentiated cells.
The **shoot apical meristem** at the growing tip initiates new organs and
stem tissues. An **axillary meristem** forms in a leaf axil and can give
rise to a lateral shoot.

A **bud** contains a meristem and young organs, often enclosed in
protective scales. The first leaves may already be present in miniature
inside a closed bud. As it opens (**bud break**), these leaves expand.

- The **terminal** or **apical bud** occupies the end of a shoot and normally
  continues its extension.
- An **axillary** or **lateral bud** occurs beside a leaf and is a potential
  branch origin.
- A **latent bud** remains externally inactive, sometimes for years, but may
  reactivate after a change in resources or damage.

AMAPSim schedules the activity of individual virtual buds. In the
[branching exercise](read-coffee.md), look for the interval between a
new lateral bud starting to develop and its first visible internode.

## From metamers to axes

Follow an **axis** from its base towards its tip. If one apical meristem
produced the entire sequence, the growth is **monopodial**. If successive
lateral meristems took over each time the previous tip stopped permanently,
the apparent axis is a **sympodium**. Each stretch produced by one tip in
this **sympodial** system is a **module**.

Repeated metamers are grouped into larger observable units:

| Entity | Botanical meaning | How to recognize it |
| --- | --- | --- |
| Metamer / phytomer | One repeated node–internode–leaf–bud unit | Repetition of homologous insertion sites |
| Growth unit | The portion of an axis elongated during one uninterrupted growth flush | A rest mark, bud-scale scar, abrupt change in internode length, or other growth boundary |
| Annual shoot | All growth units produced by an axis during one year | Calendar boundary plus morphological markers; it may contain one or several growth units |
| Axis | The ordered succession produced along one botanical line of growth | Continuous or relayed extension with a defined direction and function |
| Branched system | A bearer axis together with its lateral axes | Topological attachment plus branching order |
| Whole plant | The integrated hierarchy of axes and organs | The architecture observed through ontogeny, not one isolated snapshot |

A shoot that extends in bursts separated by rests shows **rhythmic growth**.
An annual shoot with one growth unit is **monocyclic**. With several,
it is **polycyclic**. A single tip can resume growth several times, so
a monopodial axis can be polycyclic. With **continuous growth**, a year
may leave no visible boundary on the shoot. See [CIRAD's illustrated
botany course, pp. 7–12](https://greenlab.cirad.fr/GLUVED/html/P1_Prelim/Bota/Bota_PrelimCourse.pdf#page=7).

## Architecture is multiscale

The same plant can be described at several useful scales. A botanist may ask
which bud produced a branch, how metamers are distributed within a growth
unit, how growth units form an axis, or how axis categories build the crown.
None of these scales replaces the others.

This is why AMAPSim stores a hierarchy instead of a flat list of cylinders.
At one scale, an internode has a length and diameter. At another, it belongs to
a growth unit of a particular physiological age. At a larger scale, that
growth unit belongs to an axis with a branching order and architectural role.

!!! tip "Read structure before shape"
    Two plants can have similar silhouettes but different topologies, for
    example after pruning or convergent crown development. Conversely, the same
    topology can produce different shapes when internode lengths, insertion
    angles, or bending change. Architectural analysis therefore separates
    **topology**—what is connected to what—from **geometry**—where those parts
    are and what dimensions they have.

## Continue the botanical path

Now that the repeated entities are named, continue with [How plants extend and
branch](@ref growth-and-branching). It explains how meristems turn these units
into rhythmic growth, lateral axes, and sympodial or monopodial systems.
