# Rauh incremental latency: before and after

Audit: **passed**, 6838 checks; cumulative child budget 768.265/900 s.

The explicitly selected 900-second ceiling supersedes the initial 600-second plan; every attempted child remains included.

Five fresh warm repetitions per revision; values below are descriptive medians and observed ranges. Timing covers `advance_to!` only. All retained positive warm compilation/recompilation counters are zero.

| Horizon | Simulation ms before → after | Range ms before → after | Allocated MiB before → after | Allocations before → after | GC ms before → after |
| --- | --- | --- | --- | --- | --- |
| 2.25 | 171.988 → 145.133 | [167.265, 174.827] → [135.992, 150.804] | 306.362 → 248.165 | 1,313,092 → 1,302,223 | 25.251 → 21.698 |

Full raw values, min/median/p95/max, source changes, process receipts and qualification failures are retained in the JSON audit. Profiling, startup and first-trajectory counters remain in each original measurement report.

Five fresh warm trajectories per revision in one process pair; descriptive statistics only.
First-use compilation, package load, diagnostics, explicit GC, setup, report IO and profiling are separate.
Allocation samples are observed samples; inclusive CPU stacks overlap; neither is exact disjoint byte attribution.
Headless architecture measurement; this does not rerun rendering or geometry performance.
Final candidate uses a narrower driver with identical quarter-step biological preparation and identical timed advance call, but fewer untimed canonical diagnostics and potentially different GC/heap history. Allocation volume/count is the primary comparison; timing differences are descriptive and not attributed entirely to the production patch.
Original child exited 1 after all 78 measurement rows and their declared scientific guards completed. Its trailing profiling protocol stopped before the allocation sampler; raw failed status is preserved. Completed CPU files and external post-exit source guards are qualified separately. No original allocation-profile type/source shares are claimed.


First-use target counters are separate from all five warm samples:

| Revision | First target wall s | Compile-counter s | Recompile-counter s |
| --- | --- | --- | --- |
| before | 27.791819 | 27.588166 | 0.000000 |
| after | 28.018107 | 27.824428 | 0.000000 |

Different driver scopes; counters recorded separately, never subtracted from wall time or treated as a first-call optimization comparison.

All 12 final boundary checks (before and after the transition on six fresh plants) match the original and historical reference source attributes, parameters, canonical private runtime and full serialized architecture RNG at horizons 2.0 and 2.25. These include all 16 non-RNG status fields, the complete RNG state and the PSE step; later horizons are outside final-candidate qualification.

Separate O0 functional validation: **857 assertions pass** across five unchanged original test files; zero failures, errors or broken tests. Its elapsed time counts toward the process budget and contributes no O2 timing sample.
