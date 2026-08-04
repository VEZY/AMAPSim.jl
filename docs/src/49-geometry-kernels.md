# [Geometry kernels](@id geometry-kernels)

AMAPSim keeps its botanical dimension laws separate from scene construction.
[`internode_dimensions`](@ref) ports the reference length and top-diameter
equations as a pure function over normalized parameter coordinates. It returns
an [`InternodeDimensions`](@ref) value that can be tested before PlantGeom
creates or updates any geometry.

The kernel combines three effects:

1. the initial organ length or diameter indexed by the axis's initial
   physiological age;
2. a positional ratio surface indexed by the current growth-unit age and the
   configured geometry-counting position;
3. linear maturation from the young value to the configured final ratio,
   indexed by the number of theoretical tests remaining above the internode.

The legacy diameter law also uses the sign of `diameter_variation_ratio` as a
mode. A non-negative value selects maturation controls at the axis's initial
age; a negative value selects controls at the current growth-unit age and uses
its absolute magnitude as the final ratio. This source-specific switch remains
explicit rather than being delegated to PlantGeom.

PlantGeom owns internode primitives and scene invalidation. A later integration
slice will apply these dimensions to the MTG and PlantGeom representation once
the whole-axis theoretical test count and geometry-position traversal are
available together. Bending and insertion transforms remain deferred until the
basic dimensions are validated.
