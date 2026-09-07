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

*Figure 1. The elementary shoot building blocks. Original vector artwork
generated for this manual.*

A **node** is the short region of a stem where one or more leaves are attached.
An axillary meristem or bud is normally associated with each leaf axil. A
botanical node is therefore a region carrying organs, not merely a mathematical
point.

An **internode** is the portion of stem between two successive nodes. Its
length and orientation contribute directly to the visible geometry of an axis.
Short internodes make leaves or branches appear clustered; long internodes
spread them apart.

A **metamer**, often called a **phytomer**, is the repeated shoot unit built
around a node: an internode, its node, one or more leaves, and their axillary
meristems. Exact boundary conventions differ between authors—for example,
whether the internode is assigned below or above its node—so a data model must
state its convention explicitly. The biological idea is stable: shoot axes are
constructed by repeating homologous units.

!!! warning "A node has two meanings in this manual"
    In botany, a *node* is the stem region where leaves and axillary buds are
    inserted. In a graph or Julia API, a *node* is a data record representing
    any entity: a plant, axis, growth unit, internode, or bud. When the meaning
    could be ambiguous, this manual says **botanical node** or **MTG node**.

## Meristems make organs; buds package meristems

A **meristem** is a population of dividing, incompletely differentiated cells.
At a shoot apex, the apical meristem initiates successive organs and stem
tissues. An **axillary meristem** forms in a leaf axil and may remain dormant or
develop into a lateral axis.

A **bud** is the meristem together with its young, often preformed organs and
protective tissues. The distinction matters in a simulation: a meristem is a
biological tissue, whereas a bud is a practical architectural entity whose
future can be scheduled—grow, branch, remain dormant, flower, or die.

- The **terminal** or **apical bud** occupies the end of a shoot and normally
  continues its extension.
- An **axillary** or **lateral bud** occurs beside a leaf and is a potential
  branch origin.
- A **latent bud** remains externally inactive, sometimes for years, but may
  reactivate after a change in resources or damage.

AMAPSim adopts the bud as its active developmental unit: plant architecture
emerges from the changing state and activity of many virtual buds. This is a
model abstraction, not a claim that all meristem biology is represented.

## From metamers to axes

An **axis** is a succession of shoot units produced by the same apical meristem,
or by a succession of meristems that collectively continues the same apparent
axis in sympodial growth. A trunk, branch, twig, stolon, or rhizome can each be
an axis. “Axis” describes botanical continuity and role; “stem” often refers
more narrowly to the material organ.

Repeated metamers are grouped into larger observable units:

| Entity | Botanical meaning | How to recognize it |
| --- | --- | --- |
| Metamer / phytomer | One repeated node–internode–leaf–bud unit | Repetition of homologous insertion sites |
| Growth unit | The portion of an axis elongated during one uninterrupted growth flush | A rest mark, bud-scale scar, abrupt change in internode length, or other growth boundary |
| Annual shoot | All growth units produced by an axis during one year | Calendar boundary plus morphological markers; it may contain one or several growth units |
| Axis | The ordered succession produced along one botanical line of growth | Continuous or relayed extension with a defined direction and function |
| Branched system | A bearer axis together with its lateral axes | Topological attachment plus branching order |
| Whole plant | The integrated hierarchy of axes and organs | The architecture observed through ontogeny, not one isolated snapshot |

An annual shoot and a growth unit are not synonyms. In a temperate species
with one flush per year they may coincide. In a polycyclic species, one annual
shoot contains several growth units. In continuously growing plants, a yearly
boundary may be convenient for measurement without corresponding to a visible
growth-unit boundary.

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
