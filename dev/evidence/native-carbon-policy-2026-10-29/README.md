# Cached native/PSE carbon allocation

`FixedCarbonPolicy` moves fixed whole-organ construction accounting into typed
native callbacks. An ordinary PSE plant application prepares an immutable
policy frame once per exchange; native architecture owns the plant's bank and
publishes its scalar balance. Each realized organ no longer triggers demand,
allocation-quote and settlement calls through PSE.

The policy retains only waiting quotes. It does not retain the reference
models' complete demand/decision/allocation histories. The measured gain
includes removing their repeated copies and scans. Mass, construction cost,
allocation decisions, native results and carbon totals remain equivalent for
this fixed rule. This is not automatic compilation of arbitrary PSE models.

The existing per-organ application interface remains available. The public
package runtime and coupled visualizer retain their previous implementation.
The new [executable guide](../../native/FAST_CARBON.md) describes the explicit
gDM, gC/gDM and cumulative gC inputs and the experimental API.

## Validation

**15,218 targeted assertions pass through Kaimon**:

| Scope | Assertions |
| --- | ---: |
| New cached-policy equivalence, accounting, types and lifecycle | 1,303 |
| Previous per-organ PSE demand/allocation contract | 505 |
| Existing native/PSE projection and lifecycle | 1,653 |
| Native preparation, retries, errors, ownership and retained C++ references | 11,757 |

Fast and reference paths match full native arenas, geometry, event queues,
traces and RNG at every tested boundary, including constrained supply and
catch-up. Abundant original Rauh 8 and Merisier 6 also match direct native
growth at four boundaries. Decimal Float32/Float64 demands preserve the
reference's arithmetic order: cumulative spent is added in realization order,
and remaining carbon is total supply minus spent.

Repeated supply credits once, refused organs retain their original sampled
preparation, total pruning drops obsolete quotes, and invalid supply does not
mutate native state or the bank. Two plants with equal display strings but
different typed IDs have independent banks. Native Leaf intentions create no
PSE Leaf objects unless an application actually selects that scale; selected
objects retain their Status across steps.

Both literal fences in `FAST_CARBON.md` execute successfully: 80 organs,
0.6640000000000005 gC spent, two refusals, zero waiting intentions and four
policy/architecture revisions. Validation metadata and source hashes are
retained beside this report. No failed diagnostic log is needed to reproduce
the accepted checks.

## Matched warm measurements

The portable driver is
[`benchmark/native_carbon_policy_benchmark.jl`](../../../benchmark/native_carbon_policy_benchmark.jl).
Load it through Kaimon in the pinned test environment, then call
`NativeCarbonPolicyBenchmark.execute_case` with an input FPA, horizon, a fresh
`output_path`, and the desired number of boundaries/samples. Set
`include_reference=false` on larger trees to avoid the history-model workload.

Each sample starts fresh. Parameter parsing, package imports and benchmark
module loading are outside the clock. Native construction/scenario setup,
PSE scenario preparation and stepping are measured separately. Stepping
includes analytic geometry at every boundary and disables PSE output-history
retention. Full native state and carbon totals are checked outside the clock.
There is no mesh tessellation, light calculation or rendering in these timings.

One first observation per variant is excluded; three warm observations rotate
execution order. Every accepted warm stepping sample reports zero compilation
and recompilation. CPU time is the primary comparison; raw wall time,
allocated bytes and all setup/preparation/compilation measurements remain in
the TOML reports. First observations share a process and compilation caches;
they are not independent cold-start measurements and establish no improvement
in complete application startup latency.

On the small cases, median CPU milliseconds are:

| Case / boundaries | Same bank directly in native | Cached PSE | Per-organ PSE reference | Reference / cached |
| --- | ---: | ---: | ---: | ---: |
| Merisier 1.5 / 3 | 0.644 | 0.654 | 7.574 | 11.58 |
| branch46 1 / 4 | 0.296 | 0.302 | 2.843 | 9.41 |

The PSE envelope adds about 1.6–2.0% versus the **same resource policy** here.
The reference additionally retains its inspectable organ histories. The raw
native arm does no carbon preparation/allocation and is context rather than an
equivalent resource-accounting workload.

On original Rauh 8, 31,569 organs at four geometry boundaries take 0.220486 s
CPU through cached PSE, versus 0.221313 s with the same bank directly in the
native loop. No material PSE overhead is visible at this resolution. The raw
uncontrolled arm takes 0.157920 s; the preparation/realization controller still
adds about 40% work relative to that lane.

Allocated bytes over stepping are cumulative allocations, not retained or peak
memory. Merisier 1.5 drops from 6,011,664 bytes in the history reference to
525,088 in cached PSE (524,128 for the same native bank). Rauh 8 allocates
229,097,984 bytes through cached PSE and 229,101,280 with the native bank;
the uncontrolled reference allocates 153,745,376 bytes. The envelope adds no
material allocation cost on that larger case; the native controller remains
the source of the extra accounting/preparation allocations.

The initial Merisier 6 series showed variable wall times without GC. Its raw
three-sample report is retained, and a separate seven-warm-sample repeat checks
the same workload, with 3,048 organs and four boundaries:

| Merisier 6 repeat | Same native bank | Cached PSE | Raw uncontrolled native |
| --- | ---: | ---: | ---: |
| Median CPU ms | 18.851 | 18.799 | 12.944 |
| Median wall ms | 18.742 | 18.690 | 12.828 |
| Median allocated bytes | 19,249,072 | 19,250,288 | 12,039,456 |

This confirms no material PSE-envelope overhead on that workload. Its control
still costs about 45% relative to raw native growth. All 80 individual
observations across the original series and repeat are retained; 63 warm
stepping observations have zero compilation/recompilation. This bounded check
does not establish statistically precise percent-level speed differences.

## Provenance and remaining integration

The implementation is committed as `e0a45ad`. Julia 1.13.1 runs at O2 with one
compute thread, one interactive thread and no Revise in measurement children.
Loaded package paths, versions and hashes are recorded. PSE is pinned to
`592307c5` on [PR #241](https://github.com/VirtualPlantLab/PlantSimEngine.jl/pull/241),
whose runtime optimization is unchanged from `9d0c517d`. This work changes no
MTG or PSE package source. Frozen MTG/PlantGeom source snapshots use their
recorded upstream commits and content hashes rather than pretending to be
live Git checkouts.

Task-owned Julia processes have fixed Kaimon-controlled deadlines of at most
600 s each; the targeted Merisier repeat has a 300 s deadline. Cleanup records
also account for early corrected attempts: five stopped children, with observed
lifetimes totaling 554.73 s through confirmed cleanup. This total is Julia
child lifetime rather than the elapsed duration of the complete development
task. Existing controller/visualizer sessions are preserved.

Costs remain explicit and fixed, and supply currently comes from the PSE
environment as integrated cumulative gC. Connecting plant-specific assimilation
outputs, dynamic geometry/light and the visualizer remains subsequent work.
Retries preserve virtual times and allow catch-up; the gate does not implement
progressive expansion, maintenance, respiration or starvation mortality.
Limited carbon may change later branching-draw assignment relative to an
unlimited plant; equivalence here is fast versus reference under the **same**
limited schedule. No new C++ timing comparison is claimed for carbon accounting.
