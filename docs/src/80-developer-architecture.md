# [Developer architecture](@id developer-architecture)

AMAPSim separates legacy compatibility rules from package integration. The
legacy source decides botanical semantics; Julia packages own generic data,
scheduling, geometry, tables, and visualization mechanisms.

## Layer ownership

| Layer | AMAPSim responsibility | Reused package responsibility |
| --- | --- | --- |
| Parameters | Version-2 positional schema, named normalization, legacy coordinates, validation, provenance | Julia standard-library I/O and SHA |
| Stochastic laws | Source draw order, signed modes, deterministic branches, AMAPSim-specific transitions | Random and Distributions samplers |
| Event queue | Bud event type, legacy priority, stable sequence, rescheduling semantics | DataStructures priority queue |
| Model execution | Apical, branching, mortality, pruning, and trace rules | PlantSimEngine model composition, bindings, lifecycle, and multi-object execution |
| Topology | Botanical symbols, scales, attributes, bearer identity, and mutation policy | MultiScaleTreeGraph storage, traversal, reparenting, pruning, and MTG serialization |
| Geometry | AMAPSim dimension and orientation attributes, hierarchy-to-organ bridge | PlantGeom organ creation, procedural geometry, scene invalidation, and rendering boundary |
| Outputs | Stable public schemas, MTG-versus-OPF policy, centimetre boundary, provenance, overwrite rules | Tables interface, TOML, MultiScaleTreeGraph MTG I/O, PlantGeom OPF I/O |
| High-level workflow | Legacy-horizon advancement, transparent generation result, and thin CLI orchestration | PlantSimEngine runtime and ArgParse in the separate application environment |
| Visualization | `plantviz` methods for topologies and generated plants, with reconstruction defaults | PlantGeom visualization and optional Makie backend |

## Per-plant mutable state

[`ArchitectureDevelopment`](@ref) runs on each `Plant`. Its model object is
immutable; mutable state belongs to the PlantSimEngine status:

- one concrete-typed [`BudEventQueue`](@ref AMAPSim.BudEventQueue);
- one RNG and recorded seed;
- one [`ApicalBudState`](@ref AMAPSim.ApicalBudState) per live or
  pruning bud;
- internal development time and processed-event counters;
- normalized event trace rows;
- the parameter set used by that plant.

This ownership prevents accidental coupling between plants. A scalar seed is
expanded into independent plant seeds, while functions or dictionaries can
supply explicit identities. [`ArchitectureCoordinator`](@ref) merges only the
selection order of due events; it never merges queues or RNGs.

## Event transaction

An apical event follows a consistent sequence:

1. resolve and validate the target bud and owning axis;
2. copy the bud state and plant RNG;
3. compute the pure developmental plan and all stochastic choices;
4. create or update MTG nodes through PlantSimEngine lifecycle operations;
5. materialize branches and cleanup decisions;
6. schedule continuation, child, or pruning events;
7. commit the copied state and RNG;
8. append one normalized trace row.

Checks that can fail are kept before mutation where practical. Topology
operations that necessarily span a runtime registry and the MTG always update
the PlantSimEngine lifecycle first, then the MTG, then queued events and private
bud registries. Regression tests assert that no dangling runtime object, event,
or bud state remains after removal.

## Dynamic topology

All botanical nodes use stable process-local MTG IDs. New phytomeres and organs are registered through
`PlantSimEngine.add_organ!`; reparenting is mirrored through
`reparent_object!` and `MultiScaleTreeGraph.reparent!`; recursive removal uses
`remove_object!` before `MultiScaleTreeGraph.prune!`. A bud ID remains stable as
the bud moves to its newest realized phytomere. Failed and cycle-tail tests are
private ledger rows and do not move it.

Child axes are direct children of their physical bearer phytomere and record
the bearer phytomere, bearer axis and internode IDs, canonical bearer rank,
production mode, lateral-production index, whorl identity, order, and
reiteration order. These attributes allow delayed geometry reconstruction and
auditable output without inventing additional MTG scales.

## Randomness

Botanical development and reconstruction use separate random streams. The
plant RNG owns vigor, cycle, mortality, branching, and pruning draws. Geometry
reconstruction accepts its own RNG for sympodial direction choices and the
shared insertion-mode axis draw, and persists sampled attributes so
rebuilding is idempotent.

Deterministic probability branches must not consume a draw. The standard mode
targets law and ensemble equivalence; exact same-seed compatibility would
require a separately declared legacy generator and sampler policy.

## Geometry reconstruction

The botanical MTG contains hierarchy nodes between successive internodes.
[`build_geometry!`](@ref) therefore builds a temporary organ-only MTG whose
successor and branch links match PlantGeom's reconstruction contract. Generated
geometry is copied back to the source internodes; the temporary graph is not a
second source of botanical truth.

Only source behavior supported by tests belongs in this bridge. The planar,
current-local-frame, and fixed-world-axis sympodial branches are pinned, as are
sequential mechanical bending, terminal straightening, the one-internode
shortcut, and ended-axis theoretical geometry projection. The realized bending
angles and realized insertion-mode values are copied through dedicated
per-internode result cells and ordered source references so concurrent
PlantGeom work cannot lose results. Modes 1 and 6 use AMAPSim-owned complete
frames: both apply insertion around the bearer normal before phyllotaxy around
its direction, and mode 6 then levels the secondary axis toward world up. The
bridge initializes the primary axis with the source's world-up phase, then
applies each bending angle to the complete inherited frame rather than
rebuilding its transverse axes from world up. This parallel-transports the
bearer's roll for later child insertion while retaining PlantGeom's validated
gravity-bend plane for the main direction. The primary phase keeps the source's
world-`+X` fallback for a nearly vertical direction, and the bridge conditions
only machine-scale transform drift before the strict frame kernels run. Mode 3
preserves the bearer direction. Modes 4 and 7
use PlantGeom's validated generic frame-orientation hook, while AMAPSim owns
the absolute-frame equations, source draw order, and persisted direction,
secondary, and normal
vectors. Modes 1, 2, 5, and 6 also use that hook, but AMAPSim reconstructs the
bearer frame before applying each reviewed source-specific sequence.
Global branching depth and the zero-based bearer position select mode 2's
phyllotaxy; the reconstructed bearer direction selects mode 5's nonlinear
compression. Mode 8 uses the same validated hook, but AMAPSim constructs its frame
from the inherited direction, configured insertion angle, explicit light
vector, and world up. The complete frame and light vector cross the temporary
view transaction only after successful reconstruction. AMAPSim keeps this
vector as an explicit geometry input. A separate light-interception model may
produce it from illumination and scene geometry, but AMAPSim does not bind
PlantMeteo forcing directly to mode 8. Compact regressions derived from
reviewed synthetic legacy captures pin modes 2 and 5 without making proprietary
raw outputs part of the package test environment.

## Output boundary

MTG is the complete architectural reconstruction format. It is not an exact
runtime checkpoint: event queues, RNG state, private bud state, and the private
development-site ledger are not serialized, their prior contents cannot be
recovered from MTG, and a new run must initialize them explicitly. Standalone
OPF 2.0 is the embedded-mesh interchange format and delegates to PlantGeom with
`coordinate_scale=1.0` because AMAPSim geometry is already expressed in legacy
centimetres. The OPF bridge validates complete developed-internode geometry and native
`:Scene` topology, including several `:Plant` subtrees in one file; OPS bundles
remain outside the public contract. Event,
snapshot, and summary APIs return Tables-compatible row tables, and run
manifests use deterministic TOML with hashes. Output functions protect existing
paths and publish through temporary files in the destination directory; this is
not a concurrent-writer coordination guarantee.

The generic MTG writer stores a dense preorder node-ID namespace. A sparse
live tree is copied privately for serialization; topology-local initialization,
bearer, and bending references are remapped while `SourceNodeID` and `EventID`
retain their own provenance namespaces. The live tree is never renumbered.

## Adding a model behavior

For each additional source behavior:

1. cite the active legacy code path and parameters;
2. isolate pure calculations and random draws from topology mutation;
3. test boundaries, invalid values, and RNG consumption;
4. integrate through PlantSimEngine lifecycle calls;
5. add normalized trace fields and update mixed event schemas if needed;
6. test single- and multi-plant ordering when the event can interact globally;
7. update the supported-feature boundary and relevant user documentation;
8. keep any promoted reference artifact and its provenance in a separate
   reviewable change.
