# Native AMAPSim / PlantSimEngine boundary

This record qualifies an experimental, model-driven projection of native arenas
into PSE Objects. It does not replace the package runtime or coupled visualizer.

## Work and timing boundaries

Original Merisier 6 and Rauh 8 inputs, seed 1, four equal outer development steps.
All variants compute native analytic geometry after **every** outer step.
The native parameters, actual growth, final arenas, RNG, pending events and trace
are compared. No light, physiology, allocation, tessellation or display work is
included. This is a boundary benchmark; it is not another C++/Julia comparison.

- `native`: direct native execution.
- `pse`: one native architecture application, no organ application. No organ
  Objects are registered.
- `pse_internodes`: a declared Length consumer on every native physical product.
  It includes PSE object registration/removal, immutable geometry updates,
  distributed native properties, lifecycle recompilation and actual consumer
  execution. No foliar role is assigned in this deliberate dense stress case.

Every observation starts fresh. Setup and PSE scenario preparation are measured
separately. One first observation is excluded; five subsequent warm repetitions
rotate variant order. Every accepted warm runtime reports zero compilation and
recompilation. The reported allocation amounts are cumulative, not peak memory.
History retention is disabled with `outputs=:none`; property publication into
destination Status is included.

## Warm measurements

Median process CPU seconds, identical outer cadence:

| Case | Direct native | PSE, no organs | PSE, all IN before | PSE, all IN after | Final exposed IN |
| --- | ---: | ---: | ---: | ---: | ---: |
| Merisier 6 | 0.016752 | 0.016904 | 0.301704 | 0.137956 | 2,334 |
| Rauh 8 | 0.202748 | 0.205432 | 5.228264 | 1.762598 | 16,387 |

The first two columns use the after-correction observations; each raw before
report also contains its own direct native and empty-wrapper controls.
These close wrapper timings do not establish an acceleration or a precise
percentage overhead. The measured additional allocations without organ models
are 416 bytes on Merisier and 704 bytes on Rauh.

Dense cumulative allocations fall from 505.6 MB to 102.1 MB on Merisier, and
from 10.906 GB to 0.881 GB on Rauh. Dense exposure still costs substantially more
than the native plant-level envelope. Object creation/removal and general PSE
lifecycle work remain real costs; this record does not claim organ coupling
parity with direct native execution.

## Measured cause and correction

The instrumented attribution separates native growth, synchronization and
property publication from the remaining PSE runtime. It is diagnostic only;
the primary before/after reports are uninstrumented. On Rauh, the initial
remaining runtime accounts for about 4.37 s of 5.17 s.

The CPU profile locates most of that work in
`_prepare_structural_compiled_delta`: every surviving scalar input binding
searches its small source list for **each dirty object**. Pruning/growth makes
the cross product large. The PSE correction tests intersection by scanning the
smaller side: source IDs probe the dirty Set, or a smaller dirty set uses the
existing sorted source lookup. The same predicate is used for observed hard
calls. No IDs, bindings, numerical values, execution ordering or native RNG
are changed. The growing sibling-vector search is another measured cost, but
this patch does not change it or introduce a bulk registration API.

The dependency baseline is PSE `3d1e9e3f17d626ee0146c4253f201bf858cb4600`.
Candidate source and final validation identifiers are recorded alongside the
raw reports. `source-pins.json` and verified-path records identify the loaded
AMAPSim, MTG and PlantGeom sources. The native computational files are unchanged.

The correction is committed as PSE `9d0c517d` in
[PR #241](https://github.com/VirtualPlantLab/PlantSimEngine.jl/pull/241), open
for review. PSE's main checkout remains unchanged. The measured candidate
source SHA and adapter commit are in `qualification.json`.

## Accepted validation

- **1,653 adapter assertions** pass, including model-driven exposure, property
  ownership, two plants, pruning, foreign Plant instances and relative scopes.
- **1,276 PSE assertions** pass: intersection regression 402, lifecycle empty
  targets 21, distributed runtime 93, API stabilization 760. The first three
  successful file results and corrected stabilization run are recorded separately.
  The initial standalone harness omitted the standard PSE submodule imports;
  restoring them required no package or test-source change.
- All **18,721 final consumer outputs** equal the corresponding native lengths.
  Full native fingerprints match at each of four boundaries for both cases.
- The literal documentation runs (13 exposed internodes), with no unrequested
  Leaf/GU/Axis objects. RNG-word, event-field and trace-field negative controls
  each change the fingerprint, and restoration recovers the baseline.
- All task-owned Julia children are stopped. Each had a fixed 600 s ceiling;
  the final stabilization/documentation/large-value child took 175.6 s including
  startup and compilation, after the separate adapter/initial focused checks.
  The existing controller and user visualizer were preserved. The lifecycle
  ledger records every child, including failed setup/diagnostic attempts.

## Reproduction and contracts

Use a Kaimon session with the recorded pinned dependencies. Load
`benchmark/native_pse_benchmark.jl`, then call `execute_case` on the original
fixture with a **new empty** output directory. Reports include source/input
hashes and each individual observation. `benchmark/native_pse_validation.jl`
contains the literal documentation, large consumer and fingerprint-control
checks. `test/test-native-pse.jl` runs the fast adapter checks.

The fingerprint recursively encodes logical field values, including arenas,
RNG words/counters, pending events and trace. Immutable parameter tables are
pinned by input/source hashes. Raw object serialization is deliberately avoided:
an earlier diagnostic found byte differences despite field-wise equality.
Independent value comparisons and reversible negative controls qualify this
logical encoder; it is not used as a substitute for botanical C++ qualification.

Only application targets demand objects. Symbol mappings and LP product roles
are explicit, and only requested supported native fields are published. External
canonical writers retain ownership. No lamina area or physiological units are
invented. Native state is held privately once per plant and omitted from ordinary
outputs. Exact architecture/RNG checks include two plants, dynamic creation,
pruning, persistent surviving Status identity and typed IDs with equal display
text. Carbon prepare/allocate/realize semantics and mesh/light adapters remain
subsequent work on this native boundary.
