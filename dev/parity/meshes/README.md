# Leaf, native symbol and tessellation qualification

**2026-10-24: partial native qualification; orientation fixes merged and revalidated.** Julia
leaf surfaces and native symbol vertex transformations pass their bounded
checks. The tube defect found in registered **PlantGeom 0.20.0** is corrected
by [PlantGeom PR #179](https://github.com/VEZY/PlantGeom.jl/pull/179), merged as
**`0926bd7`**. This source still reports version 0.20.0; it is not a new release.
Historical polygon boundaries are observed, but native renderer tessellation
is not. This report does not declare global mesh parity.

Fresh Kaimon checks on the merged source pass **907 selected AMAPSim assertions
and 26 supplementary native-resource assertions**, with no broken expectations.
Rauh/Merisier stage-two replay, final physical MTG and corrected meshes match
the prior candidate exactly. The released-source compatibility check passes
863 assertions and retains its 44 known broken expectations. The checked-in
tests now select these only for the exact released version and extrusion source
hash; every other source runs the strict assertions. AMAPSim production code,
architectural rules and random streams are unchanged. See the
[post-merge receipt](merged-validation.json).

The earlier winding campaign passed **644 PlantGeom and 907 AMAPSim assertions**
on candidate `5483584`, using an external strict test copy. Its
[receipt](winding-validation.json) and the earlier
[released-source receipt](validation.json) retain their original provenance.

## What is accepted

| Check | Result | Scope |
| --- | --- | --- |
| Genuine Julia `Leaf` owners | 50 new assertions pass | Planar shared prototype and folded point-mapped surface, oblique placement, anisotropic dimensions, world vertices, one-sided area, geometric normals, merged face-owner area, exact rebuild, abscission and RNG preservation. |
| Native carrier inventory | 195 Rauh + 105 Merisier owners | All 300 are `GeomElemCone` carriers. No other carrier class occurs in these two stage-two captures. Carrier class alone does not identify the visible symbol mesh. |
| Original C++ symbol materialization | Six real resources, repeated identically | Five symbols selected by the observed profiles plus one standalone fruit resource, parsed and transformed by original `Symbole::read` / `CalculerPoints`. |
| Julia backend versus C++ vertices | All six cases meet `atol=1e-6 m` | Maximum component error **2.4045e-8 m = 0.000024045 mm**, under the same source mesh, taper and placement inputs. Declared fan triangle indices and winding also match. |
| Hermetic independent oracle | Three authored shapes pass | Quad blade, capped four-sided cylinder and octahedron parsed by original C++; no historical asset is redistributed. |
| Tube area/topology | Analytic polygon areas and convergence pass | Cylinder and tapered successor, 4/8/16/32 sides, open/closed ends; finite coordinates, expected boundaries/Euler characteristic, no nonmanifold edges or orientation conflicts. Collapsed dimensions are diagnosed separately. |

The new leaf abscission check sets the status to `:abscised` explicitly and
checks geometry/area cleanup; it does not newly validate its biological trigger.
Fan-index identity checks preservation of triangles derived from shared native
polygon indices, rather than an independent historical triangulator.

The real resources are `entn105`, `fleu101`, `feulit2`, `fentn105`, `feumeri2`
and standalone `frumeri`. The fruit control is **not an observed stage-two
fruit organ**. Coordinate errors and areas under the declared fan are in
[native-qualification.json](native-qualification.json); the portable oracle is
in [authored-qualification.json](authored-qualification.json).

The 300 owner keys, native symbol identifiers and carrier classes are observed
directly. Resource names and organ labels use an **explicitly selected bundled
same-profile DTA/FCA catalog**. It classifies 260 supports as `entre-noeud` and
40 as `feuille`, conditionally on that catalog. In particular, the bundled
Merisier FPA differs numerically from the frozen replay FPA; the replay does
not automatically load the bundled DTA. This is not proof of automatic
binding or of 40 canonical botanical `Leaf` nodes. **Nature 2 is never used
to infer a leaf.** See [inventory-summary.json](inventory-summary.json).

The Julia comparator constructs public `PointMappedGeometry` and `AffineMap`
from source vertices plus explicit inputs, without using the captured C++
world vertices as Julia geometry. It validates this backend path. It neither
implements a production SMB importer nor independently reconstructs the
AMAPSim pose or catalog binding. The earlier stage-two cone/pose comparison
remains a separate qualification with its recorded residuals.

## Tube orientation corrected and revalidated

The extrusion embeds local section Y on `-v`, reflecting the profile. The fix
chooses triangle winding from the signed XY section area and the first
noncollapsed width/height scale parity. It corrects closed CCW profiles while
preserving already outward CW profiles, constant scale reflections, vertices,
diagonals and the authored orientation of open surfaces. Convex center-fan
caps remain the same triangulation. Concave, nonplanar or self-intersecting
sweeps are outside that validity guarantee.

Fresh baseline/candidate replays qualify all **195 Rauh + 105 Merisier**
stage-two tube owners, first open and then capped. Every owner is regular in
these cases. Native final MTGs and the 414/229-uniform traces match. Vertices,
per-triangle areas, dimensions, final poses and owners are exactly unchanged;
faces reverse, geometric normals reverse and become outward, and each closed
volume becomes positive and opposite to its baseline value. Analytic polygonal
frustum areas/volumes and edge topology are checked separately for every owner.

| Profile | Open area (cm²), unchanged | Capped area (cm²), unchanged | Sum of signed organ volumes (cm³), before → corrected |
| --- | ---: | ---: | ---: |
| Rauh | 152546.642589 | 222243.752080 | −1034841.510319 → +1034841.510319 |
| Merisier | 48593.575517 | 66943.022895 | −201624.850280 → +201624.850280 |

These volumes are **sums of individual closed organs**, not a union volume of
the plant. Complete RNG bytes remain unchanged within every reconstruction;
fallback RNG hashes also match between processes. The callback-bearing replay
RNG includes a model graph: its cross-process serialization hashes differ and
are not used as a canonical stream comparison. Full primitive draw/call/
zero-draw/final-state traces are compared exactly. The scene invalidation
counter is checked separately: exactly +1 per nonempty reconstruction, with
the same values before/after the fix.

[winding-profiles.json](winding-profiles.json) records the paired profile
metrics and RNG receipts; [winding-validation.json](winding-validation.json)
records provenance, code/environment hashes and all attempts. Updated
[tessellation.json](tessellation.json) contains 16 corrected cylinder/frustum
cases, with outward sides/caps and positive closed volumes. At 32 sides, area
errors relative to the smooth surface remain below **0.28%**; signed-volume
convergence now passes too. Open-surface volume sums remain diagnostics.

The fix is **merged, revalidated locally and unreleased**. No registered cache
or AMAPSim dependency manifest was patched. Validation uses external environments
that load PlantGeom main at `0926bd7`, verified by package path and Git SHA.
The merge includes prior base changes from `10530b52` (numeric aliases, terrain
and transformation matrices), so its tree is qualified separately from PR head
`5e1e95e`. The 44 known failures are conditional on the exact old released
extrusion source; they are strict tests with this merged dependency, even though
both sources report version 0.20.0.

## Post-merge qualification

| Check | Outcome | Child wall time |
| --- | --- | ---: |
| Rauh/Merisier replay and open/capped geometry | 195/105 owners, 414/229 uniforms; MTG, traces and all corrected mesh fields unchanged | 83.266 s |
| Selected AMAPSim suites | 907 strict assertions passed in each of two runs | 41.907 / 32.150 s |
| Six original native resources | 26 assertions pass; published comparison metrics exactly unchanged | 6.947 s |
| Exact released dependency compatibility | 863 passes, 44 known broken expectations | 44.448 s |

All attempts total **216.078 s / 600 s**, with no timeout. The two selected
suite runs completed successfully before a supplementary report comparison
failed: first it compared raw arrays with a compact report, then retained
`bounds` fields omitted from the historical publication. A separate 7.361 s
diagnostic isolated this projection difference. The final native run applies
the same publication projection and compares every retained metric exactly;
no geometric tolerance or product code changed. All attempts are in the receipt.

Compilation is included in measured execution time: the profile expression
took **68.273 s**, including **37.822 s** compilation; the last selected suite
expression took **26.813 s**, including **24.975 s** compilation. Child wall
times also include startup/imports and other driver checks. These are bounded
qualification timings, not performance benchmarks. Source guards and the
repository Project/Manifest remain unchanged. No fresh full-package, GUI or
documentation-build validation is claimed for the merged tree.

## Native polygons are not a unique triangulated surface

The native OBJ path chooses a symbol through `getSymbole()`; a cone carrier
is therefore insufficient to describe the final shape. We preserve original
polygons and explicitly derive first-vertex fans for comparison. The original
renderer/GPU triangles were **not observed**.

- `feulit2` contains repeated-index degeneracies: two fan triangles have zero
  area. `frumeri` has 19 zero-area fan triangles, open/nonmanifold edge
  diagnostics and polygons requiring care.
- Merisier `feumeri2` has **10/14 nonplanar polygons and one concave six-gon**
  under the recorded Float32-scale tolerances. Switching all nine quad
  diagonals changes the total chosen-fan area by **−6.5693e-6 m² (−0.0894%)**.
  This is sensitivity to a surface definition, not a Julia/C++ vertex error.
- The standalone fruit has two nonplanar and two concave polygons. Another
  polygon has a crossing in best-fit-plane projection; this audit does not
  establish a complete three-dimensional self-intersection analysis. Its worst quad has
  a 4.51% diagonal area difference and is itself concave/nonplanar, so both
  splits cannot simply be declared valid alternatives.

[polygon-audit.json](polygon-audit.json) records best-fit-plane projection,
convexity, degeneracy and diagonal sensitivity without altering the input.
Its plane uses covariance eigenvectors; `mesh_qualification.jl` separately
reports distance to an oriented fan-area plane. Those nonplanarity values
use different definitions and should not be interchanged.

The source exporter applies normalized **`A*n`** to stored shading normals,
without an inverse transpose or taper Jacobian. Those historical attributes
are recorded separately from surface normals recomputed from triangle edges.
Agreement of transformed vertices/fan indices does not establish agreement
of these two normal contracts or a unique physical leaf area.

## Reproduction and evidence boundary

The external native capture uses original source tree
`30459faa11d88eef06a09fb5cda7530f0b6b1a405de7f0373791e4a0983de273`
and a pinned local compiler image. Each profile's old architecture and cone
capture remains byte-identical; observers draw no random values. Each symbol
materialization was repeated identically. Tool/source/resource hashes are
in [native-provenance.json](native-provenance.json) and the external index.
The final reference and index hashes are verified by the Julia comparator.

Real resource bytes, raw source/world meshes, derived figures and native
source/build copies remain outside this repository under the boundary in
[reference/legacy/README.md](../../../reference/legacy/README.md). Only tools,
authored oracle shapes, hashes and compact derived diagnostics are committed.
The external locations are in [validation.json](validation.json); the paired
stem/leaf/fruit figure was generated and visually inspected with identical
paired camera/axis limits, using the declared fan.

Relevant entry points:

- [`capture_symbol_meshes.py`](../../../reference/legacy/cpp/capture_symbol_meshes.py)
  and [`publish_symbol_meshes.py`](../../../reference/legacy/cpp/publish_symbol_meshes.py):
  bounded native capture/authentication; reject repository destinations.
- [`capture_authored_symbol_meshes.py`](../../../reference/legacy/cpp/capture_authored_symbol_meshes.py):
  generate the redistributable oracle with the original parser.
- [`mesh_qualification.jl`](../../mesh_qualification.jl):
  `qualify_native_fixture(reference_path)` and `compact_report(report)`.
  Run Julia through Kaimon; preserve full results externally.
- [`mesh_polygon_audit.py`](../../mesh_polygon_audit.py):
  `--reference /external/reference.toml --output /external/polygon-audit.json`;
  emits derived diagnostics only.
- [`tube_winding_validation.jl`](../../tube_winding_validation.jl):
  `AMAPSimTubeWindingValidation.run(external_output)` with the old dependency,
  then `run(new_external_output; baseline=external_output)` with the corrected
  source. Run each in a fresh Kaimon-controlled child with pinned dependencies.
- [`test-native-mesh-qualification.jl`](../../../test/test-native-mesh-qualification.jl)
  and [`test-mesh-tessellation-convergence.jl`](../../../test/test-mesh-tessellation-convergence.jl):
  TestItems picked up by the existing package runner. Run against both the
  known released source and a pinned corrected dependency; the latter must
  report zero broken expectations without rewriting the test files.

The earlier candidate winding campaign totals **261.651 s / 600 s**, including one harness
failure that initially treated the scene invalidation counter as botanical
state. Focused test children took 9.526/38.104 s; successful baseline/candidate
profile children took 72.182/80.785 s. Both profile runs separate measured
compile time from total validation time in their receipt. No timeout. These
are validation timings, not a performance benchmark. The earlier native
asset campaign's 163.108 s Julia and 144.901 s native capture/build remain
separate. No fresh full-package, GUI, documentation-build or release validation
is claimed.

## Next decision

Retain these bounded checks and the prior cone qualification. Publish/adopt a
corrected PlantGeom release before depending on it through the registry; the
merged source is already qualified locally. Retire the narrowly scoped released
source exception once that dependency is no longer supported.
Define deterministic cleanup/triangulation for imported nonplanar, concave or
degenerate polygons before exposing their areas/normals to functional models.
Production SMB/DTA binding is a distinct implementation task. COUP-6/COUP-1
contract design and UI work can proceed; full orientation-sensitive coupling
must use the corrected dependency and an explicit surface contract. Primary modes
2/4/5/7/8, nonzero bearer-deviation whole-profile checks and other horizons
retain their previous separate scope.
