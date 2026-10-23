# PERF-3: persistent geometry view, short performance gate

Reusing the private temporary view passes this small Rauh/Merisier gate with
exact results and lower measured time/bytes. At horizon 2.25, complete geometry
plus mesh costs **5.65% less on Rauh and 7.35% less on Merisier** in paired median
changes. Both warm observations improve for each profile. With only two warm
transitions per profile, these are initial measurements, not statistical
performance validation. The prototype remains a benchmark experiment.

## What the prototype reuses

The [prototype](../../../benchmark/persistent_geometry_view.jl) owns a `Buffer`
containing a private MTG root and reusable internode nodes/attribute rows. Each
frame clears attributes, edges and traversal caches, copies current source
attributes, rebuilds parent/child relationships and runs ordinary geometry
reconstruction. It preserves every per-organ rule, hook, prototype call and RNG
draw. Geometry objects, frame calculations and merged meshes are recomputed.
The earlier frame/materialization caches are disabled.

`install!(helpers)` derives two renamed functions from the exact production
syntax and fails if its five expected rewrites change. It installs experimental
bindings without replacing public production methods. This is not integrated
into `GrowthSession` or another public API. The experiment supports default
`:Internode` geometry only, uses private MultiScaleTreeGraph mutation helpers,
and requires the pinned environment. Custom organ prototypes are rejected.

## Paired protocol and exactness

Rauh runs first; its strict gate passes before Merisier is launched. Each profile
uses only frozen states **2.0 → 2.25**, one priming transition and two warm paired
transitions. Every transition starts with a fresh buffer. Full/persistent order
alternates. Each path receives fresh detached source copies at both horizons;
the persistent buffer survives between those two frames. Biology is not rerun.
Architecture seed is 1; each geometry frame receives fresh `Xoshiro(0)`, eight
tube sides and uncapped ends.

Exact checks run outside the timers after each frame, before advancing, and stop
at the first difference. All persisted attributes, geometry objects/tables,
per-owner world meshes, actual merged vertices/faces/ordered owner IDs and
**full serialized geometry RNG bytes** match. Frozen source attributes/parameters
remain unchanged. Architecture RNG bytes are verified frozen provenance; this
gate does not provide a fresh live-biological simulation test.

The [Rauh](runs/rauh/gate.toml) and [Merisier](runs/merisier/gate.toml) reports cover
**12 exact frame pairs**, **48 warm phase records** and **8 warm constructor
records** with zero compile/recompile counters. The [offline audit](audits/audit.json)
passes **1,855 checks**, including raw RNG byte/hash bindings, repeatability,
input/source pins, constructor accounting and independently recomputed gates.
Each child protects 159 source/input files; before/after hashes and current bytes
agree. External guards additionally preserve project/test source receipts.

## Time and allocation measurements

Geometry timers include buffer reset/synchronization, attribute copies, topology
rebuilding and all normal reconstruction. Ordinary merged materialization runs
on both paths. Fresh source copying and exact diagnostics are excluded equally.
The startup-inclusive cost is the sum of nonoverlapping constructor and both
measured frame totals; it is not wall time spanning diagnostics. Buffer creation
costs 0.012 / 0.009 ms in the warm Rauh/Merisier observations and remains charged.

Milliseconds below are pooled medians of two warm observations. Percentages are
medians of individual paired changes; ratios of pooled medians can differ.
Negative percentages reduce cost. The [full summary](audits/summary.md) retains
geometry/materialization phases, allocation counts and each paired gate ratio.

| Profile / scope | Full → persistent median ms | Paired time change | Paired allocated-byte change |
| --- | ---: | ---: | ---: |
| Rauh / Target 2.25 geometry + mesh | 34.062 → 32.114 | -5.65% | -3.53% |
| Rauh / Constructor + both frames | 44.549 → 42.144 | -5.37% | -3.29% |
| Merisier / Target 2.25 geometry + mesh | 8.966 → 8.307 | -7.35% | -3.64% |
| Merisier / Constructor + both frames | 11.536 → 10.788 | -6.48% | -3.42% |

The strict gate requires lower target time/bytes and lower startup-inclusive
time/bytes in **both** warm transitions. Both profiles pass. Target geometry alone
changes by -6.02% time / -4.38% bytes on Rauh and -7.43% / -4.50% on Merisier.
Ordinary materialization has identical bytes on both paths; its timing variation
does not demonstrate an algorithmic change. Different processes/compilation/GC
histories prevent comparing these percentages causally with earlier prototypes.

## Retained storage and process boundaries

Across all six transitions, detached source-node weak references collect while
the populated private buffer remains alive. Counts per transition are 4,234
for Rauh and 905 for Merisier. The buffer intentionally retains its node pool
after `empty!`; this is reusable storage rather than released memory.

| Profile | Peak pooled internodes | Populated reachable bytes | After `empty!` bytes |
| --- | ---: | ---: | ---: |
| Rauh | 628 | 869,008 | 605,919 |
| Merisier | 161 | 268,755 | 199,114 |

Sizes are `Base.summarysize`, not allocation totals, RSS or VRAM. This two-frame
test does not establish long-term capacity bounds or pruning/reparenting safety.

Both children start through Kaimon session `35d42da5` and exit normally, without
timeout or signal. Rauh uses **83.335 / 120 s**, Merisier **70.375 / 100 s**;
cumulative runtime is **153.710 / 240 s**, with zero failed attempts. Runs are
sequential, ordinary O2 with inlining, one Julia/GC/BLAS thread, Julia 1.13.1 on
Apple M3 Max. Imports, helper/prototype loading, installation and priming/compiler
counters are recorded separately; warm compiler time is zero, never subtracted.

Both [process logs](runs/rauh/process.log) ([Merisier](runs/merisier/process.log))
record a world-age warning when `install!` obtains its new function binding via
`getfield`. Scientific calls use `Base.invokelatest`. These measurements use
isolated non-Revise children pinned to Julia 1.13.1. Loading this experimental
prototype under Revise or future Julia versions is not qualified.

## Reproduction and remaining scope

[Drivers](drivers/), [provenance](provenance.json), raw receipts and the
[environment provenance](audits/environment-provenance.json) bind the artifacts.
The [environment files](environment/) are copied verbatim from the active
`examples/interactive_growth` environment, not relocated: their relative source
paths are meaningful at the original location. Registered PlantGeom is 0.20.0,
tree `b0530e2c65a9d04df263417f89a23627fc34259a`; dependency versions do not change.
Rebase paths deliberately before replaying elsewhere, through Kaimon.

The frozen binary remains outside Git in the archive path recorded in each gate;
it is not copied into this evidence folder. Binary SHA256:
`37a99ca55f44ce4f0918fa89785d81a6de4922ad8eeee7b05a8536d8f6db4667`.
Preparation metadata SHA256:
`b2b8ef941cf84ebd65d1be4aaf809ea8169867a7e490fe061cf52c121f7acfca`.
Rendering/FPS, broader horizons, repeated growth cycles, custom organs and public
API/lifecycle integration remain unvalidated. The next step is a small lifecycle
qualification, including pruning/reparenting and explicit storage limits, before
considering integration.
