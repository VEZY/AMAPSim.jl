# Short authentic profiles: stop at the first initialization difference

This records the original capture **before the residence endpoint correction**.
The retained C++ inputs and observations remain unchanged. The current Julia
residence compatibility path consumes the endpoint threshold, so the first
checkpoint now reports `checkpoint_matched`. Public standard samplers retain
their deterministic shortcuts. See [the resumed profile protocol](NEGATIVE_ENDPOINT_REPLAY.md)
for comparison beyond this historical first checkpoint.

## Original first-divergence experiment

The requested first horizon is stage 1, seed 1, with topology and geometry
simplification disabled. The authentic Rauh and Merisier FPA files remain
unchanged. The source audit identifies an earlier checkpoint common to both:
initial nondifferentiation asks for `binodec(-1, 1, 0)` before the first
scheduled event or growth unit exists.

The historical C++ negative-binomial implementation always requests a uniform
for its CDF threshold. With success probability 1 and one required success,
the CDF is already 1, so the raw result is zero for every allowed uniform.
Julia's existing `sample_negative_binomial` returns zero immediately at `p=1`,
without requesting any uniform. The result agrees; the stream consumption
does not. The audit must stop here rather than consume an artificial Julia
draw or advance to look for a later botanical discrepancy.

The separate `capture_short_profile_replay.py` and `short_profile_replay.hpp`
copy the pinned private source externally. They observe the real constructor
call, original `binodecf` threshold and return value, then deliberately stop
after assignment of the raw count. The stop precedes the zero-to-one residence
adjustment, initial differentiation, bud attachment and scheduler registration.
The axis itself already exists. The observer does not read uninitialized bud
state or nonexistent growth-unit/cycle/test getters.

The C++ workflow first injects the prescribed value `.25` and records its actual
context, then strictly replays the emitted thirteen-column tape in a fresh
process. It uses no native RNG fallback. The initial context is event 0, axis 1,
time 0, role 4 (initial nondifferentiation), law 3 (negative binomial), requested
`n=-1,p=1,d=0`, trial 1. Growth unit, cycle and test indices are `-1`, explicitly
unavailable before growth. A valid prefix has seven records, one uniform,
result zero and a deliberate process exit **87**. The harness accepts that
exit only after validating all records, empty stderr and strict input hashes.
Neither a normal completed plant nor an `oracle_complete` record is claimed.

`dev/short_profile_replay.jl` observes the real Julia residence kernel during
ordinary parameterized model construction. Its RNG-specific wrappers invoke
the original functions; the endpoint shortcut is preserved. The observer
compares the raw law arguments, result and consumed count, records the first
difference and throws before the residence adjustment or another law executes.
Only that exact stop exception is converted into the structured audit report.
Other exceptions propagate. FPA bytes, tape bytes and the supplied uniform are
bound to the independent capture before construction.

The report distinguishes `rng_consumption_divergence` from an unsupported
callsite/draw or changed law arguments. It declares `completed=false`, stage
reached 0, zero events and no matched draw/event prefix. An initial result of
zero does not establish whole-plant equivalence, initial vigor equivalence or
parity at the requested stage 1. No later random law has been validated by
this checkpoint.

An intentional rebuild requires the private pinned source and compiler image.
Use fresh directories; capture refuses replacements:

```sh
python3 reference/legacy/cpp/capture_short_profile_replay.py build \
  --source-root /Users/rvezy/Documents/dev/AMAPSim/amapsim/thevitisnew/src \
  --build-root /private/tmp/amapsim-short-profile-build

python3 reference/legacy/cpp/capture_short_profile_replay.py record \
  --build-root /private/tmp/amapsim-short-profile-build \
  --input test/fixtures/short_profile_replay/rauh_initialization/input.fpa \
  --uniform-values /private/tmp/prescribed-value.txt \
  --output-root /private/tmp/rauh-prefix-record --stage 1 --seed 1

python3 reference/legacy/cpp/capture_short_profile_replay.py replay \
  --build-root /private/tmp/amapsim-short-profile-build \
  --input test/fixtures/short_profile_replay/rauh_initialization/input.fpa \
  --uniform-tape /private/tmp/rauh-prefix-record/uniforms.txt \
  --output-root /private/tmp/rauh-prefix-replay --stage 1 --seed 1
```

Write `.25` to the prescribed-value file first. Source inventories, build
metadata and full private execution evidence stay in the parent workspace's
`archive/validation/short-profile-replay-2026-10-20`. Ordinary tests read retained
prefixes without Docker or C++ compilation. Run Julia validation via Kaimon;
the offline producer tests are
`python3 -m unittest discover -s reference/legacy/cpp -p test_short_profile_replay.py -v`.
Earlier fixtures, producers and sampling behavior remain unchanged.
