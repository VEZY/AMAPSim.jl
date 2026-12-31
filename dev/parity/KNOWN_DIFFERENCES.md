# Geometry compatibility and remaining differences

The [release comparison](#stage-two-release-comparison)
uses the same stage-two inputs as the [historical study](README.md#par-4-decision-and-remaining-scope).
It covers internode cones. Whole-plant surface geometry and a general importer
remain outside that comparison. The native source tree is
`30459faa11d88eef06a09fb5cda7530f0b6b1a405de7f0373791e4a0983de273`.
Native line numbers below refer to that external tree.

## Leaf surfaces, native symbols and tessellation

The [mesh extension](meshes/README.md) initially recorded **863 passing assertions
and 44 known broken expectations** with the released dependency. The corrected
candidate passed **644 PlantGeom + 907 AMAPSim strict assertions**. The merged
source `0926bd7` subsequently passed **907 selected AMAPSim + 26 native-resource
assertions**, plus actual 195/105-owner before/after profile checks; see the
[post-merge receipt](meshes/merged-validation.json). Real Julia `Leaf` owners pass
surface, normal, one-sided area, merged-owner, rebuild, abscission and RNG checks.
Six historical symbol meshes pass vertex-transform checks against original
`Symbole::read` / `CalculerPoints`: maximum component error 2.4045e-8 m, under
shared source vertices, taper and placement inputs. This does not validate a
production importer, automatic DTA binding or independently reconstructed poses.
All 300 observed profile carriers are cones. Conditional DTA labels identify
40 `feuille` supports using a selected bundled catalog; its Merisier FPA differs
numerically from the frozen replay. Those labels do not establish canonical
`Leaf` identity, and Nature 2 is never interpreted as a leaf.

**The dependency defect is corrected and merged:** registered
PlantGeom 0.20.0 emits inward tube triangles/caps and negative closed volumes.
The fix in [PR #179](https://github.com/VEZY/PlantGeom.jl/pull/179), merged as `0926bd7`, chooses
winding from local XY section order and constant signed scale parity. It
preserves vertices, diagonals and open-profile orientation. All 300 real
Rauh/Merisier owners now have outward geometric normals and positive capped
volumes, with exact unchanged vertices/areas, native final MTGs and complete
primitive replay traces. Each reconstruction preserves complete RNG bytes.
The checked-in tests now reserve 44 known broken expectations for the exact
old released version and extrusion source SHA; corrected sources run strict
expectations without rewriting tests. Kaimon qualification uses external
environments loading the merged commit explicitly. Its version string remains
0.20.0; no new release, registered cache or repository dependency manifest change
is included. Publication/adoption through the registry remains a separate step.

Original native polygons are observed; GPU tessellation is not. Portable fan
triangles agree under shared inputs but some source polygons are nonplanar,
concave or degenerate. For example Merisier `feumeri2` changes chosen-fan area
by 0.0894% when all quad diagonals are switched. A deterministic import/cleanup/
triangulation contract is still required. Historical stored normals are
normalized forward `A*n` shading attributes, separate from geometric surface
normals and inverse-transpose/Jacobian transport.

Real assets, raw meshes and their figures remain external under the legacy
resource policy. The committed CI fixture contains three entirely authored
shapes processed independently by the original C++ parser; compact scalar
results and hashes document the real-resource checks.

## Release policy: remove temporary numerical emulation

The production path uses double-precision rotations and proper orthonormal
frames. The C++ observations remain independent diagnostic references.
The [kernel tests](../../test/test-geometry-kernels.jl) and
[gravity tests](../../test/test-legacy-vertical-geometry.jl) exercise both
sides of the former guards, zero angles, both poles and light rescaling.

A resolvable tilt defines the azimuth, however small. For parallel unit
directions (cross product norm at most `8eps(Float64)`), the projection
uses the least aligned world axis. This defines `+X` at either pole.
A collinear attachment has no radial offset. A collinear virtual child
uses the bearer's transverse normal as its deviation axis. Mode 4 honors
an exact zero insertion. These choices can rotate an entire subtree.
Regenerate plants from input parameters to apply them consistently.

### Deterministic mechanism cases

The 26 PAR-2 cases still match the C++ events, identities and counts exactly.
Sixteen cases also match all geometry within the original tolerances. The
other ten reproduce the 32 coordinate paths and bounds reviewed in
[`c2d53b7`](../evidence/par2-2026-10-19/README.md). Each coordinate appears
in both the primary and recursive views. The
[October rerun](mechanism-residual-refresh.toml) had removed these bounds
while Julia reproduced the C++ tilt. The acceptance metadata now matches
the original PAR-2 ledger byte for byte.

The [independent calculation](../evidence/par2-2026-10-19/near_vertical_residual.py)
predicts the drift from the C++ direction component of `1e-4`. Each segment
of length 0.1 after the first contributes about `1e-5` along X. In the
four-segment case, a 0.5° turn at the third segment also couples this drift
into Z. The largest observed differences are `3.000002e-5` in X and
`1.570585e-7` in Z, in native model units.

The [mechanism tests](../../test/test-cpp-mechanisms.jl) additionally check
both views against the analytical Julia geometry. For vertical length `v`
and inclined length `s`, the tip is `(s sin(0.5°), 0, v + s cos(0.5°))`.
The maximum coordinate error was `5.56e-17` on Julia 1.13.3 with PlantGeom
0.21.5 and MultiScaleTreeGraph 0.17.1.

### Stage-two release comparison

We ran `qualify_profile` from `dev/geometry_parity.jl` on `2e78149` and
the cleaned implementation in fresh processes with Julia 1.13.3,
PlantSimEngine 0.16.2, PlantGeom 0.21.4 and MultiScaleTreeGraph 0.17.0
on macOS arm64. Both runs matched the complete stage-two architectural
draw prefixes (414 Rauh, 229 Merisier) and final physical MTGs. Geometry
used identical recorded effective inputs and left both RNG states unchanged
within each run. All 900 Julia lengths and diameters were identical across
runs. The native dimensions stayed within the original diagnostic limits.

| Profile | Matched cones | Largest coordinate shift between Julia runs (mm) | Largest coordinate error vs C++ before → after (mm) | Largest frame component error vs C++ before → after |
| --- | ---: | ---: | ---: | ---: |
| Rauh | 195 / 195 | 0.20576 | 0.04419 → 0.19873 | 0.0001410 → 0.0002389 |
| Merisier | 105 / 105 | 0.04658 | 0.03344 → 0.06456 | 0.0001506 → 0.0002033 |

Each coordinate maximum is over individual components of bases and tips.
At unchanged `atol=rtol=1e-6` in the original units, the counts outside
the diagnostic limits changed from 306 to 387 of 390 endpoints and stayed
at 546 of 585 frame vectors for Rauh. Merisier went from 207 to 209 of 210
endpoints and from 306 to 283 of 315 frame vectors. We inspected centerlines
with a shared projection and limits per profile. Among axes with a horizontal
component norm above 0.01 in both runs, the largest changes in internode
direction were 0.00854° (161 Rauh internodes) and 0.01124° (76 Merisier).
These observations cover the two stage-two cone captures only.

A first version kept `0.0174533` as the degree conversion. A 90° terminal
target then overshot vertical by `6.73e-7` radians. Distributed over 26
Merisier internodes, this reversed the transverse reference on alternating
internodes and displaced one endpoint by 41.38 cm along one coordinate.
Using `π / 180` gives a zero increment for the vertical stem. The
[parameter regression](../../test/test-parameters.jl) checks every one
of the 26 steps. The optional [C++ comparison importer](../native/legacy_parameters.jl)
retains the original factor for the historical calculations.

## Corrected near-vertical bending

`GeomBrancAMAP.cpp::axeInsertionOn` changes reference main X to
`Float32(0.0001)` when both horizontal components have magnitude below `0.0001`
(lines 325–329). Bending aliases current/reference matrices, including at zero
angle. Mode 8 (lines 468–478) constructs a pre-bend frame using the default light
`(0, 0, 100)`, rotates, then relevels toward unit up. `determine_plagio`
(lines 104–131) uses `UtilMath.h::projection_plan` (lines 191–220), which falls
back to global X when the unnormalized projection's squared norm is below
`0.0001`. The pre-bend light magnitude therefore matters.

Julia uses a unit upward target and the same projection as light-directed
insertion. Bending preserves a vertical direction when its angle is zero.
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

Both modes use the same insertion kernels for primary and lateral axes.
The effective value is persisted; when absent, a dedicated RNG copy supplies it without
advancing the caller's existing lateral stream. The compact
[primary/attachment oracle](../../test/fixtures/legacy_attachment_primary/)
contains independently captured primary cases for each mode.

## Corrected lateral mode 6 and virtual branches

Native mode 6 uses the same separate current/reference matrices as primary
insertion. The near-vertical guard changes the reference main X component
before rotation, while leaving the current frame's initial main unchanged
(`GeomBrancAMAP.cpp`, lines 176–191, 325–329 and 446–453). After rotation,
`determine_plagio` relevels the secondary axis toward up. Julia uses
`secondary_up_insertion_frame` for the real and virtual mode-6 branches.
A virtual branch determines the bearer deviation's rotation axis by
crossing its direction with that of the bearer (native lines 934–956
and 1010–1024). Stored insertion frames and resolved deviation records
support parameter-free reconstruction without new draws.

The [eight-case native oracle](../../test/fixtures/legacy_attachment_primary/lateral_six_cases.toml)
covers guard-boundary directions, an oblique control and zero insertion.
Two captures are byte-identical and consume no RNG values. Raw native frames
and independently derived proper boundaries remain separate. Julia applies
the two rotations to each vector in sequence, while native code first
multiplies their matrices. The native observer measures a maximum `6.54e-8`
proper-frame difference between its left-associated and nested products.
The [mode-6 tests](../../test/test-lateral-six-geometry.jl) use the
captured inputs and check the analytic rotations directly. They also
compare cases unaffected by the guard against the native measurements.

## Corrected radial attachment position

Native `initGeomtry` applies `computeBending` before attachment. It calls
`computeInsertTranslation` when insertion mode is not 1 and the **nominal**
insertion angle is nonzero (`GeomBrancAMAP.cpp`, lines 192–204).
`GeomBrancCone.cpp` (lines 140–155) adds the normalized child-main projection in
the bearer plane, scaled by `0.4 × bearer_top_diameter`, to the bearer tip.
`UtilMath.h::projection_mat` (lines 222–226) uses its raw input normal despite
normalizing an unused copy. On the oblique oracle this gives the native
offset a dot product of `1.25385884e-7` with the bearer. Julia's dot product
is below `1e-14` in magnitude. Their full offsets differ by `1.33201e-7`
in Euclidean norm. Projecting the native offset into the bearer plane
leaves `4.49546e-8`, below the original `1e-7` tolerance. A separate
analytic check verifies the entire Julia offset to `1e-14`.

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

## Primary modes and observation limits

[Primary insertion tests](../../test/test-primary-insertion-geometry.jl)
cover parameter-aware initialization beyond the two modes exercised in
the original study. Primary and lateral axes support modes 1 through 9,
including the straight mode 3.

The original cone observer is now supplemented by native symbol polygon and
vertex observations, with the conditional binding and triangulation limits
described above. This does not observe other native carrier classes. Likewise,
nonzero bearer deviation is implemented and tested synthetically, but these two
native profile receipts have zero bearer-deviation records. Their shared inputs
do not qualify that complete nonzero path, or all profiles and horizons.

## Historical residuals with numerical emulation

The figures below document the old guard experiment and accompany the
archived receipts. Refer to the release comparison above for current values.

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

Other native carrier classes and native renderer tessellation remain unobserved;
the bounded symbol-backend qualification above does not establish whole-profile
leaf mesh identity or production resource binding.
Conditional shared effective geometry inputs and unchanged Julia RNG states do
not establish raw global C++/Julia RNG parity.
