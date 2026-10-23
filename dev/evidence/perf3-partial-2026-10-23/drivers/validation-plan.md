# Partial frame/subtree reconstruction prototype validation

Execution belongs to the root agent through Kaimon. This preparatory plan starts no Julia process.

## Independent exact oracles

Use the ordinary uncached reconstruction from the same PlantGeom source as the reference. The candidate receives a fresh copy of the same frozen AMAPSim state and a fresh `Xoshiro(0)`. Freeze the candidate's actual returned geometry before any independent diagnostic operation. Compare ordered geometry objects, owner meshes, merged vertices/faces/face-owner IDs, geometry table, persisted attributes, and complete serialized geometry RNG state with `isequal`. Stop at the first mismatch. Also retain complete frozen architecture RNG bytes and prove the frozen source attributes/parameters never change.

Reuse the existing `AMAPSimPerf3Geometry.detached_record`, `prepared_record`, `first_difference`, `mesh_record`, `source_paths` helpers. They already include primitive geometry fields and ordered mesh values; these comparisons require no screenshot tolerance or digest-only approximation. Hashes are receipts after direct equality, not the equality oracle.

## Mutation matrix for focused unit tests

- An identical second reconstruction reuses cached frames and reproduces owner geometry exactly.
- Changing a terminal organ's local angle/length invalidates that node and descendants, while an independent branch stays reusable.
- Changing a parent's length or frame invalidates successor attachment, lateral attachment/offset, decomposition descendants, and all downstream frames that depend on them.
- Appending/pruning/reordering successors and lateral children preserves traversal-dependent phyllotaxy, stable source-owner identity, merged face order, and sibling dependency invalidation. Reusing an old node ID cannot retrieve a stale frame.
- Changes to conventions, root alignment, prototype geometry/parameters and reconstruction options invalidate relevant signatures. Mutation of arrays/dictionaries after insertion must not mutate a stored signature.
- Explicit translations/endpoints, coordinate-delegate rewiring, stiffness propagation, allometry, selector/override callbacks, arbitrary/stateful frame/gravity hooks, and geometry constraints either have complete dependency support or trigger a documented full fallback. Unsupported mode tests verify hook count/order and RNG consumption, not just final mesh equality.
- A stateful hook with a counting RNG and a side-effect counter must consume exactly the same draws and mutate exactly the same attributes on full and candidate calls. If skipped hooks are supported through an explicit replay-safe contract, test the replay state independently.
- An exception during reconstruction cannot commit a partially valid cache; the next successful call equals a fresh cache/reference. Duplicate identities and invalid parent references fail explicitly or safely fall back.
- Populated cache contains copied values only, not scene nodes, hooks, closures or mutable scene-owned arrays. With populated cache alive, weak references to all detached source nodes collect. Cache entries remain bounded by current traversal scope after pruning. `empty!` clears retained values and reset/close clears any controller-owned cache.

## Bounded O2 comparison

Read the pinned 26 frozen states (Rauh and Merisier at 0.0:0.25:3.0), preparation metadata, and expected SHA256 receipts. Three complete trajectories per profile: one priming trajectory, two warm trajectories, for 78 exact paired comparisons and six independent cache lifecycles. Each cycle starts with a new cache; each trajectory advances in increasing horizon. Alternate full/candidate order by state and cycle. Source, active environment and frozen-input hashes must agree before and after.

Measure copied-state setup separately; geometry reconstruction separately; ordinary merged materialization separately; and complete geometry-plus-materialization as a measured enclosing call. Keep scanning, dependency fingerprinting, cache invalidation, state restoration and traversal in candidate timers. Full path uses no mesh cache; candidate uses only the partial-frame cache, so no prior mesh-cache regression is mixed into this experiment. Independent exact diagnostics, source fingerprints, GC checks and report I/O stay outside those timers.

Record compiler/recompiler counters explicitly. Require zero compilation/recompilation for all 52 warm pairs in all three measured phases, rather than subtracting compilation from wall time. Report elapsed time, allocated bytes, allocation count and GC separately per profile/horizon; descriptive paired ratios remain paired by profile/horizon/cycle. Record frames reused/recomputed, invalidated roots/subtrees, supported/fallback mode counts and entry counts so observed speedups correspond to work genuinely skipped.

Bound cumulative Kaimon child runtime to the root-announced 900 s, including failed attempts, imports and teardown. A reasonable staged allocation is an O0 focused smoke/unit gate before the O2 benchmark, retaining repair reserve. No Julia process is started by this plan.
