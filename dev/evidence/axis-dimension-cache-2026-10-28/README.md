# Axis dimension updates and rejected controls cache — 2026-10-28

**Decision: retain the existing runtime.** A cache of eight age-dependent
dimension controls, local to one axis update, increased whole-growth allocation
traffic by **5.24% for Merisier 6** and **2.56% for Rauh 8**. The deterministic
32/64/256-internode cases show no useful improvement either. No prototype source,
new test, persistent node index, dependency change or cache is integrated.

## What is repeated

The baseline audit instruments axis-owned traversal, sorting, age blocks,
dimension evaluation and the five ordinary growth-attribute writes. Each
completed invocation satisfies `accepted = live + abscised`,
`dimension_calls = live`, `valueat_calls = 14 * live`, and five writes per
dimension call. Instrumented states match the uninstrumented controls.

| Case | Axis updates | Dimension evaluations | Contiguous age blocks | Width writes changing the value |
| --- | ---: | ---: | ---: | ---: |
| One axis, 32 internodes | 32 | 528 | 32 | 0 |
| One axis, 64 internodes | 64 | 2,080 | 64 | 0 |
| One axis, 256 internodes | 256 | 32,896 | 256 | 0 |
| Merisier 6 | 2,320 | 27,765 | 3,349 | 25,445 |
| Rauh 8 | 32,328 | 207,697 | 45,048 | 175,623 |

The unbranched sequence visits `N*(N+1)/2` live phytomers: full-axis updates
really are quadratic in axis length. However, final dimensions cannot generally
be reused: width changes on 91.6%/84.6% of these Merisier/Rauh evaluations, and
`IndexFromTheoreticalEnd` changes on every evaluation in all five cases.
Maturation, positional surfaces, reverse counting, primary diameter restoration
after pipe-model growth, insertion angles and event-time visibility must remain
correct. A persistent list of nodes would also require handling pruning,
reparenting, compression and direct attribute edits.

The 14 counted `valueat` calls comprise three position controls and eleven
dimension calls; nine of the latter depend only on ages fixed for a contiguous
block. These are top-level calls in these two evaluators, **not all parameter
evaluations in the simulation**, and counts do not measure CPU-time shares.
See [audit.json](audit.json).

## Candidate and measurements

The candidate reused eight numeric controls for consecutive equal reference
ages, resetting the cache on each invocation and age change. It kept positional
surface evaluation, maturation, traversal/order, writes and scene invalidation.
Custom parameter evaluators selected the original path; the public dimension
evaluator was unchanged. It added a parameter-type eligibility scan per update
and passed/returned an optional controls tuple alongside dimensions.

| Complete architecture growth | Baseline CPU s | Candidate CPU s | Baseline allocated MB | Candidate allocated MB |
| --- | ---: | ---: | ---: | ---: |
| Merisier 6, 7,667 nodes | 0.305892 | 0.552527 | 150.221 | 158.092 |
| Rauh 8, 81,613 nodes | 5.203941 | 6.584080 | 2,256.818 | 2,314.579 |

These are medians of two fresh-state warm observations per arm/case, each with
zero compilation/recompilation. First observations and all individual timing,
allocation and fingerprint records are retained in
[measurements.json](measurements.json). Clock scope includes ordinary growth,
native geometry bookkeeping, lifecycle mutations and the final runtime refresh.
Parsing, setup, explicit GC and equality checks are outside the primary clock;
automatic GC is included. Mesh, light, physiology and rendering are excluded.

| Deterministic axis size | Baseline full-pipeline wall ms | Candidate full-pipeline wall ms |
| --- | ---: | ---: |
| 32 internodes | 8.876 | 8.603 |
| 64 internodes | 10.679 | 11.030 |
| 256 internodes | 72.399 | 76.371 |

These latter clocks include FPA parsing, initialization, model creation, growth
and native geometric reconstruction, with phase records saved separately.
The same byte-identical deterministic FPA and benchmark driver were copied into
both disposable source archives; the unrelated authoring files were preserved.

Other active Julia processes were preserved. Timing spread and concurrent load
prevent attributing the observed CPU/wall regressions precisely to the cache.
The increased allocation traffic and absence of a consistent complete-scenario
benefit are enough to reject it. Eligibility scans and boxing at the optional
tuple/paired-return boundary are plausible costs from source inspection; they
were **not isolated by an allocation profile**. No C++ timing was rerun, and no
new C++ ratio or speedup is claimed.

## Validation and limits

The six primary growth observations per arm match exact controls for scientific
topology, child order and attributes, botanical state, registry, event queue and
full RNG state. The first observation of each natural profile also matches its
additional 0.25 continuation. All nine matched-axis observations per arm match
the baseline scientific/runtime/registry/RNG/geometric fingerprints and analytic
geometry. Five additional baseline diagnostic runs preserve their controls.
Private execution/render caches and heap layout are excluded from fingerprints.

The new focused tests did **not run**: the disposable test environment could not
load TestItemRunner. They were left unintegrated after the allocation rejection.
The candidate's later minimal counter audit reached its fixed session deadline
before producing a complete report. It supplies no candidate counter or
event-by-event validation claim. No full package suite was run for this rejected
source. See [verification.json](verification.json) for completion and budget.

Both owned Kaimon children are stopped. The conservative lifetime bound through
confirmed cleanup is **1,102.48 s out of 1,200 s**, without deadline renewal.
The controller, user viewer, main runtime,
pre-existing roadmap changes and unrelated concurrent benchmark files are
preserved. Source/environment pins and hashes are in
[provenance.json](provenance.json). Julia 1.13.1/O2 used one compute thread, one
interactive thread and one GC thread, without Revise. Frozen PSE `657a2a6` and
MTG `c8004ed` are tree-identical to merged main/master `88c0bbf` and `69a5103`;
the closed grouped-organ prototype is excluded.

The next experiment should reduce repeated MTG attribute lookup/write overhead,
with whole-growth evidence before adoption. A larger asymptotic change must
first define how geometry remains observable at every event; skipping mature
organs or deferring their values would change the current contract.
