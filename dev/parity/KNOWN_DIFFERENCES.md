# Known geometry differences

This qualification leaves production geometry unchanged. Full cone coverage and
close dimensions do not establish coordinate or frame parity; PAR-4 stays open.
The native reference uses the historical source tree
`30459faa11d88eef06a09fb5cda7530f0b6b1a405de7f0373791e4a0983de273`.
Line numbers below refer to that external tree, not to copied simulation code.

## Near-vertical bearer frames

In `VitisModels/AmapSimMod/GeomBrancAMAP.cpp`, ordinary bending calls
`axeInsertionOn(currentTriedron, currentTriedron, 8, ...)` at line 789. The
single-internode `SimpleImmediateOrgan` path uses the same mode at line 1077.
Mode 8 rotates the direction and then calls `determine_plagio` toward world up
(lines 468–478). `determine_plagio` (lines 104–131) delegates to
`VitisCore/Include/UtilMath.h::projection_plan` (lines 191–220), which forces the
secondary vector to `(1, 0, 0)` when the projected vector has squared norm below
`0.0001`. This is an explicit legacy threshold rule.

Julia's `_transport_gravity_bending_frame` in
[`reconstruction.jl`](../../src/geometry/reconstruction.jl) rotates the existing
complete frame. It preserves the transverse phase instead of applying that
legacy post-bending reset. At Merisier stage 2, bearer axes 10 and 11 approach
vertical at internode index 18. C++ consequently resets both secondary vectors
to global X. Their single-internode Nature-2 children, axes 64 and 59 respectively,
then receive effectively the same insertion frame. They also share the same
observed fourth native `computeAlea` value, `0.1140751838684082` from stream 24.
Julia retains their different bearer phases; the observed child azimuth
residuals are approximately 95.46° and 178.57°. This explains the large paired
tip residuals despite a much closer whole-plant centerline envelope. The native
owner IDs use the same architectural observer map, rather than display numbers.

## Near-vertical direction perturbation

Before applying any insertion mode, `axeInsertionOn` checks both horizontal
components of its reference direction. If both magnitudes are below `0.0001`,
it sets the X component to `0.0001` (`GeomBrancAMAP.cpp`, lines 325–329). In bending
calls the current/reference matrices alias, so this also perturbs the current
direction. Rauh's second 5-unit segment consequently ends at native X ≈ 0.0005
rather than approximately zero in Julia. Subsequent support coordinates can
accumulate this difference.

Neither difference is corrected or normalized away by this report. A future
change needs a focused near-vertical bearer/child test, a review of the intended
legacy compatibility policy, and renewed geometry/visual checks. No alteration
of native poses, coordinate fitting, or relaxed threshold is used to claim parity.
