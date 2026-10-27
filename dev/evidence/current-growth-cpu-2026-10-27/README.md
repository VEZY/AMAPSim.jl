# Current complete-growth CPU diagnosis — 2026-10-27

This is a bounded diagnostic on authentic Rauh 8, using AMAPSim `9adcad3`,
PSE PR #231 `f408287` and MTG PR #110 `88de95a`. It changes no production
source. Julia processes were launched/controlled through Kaimon, package paths
were checked first, and the owned child was stopped before its 240 s lifetime
guard. The user viewer and controller were preserved.

## Complete workload and timing

The timed operation is `ParameterLayoutBenchmark.grow!`, including the entire
`PSE.continue!`: architecture events, native dimension/frame bookkeeping, organ
creation/removal and final runtime refresh. Mesh generation, light, physiology,
rendering, parsing, initialization, explicit GC and fingerprinting are outside
its clock. Seed 1 and all FPA parameters are unchanged. The recorded environment
is the same as [the Status assembly evidence](../status-assembly-2026-10-27/README.md);
its complete Manifest is retained there and its hash is checked in provenance.

The first observation is 18.828 s, including 10.515 s compilation. The following
unprofiled fresh-plant observation is **6.887 s**, **0 compilation/recompilation**,
**2,523,724,544 cumulative allocated bytes**, **56,570,245 allocations**, with
**0.697 s GC** (about 10% of this observation, not an allocation-cost percentage).
A separate preliminary diagnostic gave 6.589 s and 0.862 s GC. These are single
nearby observations, not a new robust latency comparison. They agree with the
previous timing scale. The earlier native C++ Rauh 8 reference is 0.338 s,
roughly a 20-fold gap; no new native timing/profile was made here, and the
cross-language timing/workload caveats in the previous evidence still apply.

## Sampling diagnosis

The second CPU profile records zero compilation/recompilation and **5,483**
selected stacks. The selection searches all raw frames for the benchmark
`grow!` frame, so it includes PSE work both before and after the architecture
application. Other Kaimon/GC worker-thread stacks without that marker are not
part of this denominator. `Profile.retrieve(include_meta=false)` removes sample
metadata before splitting stacks. Full source paths identify AMAPSim/PSE/MTG.

| Exclusive phase classification | Selected-stack share |
| --- | ---: |
| Organ creation and lifecycle, including descendant MTG/PSE work | 35.5% |
| Axis dimensions and lateral angles, including descendant reads/writes | 29.1% |
| Other botanical calculations | 15.0% |
| Other MTG access and traversal, outside earlier categories | 9.4% |
| Copies and ledgers | 6.4% |
| Botanical neighbor/phyllotaxy queries | 2.7% |
| AMAP event queue | 1.0% |
| Other PSE frames, including Status access | 0.9% |

The rules are ordered and exclusive; the code retains the exact rules.
**The last row is not the total PSE cost.** Registration and Status assembly
belong to creation/lifecycle, and MTG operations also appear inside dimensions.
Likewise, 9.4% is not all MTG work. A second independent classification by the
first visible project frame attributes its caller-side cost approximately
40% MTG / 31% AMAPSim / 29% PSE; that is not an exclusive native CPU accounting
by package. Do not add these orthogonal classifications together.

The inclusive tables intentionally overlap. In this complete profile the
architecture application appears in 95.6% of selected stacks, while the outer
PSE execution frame appears in 100%; these numbers do not exonerate PSE calls
made inside the application. Top individual visible sites include MTG value
reads/presence checks/traversal, PSE lifecycle snapshots and AMAP developmental
ledger append. They support reducing both repeated work and generic data access.

Sampling overhead is substantial: the profiled run takes **12.158 s**, versus
6.887 s unprofiled. Fractions are diagnostic, approximate and cannot be
multiplied by the unprofiled time to obtain exclusive phase seconds. The first
profile has 8.9 ms compilation and is not the primary observation. It gives
35.3% creation and 28.1% dimensions; copies/ledger attribution varies more.
No confidence intervals, C++ per-phase ratios or new speedups are claimed.

## Interpretation and correctness

The queue is not the main sampled cost. The source contrast with C++ is a mix
of direct persistent-state updates versus generic MTG/Status/registry handling,
repeated geometric bookkeeping, traversal and additional staging/history work.
The historical C++ is itself a heap-allocated multiscale tree, so these findings
do not prove a flat arena necessary. A wrapper-only extraction cannot remove
all those operations. Conversely, removing all PSE cost is not equivalent to
removing only its outer scheduler. See the [source audit](../cpp-julia-design-audit-2026-10-27/README.md)
for the different timing of geometry calculations and native-source identity.

Each of the four complete runs matches the previous immutable control for
scientific topology/child order/attributes, botanical state and ledgers, registry,
semantic event queue and full serialized RNG. Execution caches are excluded by
the maintained fingerprint contract. No production optimization is implemented
in this lot. The pre-existing ROADMAP.md change is untouched.

`profile.jl` is the exact temporary-path diagnostic driver that produced the
observations. For reproduction through Kaimon, adapt only `OUT` to an empty
output directory and use the recorded commits and environment. Inspect the
second profile after confirming zero compilation and matching fingerprints.
An earlier pilot filtered only `AMAPSim/src` frames and could exclude final PSE
refresh; its code/output is deliberately not retained here.
