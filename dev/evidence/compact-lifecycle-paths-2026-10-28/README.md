# Shared PSE ancestry and lifecycle paths — rejected prototype, 2026-10-28

**Decision: reject this implementation.** Shared immutable ancestry reduces
uninspected deep-path bookkeeping, but does not meet the complete-growth
performance gate on Merisier or Rauh. Ordinary allocations fall about 3.3%/5.3%;
candidate CPU is above both closing-reference medians. Public inspection can
also make the isolated mutation workload more expensive.

The unpublished PSE prototype worktree/branch and its source/tests are removed.
No production implementation or new upstream PR is retained. The report keeps
measurements and the decision, without a runnable copy of discarded feature code.

## Sources and hypothesis

Comparison sources are frozen at AMAPSim `52c7f15`, PSE `fd320960`, MTG `69a5103`
and PlantGeom `e0c8d78`. PSE includes the newer main changes through PR #237;
this campaign establishes fresh controls rather than reusing earlier timings.
[Source pins and trees](source-pins.json) record the complete revisions.

PSE ordinarily allocates a complete root-to-object ancestry vector at birth,
replaces descendant vectors on reparenting, and creates ancestry tuples for
lifecycle records. The prototype replaced those vectors with immutable shared
parent-linked paths. Births extend a prefix in constant work; reparenting builds
replacement paths, leaving retained old paths unchanged.

Nearest-ancestor and membership queries walk the links once. Root-first
iteration explicitly creates one linear projection, avoiding repeated linked
indexing and quadratic traversal. Lifecycle snapshots share frozen paths and
materialize the existing public `ancestors` tuple on access. Reparent records
lazily create their public old-path dictionary in descendant insertion order,
then retain its identity and observer mutations. Children stay eagerly frozen
as tuples; geometry retains its shared alias. Status construction, IDs, event
ordering, dirty sets, generations, scheduling and coupling barriers are unchanged.

The supported constructor/property observations remain the contract for this
experiment. Internal raw fields/types and serialization representation change;
byte-identical internal serialization is not claimed. Copy/roundtrip tests
check semantic values and sharing within copied aggregates.

## Predeclared acceptance and complete-path results

Retention requires either at least **15% lower complete CPU on both plants
against opening and closing references**, or at least **20% fewer total
allocated bytes on both plants with no more than 5% CPU regression**. Exact
final/continuation controls and focused tests are mandatory. A constructor or
path microbenchmark win alone is insufficient. See [acceptance.json](acceptance.json).

All ordinary clocks include architecture growth, its final PSE refresh, public
`model_objects`/`model_status` access for every living object, and retained
`NamedTuple` outputs. Parsing, initial model construction, explicit GC, equality
hashing and report I/O are outside clocks; automatic GC is included. Mesh,
light, physiology and display are excluded. Input FPA files and seed 1 are
unchanged. One first observation is excluded per arm/case, followed by three
fresh warm observations. Every reported warm observation has zero compilation
and recompilation.

| Complete-path median | Opening reference | Candidate | Closing reference |
| --- | ---: | ---: | ---: |
| Merisier 6 process CPU, s | 0.348985 | 0.299943 | 0.278047 |
| Rauh 8 process CPU, s | 5.874572 | 5.484377 | 5.462167 |
| Merisier 6 allocated MB, decimal | 166.656 | 161.100 | 166.634 |
| Rauh 8 allocated MB, decimal | 2,491.479 | 2,356.998 | 2,488.959 |

Candidate CPU is 14.05%/6.64% below the opening references but 7.87%/0.41%
above the closing references. Total bytes fall 3.32%/5.30% against closing
(3.33%/5.40% against opening). Neither acceptance alternative passes.
Concurrent CI/MAESPA/Kaimon work and host memory pressure remain present.
References drift, and the CPU ranges overlap; these observed comparisons are
not precise causal speedup/regression estimates. Allocation reductions are
clearer, but too small for the declared complete-path gate and added complexity.

Full first/warm phase metrics and controls:
[opening](opening-baseline-measurements.toml),
[candidate](candidate-final-measurements.toml),
[closing](closing-baseline-measurements.toml),
[verification summary](verification-summary.json).

## Public observation is charged separately and explicitly

A separate public-API probe registers an object/subtree, reparents it twice and
removes it. It retains actual addition/reparent/removal records across all
changes. Cases cover a root, leaf, 32-child branch, and branch attachments at
depths 64 and 256, using mixed Symbol/Int/Tuple/large UInt64 object IDs.
Object/fixture construction and initial lifecycle consumption are outside the
mutation clocks; registration, both reparents, removal and retained event
capture are inside. This is not a complete AMAPSim simulation benchmark.

Two modes matter:

- **Retained, uninspected:** mutation clocks retain the records without reading
  topology fields; semantic inspection is subsequently outside those clocks.
- **Forced public inspection:** every record's metadata, tuple topology and
  old-path dictionary values are materialized and retained **inside each
  mutation clock**. No first-access tuple/dictionary work is hidden in untimed
  validation. Later reads also check retained-record ownership.

One first and three warm observations are recorded per case/mode/arm. The
following are median sums of the three mutation phases; wall microseconds are
not process CPU and are not a whole-growth improvement estimate.

| Probe | Baseline probe wall µs → candidate | Baseline → candidate allocated bytes |
| --- | ---: | ---: |
| Branch, uninspected | 378.540 → 328.541 | 90,896 → 70,400 |
| Branch, forced inspection | 516.874 → 546.207 | 151,120 → 194,144 |
| Depth 64, uninspected | 553.083 → 396.583 | 260,880 → 67,712 |
| Depth 64, forced inspection | 714.667 → 808.083 | 533,600 → 594,048 |
| Depth 256, uninspected | 1,030.875 → 333.958 | 816,912 → 67,712 |
| Depth 256, forced inspection | 1,470.625 → 1,528.000 | 1,543,552 → 1,670,416 |

The table's baseline probe is executed in the **closing baseline process**, not
the opening growth process. Shared prefixes eliminate depth-dependent path
storage in the uninspected mutation case. Forced projection increases
branch/deep costs because observers still require flat, frozen public values.
This confirms the mechanism and its tradeoff, without overcoming the failed
ordinary growth gate.

Reports: [candidate probe](lifecycle-probe-candidate-final.toml),
[baseline probe](lifecycle-probe-closing-baseline.toml).

## Validation and limits

- **2,211 focused assertions pass**, across 12 entry files plus the included
  new compact-path file (13 actual files, no duplicate inclusion). Coverage
  includes object identity, creation, retained snapshots, deep/mixed-ID nearest
  queries, collision-sensitive dictionary insertion order, immutable writes,
  cached public dictionary identity/mutations, copy/serialization ownership,
  shared geometry, histories, output boundaries, initializers, status lifecycle,
  API stabilization and adaptive/empty-scope selectors.
- **24 complete growth observations and six 0.25 continuations** across the
  opening/candidate/closing arms match maintained scientific topology, child
  order, attributes, botanical state, registry, semantic event queue and full
  serialized RNG controls. Ordinary non-Plant Status payloads also match:
  object order/IDs/scales, field order, concrete types and canonical values;
  node references are normalized to verified MTG IDs. Plant state/RNG is
  covered by the maintained runtime fingerprint.
- **80 microprobe observations** pass their public semantic/ownership checks;
  40 paired cross-arm hashes match (10 unique case/mode contracts). All 60
  warm observations have zero compilation/recompilation in every timed phase.
- An initial attempt was stopped before any primary/probe performance samples.
  It exposed Julia 1.13 test-driver issues (testset API and a driver `run!`
  name shadowing the public PSE function), plus an immutable-write exception
  oracle expecting `MethodError` rather than `CanonicalIndexError`. Independent
  review also corrected collision-dependent lazy dictionary insertion order.
  The fresh corrected run is the source of all validated candidate counts;
  initial partial failures are excluded, rather than added or relabeled passes.

Full dependency suites, extended coupled light/carbon runs, new visual checks
and new C++ timings were not executed for this rejected prototype. Successful
scientific/property checks do not establish arbitrary raw-layout compatibility,
a performance-parity claim.

## Budget, cleanup and decision

All execution uses Kaimon, Julia 1.13.1/O2, one compute thread, one interactive
thread and one GC thread, without Revise in measurement children. The sum of
owned child lifetimes through confirmed termination is **1,125.85 / 1,800 s**.
Four children are stopped, including the invalidated initial attempt; guards
and logs are closed, with no deadline renewals. Three guards were 600 s and the
closing guard was 450 s. The candidate final child was terminated at 597.99 s,
within its original ceiling. The controller, viewer and unrelated jobs survive.
[Budget](budget-ledger.json), [stop proof](owned-stop-proof.json) and
[source verification](source-verification.json) record these states.

The ordinary AMAPSim/PSE/MTG/PlantGeom sources are unchanged. The unpublished
candidate branch had zero unique commits; its owned worktree, prototype source
and new/modified tests were removed after termination and source hashing. No
other branches or working-tree changes were removed. See
[prototype-cleanup.json](prototype-cleanup.json).

The result rejects this shared-path implementation for the current AMAPSim
performance objective. Reducing ancestry copying does not remove most of the
complete-path allocations or CPU cost. Do not continue tuning this representation
or keep its added complexity on the strength of a deep uninspected microcase.
The earlier current-source profile/replay remains the baseline for selecting a
larger change to registration or hot data access; this campaign demonstrates
no new production acceleration or C++ parity.
