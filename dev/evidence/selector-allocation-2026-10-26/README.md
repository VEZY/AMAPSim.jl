# Selector allocation investigation

The next high-count allocation source is PlantSimEngine's reverse selector
candidate lookup during dynamic organ registration. With no scoped entries,
it still walks every cached ancestor and constructs lookup tuples that cannot
match anything. A two-line guard preserves wildcard/global-label matching and
returns before this unnecessary work. Populated scoped indexes retain the
existing traversal, and invalid object IDs still fail before the guard.

The proposed fix is [PlantSimEngine #229](https://github.com/VirtualPlantLab/PlantSimEngine.jl/pull/229),
commit `a0c61233`, based on upstream `0c0a9626`. It is a draft for review;
AMAPSim's viewer dependency has not been changed to that branch. The busy
PlantSimEngine checkout and existing worktrees were left alone; the patch was
made in an isolated clone.

## Measured effect

Rauh stage 8, seed 1, architecture only, fresh topology/model per repetition:

| Median of three warm repetitions | Before | After | Reduction |
|:--|--:|--:|--:|
| Growth elapsed | 16.727 s | 16.299 s | 2.56% |
| Allocation count | 110.79 million | 89.25 million | 19.44% |
| Cumulative allocated volume | 17.047 GB | 16.452 GB | 3.49% |
| GC time | 3.815 s | 3.811 s | 0.10% |

Before times range from 16.574 to 18.003 s; after times from 16.034 to 16.742 s.
The ranges overlap, so this is a demonstrated reduction in allocation traffic,
not a statistically established runtime gain. The guard is small and creates
no cache or extra state; the wider C++/Julia performance gap remains unresolved.
There is no new Rauh-14 timing or extrapolated large-tree speedup in this lot.

All six accepted repetitions have zero compilation and recompilation counters.
The cold Rauh-3 growth call took 122.973 s with 122.448 s of compilation; the
first call after replacing the selector method had 0.547 s of compilation and
is excluded from the warm medians. Model construction, pre-sample full GC,
state/RNG checks, profiler extraction and report writes are outside growth
clocks. GB denotes decimal cumulative allocated bytes, not peak RAM.

The cohort used Julia 1.13.1, `-O2 --compile=yes`, one default worker and one GC
thread on the same Apple M3/macOS host. Kaimon's control thread is separate.
AMAPSim was `13fcbaa`; PlantSimEngine was the viewer's pinned `aa93452a` tree
(`TxZan`, version 0.15.1). Only the candidate selector method was replaced in the
isolated process between the before/after repetitions. Its code matches the
published patch ignoring comments and whitespace. The targeted method was
unchanged between that pinned tree and the current upstream base.

## Profile and remaining costs

A separate allocation profile used `sample_rate=1e-4` and recorded 10,787
allocations on the baseline run. First-package-frame attribution assigned
2,042 records (about 18.9%) to the ancestor-key work in
`_union_selector_candidates!`. This is sampled evidence, not an exact
percentage of total allocated bytes or CPU time. Measured total allocation
counts supply the stronger before/after result above.

After the guard, the profile still contains columnar attribute access, boxing
of `NodeMTG` values in floating-branch cleanup, attribute iteration/status
construction and column removal during pruning. These are the next candidates
to investigate by count and CPU cost. Required status cells, object identities
and lifecycle histories were retained.

Raw frame tables use the first source frame under the selected package roots.
The hot-replaced candidate lived in a temporary file, so its remaining
allocations can be attributed to its next package caller. Do not interpret
frame disappearance alone as proof that all allocations of a function vanished.
No additional traversal optimization is included in the patch or AMAPSim source.

## Validation

- **23 focused assertions pass**, covering mutable/frozen candidate indexes,
  wildcard and all global labels, preexisting Set entries and identity,
  plain/scoped label anchors across the ancestor chain, exclusions, and the
  existing missing-ID error and preceding wildcard union.
- **121 existing selector/lifecycle assertions pass**, extracted from
  `test-model-api-stabilization.jl`: compiled topology matching plus local
  additions, reparenting, scoped labels, siblings and allocation locality.
- The actual modified checkout, not the installed package, was loaded in a
  separate Kaimon validation process. Rauh 8 reproduced the reference
  normalized topology/21 selected attributes, complete event/site/branching
  ledgers and queue/time payload, and complete serialized RNG state exactly:
  **81,613 nodes, 36,110 events, 16,363 realized Internodes** plus one scaffold.
- Merisier 3 also preserves that selected-state payload and complete RNG state
  across the original and guarded methods: **745 nodes, 199 events, 161
  realized Internodes** plus one scaffold. Its additional warm observations
  are 51.56 ms before and 46.72 ms after, but one pair is not a performance
  qualification. The first guarded call included 0.562 s of compilation and
  is explicitly excluded from this warm observation.

The state fingerprint streams normalized records through Serialization before
hashing, avoiding the expensive whole-payload textual representation used by
older profiling evidence. Its hash values therefore use a different protocol
from the earlier text fingerprints; equality is checked within this protocol.
It still covers selected attributes rather than every possible attribute or
all private bud state. Complete serialized RNG hashes are checked separately.
The original C++/Julia comparison and earlier evidence are unchanged.

Both Kaimon children had fixed 900 s process-lifetime ceilings. The profiling
cohort completed before its guard; a subsequent optional experiment was stopped
by that guard and supplies no accepted results or retained implementation.
The independent checkout validation completed and was stopped at 673.34 s
without its guard firing. All task-owned child processes, timers and log
handles are closed. The user's visualizer and other sessions were preserved.
The preexisting ROADMAP.md changes were preserved byte-for-byte.

## Evidence and reproduction

- [measurements.toml](measurements.toml): completed before/after cohort,
  separate instrumented profiles and compilation counters.
- [validation.toml](validation.toml): checkout paths, test counts and matching
  Rauh/Merisier state/RNG signatures, including cold and warm samples.
- [provenance.json](provenance.json): commits, medians, method equivalence,
  source/roadmap hashes and Kaimon completion/cleanup receipts.
- [profile_driver.jl](profile_driver.jl): the executed measurement, sampled
  allocation and streaming signature routines, with configurable output path.

Connect a Kaimon process to the desired pinned project, without opening a
visualizer. Set `ENV["AMAPSIM_ALLOCATION_OUTPUT"]` to a fresh output directory,
include `profile_driver.jl`, and call `SmallAllocationProfile.before()`. Have a
Kaimon controller enforce an external process deadline. `measure(8, label)`
creates a fresh seeded plant and checks its signature against the module's
first reference at that stage. Apply only the reviewed selector method between
versions or compare fresh sessions with explicitly recorded package revisions;
retain compilation counters, prime new code before accepting timings, and run
before/after workloads sequentially. Sampling is a separate execution and is
not included in the accepted warm timing medians.
