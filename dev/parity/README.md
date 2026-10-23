# Native C++ geometry qualification

`dev/geometry_parity.jl` compares the independently captured historical C++
`GeomElemCone` observations with Julia internode geometry at stage 2. Rauh and
Merisier use the existing 414/229-uniform architecture tapes and final physical
MTG checks. Native cone observations, effective geometry inputs and provenance
are under `test/fixtures/geometry_profiles_replay/`.

## Stage-two qualification, 2026-10-23

The legacy near-vertical bending correction substantially reduces the Merisier
endpoint discrepancy. **Coordinate and frame parity remain unresolved**; this
is a bounded qualification against instrumented historical C++ source, not a
claim of archived-binary identity or global AMAPsim parity.

| Profile | Matched cones | Maximum endpoint error, before → corrected | Maximum frame component error, before → corrected | Corrected maximum length/diameter error |
| --- | ---: | ---: | ---: | ---: |
| Rauh | 195 / 195 | 0.675881 → 0.675637 | 0.000238321 → 0.000140989 | 3.815 × 10⁻⁷ |
| Merisier | 105 / 105 | 38.925875 → 0.222385 | 1.999689 → 0.398588 | 1.068 × 10⁻⁷ |

“Before” is commit `c2d96a4a60b20eddfad61ce69f60e5833c95777c`; the corrected
column is the `e7fe847` rerun with the same native architecture tapes and
geometry inputs. Endpoint errors and dimensions use native FPA units, with no
conversion; frame errors are dimensionless. All 585/315 dimension observations
remain within the declared diagnostic thresholds. Endpoint vectors exceed
those thresholds in 306/390 Rauh and 209/210 Merisier observations. Corrected
maximum centerline-envelope edge errors are 0.377050 and 0.083885, respectively.
A close envelope does not establish correct individual organ coordinates.

The [Rauh report](results/rauh/rauh-comparison.toml) and
[Merisier report](results/merisier/merisier-comparison.toml) retain exact residual
maxima, first divergences, worst samples and complete organ observations. Both
absolute and relative diagnostic thresholds remain `1e-6`; they label errors
and were not widened. Final tube frames are measured from their transformed
local basis after bending, rather than stored pre-bending insertion attributes.
An independent rotation/scale/translation test checks that observation contract.

[`_legacy_gravity_bending_frame`](../../src/geometry/reconstruction.jl) now
reproduces the guarded near-vertical main perturbation, native Float32 bending
operations and post-bending gravity releveling, including at zero bend angle.
It normalizes the result into a proper orthonormal PlantGeom frame: native
fallback frames can be skewed, so raw frame-entry identity is not the boundary
contract. The small [native frame oracle](../../test/fixtures/legacy_vertical_geometry/)
keeps raw C++ observations separate from the independently derived proper frame.
[Known differences](KNOWN_DIFFERENCES.md) documents this boundary and the
remaining primary mode-6 insertion and radial attachment mechanisms. PAR-4
remains open.

The conditional geometry inputs comprise 72/43 native effective axis values.
The full actual architecture ReplayRNG is serialized immediately before and
after detached geometry construction: all 2,078,573/1,162,659 bytes are unchanged,
without invoking its copy callback. The Julia fallback RNG is also unchanged.
The existing 414/229-uniform architectural prefixes and final physical MTG
checks still match their native references. Native receipts separately retain
289/173 geometry draws, including a final discarded draw that advances the
native caller stream. This is **not raw global C++/Julia RNG parity**. Native
captures repeat byte-identically. The CI-discoverable comparator wrapper has
passed 51 assertions: 35 pure contracts plus 16 native-fixture checks. These
fast checks are distinct from completing the two real architecture replays.

The [current validation receipt](validation.toml) records **913 focused assertions**
(553 geometry, including 38 native-frame checks; 286 controller/editor; 23 graphical;
51 comparator/fixture checks). All four Julia attempts, including the interrupted
diagnostic baseline, total **377.034 s within 600 s**. This is not a fresh full
package-suite run or an optimized performance measurement.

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
