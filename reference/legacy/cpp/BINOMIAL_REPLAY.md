# Two-uniform binomial branching replay

This small extension exercises an actual positive `binodec(2, .5, 0)` in the
historical source, rather than injecting a binomial result. In `CycleAMAP.cpp`,
the first growth cycle has two preformation tests; `binodec` determines how many
internodes are realized. Each realized internode bears one deterministic
immediate branch. Children first grow after the observation horizon (stage 1).

| Shared tape | Binomial successes | Realized parent internodes | Immediate branches |
| --- | ---: | ---: | ---: |
| `0.75, 0.75` | 0 | 0 | 0 |
| `0.25, 0.75` | 1 | 1 | 1 |
| `0.25, 0.25` | 2 | 2 | 2 |

The axillary branch count itself remains deterministic (`n = 1, p = 1`). Its
historical implementation samples each slot separately; it does not use
`binodec`. The random law under test is the preformation law that supplies the
branch bearers. Failed preformation tests and realized internodes are distinct.

The source's positive binomial loops over Bernoulli trials. The tape supplies
the original `Random()` calls, then the unmodified historical transformation
converts the uniform and probability to `float` and compares `u < p`. The Julia
validation RNG reproduces that transformation with `Float32` operands and
consumes exactly two uniforms. Distributions.jl's default binomial algorithm
can consume different uniforms; it is deliberately bypassed in this helper.
The normal Julia sampler and architecture remain unchanged.

`capture_binomial_replay.py` copies the pinned original source to a separate
build directory and adds observations around the existing positive `binodec`
and its Bernoulli trials. The original source, historical mechanism fixtures
and earlier [Bernoulli prototype](REPLAY.md) remain unchanged. The hook is
inactive without `AMAPSIM_ORACLE_BINOMIAL_TAPE`.

The C++ hook accepts exactly one nondegenerate `binodec(2, .5, 0)`. It rejects
other stochastic draws, malformed tapes, missing values, unused values and
unexpected law arguments. Raw traces retain the arguments, trial results,
aggregate result, growth events, branch attachments and strict completion
record. The independent captures in `test/fixtures/binomial_replay` pin the
input, tapes, traces, expected observations and capture manifests. The build
manifest additionally identifies source inventories, instrumentation, compiler
image and executable; full build evidence stays outside the package.

Rebuild only when intentionally refreshing the oracle, using new directories:

```sh
python3 reference/legacy/cpp/capture_binomial_replay.py build \
  --source-root /Users/rvezy/Documents/dev/AMAPSim/amapsim/thevitisnew/src \
  --build-root /private/tmp/amapsim-binomial-replay-build

python3 reference/legacy/cpp/capture_binomial_replay.py capture \
  --build-root /private/tmp/amapsim-binomial-replay-build \
  --input reference/legacy/cases/replay_microplant_branching.fpa \
  --uniform-tape test/fixtures/binomial_replay/success1/uniforms.txt \
  --output-root /private/tmp/amapsim-binomial-replay-success1 \
  --stage 1 --seed 1
```

Ordinary tests read retained captures without compiling or launching C++.
Run `dev/run_deterministic_replay_tests.jl` in a Julia process controlled by
Kaimon; it includes both replay prototypes and the retired-protocol regressions.
Python tests check the offline capture harness with
`python3 -m unittest discover -s reference/legacy/cpp -p test_binomial_replay.py -v`.

These are three conditional examples of one law and one branching profile.
They establish neither full historical parity nor distribution equivalence.
The instrumented source-built executable and the archived binary remain
separate references. No ensemble, geometry or large export is generated.
