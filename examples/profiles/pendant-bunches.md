# Pendant fruit clusters on pinnate crowns

A `PinnateLeaf@1` profile can carry a compact `AxillaryCluster@1` or hanging,
branched `PendantCluster@1`. The latter uses the existing FPA leaf and its
subtending internode. It works with a uniform, grouped, or spinose crown.
Here is a display scenario for the PB121 example. Place this table under
the active template in a copy of `pb121.toml`, next to its FPA.

```toml
[templates.organs.Infructescence.bunch]
model = "AMAPSim.PendantCluster@1"
first_site = 52
first_rank = 5
last_rank = 16
bunch_interval = 3
bunch_duration = 0.61
stalk_reach_m = 0.52
cluster_radius_m = 0.31
strand_drop_m = 0.20
strands = 8
fruits_per_strand = 1
fruit_length_m = 0.25
fruit_radius_m = 0.095
fruit_material = "husk"
```

Sites are numbered from the base. Sites 52, 55, 58 and so on may bear a
cluster. Ranks count from the most recent opening. A site starts developing
fruit when it reaches rank 5, at the actual opening time of the leaf four
insertions above it. Missing ranks in sparse inputs defer the start until a
later opening. The smooth growth clock takes 0.61 development-time units.
The cluster is discarded after rank 16 or when the crown loses its bearer,
whichever comes first. The rank window must fit inside the adult crown.
Dimensions are in metres. The ripe display materials are `fruit`, `husk`,
`fiber` and `pollen`. Young clusters use `young`.

```julia
using AMAPSim
import AMAPSim: MultiScaleTreeGraph as MTG
p = generate_plant("my-coconut.toml"; seed=2026, stage=10)
scene = profile_geometry(p)
clusters = filter(n -> MTG.symbol(n) === :Infructescence, MTG.traverse(scene, identity))
fruits = filter(n -> MTG.symbol(n) === :Fruit, MTG.traverse(scene, identity))
@show length(clusters) sum(n -> n[:FruitCount], fruits; init=0)
@show [(n[:SourceID], n[:VisibleFrom], n[:Expansion]) for n in clusters]
```

Each cluster has one fruit mesh with all fruits. `FruitCount` is the specified
display count. A 30-strand cluster with eight fruits per strand therefore
contributes one mesh and 240 visible fruits. Both meshes refer to the same
botanical internode. The rendering models leave the FPA events unchanged.
Pollination, losses, harvested yield and fruit mass are outside this model.

## A crown with proximal spines

Replace the entire `Leaf.cohort` table to enable petiole spines. Choose a
positive petiole length in `Leaf.shape`. These example inputs illustrate
a date palm.

```toml
[templates.organs.Leaf.cohort]
model = "AMAPSim.SpinoseCrown@1"
end_length_ratio = 0.42
end_width_ratio = 0.48
spine_pairs = 16
basal_spine_m = 0.075
distal_spine_m = 0.175
stub_ratio = 0.46
pinna_drop_deg = 24.0
mature_site = 90
retention_rate = 0.485
```

The two end ratios apply to leaflets along the rachis. The spine pairs form a
separate tapered row along the petiole. Spine length is interpolated at the
pair midpoints. A `Spines` mesh belongs to its source leaf. The length of old
petiole stubs is expressed relative to stem radius. Set `stub_ratio = 0.0`
to suppress these stubs.

Frond size follows `0.08 + 0.92 * sqrt(min(1, site / mature_site))` before
expansion. The number of retained fronds is the most recent opening index
multiplied by `retention_rate`, rounded and clamped between two and
`crown_size`. The actual number may be smaller if fewer fronds have appeared.
A rate in (0, 1] permits at most one extra place per new opening.

When changing models, replace the corresponding provenance entries as well.
Describe the assumed appearance of fruit clusters separately from field counts.
The [FAO description of Medjool](https://www.fao.org/4/Y4360E/y4360e05.htm)
gives lengths and counts for spines and fruits. The [PROSEA coconut description](https://plantuse.plantnet.org/en/Cocos_nucifera_%28PROSEA%29)
gives a species range for the length of a whole drupe. The two examples do
not represent a measured yield series.
