# 3. Give organs shape

Start from [the delayed model](assets/tree-delayed.fpa). Compare one change
at a time with **Compare with starting model**. Keep the camera, stage,
engine and seed fixed. The following numbers illustrate how to debug a
model before fitting a particular species.

Inspect the [reference mesh library](meshes.md) before choosing a blade, stem or flower.

## Length, taper and slenderness

In **Control ages**, open the initial length curve at age 1. Change 1 to
4 cm with **Update point**. Change the initial diameter from 0.1 to 0.4 cm.
A single control point extends across ages. The ratio of length to
diameter (**slenderness**) stays at 10. Halving just the diameter gives
20. Simulate each edit.
Return to the skeleton and check that all four axes still occur.

Use length along the centreline and diameter at a defined end of the
same segment. If your field notebook uses millimetres, 4 mm corresponds to
0.4 cm. For whole-shoot slenderness, sum segment lengths and use the shoot
base diameter. Avoid averaging individual length-to-diameter ratios for that
quantity.

```@example slenderness
using AMAPSim
file = joinpath(pkgdir(AMAPSim), "docs", "src", "assets", "tree-delayed.fpa")
tree = generate_plant(file; stage=3, seed=1)
build_geometry!(tree)
r = first(geometry_table(tree))
(; length_cm=r.geometric_length, diameter_cm=r.top_width,
   slenderness=round(r.geometric_length / r.top_width, digits=2))
```

The unedited file gives about 10. Compare internodes near the base
(**basal**) with those towards the tip (**distal**). A decrease in
diameter towards the tip is **taper**. To vary dimensions along the shoot,
use the length and diameter **ratio surfaces** (94 and 95). Measure profiles
within units first. Divide the typical length at each rank by your chosen
reference length. Check the counting direction and whether the organ has
finished expanding. Initial size uses axis age at birth. Position-dependent
multipliers can use the current growth-unit age.

## Place a leaf

1. Open a fresh merisier. Select **Organ surfaces**, stage 2, and highlight
   **feuilles**. From the side, measure the **insertion angle** between
   the leaf base direction and the local stem direction. From above,
   inspect the arrangement of leaves around the stem (**phyllotaxy**).
   Measure the rotation between successive insertions (the
   **divergence angle**). For opposite leaves, record the angle within a pair
   separately from the rotation between pairs.
2. In **Organs**, inspect the drawing symbol at age **601**. On the example
   wild cherry, change symbol 4 (`feumeri2`) to 3 (`feumeri1`), save the
   assignment and compare the blade outlines. The workshop uses PlantGeom's
   drawings for the bundled cherry and Rauh models. Opening an FPA with a
   matching `.headeropf` selects that file's drawings instead.
3. For a new species, measure the leaf stalk (**petiole**) and record the
   curvature and roll of the blade (**lamina**). Then flatten the blade
   and photograph it beside a scale. Measure the half-width from the
   central vein (**midrib**) to the margin at several points along the blade.
   Compare projected area against measured area.
   The [coffee mesh](53-coffee-growth-and-geometry.md) uses a grid along
   the midrib and across the lamina. Its template lives in
   `examples/coffee/geometry/coffee_leaf_reference.jl`.
4. Assign the **Leaf** role for a functional model. A role identifies the
   organs a model should receive. The drawing symbol selects a shape.
   Save the project to keep both choices. Exporting just the FPA retains
   numerical symbol IDs.

## Add curvature only when the observations require it

Measure the tangent at insertion, halfway along the branch and at the tip.
If all three angles have a common offset, check insertion first. For an
increasing difference along the shoot, examine taper, inflexion position,
bending and terminal straightening. The historical Young parameter has
unresolved units. A fitted curvature alone cannot determine a measured
elastic modulus.

For a **lateral** with insertion mode 8 the Julia reconstruction accepts
`build_geometry!(tree; light_direction=(1.0, 0.0, 1.0))`. Compare two fresh
runs with opposite horizontal components. This supplies a direction during
placement. A time-dependent phototropic response would also require light
measurements, a response law and independent tests. See [geometry kernels](49-geometry-kernels.md)
for the supported modes and [test predictions](evaluate.md) for the next step.
