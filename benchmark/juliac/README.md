# AMAPSim dynamic registry qualification

This is the complete selected original native AMAP architecture/analytic-geometry
scenario, with its original PSE internode projection and `LengthProbe`, plus the
same `QualificationCount` harness in every arm. It is not the coupled
carbon/development/organ-growth ecosystem. No application in the selected N+3
application graph is pruned. An increment is a native developmental coordinate,
not a day.

`ObjectPrograms` admits this graph explicitly. Its runtime owns concrete plant
and internode status arrays, Symbol/tuple ObjectIds, immutable geometry values,
canonical references, sorted destination columns, lifecycle membership and typed
retained samples. Population changes are data, not tuple arity or per-object
methods. The original architecture and property-publisher kernels execute
unchanged. The adapter bridge projects their synchronization boundary onto the
registry's typed lifecycle API. Initializer/call/environment/coupled-controller
protocols are rejected by this admitted lane.

The immutable baseline is AMAPSim revision
`86a3215e4a8ec24cb568e238007612e43e9600b5`. The separately prepared
typed variant contains only the reproducible inference repairs
in `downstream_amapsim_typing.py` and its patch/complete hash manifest:

- concrete adapter identity containers and static property metadata;
- finite transient apical-plan storage, preserving all 28 values and vector
  references; unknown merge fields are rejected;
- a positional geometry callback specialization barrier;
- literal writes into already-declared state fields;
- finite optional-argument barriers forwarding once to the original Markov
  samplers, without changing their arguments or random-law order.

The variant is **not byte-identical scientific source**. Equations, conditions,
event ordering and random draws remain original. Always report original ordinary
PSE as the primary baseline, inference-typed ordinary PSE as a separate control,
and the same-precompiled-input ordinary control. The typed ordinary arm also
loads the bridge's type-specific projection-ID validation method. Do not attribute typing-repair
or build-time parameter-compilation gains entirely to the registry executor.

The original `branch46.fpa` case has no RNG draws. The additional unchanged
`native_originals/merisier.fpa` profile exercises actual stochastic execution.
`run_checks()` checks original ordinary, inference-typed ordinary and the registry
at initial state and every step, including all mutable native fields, RNG/event
queues, canonical statuses, topology, geometry and output histories. The default
matrix runs branch46 at 1/4 plants, 16 steps, all/none retention, and Merisier at
1 plant, 8 steps with retained outputs. It also checks optional-call forwarding,
plan-vector aliases and rejected unknown plan fields.

The AMAPSim fixture, bridge, checks and entry live here. They load the shared
executor and launcher from the archived PSE checkout at
[`ff8b6e5c2d5ad1388f062627aa07a159e48df4c7`](https://github.com/VirtualPlantLab/PlantSimEngine.jl/tree/ff8b6e5c2d5ad1388f062627aa07a159e48df4c7).
This pin carries the mixed ObjectId fix required by the ordinary baseline. The
qualification does not depend on AMAPSim PR #13.

Run Python 3.12 or newer from the AMAPSim checkout with the PSE checkout at that
revision. Choose a fresh destination:

```sh
python3 benchmark/juliac/prepare.py \
  --amap-root . --pse-root /absolute/path/to/pinned/PlantSimEngine \
  --destination /absolute/path/to/qualification
```

This archives the pinned original AMAPSim commit, regenerates the typed adapter
and verifies the patch byte for byte. It writes a locked host/native Project and
Manifest, source inventories and a `settings.json` with absolute paths.

Run Julia through Kaimon using Julia 1.13.1. Start a session on the generated
project for host parity. For the build and parity in one session, use an isolated
Kaimon project with JuliaC 0.3.12 and put the generated project next on
`LOAD_PATH`. Instantiate the generated project through Kaimon before loading
either scientific package. Set the four environment variables from
`settings.json` in that session:

```julia
qualification = "/absolute/path/to/qualification"
checks = "/absolute/path/to/AMAPSim/benchmark/juliac"
insert!(LOAD_PATH, 2, qualification) # Only in the separate JuliaC build session.
ENV["PSE_JULIAC_ROOT"] = "/absolute/path/to/pinned/PlantSimEngine"
ENV["PSE_AMAPSIM_PATH"] = joinpath(qualification, "original")
ENV["PSE_AMAPSIM_TYPED_PATH"] = joinpath(qualification, "typed")
ENV["PSE_AMAPSIM_PROVENANCE"] = qualification

include(joinpath(checks, "downstream_amapsim_native_checks.jl"))
const NC = DownstreamAMAPSimNativeChecks
host = NC.C.run_checks()

# In the JuliaC build session:
include(joinpath(checks, "downstream_amapsim_build.jl"))
bundle = build_amap_registry(project=qualification,
    destination=joinpath(qualification, "bundle"))
launcher = joinpath(bundle.bundle, "bin", "run-pse-program")
NC.check_native(launcher) # Deterministic smoke check.
NC.check_native(launcher; profile=:merisier, nplants=4, steps=8) # Stochastic smoke check.

include(joinpath(checks, "downstream_amapsim_relocation.jl"))
DownstreamAMAPSimRelocation.check_relocation(NC, bundle.bundle;
    evidence=joinpath(qualification, "relocation.json"))
```

For the bounded admission suite in the same Kaimon session, bind the checks
module, include the admission file and run its tests:

```julia
const DownstreamAMAPSimChecks = NC.C
include(joinpath(checks, "downstream_amapsim_admission_checks.jl"))
DownstreamAMAPSimAdmissionChecks.run_checks()
```

The bundle records its resolved project, source patch, source hashes, compiler
log and executable hash. Native checks compare binary snapshots with original
ordinary PSE. The build uses safe trimming and a generic CPU target.

`measure_native_case` reports fresh construction/preparation boundaries, JIT
execution for all controls, and AOT setup/execution separately. Timers exclude
process startup and the final snapshot encoding; the final snapshot must still
match original ordinary PSE exactly. Reproduce the seven-case matrix through
Kaimon on a quiet host, using the generated bundle and a fresh output directory:

```julia
include(joinpath(checks, "downstream_amapsim_measurements.jl"))
include(joinpath(checks, "downstream_amapsim_matrix.jl"))
DownstreamAMAPSimMatrix.run_matrix(DownstreamAMAPSimMeasurements, launcher;
    destination=joinpath(qualification, "scaling"), samples=3)
```

Large cases and timing records are retained separately. The sum of surviving objects' counters is labelled as such; the
registry additionally records actual lifetime counter invocations and removals.

The common-precompiled ordinary factory preserves original plant declaration
order when reconstructing the scene. An initial factory sorted IDs lexically;
its mismatch at population 16 was rejected by the fingerprint gate before a
measurement checkpoint. The correction changes no scientific/native kernel.
Accepted 1/4-plant checkpoints retain their original driver hashes; their graph
order and execution timing boundary are unaffected. All remaining paths were
rewarmed and validated before resuming the serialized timing matrix.

## Downstream replay

The [fresh Kaimon replay](results/amapsim_downstream_replay.json) passed 239
host assertions and 31 admission assertions. A new safe/generic JuliaC bundle
matched original ordinary PSE byte for byte for Branch46 (one plant, two steps)
and stochastic Merisier (four plants, eight steps), both with retained outputs.
The copied bundle also matched the positive-RNG snapshot with a fresh HOME,
empty external depot and cwd, and Julia and qualification environment variables
unset. Its 180 resolved dependency entries matched the prepared lock. This
replay did not collect execution timings.

## Archived measurements

The JSON receipts under `results/` are the original measurements and preserve
their original source hashes and paths. They are separate from reruns of this
downstream entry.

These are **execution-only warm medians**, three measured trials per arm after
warmup, on the same host with other team Julia jobs paused. Construction,
ordinary `run!(...; steps=0)` preparation, registry instantiation, process startup,
source verification and final snapshot I/O are outside these execution timers.
All five arms must match the original ordinary state/RNG/history, and lifetime
calls/registrations/removals are checked in a separate untimed original run.
Times are milliseconds; `none`/`all` specify retained outputs.

| Profile, plants, steps, outputs | Objects | Original ordinary | Inference-typed ordinary | Common-input ordinary | Registry JIT | Safe AOT |
|---|---:|---:|---:|---:|---:|---:|
| branch46, 1, 16, none | 48 | 3.843 | 3.837 | 3.773 | 0.368 | 0.325 |
| branch46, 4, 16, none | 189 | 15.343 | 15.462 | 15.289 | 1.308 | 1.354 |
| branch46, 16, 16, none | 753 | 90.512 | 92.267 | 82.743 | 5.821 | 5.214 |
| merisier, 1, 8, none | 735 | 81.395 | 89.301 | 81.698 | 5.110 | 4.884 |
| merisier, 4, 8, none | 2684 | 722.229 | 656.799 | 699.205 | 21.817 | 22.712 |
| merisier, 16, 2, none | 369 | 39.714 | 40.385 | 40.248 | 2.133 | 1.867 |
| merisier, 4, 8, all | 2684 | 699.987 | 689.152 | 689.670 | 20.042 | 20.529 |

Safe AOT is 11.3–34.1× faster than the original ordinary execution in this bounded
selected scenario, and 11.3–33.6× against the common-precompiled-input ordinary
control. Registry JIT is already close to AOT: these are chiefly registry and
execution-algorithm gains, not a claim that AOT alone provides those factors.
These cases do not qualify the coupled AMAP carbon/light/development ecosystem.

Setup costs are separate. Across these cases, median original construction was
9.5–30.0 ms and ordinary preparation 0.73–2.88 ms; construction includes source
hash verification, FPA parsing and native parameter compilation. The common-input
control's construction was 0.12–0.89 ms plus 0.71–2.82 ms ordinary preparation.
Registry JIT instantiation was 0.054–0.739 ms; AOT instantiation was
0.045–0.823 ms. **Do not combine these differing construction boundaries into a
complete-time speedup.** Full native authoring/preparation occurs at build time;
the safe/generic JuliaC build took 21.485 s compilation, 0.104 s linking and
1.123 s bundling. Raw phase timings and bytes/GC time are retained in the JSON
checkpoints, together with input/source hashes and exact snapshot proofs.

Merisier's 4-plant/8-step case performs 8,462 counter invocations, registers 3,224
internodes and removes 545, ending with 2,679 internodes/2,684 objects. Removed
objects' retained histories and complete native RNG/event/arena state are part
of the exact comparison. No larger-case or cross-host performance extrapolation
is implied.

A final admission review tightened authoring-only guards for this bounded lane:
filtered IN targets, additional input criteria, environments/instances/adapters,
extra initial metadata and advanced/modified native seed state are rejected.
Both original profiles still pass exact parity. The executable runtime sections
remain byte-identical to the measured commit; the final admission record stores
their hashes. The historical untimed copied-bundle check passed with fresh HOME, empty
external depot/cwd, and Julia project/load path unset, reproducing Merisier's
positive-RNG snapshot exactly. This is a same-host relocation check.
