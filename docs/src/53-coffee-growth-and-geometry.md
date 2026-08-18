# Coffee growth, geometry, and validation

The example keeps three responsibilities separate: AMAPSim generates events
and topology, PlantGeom reconstructs organ geometry, and the example adapter
interprets leaf dimensions and blade roll.

## Deterministic replay and the fixed ensemble

The canonical seed and the ensemble are public constants:

```julia
const CANONICAL_SEED = 2026
const ENSEMBLE_SEEDS = collect(2026:2045)

snapshot = grow_coffee(3; seed=CANONICAL_SEED)
validate_architecture(snapshot)
validate_geometry(snapshot; check_idempotence=true)

ensemble = ensemble_summary()
```

Across the 20 reviewed seeds, every plant retained 24 trunk internodes, 16
primary branches in eight complete pairs, and branch ranks 7–14. The `0.98`
leaf realization probability produced 419–427 developed leaves. Failures are
reported; seeds are never filtered to select an attractive plant.

## From one lateral rule to one leaf

The path for a leaf is:

1. the second lateral production exposes two immediate nature-2 sites;
2. AMAPSim records bearer ID, bearer rank, whorl slot, phase, PA, and birth time;
3. the one-organ nature-2 axis realizes one source `:Internode`;
4. the geometry view classifies that source organ as `:Leaf` and selects
   `GeometryPrototype=:Leaf`;
5. PlantGeom applies the organ's translation, rotation, length, width, and
   thickness to a normalized reference mesh; and
6. the resulting geometry is copied back to the same source node with
   `OrganKind=:leaf` for tables and export.

The source topology remains authoritative. The temporary geometry view does
not invent leaves or re-parent organs.

## Why one mesh is enough

The repository-owned reference mesh contains 319 vertices and 560 triangles.
It is constructed once from control points with:

- the petiole attachment at the origin;
- the midrib along local `+x`;
- blade width along local `y`; and
- the upper surface toward local `+z`.

Every one of the 423 final leaves references the same `RefMesh` object. Each
leaf owns only its affine transformation and therefore differs by position,
orientation, length, width, curvature depth, and maturity scale. This is both
simpler and more efficient than tessellating 423 nearly identical meshes.

After AMAPSim fixes a leaf's midrib direction, the example applies one explicit
dorsiventral roll: world `+Z` is projected into the plane normal to the midrib
and used as the blade normal. Translation, midrib direction, paired identity,
and scale are unchanged. This localized visual rule keeps plagiotropic foliage
readable without pretending that AMAPSim contains a calibrated coffee leaf
expansion or torsion model.

## Coordinate and unit contract

AMAPSim and PlantGeom use centimetres in this example. The mesh itself is
normalized; its affine transform restores organ dimensions. A downstream
functional model must convert centimetres explicitly if it expects metres.

The final canonical geometry has:

| Metric | Reviewed value |
|---|---:|
| woody organs | 216 |
| leaf organs | 423 |
| merged vertices | 138,825 |
| merged triangles | 243,792 |
| height | 127.3 cm |
| crown width X / Y | 91.3 / 91.3 cm |
| merged surface area | 19,474.1 cm² |

The merged counts describe expanded scene geometry for validation and export;
they do not mean the canonical leaf was tessellated again during construction.

## Visual review

| Front | Side |
|:--:|:--:|
| ![Front orthographic review](coffee-assets/coffee-final-front.svg) | ![Side orthographic review](coffee-assets/coffee-final-side.svg) |

| Top | Perspective |
|:--:|:--:|
| ![Top orthographic review](coffee-assets/coffee-final-top.svg) | ![Perspective review](coffee-assets/coffee-final-perspective.svg) |

These original SVGs are dependency-free projections of the realized organ
transforms. Leaf outlines use the canonical mesh boundary; wood uses the
validated base and tip coordinates. The OPF export retains the complete mesh
geometry for downstream inspection.

## Automated acceptance gates

The example and package tests check:

- fixed-seed topology and the 20-seed structural envelope;
- `180°` separation within complete branch and leaf pairs;
- `90°` rotation between successive primary branch pairs;
- one non-branching organ on each nature-2 leaf axis;
- finite positive wood and leaf geometry;
- tube geometry for wood and reference-mesh geometry for leaves;
- object identity of the shared leaf reference mesh;
- non-negative world-Z orientation of the rolled upper leaf surface;
- configured leaf-size bounds and positive mesh area; and
- idempotent geometry rebuilding after the example adapter is reapplied.

A warmed local pilot on the documented 639-organ plant took about `0.36 s` for
architecture generation and `1.65 s` for geometry reconstruction. These are
environment-specific observations, not cross-machine benchmarks. A provisional
smoke ceiling of 2 seconds for architecture and 5 seconds for geometry may be
considered only after CI measurements are collected.

## Outputs and reproducibility record

`main()` writes parameter, topology, geometry, final-organ, and ensemble CSV
tables; a run manifest; MTG and OPF plants; reviewed SVG views; and an example
record containing software versions and SHA-256 hashes. The generated
`examples/coffee/output` directory is ignored by Git.

The optional ArchimedLight coupling is deliberately deferred. It should be
added only after assigning distinct leaf and wood optical materials and
validating that absorbed radiation is attributed to leaf surfaces. It is not a
condition for accepting the architectural example.
