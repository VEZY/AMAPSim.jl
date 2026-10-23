# Addendum: rejected accessor hint and scalar contract candidate

This addendum supersedes the production-candidate discussion in
`mechanism-review.md`. It is a static review of the final six-assertion patch
and narrowed driver. It starts no Julia process and makes no claim that the
still-running final candidate has passed.

## Rejected experiment and newly observed mechanism

The first accessor-inlining experiment completed its candidate measurements and
allocation sampler, but did not meet the allocation goal. At h2 to h2.25, its
five-sample median remained **321,244,128 allocated bytes and 1,313,092
allocation events**, identical to the original baseline. Its approximately
156.874 ms median versus the original approximately 171.988 ms is not a
validated allocation reduction or sufficient reason to retain the hint. The
`@inline` change was reverted and is excluded from the final production patch.

Its fresh h2 to h2.25 allocation sample provides a more specific candidate:
**22 sampled allocations of the whole `AMAPSimParameters` value, each 10,848
bytes, totaling 238,656 observed sampled bytes**. The complete sample has
2,557 events and 576,600 observed sampled bytes at probability 0.002.
The selected source frames include `_update_axis_dimensions!` at original
lines 2488 (seven such objects) and 2502 (five such objects), and
`_update_lateral_insertion_angles!` at original line 2742 (one such object).

These are actual sampled type/size/source observations on the rejected hint
revision, not an original-baseline allocation profile. They identify whole
parameter boxing at dynamic calls as a substantial observed allocation family.
They do not establish an exact original byte share, a disjoint CPU time share,
or that these are the only allocations. The final candidate exposes already
established scalar types at those geometry-call boundaries; it does not change
the parameter representation or introduce copies/caches.

## Static proof of the six scalar assertions

The final production diff only modifies
`src/models/architecture_development.jl`. The accessor source is restored.
It adds the following assertions, all on values whose existing implementation
already establishes the asserted type:

| Assertion | Existing return/type contract |
| --- | --- |
| Initial reference age in `_update_axis_dimensions!` is `Float64` | `_axis_initial_reference_age` explicitly converts the initial physiological age with `Float64(...)`, subtracts one, and returns `max(..., 0.0)`. |
| Per-phytomer reference age is `Float64` | `_geometry_reference_age(node, fallback::Float64)` returns that fallback on both fallback paths, otherwise `Float64(value) - 1.0`. |
| Geometry topology position is `Int` | `_geometry_position_for_phytomer` validates its current index through `_validate_development_count`, which returns `Int(value)`; its scope totals dictionary stores `Int`. Its result subtracts these `Int` values or the `Int` literal one. |
| Index from theoretical end is `Int` | Both arguments of the unchanged `Base.Checked.checked_sub` pass through `_validate_development_count`, whose successful return is `Int`. |
| Lateral insertion position from tip is `Int` | `scope_count` is `length(growth_units)::Int` or literal one; the growth-unit index is validated `Int` or literal one. The existing expression subtracts only `Int` values. The subsequent immediate-branch increment also adds an `Int`. |
| Child initial reference age at the insertion-angle call is `Float64` | The same explicitly converted `_axis_initial_reference_age` helper described above. |

These assertions do not perform conversions. The helper bodies, validations,
arithmetic expressions, call ordering, event/RNG operations and public method
signatures remain unchanged. For the existing supported helper implementations,
valid values therefore have identical types and values before and after the
patch; invalid attribute/count inputs encounter the same existing validations.
The patch makes established local contracts visible after heterogeneous MTG
attribute access and dynamic dispatch. It does not impose a new public input
type restriction. Custom replacement methods for these private helpers are not
an independently qualified extension contract.

This static argument explains why the change should preserve behavior; actual
full-state and RNG assertions in the final child remain the execution gate.

## Narrow target measurement comparison

The original measurement block uses fresh trajectories on the full
`0:0.25:3` grid. The final candidate intentionally qualifies only the target
transition **2 to 2.25**. It uses one priming preparation/transition and five
fresh warm preparations/transitions. Every preparation recreates seed-1 Rauh,
calls `GC.gc(true)` after initialization as in the original warm trajectory,
then advances along the same `0:0.25:2` prefix. The target timer uses the same
two `Base.invokelatest` boundaries around `advance_to!` as the original driver.
Preparation and all diagnostics are outside the target timer.

Every sample checks the complete state at 2 and 2.25 against the preserved
original exact records and historical references: source attributes, parameter
digest, canonical private-runtime digest plus all private field digests, full
serialized architecture RNG, PSE step and node count. The original warm target
also has the same full-state check immediately before the target at 2.0. The
candidate requires zero retained warm compile/recompile counters.

The two harnesses are not wholly identical: the narrowed candidate omits
per-prefix-step `@timed` results/report writes, later checkpoints beyond 2.25,
and the original full-grid priming trajectory. That changes diagnostic heap
history and possible GC scheduling. The explicit full GC after initialization,
the architecture prefix, the immediately preceding state check and the timed
target call boundaries are aligned. Target allocation counters are the direct
measurement of eliminated allocation volume; timing and GC differences remain
descriptive observations from one before/after process pair with five fresh
warm samples each. A portable latency guarantee or precise causal timing share
is not established by this bounded protocol.

The final candidate does not rerun the complete 13-horizon trajectory,
Merisier performance, rendering or the full geometry pipeline. Its final exact
qualification must be stated as the targeted Rauh transition. The previous full
78-frame pipeline remains historical evidence on the preceding source, not a
fresh validation of the final patch. All launched children, including the
original trailing profiling failure and rejected hint experiment, count against
the root's cumulative 600 s budget.
