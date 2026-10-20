# PAR-3: deterministic stage-two profile replay

The requested horizon is **2** in the native C++ argv, its pre-initialization
`Scheduler::getHotStop()` observation, capture manifest and terminal record.
Seed 1 and the predeclared uniform pattern `.25,.75,.125,.625` are retained.
Rauh was captured and compared through Kaimon before Merisier was started.
Each profile stops at the first observed discrepancy or unsupported request;
no additional law, synthetic outcome, statistical ensemble or geometry is added.

## Rauh

The independent native record and strict replay have identical bytes. Julia
matches **29 committed events and 73 residence calls/uniforms**, then stops
before draw 74 at the next candidate. Native pending dispatch 30 is axis 29 at
1.04 in the virtual development coordinate. The source terminal reports an
unsupported Bernoulli with probability `Float64(Float32(.9))`; Julia reports
an unsupported `Distributions.Binomial{Float64}` request. Its parameters and
callsite are not exposed by this diagnostic, so this does **not** establish
that the two unsupported requests have equal parameters. No botanical
discrepancy is established in the compared prefix. **Stage 2 is incomplete.**
The [Julia report](rauh-report.toml) retains the exact compared and omitted fields.

## Merisier

The corrected independent native record and strict replay are byte-identical.
The reference contains **101 closed dispatches: 92 growth events and 9 pruning
operations**, with **126 calls: 122 residences and 4 axillary Bernoulli calls**.
The capture manifest's historical `event_count=92` counts growth-end rows;
the new projector preserves all dispatch indices and explicitly records this
counting distinction.

Julia agrees through **34 committed events and 38 uniforms** (34 residences,
4 axillary calls), then stops on **`events[35].time`**:

| C++ next dispatch | Julia next dispatch | Difference |
| --- | --- | --- |
| `1.0101020336151123` | `1.010102010001` | about `2.36e-8` |

The C++ event is total pruning of axis 2. The cause is the native `float`
pruning clock and delays, compared with Julia's Float64 accumulation. The
[source-pinned arithmetic reproduction](pruning-time-rounding.json) yields both
observed values exactly from the time of growth dispatch 6 and the native delay
and epsilon. This is a strict numerical timing discrepancy; no tolerance or
production scheduling change has been applied. Event 35 is not
committed by Julia and uniform 39 is not consumed. The [Julia report](merisier-report.toml)
records `first_divergence` / `next_event_divergence`. **Stage 2 is incomplete.**
The later C++ unsupported boundary at dispatch 102, RETARDE1/LP1 probability
`0.39933332800865173`, is retained as source evidence; Julia did not reach it.

The initial stage-two observer reused pointer-based axis identities after
pruning. That diagnostic capture is retained outside Git and is not the
published reference. A dedicated constructor-lifetime observer now allocates
a fresh monotone ID at role 4, once per construction; later callbacks reuse
that ID. The corrected source capture has **41 constructors with IDs 1:41**.
After pruning axis 2 at dispatch 35, the next constructor at dispatch 36 gets
ID 13. This changes measurement only. The source wrapper is isolated from the
Rauh producer, and its header identity is stable across build/capture/extraction.
Both profiles' build identities are recorded separately in the fixture index.

## Measurement and scope

Only the validation adapter admits the new explicit stage. Its source origin,
reference horizon and terminal horizon must all match before model construction.
Stage-one references and both historical replay modes remain available. The
ordinary Julia engine, its queue ordering and production RNG algorithms are
unchanged. Replay bounds remain **256 uniforms, 512 events, 30 seconds per C++
capture**; Julia probes also have explicit process deadlines. Diagnostic Julia
runs use `--compile=min -O0`, so their times are not production benchmarks.

A new source-only pruning projector distinguishes completed growth observations
from all completed dispatches. It preserves source event indices and never
invents a final architecture, completion record or manifest for an incomplete
capture. Native coordinates are virtual development coordinates, not physical
time units. Full topology, geometry and plant-distribution parity are not claimed.

The fixture index binds authentic FPA bytes, raw record/replay observations,
process statuses, capture manifests, contextualized sixteen-column tapes and
expectations projected solely from C++. Julia reports remain separate from the
reference. The original source tree SHA-256 is
`30459faa11d88eef06a09fb5cda7530f0b6b1a405de7f0373791e4a0983de273`.
Private sources, builds and raw diagnostic captures stay outside Git under
`archive/validation/stage2-profile-replay-2026-10-20` in the parent workspace.

## Validation

Kaimon, Julia 1.13.1, TestItemRunner 1.3.2: **3,383 assertions pass** in
**38.709 seconds**, excluding Julia startup and dependency loading. These are
the final unique assertions; the earlier 40-guard probe is not added again.
The [byte-identical driver](run-validation.jl) runs only the new test file,
including one positive replay of each historical stage-one profile, the two
stage-two outcomes, horizon/unsupported-law/budget guards and fixture integrity.
The [test log](tests.log) and [Kaimon completion](kaimon-final-result.json)
record a normal exit with no timeout. Standalone comparisons took 9.380 seconds
for Rauh and 12.829 seconds for Merisier.

All **87 offline C++ capture/extraction tooling tests pass** in **0.751 seconds**;
see the [log](cpp-offline-tests.log) and [receipt](cpp-offline-tests.json). They
include the two import orders for the isolated producers, native horizon
authentication, strict record/replay, pruning projection and lifetime identity.
They run without compiling or simulating a plant.

All **800 frozen existing files** remain byte-identical, including production
sources and earlier fixtures/evidence. Existing edits are limited to the
validation adapter, focused runner and roadmap. The [preservation receipt](preservation.json)
and [validation receipt](validation.json) identify the exact sources and
external archive. No full-package test suite or ensemble was run.

For new native captures, use `capture_stage2_profile_replay.py` for Rauh and
`capture_stage2_lifetime_profile_replay.py` for Merisier. Each provides the
existing `build`, `record` and `replay` commands; request `--stage 2 --seed 1`
and use the retained values/tape. Their respective extractors are
`extract_stage2_profile_replay.py` and `extract_stage2_pruning_profile_replay.py`.
All use new build/output directories and refuse changed pinned dependencies.
The offline checks can be rerun with:

```sh
python3 -m unittest discover -s reference/legacy/cpp -p 'test*.py' -v
```

Run the focused Julia driver only in a process started or controlled via Kaimon.
