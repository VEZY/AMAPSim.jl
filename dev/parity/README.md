# Native C++ geometry qualification

`dev/geometry_parity.jl` compares the independently captured historical C++
`GeomElemCone` observations with Julia internode geometry at stage 2. Rauh and
Merisier use the existing 414/229-uniform architecture tapes and final physical
MTG checks. Native cone observations, effective geometry inputs and provenance
are under `test/fixtures/geometry_profiles_replay/`.

## Stage-two qualification, 2026-10-23

The comparisons completed against independent instrumented C++ source, with
**complete cone coverage and close dimensions, but unresolved coordinate/frame
differences**. This is not a geometric parity pass. The native observations are
not an assertion of archived-binary identity.

| Profile | Matched cones | Maximum endpoint component error | Maximum length/diameter error | Maximum centerline-envelope edge error |
| --- | ---: | ---: | ---: | ---: |
| Rauh | 195 / 195 | 0.675881 | 3.815 × 10⁻⁷ | 0.376982 |
| Merisier | 105 / 105 | 38.925875 | 1.068 × 10⁻⁷ | 0.082245 |

All lengths above use native historical FPA units, with no conversion. No
internode is missing or lacks coordinates within this cone-only scope. All
585/315 length/diameter observations lie within the declared diagnostic
thresholds. Endpoint vectors exceed those thresholds in 387/390 Rauh and
209/210 Merisier observations. The small Merisier envelope residual therefore
does **not** establish correct positions of individual organs.

The [Rauh report](results/rauh/rauh-comparison.toml) and
[Merisier report](results/merisier/merisier-comparison.toml) retain exact residual
maxima, first divergences, worst samples and complete organ observations. Both
absolute and relative diagnostic thresholds are `1e-6`; they label errors and
are not adjusted to accept the outputs. Actual final tube frames, after bending,
are measured from their transformed local basis rather than stored pre-bending
insertion attributes. Their maximum dimensionless component errors are `0.000238321` and
`1.999689` respectively. The independent nontrivial rotation/scale/translation
test verifies that observation contract.

[Known differences](KNOWN_DIFFERENCES.md) trace two mechanisms: the historical
near-vertical direction perturbation, and post-bending projection/reset of a
nearly vertical bearer's transverse frame. Merisier's largest discrepancies
belong to Nature-2 axes 59 and 64; their bearers' different transverse phases
lead to markedly different child azimuths. Production geometry is unchanged.
These findings do not retroactively qualify an older comparison on another
trajectory or complete PAR-4.

The conditional geometry inputs comprise 72/43 native effective axis values.
The Julia fallback RNG remains unchanged in both cases. Native receipts retain
289/173 actual geometry uniform draws, including a final discarded draw that
advances the native caller stream. Thus this is **not** raw global RNG parity;
the 414/229-uniform architectural prefixes remain byte-identical to their
existing native references. Native captures repeat byte-identically. The
CI-discoverable wrapper passes 51 assertions: 35 comparator contracts plus 16
native-fixture checks. Real replay completion is separate from these fast tests.

Paired canonical 3D views use the same camera and union bounds. They show
centerlines, not native tessellation or rendered organ radii:

![Rauh: native C++ and Julia centerlines at stage two](results/rauh/rauh-geometry.png)

![Merisier: native C++ and Julia centerlines at stage two](results/merisier/merisier-geometry.png)

## Running the tools

Start Julia through Kaimon. The environment needs AMAPSim and the already-locked
dependencies used by the existing replay tools, including Distributions.
GLMakie is optional and needed only for the static figure, on the main thread.

```julia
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
