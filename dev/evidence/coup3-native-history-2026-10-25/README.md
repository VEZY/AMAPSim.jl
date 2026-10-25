# COUP-3: native histories through organ birth and abscission

## Outcome

PlantSimEngine [#224](https://github.com/VirtualPlantLab/PlantSimEngine.jl/pull/224)
passed its complete CI and was squash-merged as `f118bc475fbe83606aa127da03fef11314e3b2bd`.
The maintained AMAPSim tests then exposed a separate named-request membership
error: when manual publication preceded growth/removal, an initial zero appeared
a step early and the named view excluded the removed leaf's last valid sample.
The raw and per-object publication histories were already correct.

The focused follow-up is [PlantSimEngine #225](https://github.com/VirtualPlantLab/PlantSimEngine.jl/pull/225),
commit `2c7ba7f57b320cedf7911133813a79d1bfbb064e`. It records accepted manual calls,
including empty calls, and uses actual per-target publications to preserve both
lifecycle orders. This PR is separate from merged #224 and remains subject to
its own CI and review. The optional ecophysiology project pins its immutable
public revision, with no local PlantSimEngine path. Registered 0.15.1 alone
still lacks these fixes; root package and test dependency declarations stay unchanged.

## Validation

Kaimon controlled the isolated Julia 1.13.1 processes and their hard timers.
Each test process had a 300 s ceiling; their combined 453.25 s stayed below
the 600 s test budget. Environment resolution was separate, capped at 180 s
per preparation process (67.39 s initially, 59.02 s for the final public pin).
The resolved public Git source was checked against the validated runtime bytes.
All validation children were closed after completion.

- The first test process was stopped at 231.07 s after the named-request
  discrepancy was observed; it is failure evidence, not a passing validation.
- The corrected process passed **13,789 assertions**, zero failures/errors,
  in **222.18 s**, loading and compilation included. The timed test block
  took **195.19 s**, including **160.73 s** compilation.
- This combines PlantSimEngine's original and extended newborn/manual-call
  regressions with the complete ecophysiology example runner and the new
  maintained native-history regression. It is not the full PlantSimEngine suite.
- The two-plant case uses overlapping source-local MTG IDs, six hourly intervals,
  progressive prepaid expansion and leaf abscission. It checks exact raw and
  named values, publication steps and weather dates, empty newborn streams,
  unique samples and historical observations after removal.
- Carbon accounts are reconstructed independently for each plant from retained
  leaf samples. Final topology, buds, event queues, allocation history and
  serialized architecture RNG match the `outputs=:none` reference exactly.
- Source and environment hashes remained unchanged during each test run.
  `results.json` records provenance, package versions and AMAPSim source hashes.

## Reproduce

Start/connect a Kaimon session on `examples/ecophysiology`, instantiate that
project, then include `test/native_history_runtests.jl` for the narrow regression
or `test/runtests.jl` for the full example suite. Both example `run_example`
functions now accept `outputs`; their default remains `:none`, and numeric
`frames` remain available independently of native retention.

The dedicated `Ecophysiology.yml` workflow runs only the narrow native-history
regression, under a 300 s test cap and 15 minute job cap. It archives the resolved
environment. Local full-example coverage must not be confused with that CI gate.

After push, GitHub refused to start both the
[native-history job](https://github.com/VEZY/AMAPSim.jl/actions/runs/40173843835)
and [documentation job](https://github.com/VEZY/AMAPSim.jl/actions/runs/40173843900).
Both check-run annotations identify failed account payments or a spending limit.
These jobs did not execute tests, so their failure is an external account blocker,
not passing CI evidence or an observed source failure. PlantSimEngine #225 has
its own CI still in progress; no merge of that follow-up is claimed.

These are runtime and coupling checks on synthetic plants, with illustrative
physiological parameters. They do not establish calibrated Rauh/Merisier physiology,
complete AMAPsim parity, a new performance result, or general subtree abscission.
