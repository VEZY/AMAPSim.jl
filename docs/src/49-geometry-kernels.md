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

PlantGeom owns internode primitives and scene invalidation. After every live
apical event, AMAPSim recomputes dimensions for the affected axis, applies them
through `PlantGeom.set_growth_attributes!`, and invalidates the scene once.
The MTG retains `GeometryPosition` and `IndexFromTheoreticalEnd` beside
`Length`, `Width`, and `Thickness`, so supported MTG output carries the inputs
needed to audit the calculation. Bending and insertion transforms remain
deferred until the basic dimensions are validated.

## Phyllotaxy and whorls

[`advance_phyllotaxy`](@ref) accumulates each lateral production's phyllotaxy
after successive bearer internodes. [`branch_azimuth`](@ref) then combines the
angle accumulated before the current bearer internode, the production's phase,
and the evenly spaced position of a branch inside its whorl. AMAPSim normalizes
the result to `[0, 2π)` before storing it as the PlantGeom-compatible
`Phyllotaxy` attribute on the child axis. The child's first realized internode
inherits that attribute so PlantGeom reconstruction can apply the orientation
without depending on AMAPSim-specific state.

## Insertion angle

[`branch_insertion_angle`](@ref) reproduces the source's growth-unit-based
maturation from the initial branch insertion angle to its configured final
ratio. It retains the historical clamped interpolation, including its behavior
when the lag and maturation endpoint coincide or appear in reverse order. The
live architecture recomputes this value as the bearer grows and stores
`YInsertionAngle` on both the child axis and its first realized internode.
