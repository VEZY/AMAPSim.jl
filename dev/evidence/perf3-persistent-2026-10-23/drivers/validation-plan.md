# Short persistent geometry view gate

Budget: at most 240 seconds of cumulative Kaimon-controlled Julia child runtime,
including imports, compilation, failed attempts and teardown. Root owns execution.
The first Rauh child has a 120-second cap. Merisier is conditional on the Rauh gate.

Use registered PlantGeom 0.20.0 and the unchanged interactive example environment.
No previous frame or mesh cache, architecture simulation, rendering or dependency
migration is part of this experiment. The production reconstruction methods are
unchanged: the prototype derives two renamed functions in an isolated child.

The buffer persists the temporary MTG root, node storage and bound attribute rows.
Every frame clears all rows and topology, including unused capacity, then copies
current source attributes directly to bound rows and reconstructs the edges.
Construction ordinal preserves ordinary temporary node IDs and child order.
All sampling, rules, hooks, geometry construction and write-back still execute.
Only default Internode geometry is supported. Private MTG storage helpers are
experimental; no public API or graphical controller integration is promised.

Rauh: frozen seed-1 states at 2.0 and 2.25, one priming and two warm paired
transitions. Alternate full/persistent order. Each path receives fresh detached
source copies and fresh Xoshiro(0) per frame. Keep those source copies: source
bending/deviation calculations can mutate attributes. No live model is changed.

Measure geometry including complete buffer reset, synchronization and allocation;
ordinary merged materialization; and an enclosing frame total. Measure the buffer
constructor separately. Report the startup-inclusive sum of constructor and both
frame totals. Source copy and exact diagnostic costs are excluded equally. Never
subtract compiler counters or charge nested phase times twice.

After each frame, stop at the first direct inequality of all persisted attributes,
geometry objects, table, per-owner meshes, actual merged vertices/faces/ordered
owners and complete serialized geometry RNG state. Preserve frozen source and
architecture RNG provenance; pin all input bytes and source files. Warm constructor
and measured phase compile/recompile counters must be zero. Collect source copies
outside their producing function while keeping the populated buffer alive; measure
reachable buffer size before/after clear, which retains maximum storage capacity.

Cheap continuation gate: BOTH warm transitions must reduce target-frame time and
allocated bytes AND startup-inclusive time and allocated bytes. Two observations
are a rejection gate, not a statistical speed or general-support qualification.
Only if Rauh passes does an equivalent short Merisier experiment run within the
remaining cumulative budget. Preserve all attempted child receipts in the evidence.
