# Native C++ geometry qualification

`dev/geometry_parity.jl` compares the independently captured historical C++
`GeomElemCone` observations with Julia internode geometry at stage 2. Rauh and
Merisier use the existing 414/229-uniform architecture tapes and final physical
MTG checks. Native cone observations, effective geometry inputs and provenance
are under `test/fixtures/geometry_profiles_replay/`.

## Stage-two qualification, 2026-10-23

Primary insertion randomization and radial attachments now reproduce the
identified historical mechanisms. Their stage-two rerun substantially reduces
both endpoint discrepancies. **Coordinate and frame residuals remain**; this is
a bounded qualification against instrumented C++ source, not a claim of
archived-binary identity or global AMAPsim parity.

| Profile | Matched cones | Maximum endpoint error, before → corrected | Maximum frame component error, before → corrected | Corrected maximum length/diameter error |
| --- | ---: | ---: | ---: | ---: |
| Rauh | 195 / 195 | 0.675637 → 0.00441928 | 0.000140989 → 0.000140989 | 3.815 × 10⁻⁷ |
| Merisier | 105 / 105 | 0.222385 → 0.00406865 | 0.398588 → 0.000184601 | 1.068 × 10⁻⁷ |

“Before” is commit `41c0a718e3221766f9e6a50db84462172aaf5248`; the corrected
column is commit `2e19e29`, rerun with the same native architecture tapes
and geometry inputs. Endpoint errors and dimensions use native FPA units,
without conversion; frame errors are dimensionless. All 585/315 dimension
observations remain within the declared diagnostic thresholds. Endpoint vectors
exceed those thresholds in 306/390 Rauh and 207/210 Merisier observations.
Corrected maximum centerline-envelope edge errors are 0.000952025 and
0.000231562, respectively. A close envelope does not establish each individual
organ's coordinate agreement.

The [Rauh report](results/rauh/rauh-comparison.toml) and
[Merisier report](results/merisier/merisier-comparison.toml) retain exact residual
maxima, first divergences, worst samples and complete organ observations. Both
absolute and relative diagnostic thresholds remain `1e-6`; they label errors
and were not widened. Final tube frames are measured from their transformed
local basis after bending, rather than stored pre-bending insertion attributes.
An independent rotation/scale/translation test checks that observation contract.

The corrected primary path randomizes modes 1 and 6 using its own persisted
effective geometry value. **Merisier's primary axis uses mode 1 at age 1**;
its missing randomized phase caused the previous 0.398588 frame error. Mode-6
primary support is separately covered by the compact native oracle. Radial
attachments now use the native nominal-angle/mode gate and `0.4 × bearer top
diameter`. The child contributes its captured source frame after bending and
before its own Euler transforms; the bearer contributes its final geometry
frame, including Euler/world rotations. A subsequent translation pass carries
offsets through successors and nested axes. Stored rebuilds recompute offsets
from current dimensions and position.

[Known differences](KNOWN_DIFFERENCES.md) details these corrected mechanisms
and a remaining small separate-reference guard in lateral mode 6. Native
Float32 transverse matrices can also be skewed; Julia projects them to the
proper orthonormal PlantGeom contract. These distinct mechanisms contribute
to the current residuals, which bound the observed discrepancy in these two
cases without establishing exact raw-frame, tessellation or general model parity.
The small [bending oracle](../../test/fixtures/legacy_vertical_geometry/)
and [primary/attachment oracle](../../test/fixtures/legacy_attachment_primary/)
retain raw C++ observations separately from independently derived proper frames.
PAR-4 remains open for the remaining qualification scope.

The conditional geometry inputs comprise 72/43 native effective axis values.
The full actual architecture ReplayRNG is serialized immediately before and
after detached geometry construction: all 2,078,593/1,162,527 bytes are unchanged,
without invoking its copy callback. The Julia fallback RNG is also unchanged.
The existing 414/229-uniform architectural prefixes and final physical MTG
checks still match their native references. Native receipts separately retain
289/173 geometry draws, including a final discarded draw that advances the
native caller stream. This is **not raw global C++/Julia RNG parity**. Native
captures repeat byte-identically. The CI-discoverable comparator wrapper passes
51 assertions: 35 pure contracts plus 16 native-fixture checks. These fast checks
are distinct from completing the two real architecture replays. The
[current validation receipt](validation.toml) records **1,036 passing targeted
assertions** (699 geometry, 286 controller/editor, 51 comparator/fixture) and
**294.924 s / 600 s** cumulative child execution over five attempts. The first
test attempt exposed a Float32 expectation and duplicate stored-frame projection;
both were fixed before the final tests and real-profile rerun. The paired figures
were regenerated and visually inspected. The graphical editor checks and full
package suite were not rerun in this batch; this is not an optimized performance
measurement.

Paired canonical 3D views use the same camera and union bounds. They show
centerlines, not native tessellation or rendered organ radii:

![Rauh: native C++ and Julia centerlines at stage two](results/rauh/rauh-geometry.png)

![Merisier: native C++ and Julia centerlines at stage two](results/merisier/merisier-geometry.png)

## Running the tools

Start Julia through Kaimon. The environment needs AMAPSim and the already-locked
dependencies used by the existing replay tools, including Distributions.
GLMakie is optional and needed only for the static figure, on the main thread.

```julia
using AMAPSim
include("dev/geometry_parity.jl")
reference = joinpath(pkgdir(AMAPSim), "test", "fixtures",
    "geometry_profiles_replay", "rauh", "reference.toml")
comparison = AMAPSimGeometryParity.qualify_profile(reference, "/tmp/geometry-qualification")
AMAPSimGeometryParity.render_pair(comparison, "/tmp/geometry-qualification/rauh.png")
```

The replay authenticates its native input/tape/state fixtures. Only the native
effective geometry random inputs are copied into existing persisted geometry
attributes on the detached Julia snapshot. Coordinates, dimensions, frames and
branch states are never supplied to the Julia reconstruction. Native MT stream
resets and the full native draw receipt remain distinct from Julia RNG behavior;
the tool does not claim raw cross-language RNG state/sequence identity.

The comparison separates anatomical organ coverage, unavailable geometry,
endpoint coordinates, frame vectors, lengths/diameters, centerline envelopes and
tessellation availability. Explicit numerical thresholds label residuals without
rounding or fitting. They cannot hide a missing organ or geometry. All residuals
are computed in memory; the report keeps summary maxima, worst samples, the
first outside-threshold observation and complete native/Julia organ rows for
recomputation. Figures use identical limits and camera, with no coordinate fit,
rescaling or alignment. They show centerlines rather than invented native meshes.

The native observer exports cones. Other historical geometry kinds, native leaf
coverage and actual tessellated native vertices/faces are unobserved. A small
endpoint residual is not proof of matching tessellation or global AMAPsim parity.

Fast comparator contracts and native fixture integrity are CI-discoverable in
`test/test-geometry-profile-comparator.jl`. To run the standalone contracts
through Kaimon without simulating biology:

```julia
include("dev/parity/test_geometry_parity.jl")
AMAPSimGeometryParityTests.run_tests()
```
