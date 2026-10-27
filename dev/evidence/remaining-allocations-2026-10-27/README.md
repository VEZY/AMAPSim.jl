# Remaining architecture allocations — 2026-10-27

The retained change makes floating-immediate-branch cleanup visit the owning axis and its lateral-axis boundaries. It no longer scans the descendants of those lateral axes. It preserves preorder and the existing bearer metadata, production-window and sorted-removal checks. It uses ordinary live MTG nodes and PSE mutation APIs, without a cache or a new storage backend.

## Paired measurements

Julia 1.13.1, O2, one default thread and one GC thread. Both arms use AMAPSim main `a9583ee` (the candidate changes only the traversal), PSE main `91317b622ff051de39791598640c288671a95151` and MTG master `91115265ed80083b8e223341da9c7708caa20e63`. Seed 1 and unchanged physical FPA inputs. Fresh model per observation; median of two warm observations, each reporting zero compilation/recompilation time. Parsing, model preparation, explicit GC and fingerprints are outside the growth clock. Architecture includes its existing native dimension/frame bookkeeping; mesh reconstruction, display, light, physiology and exports are outside scope.

| Case | Before (s) | After (s) | Speedup | Allocations before (GB) | After (GB) |
| --- | ---: | ---: | ---: | ---: | ---: |
| Rauh 8, 81,613 final nodes | 11.388 | 9.070 | 1.26x | 4.069 | 3.499 |
| Merisier 6, 7,667 final nodes | 0.560 | 0.433 | 1.29x | 0.250 | 0.221 |

These are cumulative decimal-GB allocation traffic, not RSS or peak memory. The candidate was method-reloaded in the same controlled process, after the baseline. The separately recorded first candidate observation includes recompilation (0.532 s Merisier, 0.682 s Rauh); it is excluded from the warm medians. This is not a controlled cold-start comparison. Two repetitions and fixed ordering bound the claim; no new C++ timing or scaling curve was measured.

## What the allocation profile says

`profile-summary.toml` records 5,023 sampled Merisier allocations and 8,808 Rauh allocations. Each allocation has equal sampling probability; observed byte shares are diagnostic samples, not exact traffic accounting. Exclusive attribution uses the first AMAPSim/PSE/MTG source frame, and inclusive sites overlap.

The largest individual exclusive site was MTG `node_mtg` (6.5% / 8.3% of observed sample bytes). `metadata-callers.toml` resolves almost all these samples to `symbol` in floating-immediate-branch cleanup: an untyped whole-subtree selection followed by a per-node axis test. The retained typed boundary traversal avoids both this scan and its boxed encoding reads. This is the largest individual sampled site, not a claim that it accounts for most total time.

`merisier-after-profile.toml` validates the maintained profiler in a fresh process, using the final source and another complete Merisier 6 run: 4,707 allocations were sampled and state/queue/RNG equality passed. `node_mtg` is absent from the reported top sites/types; attribute construction and application-target lookup lead the new list. Its extra warm observations took 0.541, 0.560 and 0.549 s with about 220.6–220.8 MB, so the short paired wall-time gains above should not be treated as stable cross-session guarantees. Allocation reductions are much more consistent.

Creation/registration remains the larger aggregate cost: hierarchy/add-organ calls occur in about 44% of observed sampled bytes, including attribute construction/copies, Status assembly, validation and registry/template/lifecycle work. Those inclusive frames overlap. Optimizing one accessor cannot deliver 100x: the next investigation should measure these phases together and test one creation path that avoids repeated temporary representations while preserving ordinary MTG/PSE ownership and lifecycle contracts. This lot reaches 1.26–1.29x, not the requested 100x.

## Scientific and topology contract

Every complete timed observation and sampled baseline run compares exact scientific topology/child order and attributes, bud/site/branch state, event trace and pending event records, development time/count, PSE registry and the full serialized RNG. This lot additionally compares scheduler next IDs/sequences/process counters, process mapping, legacy order, priorities and last event ID. The candidate also matches continuation by a further 0.25 after the measured horizon. Private fields outside these explicit predicates are not claimed identical.

The boundary query assumes canonical AMAPSim topology: a lateral axis belongs to its nearest structural Axis, as enforced by creation/normalization. Internal pruning removes complete axis subtrees and does not reparent axes. Manually corrupted bearer metadata is outside this contract. Tests compare against the former full-traversal oracle on compressed and continuation topology, including insertion, cached traversals, reparenting with updated ownership, pruning and detached roots.

The first targeted run exposed a test-oracle mistake: MTG pruning deletes columnar attribute rows, whereas detachment preserves them. The regression now exercises detachment before pruning and checks only the surviving topology after pruning. Production fingerprints were unchanged throughout. The profiling child had a 1,200-second initial lifetime guard; a 1,500-second intermediate validation attempt reached its guard, so the final source validation uses a fresh Kaimon child capped at 300 seconds. No further large benchmark campaign was started. A final optional same-process Merisier timing recheck was interrupted by the 300-second lifetime guard after the completed tests/profiler validation; it produced no complete paired report and is excluded from all reported gains. **Final source validation passed 2,315 assertions across six maintained test files** (architecture, ownership/mutations, branching ledger, native mechanism regressions and Rauh/Merisier final-state replay). The full suite was not repeated in this bounded lot. `validation.toml` and `provenance.json` record the counts and selected files. The preexisting local ROADMAP.md edit is deliberately excluded from this lot.

## Reproduce via Kaimon

Start a controlled Julia process with the recorded dependency commits, load the desired AMAPSim source commit, then run:

```julia
include(joinpath(pkgdir(AMAPSim), "benchmark", "architecture_allocation_profile.jl"))
ArchitectureAllocationProfile.run(output="/tmp/architecture-allocations.toml")
```

The driver does not run on include, records the first observation separately and checks repeated/profiling states against it. For an independent before/after run, use `a9583ee` for the baseline source and `527fb5a` for the candidate, compare the reported scientific/runtime/registry and queue fingerprints, and keep the same package manifest, inputs and CPU/thread settings. The same-process comparison recorded here reloaded only the two changed methods and checked the candidate against in-memory baseline snapshots, including continuation; the temporary reload harness is not production code.
