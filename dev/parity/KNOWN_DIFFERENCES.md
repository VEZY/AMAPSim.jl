# Known geometry differences

The stage-two rerun includes the legacy near-vertical bending correction. Cone
coverage is complete and dimensions agree within the diagnostic thresholds;
coordinate and frame residuals still leave PAR-4 open. The native source tree is
`30459faa11d88eef06a09fb5cda7530f0b6b1a405de7f0373791e4a0983de273`.
Native line numbers below refer to that external tree.

## Corrected bending rule and proper-frame boundary

`GeomBrancAMAP.cpp::axeInsertionOn` changes the reference main X component to
`Float32(0.0001)` when both horizontal components have magnitude below `0.0001`
(lines 325–329). Ordinary bending passes the same matrix as current and reference
(line 789), so the guard also perturbs the current main direction. The
single-internode path uses the same mode at line 1077. Even a zero bend runs
this guard and subsequent frame releveling.

Mode 8 (lines 468–478) constructs its pre-bend frame using the default light
vector `(0, 0, 100)`, rotates the current frame, then calls `determine_plagio`
toward unit world up. `determine_plagio` (lines 104–131) uses
`UtilMath.h::projection_plan` (lines 191–220): when the unnormalized projection's
squared norm is below `0.0001`, its secondary falls back to global X. The light
magnitude therefore matters before bending. Previously Julia transported the
old transverse phase instead of applying this final reset. Near-vertical
Merisier bearers 10/11 then gave their Nature-2 children 64/59 markedly different
azimuths despite the same native effective random input.

[`_legacy_gravity_bending_frame`](../../src/geometry/reconstruction.jl) now
implements that guard, Float32 rotation order and releveling. It then normalizes
the main and projects the secondary perpendicular to it to satisfy PlantGeom's
proper orthonormal frame contract. Native fallback secondary/normal vectors can
be skewed: preserving their raw components would violate that contract. The
[compact native oracle](../../test/fixtures/legacy_vertical_geometry/) retains
raw native observations and separately derived proper-boundary expectations;
the [focused regression](../../test/test-legacy-vertical-geometry.jl) tests the
boundary, strict thresholds, zero-angle behavior and bearer-to-child phase.

The maximum Merisier endpoint component residual falls from 38.925875 to
0.222385 native units; Rauh changes from 0.675881 to 0.675637. Thresholds remain
`atol=rtol=1e-6`. These changes do not establish complete geometric parity.

## Remaining primary insertion mode 6

Native `initGeomtry` applies `axeInsertionOn` to primary axes too
(`GeomBrancAMAP.cpp`, lines 161–191); it only skips the bearer lookup.
`computeInsertAnglePhy` supplies nominal primary phyllotaxy zero (lines 513–516),
but mode 6 adds `π × aleas × (0.5 − alea)`, rotates around the guarded reference
main/normal and relevels toward world up (lines 446–453).

Julia's primary initialization in
[`reconstruction.jl`](../../src/geometry/reconstruction.jl) currently handles
insertion type 1 only. Merisier's first native secondary is approximately
`(0.917130, −0.398588, 0.00000829)`, while Julia starts along X. This identifies a
remaining insertion mechanism; the bending correction does not add it. The
corrected maximum frame component residual remains 0.398588.

## Remaining radial attachment position

Native `initGeomtry` calls `computeInsertTranslation` when insertion type is not
1 and the insertion angle is nonzero (`GeomBrancAMAP.cpp`, lines 199–204).
`GeomBrancCone.cpp` (lines 140–155) attaches at the bearer tip plus the normalized
projection of the child's main into the bearer plane, scaled by
`0.4 × bearer_top_diameter`. `UtilMath.h::projection_mat` (lines 222–226) uses the
raw native normal, despite normalizing an unused copy.

Julia currently sets `InsertionMode="CENTER"` for the corresponding lateral
attachment in [`reconstruction.jl`](../../src/geometry/reconstruction.jl).
Native Rauh axis 80, attached to primary internode index 23, has an attachment
offset norm of 0.680000010, matching `0.4 × diameter = 0.680000019`. Its Y offset
is −0.675636649, equal to the corrected maximum coordinate component residual.
Merisier axis 15 at primary index 17 similarly has offset norm 0.231280017.
These source rules and observations identify the next attachment work; no
coordinate fitting, native-pose injection or threshold relaxation is used here.
