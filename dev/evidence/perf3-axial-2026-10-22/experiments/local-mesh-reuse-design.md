# Narrow local-mesh reuse experiment (design; no package changes)

The first implementable slice is **resolved `ExtrudedTubeGeometry` materialization**,
not selective AMAP reconstruction or a replacement unit-cylinder prototype.
All reconstruction traversals, prototype builders/selectors, intrinsic/physical
hooks, frame hooks and RNG draws still execute, in their existing order. After
reconstruction, cache only the deterministic mesh produced by `extrude_tube_mesh`;
apply the current world transformation on every call. Do not cache a transformed
mesh, owner map, node, source/prototype identity or GPU resource.

This does not reduce `build_geometry!` itself. Existing warm report medians from
`dev/evidence/perf3-upstream-2026-10-22/runs/amap-geometry-candidate/comparison.toml`
(36 nonzero warm observations/profile, current AMAP adapter) are:

| Profile | build_geometry! | detached snapshot copy | per-owner materialization | merged materialization |
|---|---:|---:|---:|---:|
| Rauh | 10.516 ms | 4.025 ms | 7.923 ms | 0.390 ms |
| Merisier | 2.343 ms | 2.167 ms | 1.586 ms | 0.114 ms |

Those are separate benchmark phases, not an additive UI pipeline. The last two
phases are not interchangeable: the benchmark's per-owner calls cross a dynamic
boundary and scene merging batches by type. Profile the actual UI path before
claiming an end-to-end benefit.

## Minimal API shape, only if the probe justifies it

A caller-owned `LocalMeshCache(max_entries=256, max_vertices=...)`, no global
cache and no automatic cache attached to botanical MTGs. An internal wrapper
`_geometry_to_mesh(geom, cache)` dispatches only the supported source; generic
fallback calls existing `geometry_to_mesh(geom)` with **no new keyword forced on
custom geometry methods**. Optional cache plumbing can be limited to the scene
materialization entry point. Do not export a broad incremental engine yet.

- Cache key copies every local extrusion input **by value**: path, n_sides,
  radius, radii, widths, heights, path_normals, torsion and cap_ends. Float64 bit
  keys preserve signed zeros. Dimensions/units are already resolved in the path
  and cross-section scales; changed numerical units necessarily change the key.
- Do not include `transformation`: pose/support changes still apply that current
  transformation to every vertex. Pose changes must never return an earlier
  world-space mesh.
- Material is not used by local extrusion. Exclude it from the local key but
  never cache materials/UV/normals or rendered geometry. Current source material
  and ownership are still consumed downstream.
- Restrict eligibility to plain built-in Float64 scalars and ordinary vectors
  containing built-in immutable 3D points/tuples, plus ordinary numeric vectors;
  unexpected/custom scalar/vector types take the existing full path. Do not
  accidentally memoize arbitrary `getindex`/iteration side effects.
- PointMappedGeometry and custom materializers take the old path. Their maps can
  carry mutable state or consume RNG even if the source type is immutable.
- Cache stores an internal local mesh, never returns it to users. Transformation
  always allocates a fresh result through existing `apply_transformation_to_mesh`.
  Mutating the returned mesh cannot corrupt another organ or later frame.
- Copy key contents, not references to mutable input arrays. Mutating path/radii
  after a call must miss; moving values back can safely hit the old immutable
  snapshot. Prototype mutation is resolved by normal reconstruction before the
  key is built, so no implicit prototype revision registry is required here.
- A strict entry bound is insufficient for arbitrary dense paths: also cap total
  cached vertices/faces or bytes and bypass individually oversized entries.
  Caller/session lifetime owns disposal; no cross-session sharing/thread safety
  promise in this first slice.
- Unknown custom callbacks and allometry still run. A changed resolved local
  shape misses naturally. Curvature and physical deformation outside the
  extrusion inputs remain uncached/fallback. This slice requires no incremental
  scientific invalidation mechanism because it skips no scientific evaluation.

## Why not default unit-cylinder replacement now?

AMAP creates a two-point ExtrusionPrototype with per-organ BaseDiameterRatio;
that is tapered geometry, not one uniform cylinder. RefMeshPrototype would change
geometry-source types and potentially floating-point operation order. Existing
`taper` applies only when both dUp and dDwn differ from one, so it is not a safe
replacement for the AMAP ratio-to-one path. A global mutable unit mesh also risks
cross-session mutation. RefMesh sharing already exists for leaves and VPalm
cylinder/leaflet meshes; avoid a parallel framework.

## Gates before adopting

1. First measure actual hit potential across the 26 frozen scenes and bounded
   LRU capacities, separately by profile; report key construction time as well as
   avoided extrusion. A no-benefit result is useful and should stop adoption.
2. Exact ordered vertex/face equality for miss, hit, translation and rotation;
   n_sides 3/8/12, caps, taper, anisotropy, 2-point and curved paths. Check signed
   zero, zero lengths, invalid inputs/error paths and cache eviction. Keep face
   and owner order unchanged.
3. Mutate every input array individually, mutate returned meshes, mutate a
   prototype's backing mesh/defaults, and switch scene m/cm units. Existing
   RefMesh/PointMap sources must retain ordinary behavior.
4. A seeded prototype builder plus a seeded PointMap hook records invocation
   order and full RNG serialization before/after repeated reconstruction and
   materialization. Cached/miss execution must match uncached calls exactly.
   Generic custom geometry uses the one-argument fallback unchanged.
5. Same frozen Rauh/Merisier digest protocol: botanical state, geometry sources,
   attributes/tables, raw ordered meshes/merged owners and full RNG bytes. No
   benchmark artifact should suppress the semantic checks just to get a speedup.
6. Modern XPalm VPalm static and dynamic 2->3->4, leaflet curvature, mesh
   coordinates/owner ordering, units and explicit RNG. Since it mostly uses
   Geometry backed by shared RefMesh, fallback is expected; do not claim a VPalm
   speedup without measurement. Exercise snag ExtrudedTubeGeometry explicitly.
7. Bounded repeated-frame test includes hit/miss/eviction statistics and retained
   vertices/bytes after each frame. No timing of cache validation, compilation or
   copies hidden inside another phase; no FPS claim from local mesh timings.

`local-mesh-probe.jl` is an unexecuted read-only prototype driver for Kaimon. It
builds geometry once per frozen scene (no biological simulation), counts exact
intrinsic-key reuse across those scenes, and samples original materialization,
key construction and reuse with changed poses. It neither installs methods nor
changes package sources. Root must impose an external deadline before running.
