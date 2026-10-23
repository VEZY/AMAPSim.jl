# Leaf, native symbol and tessellation qualification

**2026-10-23: partial qualification.** Julia leaf surfaces and the native
symbol vertex transformations pass their bounded checks. Surface orientation
of generated tubes fails under registered **PlantGeom 0.20.0**. Historical
polygon boundaries are observed, but native renderer tessellation is not.
These are separate findings; this report does not declare global mesh parity.

The targeted Kaimon suite has **863 passing assertions, 44 known broken gates,
zero unexpected failures and zero errors**. The 44 markers concern outward
tube faces/caps, positive signed volume and its convergence. They remain
explicit failed scientific expectations, not 44 additional passing checks.
No production code, architectural rule or random stream was changed.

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

## Confirmed tube orientation defect

The emitted `ExtrudedTubeGeometry` triangles point **inward**, including caps,
in the registered PlantGeom version. A closed 4 cm long, 2 cm diameter tube
with eight sides has area 30.1485939209 cm² but signed volume
**−11.3137084990 cm³**. This is a winding defect, not a small C++ coordinate
residual. Taking an absolute volume or reversing triangles only in the
comparator would conceal it; neither is used to pass the gates.

[tessellation.json](tessellation.json) records 16 cylinder/frustum cases.
At 32 sides, area errors relative to the smooth surface are below **0.28%**
for all four open/closed configurations, down from 9.97–15.86% at four sides.
Closed volumes remain negative; their outward-volume expectations fail.
Open-surface volume sums are recorded diagnostically and have no solid-volume
interpretation. Tube orientation must be corrected in PlantGeom and these
markers removed after revalidation, before accepting orientation-sensitive
light/physiology coupling or release geometry. This task validates and
localizes the defect; it does not patch a dependency cache or another repo.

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
- [`test-native-mesh-qualification.jl`](../../../test/test-native-mesh-qualification.jl)
  and [`test-mesh-tessellation-convergence.jl`](../../../test/test-mesh-tessellation-convergence.jl):
  new TestItems picked up by the existing package runner.

All Julia child attempts total **163.108 s / 600 s**, including three failed
setup/report-generation attempts subsequently corrected. Native capture/build
processes total **144.901 s / 300 s**, including the authored oracle. No timeout.
The successful final test child took 37.463 s; its measured test body was
30.898 s including 28.299 s attributed to compilation. These are validation
timings, not a performance benchmark. No fresh full-package, GUI or release
validation is claimed.

## Next decision

Retain these bounded checks and the prior cone qualification. First correct
the PlantGeom tube winding and repeat its area/topology/normal/volume checks.
Define deterministic cleanup/triangulation for imported nonplanar, concave or
degenerate polygons before exposing their areas/normals to functional models.
Production SMB/DTA binding is a distinct implementation task. COUP-6/COUP-1
contract design and UI work can proceed while those surface gates remain
open; full orientation-sensitive coupling needs them resolved. Primary modes
2/4/5/7/8, nonzero bearer-deviation whole-profile checks and other horizons
retain their previous separate scope.
