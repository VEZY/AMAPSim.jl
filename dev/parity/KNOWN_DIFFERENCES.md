# Geometry compatibility and remaining differences

The current stage-two rerun includes near-vertical bending, primary insertion
randomization, radial attachment and lateral-mode-6 direction-guard corrections.
Cone coverage is complete and
dimensions meet the diagnostic thresholds. Coordinate/frame residuals and the
unobserved geometry kinds still leave PAR-4 open. The native source tree is
`30459faa11d88eef06a09fb5cda7530f0b6b1a405de7f0373791e4a0983de273`.
Native line numbers below refer to that external tree.

## Corrected near-vertical bending

`GeomBrancAMAP.cpp::axeInsertionOn` changes reference main X to
`Float32(0.0001)` when both horizontal components have magnitude below `0.0001`
(lines 325–329). Bending aliases current/reference matrices, including at zero
angle. Mode 8 (lines 468–478) constructs a pre-bend frame using the default light
`(0, 0, 100)`, rotates, then relevels toward unit up. `determine_plagio`
(lines 104–131) uses `UtilMath.h::projection_plan` (lines 191–220), which falls
back to global X when the unnormalized projection's squared norm is below
`0.0001`. The pre-bend light magnitude therefore matters.

[`_legacy_gravity_bending_frame`](../../src/geometry/reconstruction.jl) follows
this Float32 sequence, then projects the result to a proper PlantGeom frame.
The [bending oracle](../../test/fixtures/legacy_vertical_geometry/) retains raw
C++ vectors separately from its independently derived proper-frame expectations.

## Corrected primary randomization, modes 1 and 6

Native `initGeomtry` applies `axeInsertionOn` to primary axes too
(`GeomBrancAMAP.cpp`, lines 161–191); it only skips the bearer lookup.
`computeInsertAnglePhy` supplies nominal primary phyllotaxy zero (lines 513–516).
Modes 1 and 6 still add `π × aleas × (0.5 − alea)` to that phase and randomize
insertion (lines 362–373 and 446–453). Mode 6 additionally relevels toward up.

The Merisier FPA resolves **mode 1 for its age-1 primary**, and mode 6 for age-601
axes. Its primary's native effective value is `0.7609995603561401` with amplitude
`0.5`; omitting that randomized phase explained its initial secondary vector's
0.398588 component error. This was not evidence that the primary used mode 6.

Julia now supports both primary modes through
`_legacy_relative_insertion_frame` in
[`reconstruction.jl`](../../src/geometry/reconstruction.jl), including the
native separate-reference direction guard and Float32 rotations. The effective
value is persisted; when absent, a dedicated RNG copy supplies it without
advancing the caller's existing lateral stream. The compact
[primary/attachment oracle](../../test/fixtures/legacy_attachment_primary/)
contains independently captured primary cases for each mode.

## Corrected lateral mode 6 and virtual branches

Native mode 6 uses the same separate current/reference matrices as primary
insertion. The near-vertical guard changes the reference main X component
before rotation, while leaving the current frame's initial main unchanged
(`GeomBrancAMAP.cpp`, lines 176–191, 325–329 and 446–453). After rotation,
`determine_plagio` relevels the secondary axis toward up. Julia now performs
this Float32 sequence in `_legacy_relative_insertion_frame`, then constructs
a proper orthonormal frame for PlantGeom.

The same helper is used for the virtual mode-6 branch that determines a bearer
deviation's rotation axis. Native code constructs a virtual `SecondaryBranch`
and calls `initGeomtry` (lines 934–956), then crosses its direction with the
bearer's current direction (lines 1010–1024). Both actual and virtual mode-6
paths therefore receive the guard. Primary behavior is retained, and the public
proper-frame insertion kernels keep their existing semantics. Stored insertion
frames and resolved bearer-deviation records continue to support parameter-free
reconstruction without new draws.

The [eight-case native oracle](../../test/fixtures/legacy_attachment_primary/lateral_six_cases.toml)
covers guard-boundary directions, an oblique control and zero insertion.
Two captures are byte-identical and consume no RNG values. Raw native frames
and independently derived proper boundaries remain separate. Julia applies
the two rotations to each vector in sequence, while native code first
multiplies their matrices. The native observer measures a maximum `6.54e-8`
proper-frame difference between its left-associated and nested products.
The focused oracle check allows two Float32
epsilons. The stage-two diagnostic thresholds below remain unchanged.

## Corrected radial attachment position

Native `initGeomtry` applies `computeBending` before attachment. It calls
`computeInsertTranslation` when insertion mode is not 1 and the **nominal**
insertion angle is nonzero (`GeomBrancAMAP.cpp`, lines 192–204).
`GeomBrancCone.cpp` (lines 140–155) adds the normalized child-main projection in
the bearer plane, scaled by `0.4 × bearer_top_diameter`, to the bearer tip.
`UtilMath.h::projection_mat` (lines 222–226) uses its raw input normal despite
normalizing an unused copy.

Julia records that nominal gate as `GeometryRadialAttachment` and computes the
offset from the child's captured source frame after bending, before its own Euler
transforms, and the bearer's final geometry frame including Euler/world rotations.
A temporary-view pass applies each cumulative translation once and carries it
through successors and nested axes. It uses the bearer's top diameter, not the child's width or bearer
basal width. No absolute attachment offset is persisted, so stored-only rebuilds
respond to changed dimensions and plant origin. The
[focused tests](../../test/test-legacy-attachment-geometry.jl) cover the native
frames/offset, randomized controls, exact mesh persistence, caller RNG, changed
dimensions/origin and clearing the gate when nominal insertion becomes zero.

## Remaining numerical and observation scope

Against commit `2ce00c8`, maximum endpoint component errors change from
0.00441928 to 0.00441885 cm for Rauh and from 0.00406865 to 0.00334410 cm for
Merisier, in native historical FPA centimetres. Maximum frame component errors
are 0.000140989 and 0.000150607. Diagnostic thresholds remain
`atol=rtol=1e-6`; many observations
still exceed them.

The separate-reference guard previously missing from lateral mode 6 is now
implemented. On Merisier Nature-2 axes 59/64, signed tip-Z residuals change from
`0.004068652`/`0.004020953` cm to `0.000001089`/`-0.000013851` cm. Their main-Z
component residuals change from `0.000184601`/`0.000183484` to
`-2.879e-7`/`8.403e-8`. These observations confirm the requested correction.

The maximum Merisier endpoint and frame residuals now occur on axis 46. Its
tip-X residual is `-0.00334410` cm, close to the previous `-0.00333400` cm;
the guard correction did not create this discrepancy. Remaining horizontal
residuals on axes 59/64 already include bearer-position offsets and are
consistent with propagation through the native raw versus Julia proper frames.
This does not attribute every remaining component to one cause.

Rauh's axis-66 residual is consistent with propagation of a native skew
transverse frame: primary internode index 10 retains an approximately `1e-4`
normal-Z component in C++, whereas the proper boundary removes it before later
branches inherit the frame. Native fallback transverse frames can be skewed;
Julia preserves their main direction and phase through an orthonormal boundary
instead of propagating that skew. Float32 source arithmetic and accumulation
also differ from subsequent Julia placement. The measured residuals bound these
two stage-two cases without separately attributing every remaining component.

Native non-cone geometry, leaves and tessellated mesh identity remain unobserved.
Conditional shared effective geometry inputs and unchanged Julia RNG states do
not establish raw global C++/Julia RNG parity.
