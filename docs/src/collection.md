# The historical plant collection

The [3D gallery](gallery.md) lets you follow the same profiles at every
whole stage. Move **Stage** to inspect a plant and set **Max** to choose
where playback ends. The runs extend to 40 for eucalyptus, 10 for beech,
8 for black pine, 6 for the second cherry, and 4 for the coconut palm
and maritime pine. Treat these extensions as demonstrations.

These five-frame sequences use the **Julia architecture engine** with
seed 1. They come from the separate AMAPsim database
`AmapSimEnv/bdd/ParameterFiles.Plant`. Each plate starts at zero and
ends at the indicated stage. Sizes cannot be compared between plates.
The names reproduce file labels. Site, cultivar and calibration samples
are unverified. The [PlantGeom library](meshes.md) supplies the original
drawings wherever the corresponding `.dta` table could be checked.
Drawings by AMAP (CIRAD), AMAPSim symbol library,
[CC BY 4.0](https://creativecommons.org/licenses/by/4.0/), scaled and
oriented by AMAPSim.

## Coconut palm · Coco.fpa

```@raw html
<div id="growth-Coco" data-growth="Coconut palm" data-end="2" data-rows="1"><img alt="Coconut palm at stage 2" src="assets/Coco-final.webp"></div>
<p style="text-align:center"><a href="gallery.html?plant=Coco#plant-motion">Follow growth to stage 4 in 3D</a></p>
```

This early fragment shows the appearance of a long frond with many leaflets.
Nearly all of the 1,319 segments appear between stages 1 and 1.5.
The table splits each leaflet into a base, a middle and a tip. The left
and right sides have separate drawings. The rachis uses `rachcoco`.

## Eucalyptus · eucapf2.fpa

```@raw html
<div id="growth-eucapf2" data-growth="Eucalyptus PF1" data-end="16" data-rows="1"><img alt="Eucalyptus PF1 at stage 16" src="assets/eucapf2-final.webp"></div>
<p style="text-align:center"><a href="gallery.html?plant=eucapf2#plant-motion">Follow growth to stage 40 in 3D</a></p>
```

Watch for the insertion of leaves and the growth of side branches.
The final frame contains 215 records. This profile is distinct from the
whole-plant file with ten productions. No matching drawing table was
verified for `eucapf2`. The gallery gives named leaf productions a generic
PlantGeom broadleaf with an illustrative aspect ratio. Follow the same
seed in 3D to see 1,232 organs at stage 32 and 2,218 at stage 40.

## Beech · fagus.fpa

```@raw html
<div id="growth-fagus" data-growth="Fagus" data-end="6" data-rows="1"><img alt="Fagus at stage 6" src="assets/fagus-final.webp"></div>
<p style="text-align:center"><a href="gallery.html?plant=fagus#plant-motion">Follow growth to stage 10 in 3D</a></p>
```

Trace the changing direction of the leader and the distribution of leaves
on the laterals. The final frame contains 245 records. The original beech
table uses `feuipopulus` for symbol 2, despite the drawing's poplar name.

## Maritime pine · pinmar.fpa

```@raw html
<div id="growth-pinmar" data-growth="Maritime pine" data-end="4" data-rows="1"><img alt="Maritime pine at stage 4" src="assets/pinmar-final.webp"></div>
<p style="text-align:center"><a href="gallery.html?plant=pinmar#plant-motion">Explore flexion and wind in 3D ↗</a></p>
```

The skeleton shows the spacing of successive tiers. The final frame contains
560 records. Limit this example to the displayed range. A later historical
run encountered cycle probabilities whose rounded sum exceeded one.

## Black pine · pinoir.fpa

```@raw html
<div id="growth-pinoir" data-growth="Black pine" data-end="3" data-rows="1"><img alt="Black pine at stage 3" src="assets/pinoir-final.webp"></div>
<p style="text-align:center"><a href="gallery.html?plant=pinoir#plant-motion">Follow growth to stage 8 in 3D</a></p>
```

Use the skeleton to compare extension and branching with maritime pine.
The last frame contains 153 records. Both drawing tables assign the
`aigu101` needle to symbol 11. It appears only when a growth unit selects
that symbol. Stems are shown as centrelines to make branching legible.

## Second cherry profile · CheryTree.fpa

```@raw html
<div id="growth-CheryTree" data-growth="Cherry variant" data-end="4" data-rows="1"><img alt="Cherry variant at stage 4" src="assets/CheryTree-final.webp"></div>
<p style="text-align:center"><a href="gallery.html?plant=CheryTree#plant-motion">Follow growth to stage 6 in 3D</a></p>
```

This file calls the plant *merisier*. It produces 354 records at stage 4.
Its drawing table matches the wild cherry's leaves, flowers and fruits.
Compare against the same engine and seed with `merisier.fpa` before
attributing any difference to the parameter files.

## Reproduce a sequence

Set `folder` to your own database directory. The original files remain
separate. The rendering code in `docs/archived_growth.jl` uses each
reconstructed organ's mesh for the recognized historical drawings.

```julia
using AMAPSim
tree = generate_plant(joinpath(folder, "eucapf2.fpa"); stage=0, seed=1, outputs=:none)
for t in 1:40
    advance_to!(tree.simulation, t)
    build_geometry!(tree)
    @show t length(geometry_table(tree))
end
```

Two inputs have no plate. The parser rejects a negative maximum count
in `cecropia.fpa` at line 59. The whole-plant `Eucapf1Plante.fpa` run
encountered a negative event time. The review retained both files unchanged.
