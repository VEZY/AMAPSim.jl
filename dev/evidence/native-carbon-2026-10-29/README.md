# Native organ resource control and PSE carbon transactions

The native engine now prepares each prospective primary organ once, asks a
resource policy, and realizes or defers it. Refusal holds that axis's dependent
continuation while independent axes and pruning proceed. PSE can invoke named
demand/allocation applications and settle a successful organ after native commit.
This remains a development API; the package runtime and visualizer retain their
existing implementation.

## Contracts exercised

- An immutable intention retains native axis/generation, original event sequence,
  physical rank, semantic product role and original virtual development time.
  PSE adds the complete typed plant identity. A retry consumes no new apical draw.
- Preparation holds only one apical transition, not a future plant. Branching
  draws and births run in their original order when the organ is funded.
- Refusal creates no GU, site, organ or dependent branch; other queued axes
  continue. Pruning invalidates waiting plans without carbon debit.
- Quotes spend no carbon. Successful settlement debits exactly once. Cumulative
  supply is credited once, including outer steps with no due organ.
- Mass and construction cost are explicit inputs in gDM and gC/gDM. No biomass,
  leaf area, calendar time, maintenance or respiration law is inferred.
- Native semantic Leaf requests do not create Leaf PSE Objects unless a model
  is declared on that scale. Waiting intentions have no future Object ID.

Retries use original developmental times and can catch up to the new horizon.
After the first refusal, the geometry clock stays monotonic. The geometry pass
retains nominal AMAPsim allometry; organ expansion and independent starvation
mortality are separate work. Under limited carbon, changed realization order can
change subsequent branching-draw assignment. Abundant runs retain full native
state and RNG equivalence.

## Validation

All execution used controlled Kaimon children: O2, one compute and one interactive
thread, no Revise, fixed deadlines of at most 600 s. Every task-owned child was
stopped; the existing controller and visualizer were preserved.

**13,915 assertions pass**:

| Scope | Assertions |
| --- | ---: |
| Native preparation, retries, independent funding, errors, pruning and retained C++ references | 11,757 |
| New PSE demand/allocation, credits, Float32/Float64, namespaces and preflight guards | 505 |
| Existing model-driven projection and lifecycle regression | 1,653 |

An additional 20 assertions compare five prefixes against a source-independent
native snapshot extracted from Git `5ff5dce`, including all mutable arenas,
RNG, queue, trace and geometry. The retained C++ reference cases and unchanged
geometry tolerances are included in the native suite. A separate 402-assertion
PSE intersection check validates the CI dependency correction below.

Successful groups are consolidated across fresh bounded runs, with provenance in
`accepted-validation-summary.json`. Setup errors and invalid test configurations
were corrected without changing the source fixtures or weakening geometry guards.
Total pruning before a first funded organ also revealed a genuine engine issue:
it unnecessarily looked up an uninitialized progressive-pruning coefficient.
That lookup now occurs only for progressive pruning.

Both literal documentation recipes pass. The carbon recipe creates 80 native
organs, records 80 demands, refuses twice, then spends 0.664 gC of 1 gC supplied,
with no waiting intentions and no requested Leaf PSE objects. Two native plants
with the same raw meristem/event IDs use distinct typed plant identities and
independent reserve/status/history objects. Both independently fund their organs.

## Native computational cost

Fresh construction, growth and analytic geometry at **four equal boundaries**,
original FPA, seed 1. One first observation excluded; three subsequent warm
repetitions rotate order. All accepted warm observations have zero compilation
and recompilation. Full native state/RNG equality is checked outside clocks.
These measurements include no PSE carbon model calls.

Median process CPU seconds:

| Case | Frozen pre-change native | Current, no policy | Current, cheap accepting policy |
| --- | ---: | ---: | ---: |
| Merisier 6 | 0.017610 | 0.013723 | 0.019216 |
| Rauh 8 | 0.200543 | 0.155342 | 0.211852 |

Median cumulative allocated bytes are respectively 12.24 / 13.22 / 20.33 MB on
Merisier and 150.75 / 154.77 / 229.11 MB on Rauh. Allocations are not peak memory.
The cheap native control adds about 36–40% CPU versus the current unconstrained
lane; measured CPU remains close to the frozen native implementation. The
uncontrolled refactor shows no runtime regression on these two cases. Three
warm observations establish a bounded check, not a broad performance guarantee.

`native-performance.json` retains all 24 observations. The reusable
`benchmark/native_growth_control_benchmark.jl` passed a six-observation branch46
smoke test. Extract the baseline native directory from immutable Git `5ff5dce`,
set `ENV["AMAPSIM_NATIVE_BASELINE"]` to that directory in Kaimon, then include the
benchmark and call `execute_case` with a fresh output path. It records both sets
of source hashes and input hashes. Julia execution belongs in the test environment.

## Actual PSE model calls cost more

The illustrative `MassConstructionDemand`/`CarbonReserveAllocation` path performs
three manual calls per successful organ: demand, allocation quote and settlement,
plus one empty credit call per outer step. It also copies and scans inspectable
history records. Its timing is distinct from the cheap native policy above.

On small abundant cases, with initialization and PSE scenario preparation
reported separately, median warm runtime is:

| Case / outer steps | Direct current native | PSE demand + allocation + native |
| --- | ---: | ---: |
| Merisier 1.5 / 3 | 0.000441 s | 0.007535 s |
| branch46 1 / 4 | 0.000185 s | 0.002784 s |

Both variants recompute native geometry at every boundary, retain identical
native state/RNG and start fresh. The PSE path additionally performs resource
accounting. Three warm repetitions exclude compilation and match full native
state; all 16 individual observations are in `optional-marker.toml`.

The absolute costs are small here, but the relative overhead is **15–17 times**
the direct growth-only workload. This prototype establishes a working transaction
contract. It does not establish low overhead for large-tree carbon coupling.
The next performance priority is a typed, cached demand/allocation policy
prepared through PSE at outer boundaries, avoiding repeated PSE calls and history
scans for every organ. The native `GrowthControl` seam supports that direction.
No large-tree history-model benchmark was launched.

## Dependency and repository state

PSE [PR #241](https://github.com/VirtualPlantLab/PlantSimEngine.jl/pull/241) remains
open. This turn fixes its CI test environment: `Random` was imported by the new
intersection regression but missing from `test/Project.toml`. Commit `592307c5`
declares it; the runtime code is unchanged from `9d0c517d`. Kaimon verifies the
declaration and all 402 focused assertions. Hosted CI was restarted; no merge is
claimed here. Source pins, hashes, commit identities and the cleanup ledger are
recorded beside these results. Pre-existing roadmap edits and benchmark work
were preserved.
