# PSE organ Status assembly — 2026-10-27

The retained change is a small private function barrier in PSE PR #231.
The runtime field-name tuple is carried by `Val` into a method that performs
the existing `Ref.(values)` and `NamedTuple` construction. This avoids repeatedly
constructing the partially specified `Status{names}` UnionAll type. The public
Status representation and constructors, attribute merge sequence, callback
order, node ownership, reference wrapping and scientific value aliases are
unchanged. No schema cache, generated constructor or MTG change is retained.

## Complete architecture measurements

Julia 1.13.1, `-O2`, one default and one interactive thread, one GC thread,
same machine and unchanged FPA inputs/seed 1. PSE before is PR #231 at
`ce2b92a9126b3c20e59137a0a152c70269e546dd`, candidate at `f408287`; MTG is fixed at
`88de95af41ff2a371fb63bf31495ec99e2714c49`; AMAPSim is `29ab292`.
The retained candidate changes only the final assembly call described above.

The primary comparison reloads that private method in one disposable Kaimon
process: baseline block followed by candidate block, each with one excluded
compilation/recompilation pass and three warm passes. Each pass parses and
initializes a fresh plant; parsing, initialization, hashing and explicit GC
are outside the reported growth time. GC occurring during growth is included.
No geometry mesh, rendering, light or physiology is timed. Native dimension
and frame bookkeeping performed by architecture remains included.

| Case | Warm median before → after | All warm times before → after (s) | Allocated bytes, median before → after |
| --- | --- | --- | --- |
| Rauh 8 | 6.416 → 6.155 s | 6.416 / 6.463 / 5.958 → 6.226 / 6.155 / 6.141 | 2,545,973,456 → 2,523,926,512 (−0.87%) |
| Merisier 6 | 0.304 → 0.332 s | 0.304 / 0.346 / 0.300 → 0.332 / 0.312 / 0.341 | 165,911,120 → 164,513,888 (−0.84%) |

Every warm sample has zero recorded compilation and recompilation. The fixed
ordering, three samples and overlapping time ranges do **not** establish a
whole-simulation latency improvement. In particular, the Merisier median
increases in the primary block comparison. An independent fresh candidate
session gives 0.304 s for Merisier and 6.153 s for Rauh; this illustrates the
timing variation rather than cancelling the primary observation.

Compilation is reported separately in the raw TOML files. The fresh candidate
first growth takes 9.073 s for Merisier, including 8.684 s compilation, then
9.395 s for Rauh, including 2.963 s compilation. This is first growth after
package loading, not end-to-end Julia startup. The primary reloaded-method
first passes measure recompilation and are not cold-start estimates.

The change saves about 22 MB on Rauh and 1.4 MB on Merisier. These are cumulative
allocation traffic, not retained memory or peak RSS. The C++ latency objective
has **not** been reached. For context only, the preceding evidence lot measured
native C++ Rauh 8 at 0.338 s and Merisier 6 at 0.0083 s. Those are not new runs
and the native RNG/product counts differ, especially for Merisier; see the
[previous protocol](../organ-creation-2026-10-27/README.md).

## Mechanism measurement

`type-application.toml` measures an escaping runtime name carrier 3,000 times:
528,000 bytes for `Status{names}` versus 144,000 for `Val(names)`, a difference
of 128 bytes per operation. Both dynamic outputs can allocate in this probe;
the new path is not claimed allocation-free.

`assembly-production-micro.toml` compares the former assembly against the
actual production `_organ_status`, from three warm batches of 3,000 escaping
statuses, reproduced by `assembly-micro.jl`. The fixtures have
8/36/64 scalar attributes plus a mutable payload, a scientific Ref and the
node. They check equal names and values. The byte difference is approximately
128 bytes per status; micro timings are not whole-simulation speedups.

## Semantic gates and reproduction

The complete runs compare exact fingerprints of topology and child order,
scientific attributes, runtime/bud/branch/site state, event ledger, registry,
the full serialized RNG state, semantic queue records and counters. Each
excluded first pass also continues the plant by 0.25 and compares against the
same baseline continuation. All recorded comparisons pass. This does not
claim equality of private engine caches or scheduler heap layout.

`measure.jl` uses the maintained architecture profiling driver. Run
`paired-assembly.jl` through **Kaimon in a disposable session** with the recorded
AMAP/PSE/MTG revisions and dependencies. It reloads the baseline assembly
method, then the candidate, and restores the candidate in `finally`. Set
`AMAPSIM_STATUS_EVIDENCE_OUT` to an empty output directory if desired. On a
fresh process its excluded first pass includes more compilation than the
already-loaded primary comparison. Use `type-probe.jl` after defining `OUT`
and loading TOML/PSE to repeat the small type-allocation probe.

The environment snapshot records the dependency selections. Local absolute
checkout paths must be adapted for reproduction. Raw warm and first-pass
observations are retained without dropping outliers.

Local Kaimon gates: **7,222** assertions for PSE Status, assembly, creation,
object API/IDs, initial status and lifecycle; **6,662** for the final strengthened
organ-assembly test file, including direct helper tests (overlaps the previous
gate); **3,698** maintained AMAP architecture, creation, ownership, allocation
and RNG assertions. There are zero failures or errors. The production code
is unchanged between those PSE gates. The complete local PSE/AMAP suites were
not repeated. The final Kaimon process has a 1,800 s lifetime guard; the
observed PSE gate took 6m32s, its strengthened-file rerun 14.8s, and AMAP gate
2m52s including setup. Package paths were checked through Kaimon first.

Validation drivers assume `ROOT` and `OUT` from `measure.jl`; run
`retained-tests.jl` before `final-assembly-tests.jl`, then
`amap-validation.jl` and `native-history-driver.jl`. Test environments are
added to `LOAD_PATH` by the drivers; all Julia starts/execution use Kaimon.

The two-plant light/physiology/expansion/abscission native-history gate also
passes **1,375** assertions in 1m48s including setup. The PlantGeom and
ArchimedLight PSE extensions are explicitly confirmed loaded. Retention modes
agree, separate carbon balances hold, and the tested RNG contracts pass.
This is the synthetic native-history gate, not a new full-FPA coupled campaign.

After static review, continuation checks were repeated with `invokelatest` for
both growth and continuation, explicitly using the latest method after each
reload. `continuation_baseline-measurements.toml` and
`continuation_retained-measurements.toml` contain those additional first-pass
records; all baseline fingerprints and +0.25 continuation controls agree.
These passes are semantic checks and are not added to the warm timing sample.

`control-fingerprints.toml` exports the main and continuation reference hashes.
The final production-assembly microprobe has zero recorded compilation in all
18 timed batches. Median times for 3,000 assemblies are 5.21 → 3.77 ms,
13.36 → 10.55 ms and 22.79 → 19.23 ms at widths 8/36/64 respectively. This local
improvement (about 16–28%) is not visible as a robust gain on the complete
simulations; Dict overlays, dynamic attribute reads and other creation costs
remain present.
