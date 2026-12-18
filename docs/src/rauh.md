# Rauh's architectural model

```@raw html
<div id="growth-rauh" data-growth="Rauh" data-end="4" data-rows="5"><img alt="Rauh at stage 4" src="assets/rauh-final.webp"></div>
<p style="text-align:center"><a href="gallery.html?plant=rauh#plant-motion">Explore flexion and wind in 3D ↗</a></p>
```

Trace the trunk between successive groups of branches. In Rauh's model,
rhythmic growth of the main axis and upright branches produces a tiered
structure. Inspect the axis tips as well as their points of insertion.
Read [Barthélémy & Caraglio (2007)](https://doi.org/10.1093/aob/mcl260)
for the distinction between architectural strategy and species-specific form.

## Look for the first flowers

Open the [reference mesh library](meshes.md) and search for `mod_Rauh`
to compare the drawings.

Move the slider from stage 1 to 1.167. Five pale flowers appear on the
lower branches. The `inflo` production uses drawing symbol 5 (`fleu101`).
Its width scales the entire flower. The stalk spans just 7.5% of that width.
PlantGeom supplies the green blade `feulit2` (symbol 6). It spans 0.30
across the drawing, so a diameter parameter of 30 cm gives a 9 cm blade.

At stage 4, the historical LP64 replay of `mod_Rauh.fpa` with seed 1
has 2,129 active organs. The gallery draws 1,652 stem segments, 318
leaf blades and 159 floral symbols. Each five-petalled symbol
represents one simulated `inflo` organ.

Use the [cherry replay script](cherry.md) with `mod_Rauh.fpa` and stage
`4`. Compare the first tier with the [coffee tree](coffee.md), paying
attention to branch orientation and the sequence of bud breaks.
