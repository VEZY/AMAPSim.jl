# One-uniform microplant replay

This opt-in prototype runs a real microplant in the source-built C++ engine with
one recorded uniform value. It observes the existing Bernoulli survival decision
at `p = 0.5`. The fixtures in `test/fixtures/deterministic_replay` retain two
independent captures: `u = 0.25` survives and `u = 0.75` dies. Both captures realize
one internode before the mortality decision. Each tape is used once in one model
run; these are two conditional examples, without statistical inference.

`capture_replay.py` is separate from the frozen `capture_mechanisms.py` producer.
It copies the pinned source tree externally and reuses the historical observer
patches and two numeric variadic ABI compatibility patches. Three additional
patches hook `TRandomMersenne::Random()`, observe the actual nondegenerate
`bernouilli()` return, and enforce tape completion. The original source tree and
historical tools remain unchanged. Without `AMAPSIM_ORACLE_UNIFORM_TAPE`, the new
hook follows the original RNG path.

The tape contains exactly one finite number in `[0, 1)`. An exhausted tape, an
unused value, a malformed tape, another nondegenerate probability, or an
unexpected consumption count fails the capture. The uniform is converted to the
existing C++ `float` before its Bernoulli comparison. The hook bypasses the native
RNG state while enabled; it provides no general replay or checkpoint contract.
The bounded input uses no geometry, no exports, and explicit `-S0 -s0`.

## Retained observations

The fixture index pins the input, tapes, raw JSONL, capture manifests and expected
TOML. Expected values come only from the C++ records. Build metadata pins the
source tree, observer and replay tools, instrumented source, GCC 15.2 Linux arm64
image, and executable. The full external evidence is retained under
`archive/validation/deterministic-replay-2026-10-20` in the parent workspace.
Private historical source and the binary are not redistributed in the fixtures.

For this observation point only, `death_after_growth == 0` means `survived`, and
`death_after_growth == 1` means `bud_died`. The source assigns `1 - bernouilli()`
in `GrowthEngineAMAP.cpp:1045`; the existing Bud observer records it after growth,
before the later pruning branch can overload the death field. This is not a
mapping for arbitrary final-state `DEATH` values. The retained raw source fields
remain available alongside those two derived booleans.

The historical source executable returns status 1 on these successful runs.
The capture harness accepts that status only after validating the complete
trace, zero signal, empty stderr, expected law and exact tape consumption; it
then records harness status 0. No archived-binary identity, geometry parity, or
distribution equivalence is established by this prototype.

## Opt-in rebuild

The private pinned source and existing local Docker image are required. Use new
external directories; the commands refuse to replace an existing build or
capture directory. Replace the example absolute paths for a different checkout.

```sh
python3 reference/legacy/cpp/capture_replay.py build \
  --source-root /Users/rvezy/Documents/dev/AMAPSim/amapsim/thevitisnew/src \
  --build-root /private/tmp/amapsim-replay-build

python3 reference/legacy/cpp/capture_replay.py capture \
  --build-root /private/tmp/amapsim-replay-build \
  --input test/fixtures/deterministic_replay/input.fpa \
  --uniform-tape test/fixtures/deterministic_replay/u025/uniforms.txt \
  --output-root /private/tmp/amapsim-replay-u025 \
  --stage 1 --seed 1
```

Use the `u075` tape and another output directory for the second case. Ordinary
Python tests validate the tape and trace guards without Docker, a C++ compiler,
or model execution:

```sh
python3 -m unittest discover -s reference/legacy/cpp -p test_replay.py -v
```

Julia tests consume the retained references; CI does not build or run the private
C++ engine. Julia execution is managed through Kaimon.
