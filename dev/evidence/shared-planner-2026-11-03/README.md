# Shared apical planner: ordinary default-engine qualification

The default public MTG/PSE architecture model now constructs a private
`ApicalPlan` directly in the shared scientific planner. The arena engine uses
that same result; its duplicate result class and conversion wrapper are removed.
No botanical equation, condition, sampler, RNG sequence, or evaluation order is
changed. This is ordinary Julia execution, without JuliaC or another executor.

The 28 named fields retain their actual numeric and optional types. Clock-derived
fields can be Float32 independently of the existing Float64 vigor/rhythm values.
Branch vectors keep their references. Internal merges reject unknown fields.
No compatibility API or nominal equality with the previous NamedTuple is added.

## Evidence

The original public package source at `86a3215` and this shared-core candidate
were loaded in distinct Kaimon Julia worlds, both using fixed PSE revision
`48492cb`. The old source checkout stayed physically unchanged. The observer
compares all MTG topology/ordered children/attributes, registry status/geometry,
event queue and counters, development sites, retained histories and RNG state at
every recorded boundary. Actual IDs, numeric types/bits, array element types and
shapes remain part of the comparison. Only the private `plan` container changes
from NamedTuple to record: all 28 field names, actual types and payloads remain
compared. Whole-model binary serialization is not a claimed compatibility contract.

`source-only-parity.json` records 14 cases and 59 exact full boundary records:

- Branch46 and Merisier, 1/4 plants, all/none outputs, Float64 clocks;
- an additional Float32 case, Rauh branching, explicit mortality and sympody;
- refused/refused/funded growth, and a second case where another real bud draws
  from the shared RNG before a cached retry. Within-arm plan/vector identities
  persist, cached fields/types remain equal, and retry neither redraws nor rewinds.

The eight primary cases finish with 116/461 nodes for Branch46 and 508/1,672 nodes
for Merisier. Their MTG exports are byte-identical and their read-back topology
and attributes match. The witness cases likewise compare exports. Funding cases
compare full live state and histories, not a fabricated replay.

The maintained targeted default-engine tests pass 2,650 assertions without
failures/errors, including funding, pruning/clock, architecture, mechanism and
development checks. Separate generic result-contract checks pass 26 assertions;
36 native typing and 6,144 original C++ fixture assertions are supplementary.
Some checks overlap: these counts are not a unique aggregate total.

All 48 excluded primary warmup trials (eight cases × three trials × two source
worlds) have zero construction/preparation/execution compilation and recompilation
counters. They are **not accepted performance measurements**. The separately requested clean combined-PSE benchmark is reported in
[combined-primary](combined-primary/README.md). It shows flat/slightly slower warm
runtime, not a performance win; the source-only cohort remains unmeasured.

## Reproduction and boundaries

Load the chosen AMAPSim and PSE source packages in separate Kaimon worlds, then
include `dev/qualification/default_core_qualification.jl`. `run_case` uses public
`read_parameters`, topology/build_model, ordinary `run!`/`continue!`, and
`write_plant`/`read_plant`. The optional funding driver reuses the maintained
botanical parameter fixture and public growth-demand example from the package
loaded in each world. `compare_default_core.py` checks saved complete records.
Raw records stay in temporary storage; compact hashes and source inventories are
committed here.

The measurement helper constructs fresh inputs/models for every trial and
separates FPA parsing/topology/model construction, ordinary `run!(steps=0)`
preparation, and `continue!(steps=N)` execution. Full state/history/RNG validation
and source/input guards run outside the clocks. No precompiled-input or reused
simulation advantage is credited to the candidate.

## Registered-PSE CI limitation

The earlier PR CI using registered PSE 0.15.1 reports heterogeneous ObjectId
conversion errors in PSE's environment-binding refresh, not AMAPSim containers.
That PSE version infers the target-position dictionary from the initial plant ID;
later tuple organ IDs cannot enter it. The fixed PSE `48492cb` control explicitly
uses `Dict{Tuple{Symbol,ObjectId},Int}`. These compatible integration checks are
reported separately; the primary registered-dependency CI is neither disabled
nor silently pinned to hide that upstream failure. The shared default planner
itself does not require a PSE API/version change. Serialization is now explicitly
a test dependency because an existing compilation-performance test imports it.

The earlier `native-typing-2026-11-02` evidence remains a historical experimental
arena/PSE component qualification, not proof for this shared-core change.
