# Proposed Rauh/Merisier distribution validation

`protocol.toml` is **proposed_not_frozen**. It authorizes no simulation, ensemble generation, holdout access, execution or freeze. The existing single-seed captures are diagnostic/calibration evidence. The archived binary has unknown source revision; source-built PAR-2 results are a separate cohort.

The proposal keeps the authentic Rauh age 14 and Merisier age 20 parameters unchanged, with explicit `-S0 -s0`. Per profile and engine it proposes 32 calibration plants and 512 holdout plants. All four seed lists are explicit and disjoint: C++ calibration 20001–20032, Julia calibration 40001–40032, C++ holdout 30001–30512, Julia holdout 50001–50512. A bounded inventory hashes 78 repository metadata files and reserves their seeds plus conservative manual reserves. Review of all external exposure remains pending. Distinct seed labels do not prove independent random streams; the future unpaired adapter and Welch assumptions need review before freeze.

Required counts are visible exported B/E rows and, after projection validation, U/Z rows. C is optional and not confirmatory. U/C/Z count **raw exported rows after the global mask**, never logical organs or candidate containers; masks may vary across seeds. Strata are descriptive. Semantic DEATH states, mechanism types, initial physiological ages, geometry and full architecture-law equivalence remain outside acceptance.

Proposed engineering margins are mean ratio 0.95–1.05, population CDF distance ≤ 0.20, and quantile ratios 0.90–1.10 at probabilities 0.1/0.5/0.9. These are proposals for review, not established biological equivalence margins. A future tested/pinned evaluator must implement the declared uncertainty gates: Welch contrasts for the mean and marginal DKW bands with a union bound across engines for CDF/quantile bounds. The latter union bound does not require independence between engines. Current `compare_ensembles.py` uses point thresholds, matching seed indexes and descriptive intervals/type 7 quantiles; it cannot certify this proposal. Its current `accepted` field must not be relabeled as prospective acceptance.

At 512 plants per engine the two marginal DKW bounds contribute about 0.13083 to an upper distance bound. At 128 their contribution exceeds 0.20 even for empirical distance 0; 256 leaves little headroom. This motivates proposing 512 plants per engine despite the cost, without guaranteeing power or acceptance. Two C++ repeats per seed and eight Julia technical repeats produce 3272 planned invocations; repeats do not increase N. Resource/storage estimates and margin approval remain open. Missing/failed samples block the cohort; they are never dropped, replaced, or imputed as zero. An inconclusive interval is distinct from evidence of unequal distributions.

The offline planner reads only this proposal, fixed contracts/templates, pinned tools and bounded prior metadata. It verifies the two projection files against source commit `c092a63aa5fa9f82f0a04be39ff9ebecf350386a` as checked during preparation, and against the completed independent controls receipt (five cases/two seeds). The planner rechecks every file in that receipt; it does not run Git or repeat the scientific controls. It imports no AMAPSim model and starts no process. It writes only a new derived TOML outside the package, refuses overwrite, and exposes no execution/freeze mode. In a Kaimon session for this project:

```julia
include(joinpath(pkgdir(AMAPSim), "dev", "prepare_distribution_validation.jl"))
plan = DistributionValidationPreparation.main([
    "--mode", "plan", "--output", "/private/tmp/amapsim-distribution-plan.toml",
])
```

Run the dedicated TestItems file `test/test-distribution-preparation.jl` through Kaimon's test tooling. The valid outcome is `valid_proposal_execution_blocked`, with three unresolved freeze gates; the bounded projection/source gate is already pinned. This does not validate the distributions. Before any calibration run, authorize it separately and select a pinned baseline. Before holdout generation, create a new reviewed frozen protocol with projection/source receipts, a validated uncertainty evaluator, prior-exposure attestation and budget/margin approval. Any model or criterion change after holdout inspection retires that holdout for confirmation.

Method references: [Lakens 2017, equivalence tests and prespecified bounds](https://doi.org/10.1177/1948550617697177); [Massart 1990, the sharp one-sample DKW constant](https://doi.org/10.1214/aop/1176990746). The two-engine uncertainty penalty in this draft is derived by applying the one-sample bound at failure probability alpha/2 to each engine and adding their radii, rather than assuming a finite-N two-sample bound.
