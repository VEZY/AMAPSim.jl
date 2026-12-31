# Native C++ geometry qualification

`dev/geometry_parity.jl` compares the independently captured historical C++
`GeomElemCone` observations with Julia internode geometry at stage 2. Rauh and
Merisier use the existing 414/229-uniform architecture tapes and final physical
MTG checks. Native cone observations, effective geometry inputs and provenance
are under `test/fixtures/geometry_profiles_replay/`.

## PAR-4 decision and remaining scope

The [release comparison](KNOWN_DIFFERENCES.md#release-policy-remove-temporary-numerical-emulation)
reports the effects of removing numerical emulation. The results and
receipts below document the earlier C++ qualification.

**The bounded Rauh/Merisier stage-two milestone is accepted and closed.** Its
coverage, dimensions, independent mechanism checks, unchanged architecture/RNG
contracts and inspected paired centerlines are sufficient to continue with
coupling contracts and the existing parameter editor. This accepts a specific
working geometry path; it does not declare global historical geometry parity.

| Category | Current finding | Disposition |
| --- | --- | --- |
| Small numerical and frame-convention differences | Maximum endpoint component errors are 0.04419 mm / 0.03344 mm; frame-component errors are 1.410e-4 / 1.506e-4. Identified causes include Float32 arithmetic and conditioning raw skew frames into proper PlantGeom frames. Attribution is not exhaustive. | Accept these measured residuals for the two stage-two cases; keep the unchanged diagnostic thresholds and their failing labels visible. Do not pursue bitwise identity. |
| Implemented and exercised mechanisms | Dimensions, primary modes 1/6, radial placement, bending and lateral mode-6 actual/virtual insertion have independent reference checks; other lateral modes, sympodial and bearer-deviation paths also have focused regression coverage. | Keep the tests and model rules. Kernel coverage is distinct from native whole-profile coverage. |
| Primary insertion | The original comparison covered modes 1 and 6. | All nine modes now have parameter-aware initialization. Keep broader profile validation separate. |
| Leaf/native mesh qualification | [The mesh extension](meshes/README.md) validates genuine Julia `Leaf` surfaces/lifecycle and six native symbol vertex transformations under shared explicit placement inputs. The 300 observed carriers are cones; resource/leaf labels depend on an explicitly selected DTA catalog, whose bundled Merisier FPA differs from the frozen replay. | Accept these bounded checks, without claiming production SMB/DTA binding or whole-plant leaf mesh parity. Native GPU tessellation remains unobserved; concave/nonplanar polygons require a surface contract. |
| Tube winding corrected | Registered PlantGeom 0.20.0 emits inward tube faces/caps. [PR #179](https://github.com/VEZY/PlantGeom.jl/pull/179) is merged at `0926bd7`; the merged source passes **907 selected AMAPSim + 26 native-resource assertions**, plus paired open/capped checks on all 195/105 profile owners. Vertices, areas, MTGs and RNG contracts are preserved; normals and signed volumes reverse correctly. | Integrated and qualified in external pinned environments, **216.078 s / 600 s** including all attempts. The corrected source is unreleased. The 44 known failures now apply only to the exact old released version/source hash; other sources run strict tests. [Post-merge receipt](meshes/merged-validation.json). |
| Other observations still missing | These two replays contain no nonzero bearer-deviation records. Other profiles/horizons remain unqualified. | Extend observation for a concrete target. Bearer deviation already exists; missing native observations do not establish missing implementation. |
| Numerical emulation | The original experiments imitated native rounding and guard thresholds. | Production uses [orthonormal frames](KNOWN_DIFFERENCES.md#release-policy-remove-temporary-numerical-emulation). |

The stop criterion combines **195/195 + 105/105 cone owners**, no missing or
extra geometry in that scope, **900 dimension observations within thresholds**,
414/229 matched architecture draws and final physical MTGs, unchanged Julia RNG
states during geometry, independent native mechanism oracles, and the existing
**1,129 passing targeted assertions in 264.826 s / 600 s**. Coordinate and frame
comparisons do not all pass `1e-6`; acceptance here is an explicit scope decision,
not a wider tolerance or proof that every remaining discrepancy is explained.

The tube winding correction is merged and revalidated locally; publication and
adoption through the dependency registry remain. Imported polygons also need a
deterministic cleanup/triangulation contract. These gates
matter before orientation-sensitive light/physiology qualification. In parallel,
the next contract priority remains **COUP-6 then COUP-1**: verify wrapper variable contracts,
then define a growth intent before organ creation, its identity, carbon demand
and time/unit conventions. Allocation and realization follow in COUP-2. Existing
after-event callbacks do not provide that pre-creation decision. UI-2/UI-3 can
advance through small editor improvements without waiting for universal geometry
parity. Compound leaves and textured realism remain separate extension work.

The original cone assessment reuses the authenticated reports and receipt below.
The [mesh extension](meshes/README.md) records separate Kaimon campaigns: native
asset qualification (163.108 s Julia / 600 s plus 144.901 s native / 300 s) and
the candidate winding correction (261.651 s Julia / 600 s, all attempts), then
merged-tree qualification (216.078 s Julia / 600 s, all attempts). No new full suite, graphical-editor run, performance
benchmark or release validation is claimed.

## Stage-two qualification, 2026-10-23

This section describes the archived experiment. The release implementation
uses the shared insertion and light-directed kernels instead of the private
helpers named in this record.

Lateral mode 6 now applies the native separate-reference direction guard and
Float32 rotations, including virtual branches used for bearer deviation. The
stage-two rerun reduces the Merisier discrepancy; Rauh is almost unchanged.
**Coordinate and frame residuals remain**; this is
a bounded qualification against instrumented C++ source, not a claim of
archived-binary identity or global AMAPsim parity.

| Profile | Matched cones | Maximum endpoint error (cm), before → corrected | Maximum frame component error, before → corrected | Corrected maximum length/diameter error (cm) |
| --- | ---: | ---: | ---: | ---: |
| Rauh | 195 / 195 | 0.00441928 → 0.00441885 | 0.000140989 → 0.000140989 | 3.815 × 10⁻⁷ |
| Merisier | 105 / 105 | 0.00406865 → 0.00334410 | 0.000184601 → 0.000150607 | 1.068 × 10⁻⁷ |

“Before” is commit `2ce00c82ac32b3053ffec18e9b6ecc7d4a0b67b6`; the corrected
column is commit `780595e`, rerun with the same native architecture tapes
and geometry inputs. Endpoint errors and dimensions use native historical FPA
centimetres, without conversion; frame errors are dimensionless. All 585/315 dimension
observations remain within the declared diagnostic thresholds. Endpoint vectors
exceed those thresholds in 306/390 Rauh and 207/210 Merisier observations.
Frame vectors exceed their thresholds in 546/585 Rauh and 306/315 Merisier
observations. Corrected maximum centerline-envelope edge errors are 0.000952025
and 0.000231572 cm, respectively. A close envelope does not establish each individual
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

[Known differences](KNOWN_DIFFERENCES.md) details these corrected mechanisms.
The private `_legacy_relative_insertion_frame` now serves primary modes 1/6,
lateral mode 6 and mode-6 virtual branches used to resolve bearer-deviation
rotation axes. The public proper-frame insertion kernels retain their existing
semantics. Native Float32 transverse matrices can be skewed; Julia projects
them to the proper orthonormal PlantGeom contract. The remaining residuals
bound the observed discrepancy in these two cases without establishing exact
raw-frame, tessellation or general model parity. They are not all individually
attributed to one cause.
The small [bending oracle](../../test/fixtures/legacy_vertical_geometry/)
and [primary/attachment oracle](../../test/fixtures/legacy_attachment_primary/)
retain raw C++ observations separately from independently derived proper frames.
The latter includes eight lateral-mode-6 cases, captured twice identically
without RNG calls. Its proper-frame tolerance is explicitly two Float32 epsilons
for the different matrix/vector multiplication association. The native observer
measures a maximum `6.54e-8` proper-frame difference between its left-associated
and nested matrix products on those cases.
The bounded milestone is closed; global PAR-4 remains partial for the explicit
implementation and observation scope above.

The conditional geometry inputs comprise 72/43 native effective axis values.
The full actual architecture ReplayRNG is serialized immediately before and
after detached geometry construction: all 2,078,609/1,162,591 bytes are unchanged
within each run, without invoking its copy callback. Serialized bytes and hashes
are not required to match those of another Julia process. The Julia fallback
RNG is also unchanged.
The existing 414/229-uniform architectural prefixes and final physical MTG
checks still match their native references. Native receipts separately retain
289/173 geometry draws, including a final discarded draw that advances the
native caller stream. This is **not raw global C++/Julia RNG parity**. Native
captures repeat byte-identically. The CI-discoverable comparator wrapper passes
51 assertions: 35 pure contracts plus 16 native-fixture checks. These fast checks
are distinct from completing the two real architecture replays. The
[current validation receipt](validation.toml) records **1,129 passing targeted
assertions** and **264.826 s / 600 s** cumulative child execution, including
all attempts. The paired figures were regenerated and visually inspected. The
graphical editor checks and full package suite were not rerun in this batch;
this is not an optimized performance measurement.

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

This original observer exports cones. The [mesh extension](meshes/README.md)
separately observes native symbol vertices/polygons and conditional leaf labels;
it does not qualify automatic resource binding or native GPU tessellation.
Other carrier classes remain unobserved. A small endpoint residual is not
proof of matching surfaces or global AMAPsim parity.

Fast comparator contracts and native fixture integrity are CI-discoverable in
`test/test-geometry-profile-comparator.jl`. To run the standalone contracts
through Kaimon without simulating biology:

```julia
include("dev/parity/test_geometry_parity.jl")
AMAPSimGeometryParityTests.run_tests()
```
