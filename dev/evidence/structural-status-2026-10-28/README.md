# Structural PSE status rows — rejected experiment, 2026-10-28

**Decision: reject this implementation.** Independent typed rows reduced
escaping constructor allocations, but failed the predeclared 20% complete-path
CPU improvement criterion on both plants. Complete execution, including ordinary
final status reads, was slower than the opening and closing references.

The unpublished PSE experiment branch/worktree, AMAPSim activation copy, new
tests and temporary Julia drivers have been removed. No prototype code or new
upstream PR is retained. AMAPSim/PSE production source is unchanged. This record
contains measurements and the rejection decision, rather than an implemented
feature or a runnable copy of the discarded experiment.

## What was tested

The prototype retained PSE's existing `Status` interface. A private typed record
owned its scalar values independently of MTG; immutable field-reference views
replaced separate heap-allocated `RefValue` cells. Mutable scientific payloads
kept their shallow aliases. A generated constructor resolved field types during
specialization after the first constructor proved allocation-heavy.

An opt-in birth path reused an adapter-local, bounded schema recipe to avoid
rebuilding the attribute dictionary after the first matching layout. It retained
actual MTG keys, historical Status key order, object IDs, registry visibility
and per-birth lifecycle order. Unknown selectors, active/bound scales, custom
accessors, conversions and unsupported attributes used the ordinary path.

Only Phytomer, GrowthUnit, Zone, GrowthCycle and AnnualShoot births requested
rows. Actual row-backed final statuses were **4,483 / 7,667 for Merisier 6** and
**44,871 / 81,613 for Rauh 8**. Plant and physical-organ/model statuses retained
their ordinary storage. The prototype assumed a static application graph;
later model additions and broader RefVector compatibility were not generalized.
Saved row views retain their entire row, another lifetime tradeoff to assess in
any future design.

## Results

The escaping constructor probe keeps 1,000 independent mixed five-field
statuses alive beyond the clock. The final constructor preserves values,
conversions, reference identity and mutable aliases:

| Constructor | Median allocated bytes | Median allocation count |
| --- | ---: | ---: |
| Ordinary cells | 161,920 | 7,022 |
| Typed row and reference views | 128,272 | 3,004 |

All warm constructor observations have zero compilation/recompilation. The
original constructor failed this gate at 5/16/32 fields; moving runtime type
construction into specialization corrected the micro result. The final probe is
in [constructor-replay.toml](constructor-replay.toml). This isolated reduction
did not translate into a complete-path benefit.

The main clock includes growth, final PSE refresh, public `model_objects` and
`model_status` access for every live object, and retained `NamedTuple` outputs.
No work is deferred to an untimed status-materialization step. Parsing, setup,
explicit GC and equality hashing are outside clocks; automatic GC is included.
Light, physiology, mesh reconstruction/export and display are excluded. This
scope includes more output access than the earlier bulk-write growth clock.

Each arm/profile has one excluded first observation and three fresh-state warm
observations. CPU is macOS process `clock()`; all reported warm observations
have zero compilation/recompilation.

| Case | Opening reference CPU s | Candidate CPU s | Closing reference CPU s | Opening → candidate total allocated MB |
| --- | ---: | ---: | ---: | ---: |
| Merisier 6 | 0.288024 | 0.340961 | 0.278635 | 167.903 → 170.184 |
| Rauh 8 | 5.627843 | 5.831388 | 5.259206 | 2,484.778 → 2,476.091 |

Candidate CPU is **18.4–22.4% higher for Merisier** and **3.6–10.9% higher for
Rauh**, relative to the two reference medians. Total allocated bytes change
**+1.36% / −0.35%** against the opening reference. Concurrent CI jobs, the
Kaimon server and host memory pressure were preserved; these short observations
are not precise causal regression factors or confidence intervals. They supply
no evidence meeting the required complete-path gain.

Final ordinary access is particularly unfavorable: candidate allocated bytes
increase from **17.48 to 27.42 MB for Merisier** and **228.70 to 322.92 MB for
Rauh**. Opening-reference/candidate/closing wall medians for this phase are
0.0110/0.0513/0.0108 s and 0.1765/0.6300/0.4848 s. The closing Rauh drift makes
an exact access-speed factor inappropriate. The phase data establish that
constructor savings alone are insufficient; no allocation profile isolates a
particular accessor instruction as the cause.

Individual first/warm timings, compilation, phases and fingerprints:
[opening](baseline-primary-measurements.toml),
[candidate](candidate-v2-final-primary-measurements.toml),
[closing](closing-baseline-primary-measurements.toml),
[compact comparison](summary.json).

## Validation and budget

- **117 focused assertions pass**: existing Status behavior, independent row
  values/references, conversion errors, aliases, deepcopy, births, defaults,
  key order and conservative active/binding fallbacks. Another 32 escaping
  semantic assertions pass; partial failed gate counts are not added.
- **24 complete growth runs and six 0.25 continuations** match the maintained
  scientific topology/child order/attributes, botanical state, registry,
  semantic event queue and full serialized RNG controls. They also match the
  prior controls under the newly merged PSE revision.
- The eight candidate final non-Plant status payloads and two continuations
  match the corresponding closing-reference payload hashes exactly, including
  object order/IDs/scales, field order, concrete value types and canonical
  values. The `node` field is compared by verified MTG node ID. Plant status is
  covered by the maintained runtime/RNG fingerprint. These checks prevent
  structural fields being omitted or silently changed by the new storage.
- Full package suites, extended histories, coupled physiology/light and
  visual validation were not run for this rejected implementation.

All Julia execution used Kaimon, Julia 1.13.1/O2, one compute thread, one
interactive thread and one GC thread, without Revise. The conservative sum of
owned child lifetimes through confirmed cleanup is **917.29 / 1,800 s**,
without deadline renewal. All seven owned children are stopped; guards and logs
are closed. The controller, user viewer and unrelated jobs were preserved.
See [verification](verification.json), [budget](budget-ledger.json) and
[stop proof](owned-stop-proof.json).

Baseline source pins: AMAPSim `29e18b4`, PSE `9a626cef` (including merged
#233–235), MTG `69a5103`, PlantGeom `e0c8d78`. Input FPA files and seed 1 are
unchanged. [Provenance](provenance.json) records source/report hashes and cleanup.

The result rejects this ABI-compatible implementation, not every possible
row-native status design. Removing per-field heap cells while retaining generic
Status construction, access, registry and lifecycle work did not produce the
required overall improvement. No new C++ timing or performance-parity claim is
made.
