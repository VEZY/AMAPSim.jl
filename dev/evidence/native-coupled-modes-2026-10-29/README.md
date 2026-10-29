# Reference architecture and PSE-controlled structure–function prototype

The native engine now supports two explicit workflows:

- Reference development retains the existing dispatcher, architectural rules,
  RNG and nominal analytic geometry at successive AMAPsim virtual ages.
- Coupled development lets ordinary PlantSimEngine models provide a plant rate
  and sparse axis replacements, then compute demand, allocation and realized
  expansion from separate potential dimensions. Native arenas and the event
  loop remain the architectural state and execution machinery.

The [executable guide](../../native/MODES.md) demonstrates both workflows,
local arrest/resumption, carbon accounting and a management cut. This remains
a development API; the package's default runtime and visualizer are unchanged.

## Scientific and execution contracts

Each existing axis currently has one apical developmental clock. A missing
override uses the current plant rate; an explicit override replaces it. Zero
suspends future development. Removing an override preserves accumulated lag.
New axes use the plant default, retaining their native birth phase. Local
thresholds are ordered on a common physical timeline, with event identity and
deterministic tie ordering retained. Default/uniform controls use the original
native dispatcher directly.

Natural pruning can follow development or explicitly converted physical delays.
The latter requires `pruning_seconds_per_stage`; no calendar conversion or
independent tissue lifespan is inferred. Management commands cut whole axes and
their subtrees at coupling boundaries, invalidate future events and update PSE
membership. Removed structural mass is counted once and construction carbon
is not refunded.

The coupled growth hypothesis initiates architectural organs before material
construction. Unfunded organs can therefore exist with zero realized dimensions
and mass. This is distinct from the previous whole-organ creation gate, which
remains available in reference mode and cannot be charged simultaneously.

PSE demand models receive potential dimensions with explicit native-to-cm
conversion, density and construction cost. The example solid-frustum model
requests only positive mass increments. Allocation quotes are pure and can
fund partial growth. Expansion commits mass, geometry and the cumulative bank
through the shared `realize_growth!` transaction. An alternative axial law was
tested alongside isometric expansion, using the same accounting implementation.

Potential objects/properties are registered and published before organ demand.
Actual geometry and mass are published after expansion. `OrganDemandCollector`
allows real organ-scale PSE models to feed the plant allocation batch; this
is tested with newborn organs in the same exchange and with independent plants.
Only scales selected by declared applications become PSE Objects. Feedback
controllers must explicitly consume committed/prior-step state rather than
depending on their own future development output.

## Validation

**20,887 unique targeted assertions pass through Kaimon**:

| Scope | Assertions |
| --- | ---: |
| Existing native, C++ reference, projection and carbon-policy regressions | 15,218 |
| Native local clocks, birth, natural removal and physical deadline units | 138 |
| Separate potential/realized geometry, removed mass and explicit units | 226 |
| Coupled PSE workflow, original-species prefixes, properties, cuts and model substitution | 3,048 |
| Organ-scale demand bridge and independent plant banks | 2,252 |
| Literal guide checks | 5 |

The organ bridge compares full native state/RNG, realized dimensions, mass and
ledgers against the equivalent bulk demand model in Float32/Float64, with zero,
limited and abundant carbon. The same-step newborn check protects causal
scheduling rather than merely observing potential properties after growth.
Independent banks use typed plant IDs with equal display strings and equal raw
native organ IDs. Existing Object/Status identity, removal and absence of
unrequested scales are exercised.

Natural pruning, public cuts and PSE-produced management commands preserve
resource accounting. The literal guide runs all three Julia fences: reference
age 2, coupled physical time 4 s, root pause/resume, then whole-plant removal.
It spends 0.04499234408674395 gC and records 0.0899846881734879 gDM removed with
the illustrative cost 0.5 gC/gDM. This is a computational demonstration, not
Merisier calibration.

The local scheduler audit exposed an actual unit error: native developmental
`EPSILON` had been used as a physical-second tolerance. Commit `1b148c3` fixes
eligibility to a finite deadline within one physical Float64 ULP and clamps the
accepted dispatch time to its horizon. Twenty-one focused checks cover high
local rates, zero/tiny durations and suspended infinite deadlines. The uniform
reference tolerance is unchanged. The complete local suite, sparse PSE cases,
property consumers and guide were requalified after this correction.

`accepted-validation-summary.json` consolidates accepted groups across bounded
runs without double-counting reruns. Original private marker names identify
their provenance; rejected test/setup outputs are not included. Separate
source manifests record the scoped differences. Legacy reference tests do not
exercise the corrected heterogeneous dispatcher. This is a focused validation,
not a complete package/hosted-CI run.

## Warm runtime and allocations

The portable
[`benchmark/native_coupled_modes_benchmark.jl`](../../../benchmark/native_coupled_modes_benchmark.jl)
loads an immutable native baseline extracted from Git `562569a` via
`AMAPSIM_COUPLED_BASELINE`. Setup and PSE preparation are measured separately
from stepping. Every sample starts fresh, parses outside the clock, recomputes
analytic geometry at four equal boundaries and disables PSE output history.
No mesh tessellation, light, rendering or organ Objects are included here.

First observations are excluded; three warm observations rotate execution
order. All 36 warm stepping observations report zero compilation/recompilation.
First observations share a process and compilation caches; they are not
independent end-to-end cold-start measurements. Package loading is outside
these clocks. Raw wall time, compilation, setup and allocated bytes are retained.

Median process CPU milliseconds:

| Workload | Frozen reference | Current reference | PSE identity clock | PSE demand/allocation/expansion |
| --- | ---: | ---: | ---: | ---: |
| Merisier 6 | 13.843 | 13.294 | 13.039 | 15.265 |
| Rauh 8 | 163.131 | 161.373 | 158.807 | 174.850 |

Reference and PSE identity arms match the complete native state, including RNG,
events, trace and geometry. The structure–function arm additionally performs
incremental biomass accounting and expansion; its architecture/RNG match, while
its actual dimensions follow the explicit growth law. Its runtime is about
15% / 8% above the current growth-only reference on these bounded cases, not
a measurement of an identical biological workload.

Median stepping allocations are 12.039 MB reference / 12.043 MB PSE identity /
14.120 MB structure–function on Merisier; 153.774 / 153.777 / 174.501 MB on Rauh.
These are cumulative allocation traffic, not retained or peak memory. There is
no visible reference-runtime regression or material identity-envelope cost at
this measurement resolution. Small apparent accelerations are not established
causal gains.

## Sparse local-clock workload

`execute_local_case` measures the actual heterogeneous path, rather than relying
on its uniform fast path. It selects an active axis after the first exchange,
arrests it for the second, slows it to half rate for the third, then restores
the default. The selected axes are native slots 10 (Merisier) and 13 (Rauh).
Direct native and PSE variants apply the exact same controls.

| Workload | Direct local clocks | Same controls through PSE | Allocated bytes, direct / PSE |
| --- | ---: | ---: | ---: |
| Merisier 6 | 14.866 ms | 15.013 ms | 14,259,744 / 14,262,816 |
| Rauh 8 | 164.189 ms | 156.841 ms | 150,903,808 / 150,906,304 |

Full native and clock fingerprints match, including pending events and RNG.
Three warm observations per arm bound the claim: no material PSE envelope
overhead is detected; they do not prove a percentage acceleration. Sparse
stressed runs are not compared with unstressed C++ as equivalent work. The
large structure–function timing uses the identity clock; the combined local
stress/structure–function behavior is covered on short original-species cases.
Dense organ-model performance and long-run memory retention remain unqualified.

All 48 first/warm observations are retained in four raw TOML reports.

## Provenance, cleanup and limits

Implementation commits are `ce28642` (native foundation), `1abfee5` (PSE
composition and organ bridge), and `1b148c3` (physical tolerance correction).
Julia 1.13.1/O2, one compute thread, one interactive thread and no Revise were
verified. Source pins identify PSE `592307c5`, frozen MTG/PlantGeom content and
the independent baseline. No PSE/MTG package modification was needed.
`final-source-sha256.json` records the final implementation, tests, guide and
portable benchmark. Nonexecuted cross-links changed after measurement; the
literal guide and all Julia sources remained identical.

Every task-owned Julia child is stopped. `cleanup.json` consolidates the eight
stop proofs, controller result and full lifetime ledger. Each child had a fixed
ceiling of 600 s. Observed lifetimes total 1,338.71 s, including corrected
setup/test attempts and an explicitly recorded 270 s idle preparation process;
this is not an aggregate-600-second claim. The existing controller and user
visualizer were preserved.

The prototype controls existing axes' apical clocks, not separate dormant
axillary meristems. First-GU bearer clipping is forecast at initialization and
retained in the child's coordinate; continuous parent/child co-ending after
later differential rate changes is not implemented. Native initial-dormancy
and mechanism coverage guards remain. The example does not infer leaf area,
expansion kinetics, organ lifespan, maintenance or respiration. The default
package runtime, interactive visualizer and full light/assimilation integration
remain subsequent adoption work.
