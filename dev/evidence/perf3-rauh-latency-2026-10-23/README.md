# PERF-3: Rauh allocation peak at horizon 2.25

The targeted Rauh transition from **2 to 2.25** allocates **19.0% fewer bytes**
after six existing scalar type contracts are made explicit at geometry-call
boundaries. Five fresh warm samples give a median of **145.133 ms**, compared
with **171.988 ms** before the change (−15.6%). Exact source/parameter/runtime
state and full architecture RNG checks pass at both ends of every retained
candidate sample. This is a bounded target comparison; later rendering and
Merisier performance are outside its scope.

The final O2 measurement child completes normally in **163.250 s**. Focused
functional tests pass all 857 assertions. The full artifact audit passes
6,838 checks, including source integrity and the 768.265 s cumulative budget
under the revised 900 s ceiling.

## Change and measured mechanism

Only `src/models/architecture_development.jl` changes in production. It adds
six assertions on values the existing helpers already return: `Float64` ages
and `Int` ranks. These make their types visible after heterogeneous MTG
attribute access and dynamic dispatch, before calls involving the large
parameter object. There is no conversion, arithmetic change, RNG call,
event-order change, cache, public signature change or altered parameter
representation. The [static review](mechanism-review-addendum.md) traces each
assertion to the existing helper implementation.

A first experiment added `@inline` to the parameter-group accessor. It did
**not** reduce the target allocation volume: both its median bytes and
allocation count equal the original. That experiment was discarded and the
accessor was restored. Its completed fresh allocation sample instead exposed
22 whole `AMAPSimParameters` objects, each 10,848 bytes, including geometry-call
boundaries in axis dimension updates and lateral insertion angles. These are
238,656 observed sampled bytes out of 576,600, at sampling probability 0.002.
They identify substantial whole-parameter boxing in that experiment; sampled
bytes are not exact original byte attribution. The retained six-assertion
patch reduces measured total allocation volume without changing those objects'
scientific content.

## Warm target measurements

Each revision contributes five fresh warm plants, seed 1, ordinary O2 inlining,
one Julia thread and one BLAS thread. Timers cover only the same
`Base.invokelatest` boundaries around `advance_to!(simulation, 2.25)`.
Fresh initialization, the incremental prefix to 2.0, explicit GC, diagnostics,
profiling and report writes are outside the target timer.

| Metric | Original | Retained candidate | Median change |
| --- | ---: | ---: | ---: |
| Simulation median | 171.988 ms | 145.133 ms | −15.6% |
| Observed simulation range | 167.265–174.827 ms | 135.992–150.804 ms | descriptive |
| Allocation volume | 321,244,128 B (306.362 MiB) | 260,220,176 B (248.165 MiB) | −19.0% |
| Allocation events | 1,313,092 | 1,302,223 | −0.83% |
| GC median inside target timer | 25.251 ms | 21.698 ms | −14.1% |
| Warm compilation / recompilation | 0 / 0 s | 0 / 0 s | unchanged |

The target saves **61,023,952 bytes (58.197 MiB)** per median transition.
Allocation volume measures temporary allocations, not retained memory, RSS or
GPU memory. Five samples in one process per selected revision are descriptive;
they do not establish portable latency guarantees or independent process-level
replication.

## Compilation remains separate

| First-use scope | Elapsed | Reported compilation |
| --- | ---: | ---: |
| Original target transition 2→2.25 | 27.792 s | 27.588 s |
| Candidate target transition 2→2.25 | 28.018 s | 27.824 s |
| Candidate fresh initialization plus prefix 0→2 | 100.207 s | 99.941 s |

Candidate package loading takes 3.048 s and harness inclusion 0.466 s; these
are outside the target rows. No compilation improvement is claimed. The
candidate's prefix scope includes initialization and all prefix advances; it
must not be compared directly with the original initialization-only 23.375 s
measurement. The original initialization plus disjoint timed prefix advances
sum to 108.757 s (108.614 s reported compilation), with different surrounding
diagnostics and GC scopes. All retained warm target compilation and
recompilation counters are exactly zero.

## Exact-state checks and protocol limits

The original measurement block contains 13 priming checkpoints on
`0:0.25:3`, plus five warm trajectories of 13 checkpoints. Full exact records
are retained at all 13 priming horizons and at 2.0, 2.25 and 2.5 in each warm
trajectory: **28 actual exact records**, with the remaining warm rows explicitly
marked `timed_only`. The original child later stops before its allocation
sampler; its raw failed status is preserved. Its completed rows are qualified
using post-exit unchanged-source guards captured before any edit: 160 internal
and 287 external protected paths. No original allocation profile is invented.

The final driver recreates the same incremental `0:0.25:2` prefix for one
priming sample and five fresh warm samples. Every sample compares the full
record at 2.0 and 2.25 against the original record and historical references:
all source attributes, parameter digest, canonical private runtime and per-field
digests, node count, PlantSimEngine step and complete serialized architecture
RNG. The target's initial and final scientific state and RNG are exact. The
final report protects 162 source/input paths and confirms they are unchanged
during the successful run. The [independent artifact audit](audit.json) passes **6,838 checks**,
including all process receipts, cumulative budget and focused-test qualification.

Both selected protocols call full GC after fresh initialization and perform
the full 2.0 state check immediately before the target. The narrowed candidate
omits prefix-step timing/report writes, later horizons and full-grid priming;
that changes heap history and possible GC scheduling. Target bytes are direct
counters; elapsed/GC changes remain descriptive observations under this stated
asymmetry. This is **Rauh 2→2.25 qualification**, not a fresh complete 13-horizon
run, Merisier comparison, C++ replay campaign, rendering/geometry benchmark or
full package-suite result. The previous 78-frame pipeline validation remains
historical evidence on the preceding source.

## Kaimon process budget and unsuccessful attempts

All Julia children are started and controlled by the Kaimon parent, with an
external deadline. The initially chosen 600 s cumulative budget was raised to
a bounded **900 s ceiling**, announced before launching the successful retry.
Every attempt remains counted, including discarded and interrupted work.

| Child | Outcome | Final process elapsed |
| --- | --- | ---: |
| `before` | Complete measurement block; soft stop before trailing allocation profiling, exit 1, no signal/timeout | 218.916 s |
| `after` | Accessor hint measured successfully but discarded: no allocation benefit | 207.576 s |
| `final` | Six-assertion patch; 153 s child cap reached during first-use work, signal 9; no completed target sample | 151.077 s |
| `final2` | Same production patch and narrow driver, O2; successful normal exit | 163.250 s |
| `focused` | Five unchanged focused test files; 857 assertions pass; normal exit | 27.447 s |
| **Total** | **All five children terminated, including unsuccessful attempts** | **768.265 / 900 s** |

The focused run terminates normally within its 140 s external cap. Its actual
coverage includes
parameter parsing/interpolation, branching/geometry kernels, bud-copy/RNG and
rollback behavior, and axis-owned traversal. It must not be labeled as the
full package suite.

## Preserved artifacts and offline audit

The production patch is committed as `fe62ed0`, based on `dc66af9`.
[Measurement tables](summary.md), [budget receipts](budget.json) and the
[287-file source comparison](source-comparison.json) retain the exact scope.
Project/Manifest files are byte-identical to the preceding pipeline evidence;
[environment reuse](environment-reuse.json) records their existing snapshots.
The 18 MiB sampled stack CSV is preserved losslessly as
`after/allocation-samples.csv.gz`. The original stopped measurement driver and
the interrupted narrow driver are retained under their respective run folders.
The latter is reconstructed exactly against its saved SHA256, before the added
progress printing used by `final2`.

The auditor binds the original absolute archive layout as well as the model
sources. Its offline check can be repeated without Julia against those original
inputs; the hash manifest separately binds the copies retained here:

```sh
rauh_archive=/Users/rvezy/Documents/dev/AMAPSim/archive/validation/perf3-rauh-latency-2026-10-23
python3 audit-measurements.py \
  --before "$rauh_archive/before/measurements.toml" \
  --after "$rauh_archive/final2/measurements.toml" \
  --diagnostic-run "$rauh_archive/after/measurements.toml" \
  --focused-run "$rauh_archive/focused/focused.toml" \
  --allow-before-profiling-budget-stop \
  --budget-root "$rauh_archive" --initial-budget-seconds 600 --budget-seconds 900 \
  --expected-changed-source /Users/rvezy/Documents/dev/AMAPSim/AMAPSim.jl/src/models/architecture_development.jl \
  --output audit-recheck.json
```

The saved live audit additionally used `--verify-current`. The retrospective
command preserves the original receipt and omits that flag so later checkout
changes do not masquerade as corruption of historical evidence. Some reference
checks still require the original frozen metadata and historical pipeline
receipt at their recorded local paths. These Python tools inspect saved data;
Julia simulations and functional tests run through Kaimon only. Launcher,
driver and explicit compilation/project flags are preserved in `drivers/` and
the launch/termination receipts. A new Julia run needs its own bounded budget.
