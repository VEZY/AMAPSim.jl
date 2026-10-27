# CPU refresh and typed MTG column reads — 2026-10-27

Fresh CPU profiles on current Rauh 8 and Merisier 6 identify repeated attribute
presence/value reads as a shared hot site inside creation, dimensions and other
botanical work. The retained optimization resolves the column once and reads
presence/value through a `Column{T}` helper. Generic `get` still returns the
original value/type/alias; the numeric `attribute` path retains its conversions.
Exact/nullable paths, staged attributes, errors, widening and row relocation
retain their semantics. No cache, public API or storage representation is added.

Only MTG production source changes. AMAPSim remains `fe13265`, PSE remains
`657a2a6`. The initial profile loaded MTG `88de95a`; the new branch starts at
latest master `8e22951`, whose `src` tree is byte-identical. Its only difference
from that old head widens XLSX compatibility, and the resolved packages are
unchanged. Candidate: MTG `c8004ed`, branch `codex/typed-column-reads`.

## Profiles before and after

Julia 1.13.1/O2, one compute and one control thread, one GC thread, unchanged
authentic FPA files and seed 1. Every child starts through Kaimon and its package
paths are checked first. Each case has a separate first observation, three warm
unprofiled observations, and two profile batches. Merisier batches contain ten
fresh growth runs; Rauh batches contain one. All parsing/initialization,
explicit GC, fingerprints and stack analysis are outside the profiled region.

Selection searches all raw frames for benchmark `grow!`, so PSE work before
and after the architecture application is included. The second batch is the
primary diagnostic; it has zero compilation in both cases/arms. Before, it
contains 2,062 Merisier and 3,730 Rauh stacks; after, 2,125 and 3,777. The first
Merisier batch before includes 9.4 ms compilation and is retained for context.

| Caller-phase partition, second batch | Rauh before → after | Merisier before → after |
| --- | ---: | ---: |
| Creation/lifecycle, including descendant MTG work | 50.2% → 53.5% | 40.8% → 43.7% |
| Dimensions/angles, including descendant reads/writes | 17.4% → 15.3% | 28.6% → 25.5% |
| Other MTG access/traversal | 8.0% → 6.2% | 5.5% → 4.9% |

These are approximate, exclusive caller-context classifications of selected
growth stacks, not total process-CPU or package-exclusive costs. They cannot be
multiplied by unprofiled time. An increased relative share does not establish
an increased absolute cost. GC/control-thread stacks without the growth marker
are excluded. Direct copy/trace line rules refer to the unchanged AMAP source.

Former `_row_has_value` / `_get_value` first-project sites appear 380 times
before on Rauh and 259 times on Merisier. After, `_row_has_value` and the new
column helpers together appear 30 / 14 times; samples also move into `get`
and other callers because of inlining. This is mechanism evidence, not a
claim to recover the whole percentage difference as elapsed time. Compare
functions across shifted MTG line numbers. The full top-site and overlapping
inclusive-function tables are retained in `cpu-before.toml` and `cpu-after.toml`.

The AFTER profile runs in a new process loading actual candidate `src` files.
Profiling reloaded methods from a temporary file would defeat source-path
attribution, so it was not used. Selected-frame catalogs/counts were saved in
temporary `.jls` packs for independent analysis. Their hashes are recorded;
these packs omit nonproject frames/linfo and do not reconstruct the original
growth-marker selection. The profiling script retains that exact selection.

## Unprofiled complete-growth measurements

After the BEFORE profiles, the primary same-process experiment measures three
fresh plants per case on the baseline and three on the candidate, then two
closing baseline controls. Only selected read methods are reloaded. Separate
first passes absorb invalidation/recompilation and check continuation. All
primary CPU observations have zero compilation/recompilation. CPU is macOS
process `clock()` over all Julia threads; wall time is also retained.

| Case | CPU median before → after | Wall median before → after | Allocated bytes before → after |
| --- | ---: | ---: | ---: |
| Rauh 8 | 5.192 → 4.928 s (−5.1%) | 5.156 → 4.894 s | 2,253,425,680 → 2,255,869,424 |
| Merisier 6 | 0.300 → 0.276 s (−8.2%) | 0.297 → 0.272 s | 150,030,096 → 150,182,336 |

This is principally a work/dispatch reduction. Allocation traffic is nearly
unchanged, slightly higher by about 0.1%; it is not retained RAM or peak RSS.
Closing baseline CPU medians are 5.326 s and 0.301 s. The short, fixed-order
observations and all outliers are retained; no confidence interval is claimed.

The independent unprofiled series from the two profiling processes gives
5.040 → 5.002 s CPU on Rauh and 0.312 → 0.275 s on Merisier. Thus the Rauh
latency gain is less stable across processes than the principal block suggests;
Merisier improves more consistently. Profiled wall time is not a performance
benchmark: the second Rauh captures take 7.688 and 7.898 s, while the ten-run
Merisier captures total 4.229 and 4.430 s. Sampling overhead alters timing.
No new C++ timing or approach to native-latency parity is claimed.

The timed operation includes full architecture, native geometric bookkeeping,
MTG/PSE mutations and final runtime refresh. Mesh, rendering, light and
physiology are excluded from these timings. Normalized paired observations
preserve every numeric metric and reference identical full fingerprints once
per profile. Warm and compilation-bearing observations remain separate.

## Scientific and regression gates

All **82** complete growth observations and **10** short +0.25 continuations
match the immutable previous control: scientific attributes/topology/child
order, botanical state and ledgers, registry, semantic queue/counters and full
serialized RNG. Execution/render caches are outside this predicate.

- Complete MTG suite: **6,209** passing assertions, including **4,985** new
  historical-oracle read assertions (these counts overlap).
- Maintained AMAP architecture/native/geometry/allocation/RNG selection:
  **4,079** passing assertions.
- PSE read/metadata regression selection: **468** passing assertions.
- Two-plant native histories/expansion/abscission: **1,375** passing assertions.
- Authentic Rauh/Merisier light/carbon/growth, abundant and limited:
  **1,265** passing assertions; both PSE extensions are confirmed loaded.

New read tests cover actual value types, numeric conversion/errors, normalized
keys, missing/absent/present-nothing distinctions, mutable aliases, widening,
saved views after row swapping and deleted attributes becoming staged. Broad
local AMAP/PSE full suites are not claimed. Validation starts after all timing
and profiling has finished; independent test children can run concurrently.

## Reproduce via Kaimon

Use commits and hashes in `provenance.json`, and the unchanged manifest from
the previous [creation/dimensions lot](../creation-dimensions-2026-10-27/README.md).
Adapt only temporary paths/`OUT` and source checkout paths. In a disposable
controlled process, include `profile.jl` and call
`NextHotspotProfile.run_profiles("before")`; repeat with actual candidate
sources in a new process for `"after"`. Retain the zero-compilation batch and
check every fingerprint and continuation. No Julia process is shell-launched.

For paired timing, include `measure.jl`, establish baseline `EXPECTED` and
`CONTINUED` with `first_pass`, then include `paired_cpu.jl` and
`reload-setup.jl`. Compare the baseline/candidate definitions with excluded
first passes and a closing control. The setup expects frozen source archives
under `OUT` and the candidate checkout at the recorded path. Method reloads
belong only in disposable processes. Exact validation drivers/counts are
retained; test LOAD_PATH setup precedes importing test-only dependencies.
