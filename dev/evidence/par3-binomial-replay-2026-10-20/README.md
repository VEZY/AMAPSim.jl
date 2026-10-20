# PAR-3: shared binomial draws on a branching microplant

The new case uses a genuine historical positive `binodec(2, .5, 0)` for
preformation. It determines the realized parent internodes, each of which bears
one deterministic immediate branch. Both engines read the same two-value file.
The Julia validation helper sums the same `Float32(u) < Float32(p)` trials;
it does not inject the final binomial outcome or change the production sampler.

| Tape | Binomial result | Realized internodes / branches | Parent event times |
| --- | ---: | ---: | --- |
| `.75, .75` | 0 | 0 / 0 | `.5` |
| `.25, .75` | 1 | 1 / 1 | `.5` |
| `.25, .25` | 2 | 2 / 2 | `.5, 1` |

All three cases have two preformation tests. In the one-success case, the
remaining failed test is consumed in the cycle tail; it does not move the
realized branch from bearer rank 1 to rank 2. In the two-success case, branches
attach to ranks 1 and 2, with birth times `.5` and `1`. Children have no growth
dispatch within the horizon. No geometry or statistical ensemble is generated.

The three C++ captures were built and executed independently from Julia. The
[fixture index](../../../test/fixtures/binomial_replay/index.toml) pins input,
tapes, raw observations, capture receipts and expected observations. The raw
trace records one positive binomial, its two actual Bernoulli trials, growth
events, branch attachments and strict completion. Expected observations are
derived only from these C++ records.

The source tree is the pinned nested historical source
`30459faa11d88eef06a09fb5cda7530f0b6b1a405de7f0373791e4a0983de273`.
The separate replay executable is
`0fbbf0fcccb1cc25dad7166f99fdb0e0f8fdbefce95c0de23f5254d974fcad50`,
built with GCC 15.2.0 on Linux arm64. The complete private build, source
inventories, compiler log, execution receipts and guard probes are retained in
the parent workspace at `archive/validation/binomial-replay-2026-10-20`.
They are not redistributed in the package.

The new [Julia helper](../../binomial_replay.jl) is validation-only and separate
from the earlier Bernoulli helper. Exhausted or leftover tapes, wrong laws,
wrong trial counts/probabilities and raw draws fail. Copies isolate both the
trial log and aggregate log for transactional events. Probabilities that round
to a deterministic C++ `float` endpoint are refused. Existing engine code,
default RNG behavior, old producers, captures and Bernoulli evidence remain
unchanged. The [protocol](../../../reference/legacy/cpp/BINOMIAL_REPLAY.md)
documents the opt-in rebuild and ordinary offline tests.

Final validation through Kaimon (Julia 1.13.1, Distributions 0.25.132): **757
assertions passed**, including **424 binomial**, 244 earlier Bernoulli and 89
retired-protocol regressions. Focused discovery and execution took **22.247 s**,
excluding Julia startup and dependency loading; the binomial testset itself
reported **3.5 s**. No full-package test run is claimed. The two diagnostic
`Issue in function` lines in the [log](tests.log) come from existing intentional
negative initialization tests and accompany passing assertions.

The offline C++ harness passes **6 tests**, and its separately compiled header
probe passes **11 cases**. Ordinary tests invoke neither Docker nor model
compilation. All **214 previously frozen files** remain byte-identical,
including the 38 original reference files, 157 mechanism fixture files and the
earlier Bernoulli captures/tools/evidence. The original 195 reference files were
also compared directly with commit `77cb0246f95df9852faae2bc93ad350a580b17c2`.
The [validation receipt](validation.json) binds the final tested source hashes,
log and external C++ receipts; it records the earlier passing run superseded
by the final additional initial-age assertions.

These three conditional cases validate one positive binomial and its effect on
one architecture. They do not establish full Rauh/Merisier parity, negative
binomial compatibility, arbitrary draw-context replay, distribution equivalence
or identity with the archived historical executable.
