# Geometry compatibility and remaining differences

The current stage-two rerun includes near-vertical bending, primary insertion
randomization, radial attachment and lateral-mode-6 direction-guard corrections.
Cone coverage is complete and dimensions meet the diagnostic thresholds. The
bounded stage-two milestone is accepted; global PAR-4 remains partial for
primary-mode integration, corrected-dependency publication and native surface/import contracts. See the
[decision and remaining scope](README.md#par-4-decision-and-remaining-scope). The native source tree is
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

Exact numerical or bitwise reproduction of the historical C++ implementation
is **not a release requirement**. The purpose of the reference comparisons is
to establish that the AMAPsim mechanisms are understood and correctly
reimplemented. Numerical emulation added to diagnose discrepancies is temporary
validation machinery, even where it currently runs in production reconstruction.

Once the bounded C++ reference validation is considered sufficient, remove
production code whose only purpose is to reproduce historical numerical quirks
**before release**. This includes forced Float32 rounding and multiplication
order, the near-vertical `main.x = 0.0001` perturbation, and historical projection
fallbacks or light-vector magnitude effects that lack a model-level rationale.
Audit the geometry RNG handling too: retain the intended sampling and
reconstruction contracts, rather than historical draw bookkeeping solely for
output matching. These artifacts should not become a permanent public
compatibility option merely to preserve numerical identity.

Keep the actual model rules: insertion modes, primary insertion and randomized
phyllotaxy, radial attachment, and the biological bending laws. Replace numerical
workarounds with robust geometric operations and proper orthonormal frames.
Independent C++ captures and any emulation still needed to explain them belong
in development/reference tooling rather than the released runtime.

Release acceptance must include a review of these removals, regression tests for
the retained mechanisms and degenerate directions, and a renewed Rauh/Merisier
comparison with visual inspection. Preserve the architectural state and RNG
contracts; record intentional geometric differences and their justification.
Update tests that enforce implementation artifacts to check the intended
behavior instead. Do not require bitwise geometry equality or widen thresholds
to conceal an unexplained mechanism error. This cleanup is planned, not yet done.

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

## Missing primary-mode integration

The parameter-aware first-organ initialization in
[`_build_geometry_view`](../../src/geometry/reconstruction.jl) only selects
primary insertion types 1 and 6. Native `initGeomtry` calls `axeInsertionOn` for
primary axes as well as laterals (lines 161–191), with the configured type.
Thus nontrivial primary modes **2, 4, 5, 7 and 8 still lack that initialization
path**; mode 3 is straight. Available pure kernels and live lateral modes 1–8
do not establish support for those primary configurations. This is a real
compatibility gap outside the accepted Rauh/Merisier cases, to cover with small
independent cases before expanding to an affected FPA profile.

The original cone observer is now supplemented by native symbol polygon and
vertex observations, with the conditional binding and triangulation limits
described above. This does not observe other native carrier classes. Likewise,
nonzero bearer deviation is implemented and tested synthetically, but these two
native profile receipts have zero bearer-deviation records. Their shared inputs
do not qualify that complete nonzero path, or all profiles and horizons.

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

Other native carrier classes and native renderer tessellation remain unobserved;
the bounded symbol-backend qualification above does not establish whole-profile
leaf mesh identity or production resource binding.
Conditional shared effective geometry inputs and unchanged Julia RNG states do
not establish raw global C++/Julia RNG parity.
