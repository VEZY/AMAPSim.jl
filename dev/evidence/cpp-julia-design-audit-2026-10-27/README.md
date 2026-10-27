# C++ / Julia architectural design audit

The remaining performance gap concerns both **extra/repeated work** and **the
representation of hot runtime data**. Generic MTG/PSE mutation handling is only
one component. The historical C++ does not use a flat allocation-free plant;
it also has a multiscale object tree, heap allocations and recursive queries.
Its hot calculations more often use direct typed fields, shared parameter
references and existing positional context.

This is a source audit and a short recorded-workload analysis, not a new
end-to-end speedup claim or an implementation of a replacement engine.

## Source identity

The native benchmark used
`/Users/rvezy/Documents/dev/AMAPSim/amapsim/thevitisnew/src`.
All **460** files in its original inventory still match their benchmark hashes.
The sibling `/thevitisnew/src` is not an interchangeable whole tree: ten files
differ and three inventory files are absent. The findings below use the verified
benchmark source. The key AMAPSim model files inspected in both copies agree.
[provenance.json](provenance.json) records source hashes and the Kaimon receipt.

Julia architecture and parameter source is unchanged from the preceding lot;
AMAPSim checkout is `ef1fc15`. The short diagnostic used the already-recorded
Rauh-8 trajectory under PSE `bc919b9` and MTG `d240a36`.

## What differs

| Concern | Historical C++ | Julia source |
|:--|:--|:--|
| Parameter access | `AxisReference*` shared by buds; homogeneous `vector<AmapSimVariable>`; last-query caches | Large immutable grouped records, heterogeneous lateral-production values, abstract curve vectors, groups escaping through abstract plans/closures |
| Branching context | Typed branch/bud fields, current decomposition cursors and direct child-axis access | Context repeatedly recovered from MTG attributes, ancestors, axis scans and sorted temporary collections |
| Neighbor lookup | Existing positional/decomposition context | DFS from the axis root for rank minus/plus one, repeated inside branching scans |
| Botanical dimensions | Much of dimension evaluation belongs to the geometry/output pass | Dimensions and lateral insertion angles updated after every ordinary apical-growth event |
| Phyllotaxy | Accumulated `phy[k]`, then direct lookup during geometry | Prior phytomers collected/sorted and prefix accumulation repeated for each branch |
| Event scheduling | Heap action dispatch to the bud process | Already a concrete priority queue, driven by AMAPSim's own plant-level event loop |

Relevant source locations: AMAPSim model filenames below live under
`VitisModels/AmapSimMod`; other paths are relative to the verified C++ `src`.

- `VitisModels/AmapSimMod/Include/Bud.h:50–118`: scalar state and direct pointers.
  `Bud.cpp:43,77–79`: shared axis reference, separately allocated engines.
- `Include/AxisReference.h:48,69` and `AxisReference.cpp:100–106,173–184`:
  parameter table and last-query caches. Bud-specific signals are applied after
  the cached base value, so a new cache must preserve that ordering.
- `GrowthEngineAMAP.cpp:439–483`: current-cycle/internode creation.
  `GeomBrancAMAP.cpp:677–693` and `BrancAMAP.cpp:553–654`: dimension evaluation.
  `VitisCore/GeomManager.cpp:116–157,196–229` and
  `VitisPlugins/OutputMtg/OutputGeom.cpp:46–52`: geometry/output entry path.
- `GeomBrancAMAP.cpp:642–665,499–525`: phyllotaxy accumulation and lookup.
- `RamifEngineAMAP.cpp:216–230`: floating-branch pruning over direct child axes.
- `VitisCore/scheduler.cpp:165–214`: event dispatch.

Relevant Julia source:

- [Parameter types](../../../src/parameters/types.jl): abstract curve vector at
  line 78, immutable `ParameterGroup{NamedTuple}` at 99–105, heterogeneous
  lateral definitions at 159 and 240–245.
- [Interpolation](../../../src/parameters/interpolation.jl): `valueat` at 84–101
  and 145–163 has no last-result cache. Many one-point curves return immediately,
  so interpolation search alone is not an established large bottleneck.
- [Architecture](../../../src/models/architecture_development.jl): typed bud
  state at 89–130; dimension call at 5425; axis collection/filter/sort at
  2552–2600; dimension evaluation/writes at 2601–2679.
- Lateral-angle updates at 2819–2921 scan the descendant subtree and then each
  selected child axis. The MTG filter does not prune unrelated subtrees.
- `_branch_phyllotaxy` at 2767–2799 repeats ordered prefix work.
- `_adjacent_axis_phytomer` at 3430–3455 performs a DFS for one neighbor;
  `_physical_branching_site` calls it at 3469 inside delayed branching scans
  around 3893. Repeated rank searches can be quadratic in axis length.
- Planners use `NamedTuple[]` at 1423/3752 and parameter-capturing closures around
  4010. Unannotated arguments alone are not a Julia defect: heterogeneous storage
  and escaping large values are the relevant inference boundaries.
- [Event queue](../../../src/development/event_queue.jl): concrete priority queue
  and event dictionary at 57–64. The architecture event loop is at 5718–5735;
  PSE does not schedule every bud independently.

## New counts from the real Rauh-8 trajectory

The diagnostic replayed the previously recorded 2,349,666 mutations into a direct
MTG and checked its **complete scientific graph fingerprint** against the saved
reference. It did not execute growth decisions or coupled models. Counts are in
[counts.toml](counts.toml).

The trajectory creates **31,534 Internodes**. The final graph contains 16,364,
including the pre-existing initialization scaffold. It performs **2,107,346
attribute writes**:

| Fields | Writes |
|:--|--:|
| `Length`, `Width`, `Thickness`, `GeometryPosition`, `IndexFromTheoreticalEnd` | 1,038,485 |
| `YInsertionAngle`, `InsertionPositionFromTip` | 382,298 |
| These seven fields together | **1,420,783 (67.42%)** |

`GeometryPosition` is written 207,697 times to 31,534 distinct products: about
**6.59 dimension updates per created Internode** over the trajectory. This is
recorded bookkeeping volume, not its CPU share or proof that all writes can be
removed. The C++/Julia architecture clocks already differ in how much geometry
bookkeeping they perform. Coupled consumers can require updated dimensions.

The final snapshot also limits simplistic complexity explanations:

- 81,613 MTG nodes, 10,186 axes and 16,363 phytomers;
- **9,087 axes (89.2%) have at most two phytomers**;
- the lower median is zero phytomers, 95th percentile has 12, maximum 136;
- one descendant-node query on every axis would visit 319,439 nodes, versus
  10,185 direct axis relations. These are final-snapshot query-shape counts,
  not accumulated visit counts during growth and not a measured speedup ratio.

Thus quadratic worst cases exist, but Rauh is not simply one long axis.

The actual inline Julia record sizes are **10,840 B** for `AMAPSimParameters`,
**10,736 B** for its axis parameters, **11,576 B** for the first lateral production
and **5,288 B** for its first zone. These are inline record sizes, not deep retained
sizes or the cost of every access. The existing allocation profile separately
observed boxes of these parameter/group/capture families.

## What the profiles establish

The earlier comparable large Rauh result was 122.60 s in Julia versus 6.291 s in
C++, approximately 19.5 times, with near-matching structural counts. Small Rauh
was roughly 94 times slower. Native seeds are not shared cross-language streams;
see the [original scope and fairness limits](../cpp-julia-architecture-2026-10-25/README.md).

The [allocation profile](../selector-allocation-2026-10-26/README.md) sampled
802,872 of 1,391,008 bytes in six parameter/group/capture families (57.7%, only
84 records). This is sparse sampled evidence, not an exact current byte share.
Its source-level boxing mechanism supports a runtime-parameter redesign.

The older CPU profile had about 328/2,892 active samples in dimension updates,
484 in delayed planning and 575 in PSE organ insertion. These inclusive frames
overlap and precede the newest MTG/PSE patches; they cannot be added into an
exclusive CPU breakdown. Dimensions alone cannot plausibly deliver 100 times.

C++ also allocates engines and branch-state arrays; its `MemoryManager` is a
malloc/leak tracker rather than a pool (debug overloads are gated by Windows and
`_DEBUGM`). C++ decomposition queries also recurse (`DecompAxeLevel.cpp:77–108,
527–576`). Conversely, Julia's MTG parent/child pointers and bud state are already
typed. A blanket rewrite into structs would miss the actual boundaries.

## Next experiment with credible structural leverage

1. Build a **typed per-planning-pass axis context**, initially for delayed
   branching: ordered phytomer references, rank-to-node map, first products and
   GU/cycle/zone ownership/counts. The planner already collects its sites before
   materialization, so this first prototype need not add a persistent cache or
   change external-MTG-edit semantics. Reuse neighbor/context answers across
   sites and lateral productions; preserve their order and exact RNG calls.
2. Compile the lossless FPA representation into **compact runtime parameter
   tables and stable references**. Keep provenance/raw data in the parsed model.
   Specialize a whole production kernel and return scalars/small plans rather
   than allowing large groups to escape through abstract containers/closures.
3. Separately quantify deferred geometry at observation boundaries. A diagnostic
   suppression is not parity: arbitrary positional laws may change older organs,
   and light/carbon/callback models may observe intermediate geometry. A real
   implementation needs dirty scopes and materialization before those consumers.

Measure the complete growth path, including MTG/PSE creation/synchronization and
required outputs, and compare topology, event order, developmental state and full
RNG. A fast isolated query is insufficient. No evidence here establishes an
end-to-end factor of 100; the target requires reducing both work and dynamic
runtime overhead rather than accumulating small interface-level optimizations.

The short Kaimon child completed in 168.37 s within a 240 s ceiling and was stopped
without its guard firing. No production source, dependency, RNG rule or roadmap
was changed by this audit. The prior full coupled-validation timeout remains
unresolved; this source investigation does not establish its cause.
