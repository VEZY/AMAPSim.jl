# COUP-3: short Rauh and Merisier FPA coupling

## Scope

The example reuses one CompositeModel: native AMAPSim growth and per-organ
allocation, PlantGeom geometry, distributed ArchimedLight PAR/NIR interception,
PlantBiophysics Monteith → Fvcb → Medlyn, and signed leaf carbon exchange.
PlantSimEngine #225 was merged by the user as
`aa93452a1cbaac4a895ef2d08ab833492b0f4859`; all executed PR checks pass. The optional
example project pins this immutable main revision, not an unmerged branch or a
local checkout. Its tree is identical to the previously validated follow-up.

Both retained FPA files stay byte-identical. Only the named foliar program gets
an explicit native role: Rauh LP3 `feuille`, Merisier LP2 `feuilles`. Numeric
parameter groups, source provenance and other productions are retained intact.
This is not a global interpretation of Nature 2. Rauh's `inflo` carrier stays
unclassified; no inflorescence physiology or carbon stock is invented.

## Explicit cases

All cases use seed 1 and one-hour physical intervals. A virtual increment of
0.5 stage per interval is authored for software validation, not calibrated phenology.
Dry masses and construction costs below are illustrative inputs, not FPA allometry.

| Profile | Intervals / final stage | Dry mass Internode / Leaf (g) | Cost (gC/gDM) | Abundant / limited reserve (gC) |
| --- | --- | --- | --- | --- |
| Rauh | 3 / 1.5 | 0.1 / 0.05 | 0.5 each | 10 / 0.3375 |
| Merisier | 4 / 2.0 | 0.0001 / 0.00005 | 0.5 each | 1 / 0.0002875 |

The Rauh microplant-sized costs left no reserve for negative leaf net exchange;
the model correctly rejected those trial budgets rather than creating carbon
debt. The retained Rauh case explicitly uses larger construction masses and a
shorter horizon, preserving the FPA and physiological models. Its limited leaf
is physiologically active but a net carbon sink, paid from reserve; native
pruning removes it at the end of the third interval. Merisier's limited reserve
first defers growth, then photosynthesis funds construction beyond that initial
reserve. No monotonic organ count or historical RNG equivalence is promised
under constrained carbon.

## Executed validation

Kaimon controlled every Julia child and hard timer under Julia 1.13.1.
The final guarded process passed **1,265 assertions** (Rauh 569, Merisier 696),
zero failures/errors, in **118.92 s**, loading and compilation included, under
its **280 s** cap. The timed test block took **108.49 s**, including **101.20 s**
compilation. All source, fixture and environment hashes stayed unchanged.

Independent plain architectural controls use no light, physiology, demand or
allocation applications. In the abundant case, the coupled simulation matches
the annotated control's topology, potential dimensions, buds, branching sites,
event trace, queue and development time exactly. Complete serialized RNG bytes
also match the raw, unannotated FPA control; normalizing only the intentional
Leaf role recovers the raw topology.

Each active leaf checks radiation ownership, energy closure and the independent
`A × area_m² × seconds × 12e-6` conversion. Per-step positive and negative net
exchanges, reserve and paid construction close the signed carbon ledger. Births
have no retroactive physiology. Demands and payments have unique keys, and
named/raw histories preserve values, dates and pruned-leaf observations.

The cumulative local probes and tests used **432.07 s**, below a **600 s** budget.
This includes rejected resource budgets and a 59.78 s initial harness error
(unqualified `topology_signature`, corrected before the passing run). Preparation
was separate: 42.89 s under 180 s. Rejected/error runs are not passing evidence.
`results.json` records every phase, source hashes, versions and bounded probe metrics.

## Reproduce

Start a Kaimon session in `examples/ecophysiology`, instantiate the project,
include `test/fpa_runtests.jl`, then call
`FpaCouplingValidation.run_tests()` or `run_profile_tests(:rauh)` / `(:merisier)`.
The maintained full example runner calls these tests too. The dedicated GitHub
workflow has a separate 300 s FPA step alongside its native-history step.

The [workflow triggered by `f161467`](https://github.com/VEZY/AMAPSim.jl/actions/runs/40180369686)
did not start: its check-run annotation reports failed account payments or an
insufficient spending limit. This is an external account blocker; it neither
executes the tests nor replaces the passing Kaimon evidence above.

This validates coupling mechanisms on these short, explicitly authored cases.
It does not calibrate either species, establish a physical phenological calendar,
or validate arbitrary stand sizes, complete subtree abscission or all FPA programs.
