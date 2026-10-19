# Final proposal for Rauh/Merisier distribution validation

This is a **final proposal pending review**, with no human approval, freeze, simulation or ensemble generation authorized. It preserves the earlier `proposed-v1` documents and planner. Source/projection identity, the mathematical core and the calibration-only cohort adapter are pinned. Kaimon checks passed 424 assertions: 285 core tests, 58 new admission tests and 81 preparation regressions (343 new assertions plus 81 regressions). These were targeted analytic/synthetic/offline checks, without a full-suite rerun or plant ensembles. The [core test receipt](../../../../dev/evidence/par3-uncertainty-2026-10-19/core-test-receipt.toml) and [cohort/preparation receipt](../../../../dev/evidence/par3-uncertainty-2026-10-19/cohort-test-receipt.toml) identify the exact tested files and retained logs. A tested evaluator will not itself approve the proposed margins, assumptions or resource budget.

## Scope and proposed criteria

Use unchanged Rauh age 14 and Merisier age 20 inputs. The reference is the archived binary with unknown source revision, explicit `-S0 -s0`, and all three existing output modes. Never pool it with the source-built PAR-2 oracle. The Julia source identity is the pinned `Project.toml` plus package source inventory from commit `c092a63aa5fa9f82f0a04be39ff9ebecf350386a`. The independent projection receipt preserves five C++ controls at seed 1, each with two technical repeats, followed by Julia replay at seeds 1 and 2. This bounds the observation contract; it does not validate Rauh/Merisier distributions.

Required metrics are exported B/E/U/Z counts. U/C/Z are numbers of raw exported MTG rows after the global level mask, never numbers of logical organs or candidate containers. C remains optional and descriptive. The projection rule and scope stay constant across samples; realized masks may differ across seeds or engines. Order/bearer strata remain descriptive. Semantic DEATH states, mechanism-resolved branching, initial physiological-age comparisons, geometry and whole-architecture equivalence are outside acceptance.

Engineering margins proposed for review remain unchanged: mean ratio 0.95–1.05, population CDF distance at most 0.20, and quantile ratios 0.90–1.10 at probabilities 0.1, 0.5 and 0.9. They are not established biological equivalence margins. The proposed mean test uses coefficient-specific Welch/Satterthwaite contrasts. The CDF and quantile gates use marginal one-sample DKW bands with a union bound across engines, without assuming independence between engines for that union bound. Quantiles use a left empirical inverse, distinct from the historical descriptive comparator's interpolated quantiles.

`assumptions.iid_samples=false` and `assumptions.independent_streams=false` are intentional. Distinct seed integers prove neither assumption. A numerical pass must not become an affirmative equivalence statement while those assumptions and their justification remain unreviewed. The historical point-threshold comparator is descriptive evidence, not the new uncertainty evaluator. Two additional implementation gates remain explicit: sampling/RNG justification is false, and the real raw-to-observation extractors plus preflight receipt producer are not yet implemented, validated and pinned. Mathematics and synthetic admission tests cannot resolve either gate. Human approval of the proposal is a separate requirement. Missing samples, absent required metrics, invalid identities or failed/unclassified captures block the cohort. No replacement seeds, successful-subset comparison, zero imputation, post-hoc scaling or sample-size top-up are permitted.

## Seeds and sequence

The four explicit lists in `protocol.toml` are disjoint:

| Phase | C++ | Julia | Plants per profile and engine |
|---|---|---|---:|
| Calibration | 20001–20032 | 40001–40032 | 32 |
| Holdout | 30001–30512 | 50001–50512 | 512 |

The bounded exposure inventory covers 218 existing external metadata files, with singular seed fields in 168. It reserves declarations and captures conservatively, including failed/diagnostic runs. None of the four lists intersects those fields or the earlier 78-file repository metadata inventory. This does not certify the absence of temporary, deleted, remote or otherwise unknown runs. The human exposure attestation remains pending. Planning seed arrays are not treated as generated plant observations.

First review the proposal, code tests, provenance, assumptions, margins and calibration budget. A separate authorization would permit calibration only. Calibration diagnoses the pipeline and measures costs; it does not tune FPA parameters or inspect the holdout. Any implementation correction requires a new source pin and fresh calibration. Then review the measured resource budget and immutable evaluator/extractor pins in a future frozen protocol. Generate the holdout only after another explicit authorization. Evaluate it once; changes after inspection retire that holdout for confirmation.

## Budget for discussion

`budget.toml` separates counted invocations, historical observations and extrapolations. There are 2,176 logical plants across both engines, with 3,272 planned invocations after technical repeats. Repeats never increase statistical N.

| Phase | C++ invocations | Julia invocations | Total | C++ raw output extrapolation |
|---|---:|---:|---:|---:|
| Calibration first | 128 | 68 | 196 | 5.25 GB |
| Holdout, separately reviewed | 2,048 | 1,028 | 3,076 | 83.98 GB |
| Both phases | 2,176 | 1,096 | 3,272 | 89.23 GB |

Those sizes extrapolate existing seed-1 captures retaining line-tree, OPF and MTG outputs. A proposed ×2 raw-size reserve is about 10.50 GB for calibration and 178.47 GB overall, before unmeasured artifacts and variability. Discussion targets of 12 GB for calibration and 200 GB for the full campaign are proposals, not storage guarantees. Compression or deduplication savings are not assumed. The parent-reported `df -k` snapshot dated 2026-10-19 shows 90.112 GB available on the shared workspace. It cannot accommodate the proposed 200 GB campaign reservation. The 12 GB calibration target fits that snapshot only; capacity changes and is not reserved. Review another volume or separately authorized space recovery before holdout, and recheck capacity before either phase. Additional cleanup has not been authorized by this proposal.

The existing elapsed-time metadata extrapolate to about 7.41 hours for sequential calibration and 113.09 additional hours for sequential holdout, about 120.51 hours overall. These are sums of historical elapsed wall durations, **not CPU hours, full-pipeline predictions or production/cold/warm forecasts**. The Julia measurements used `--compile=yes -O0` and timed only `generate_plant`; the separate focused tests used `--compile=min -O0` and are not extrapolated here. Julia manifest creation/writing, between-case work and authentication are outside that timer. They do not establish cold/warm costs, safe concurrency, peak memory, other-seed variability, retries or authentication overhead. Recalibrate the complete intended pipeline, execution mode, storage and worker costs after authorized calibration before deciding whether to proceed with holdout.

The 512-sample choice is costly and provisional. Each marginal DKW radius is about 0.0654165, so the two-engine CDF penalty is about 0.130833. To establish the proposed 0.20 upper distance bound, the empirical distance would therefore need to be at most about 0.069167. Probabilities 0.1 and 0.9 remain strictly inside the finite inverse-band range because the marginal radius is below 0.1; this does not guarantee narrow or passing quantile-ratio intervals. At 32 samples the CDF penalty exceeds 0.20 even at empirical distance zero, and tail quantile bands are unbounded. Calibration is diagnostic only. This design arithmetic establishes no biological power, and no N or margin is selected or adjusted from new outcomes or retrospective cost tradeoffs.

## Reproducible metadata checks

The four TOML documents are data and proposals. They contain no simulation command. `budget.toml` pins the historical cost metadata; `seed-exposure-inventory.toml` pins the exact bounded scan; `julia-source-inventory.toml` defines the canonical engine identity. The canonical source digest hashes UTF-8 lines sorted by relative path, each `path<TAB>lowercase_sha256<LF>`, without a header. `Project.toml` and source files are identity inputs; Julia version, the historical ignored test manifest, driver and extractor require their own context and receipts.

To verify the retained exposure snapshot from the package root without opening scientific raw outputs:

```sh
python3 - <<'PY'
from pathlib import Path
import hashlib, tomllib
root = Path.cwd()
inventory = tomllib.loads((root / "reference/legacy/distributions/final-proposal-v1/seed-exposure-inventory.toml").read_text())
archive = root.parent / "archive/validation"
for row in inventory["inventory"]["files"]:
    data = (archive / row["path"]).read_bytes()
    assert len(data) == row["size_bytes"]
    assert hashlib.sha256(data).hexdigest() == row["sha256"]
print("Verified retained metadata files:", len(inventory["inventory"]["files"]))
PY
```

The current adapter admits calibration only for a pending proposal and refuses holdout before opening its index. A future frozen protocol needs a separately reviewed admission contract. Actual observations need source/preflight receipts and raw/normalized artifact hashes. Pending extractor fields block real admission; synthetic adapter tests cannot substitute for raw re-extraction or live bundle/runtime authentication. No ensemble has been generated for this proposal.

Method references: [Lakens 2017, equivalence bounds and tests](https://doi.org/10.1177/1948550617697177), [Massart 1990, the sharp one-sample DKW inequality](https://doi.org/10.1214/aop/1176990746). The proposed two-engine DKW penalty is derived from two marginal bounds and a union bound; it does not assume a finite-sample two-sample constant.
