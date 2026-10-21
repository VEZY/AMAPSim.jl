# PAR-3: Rauh LP2/LP3 zero-draw comparison

Rauh reaches stage 2 with no difference on the declared shared fields:
219 dispatches, 414 uniforms, all 308 zero-draw calls and the 773 final
physical records match. The formerly uncompared 53 LP2 and 75 LP3 shortcuts
are now checked against independent native observations in source order.

This continuation starts from `2bfa50c06bbb664d9e5989f3fc2ced7da1f1637b`.
The preceding [GU/final-state result](../par3-rauh-gu-observation-fix-2026-10-21/README.md)
retains its original 180-entry scope and 128 explicitly uncompared callbacks.
Its partial LP2/LP3 records are not retroactively upgraded to native evidence.

## Independent native reference

The native engine already prepares context at delayed Markov callsite 1262
for each LP. Only its diagnostic shortcut observer was restricted to LP1.
A separate pinned producer/header admits deterministic LP2/LP3 observations;
the native arithmetic, scheduler, stochastic-law guards and transforms remain
unchanged. No Julia simulation output participates in reference generation.

The new native record and strict replay are identical. Stage 2 still closes
219 dispatches with the same 414 uniforms. The source now records 308
zero-draw calls: 80 Cycle135 preformations, 100 LP1 categorical shortcuts,
53 LP2 shortcuts and 75 LP3 shortcuts. These counts are measured from the
capture. Removing only the 256 new LP2/LP3 shortcut/semantic records recovers
the historical raw bytes exactly. The seven-file supplemental fixture retains
insertions, manifests, process outcomes and the ordered zero-draw projection;
it does not duplicate the historical raw, FPA or tape.

The first LP2 observation is event 28 / axis 1 / time 0.68 / U60;
the first LP3 is the same event/axis/time at U72. Both observe GU 0 / cycle 0 /
test 0 / zone 0 / position 0, with query age 0 and current age 1. Their native
vectors are respectively `[0,1,0]` and `[1,0,0]`, yielding semantic families
Type1 and unbranched without a uniform. Full context and source ordinals are
retained in the authenticated fixture.

## Julia observation contract

`compare_lp23=true` explicitly enables the new lane. The historical default
retains its old reference and uncompared-callback behavior. The adapter finds
the actual LP/zone by parameter-object identity and the unique real bearer
using the production position helpers. It reads GU/cycle/test ranks, ages,
direction, position, previous semantic family and native Float32 vector/CDF
from that live call. It invokes the original Julia kernel and compares its
return and zero-uniform consumption; reference values never drive simulation.

Raw C++ state aliases are retained in the native reference. Comparison uses
their declared semantic families, with the native shortcut index and original
Julia return checked separately. Ambiguous contexts and unreviewed stochastic
requests stop before another uniform. Missing, extra, reordered or differing
zero-draw calls stop at the first mismatch alongside the existing event and
stochastic-stream checks.

## Reproduction and bounds

Use a Kaimon-controlled Julia process with the test project:

```julia
include("dev/evidence/par3-rauh-lp23-zero-replay-2026-10-21/run-micro-tests.jl")
include("dev/evidence/par3-rauh-lp23-zero-replay-2026-10-21/run-validation.jl")
```

The complete diagnostic stays outside default tests:

```julia
include("dev/evidence/par3-rauh-lp23-zero-replay-2026-10-21/replay-rauh.jl")
```

Seed 1 and the same `.25,.75,.125,.625` sequence are retained: 512 available
values, 414 contextual tape rows, 512-event ceiling. Native capture limits
remain 30 seconds per run and 180 seconds for compilation. The successful
Julia diagnostic retains a 240-second deadline and uses ordinary compilation
with `--compile=yes -O0 --inline=no`. Fast tests use `--compile=min -O0`.

The provenance review added one missing parent-serializer SHA to the new
index, leaving the capture, tools and zero-draw payloads unchanged. The first
concurrent diagnostic/test attempts were intentionally stopped before this
index-only correction and are excluded from acceptance. Diagnostic attempts
with `-O1` and `--compile=min` reached 240-second limits without a comparison
report. The combined eight-file test batch reached its 150-second limit
during a historical Merisier test. A one-second sample of a subsequent solo
`-O1` attempt found the active thread in LLVM machine scheduling; that attempt
was stopped before switching compiler settings. These incomplete attempts
are retained in the process receipts and contribute no accepted comparison
or assertion count. The accepted diagnostic and compatibility run are
sequential, with the 121 LP2/LP3 microtest assertions run separately.

The successful **timed replay call takes 42.814 seconds**, including
**24.102 seconds of Julia-reported compilation**. This excludes process
startup, module loading and preparation of the final-state callback. The
source files and inputs remain identical across compiler-mode trials.

## Accepted comparison

The report records `requested_stage_completed=true`,
`status="bounded_stage_matched"`, `stop_kind="requested_stage_reached"`
and `final_state.status="final_mtg_shared_state_matched"`, with no first
mismatch. The generic `completed=false` field retains the historical bounded
replay contract; acceptance here is completion of the requested stage.

The zero-draw stream contains 80 Cycle135 calls and 228 categorical calls
(100 LP1, 53 LP2, 75 LP3). No observed callback in this declared lane remains
uncompared. The 414 stochastic calls remain 409 residences and 5 one-trial
preformations. The final projection still matches 150 axes, 73 GUs, 73 cycles,
87 zones, 195 tests and 195 internodes on the declared shared fields.

[`rauh-report.toml`](rauh-report.toml) retains actual Julia observations and
the exact compared/omitted fields. `final-comparison-audit.json` independently
checks retained zero-draw, stochastic and physical records: 41,877 scalar
comparisons, including 1,894 times, all equal. Event fields are checked online
by the Julia observer; offline auditing verifies their 219 accepted counter
against the native reference without claiming to reinspect unretained actual
event tables. Geometry and global distributional parity remain unqualified.

## Tests and preservation

Kaimon verifies Julia 1.13.1, the test project and the actual local AMAPSim
package path. The final 121-assertion LP2/LP3 microtest file passes in
22.453 seconds; the seven-file 6,936-assertion compatibility suite passes
separately in 94.435 seconds. These are **7,057 unique Julia assertions**,
with no failures, errors or broken tests in the accepted runs. The 73 earlier
interface assertions and earlier microtest runs are subsets, not extra counts.
Synthetic ownership tests are explicitly distinguished from the genuine
unmodified-FPA/native LP2/LP3 checkpoints. No complete trajectory is added to
the default test runner.

The 150 offline native controls pass, including 14 new controls. After the
index-only provenance correction, those 14 controls pass again; they are not
counted twice. `cpp-offline-tests.json` and `cpp-provenance-recheck.json`
retain these separate outcomes. `native-retention.json` records the original
source/build recovery boundary; private source and build inventories remain
outside Git.

`validation.json`, `kaimon-runs.json`, the accepted logs and pre-launch
`source-hashes.json` retain process and source provenance. All accepted
runtime inputs remain unchanged after validation. `preservation.json` verifies
1,051 existing files remain byte-identical, with exactly four permitted
existing-file changes: the two development observers, focused runner and
roadmap. Production sources, dependencies, historical fixtures, prior evidence
and cleanup remain intact. The native reference is a separate pushed commit,
`556ffff`; Julia comparison and the updated roadmap follow separately.

Next: qualify omitted state fields and the Merisier final MTG, then extend
the deterministic horizon within explicit bounds.

Qualification remains limited to the declared shared fields at stage 2.
Geometry, raw state aliases, primary-axis birth time, C++ death/scheduling
flags, GU test interval, intrinsic cycle-ended flags and other omitted organ
attributes remain outside the comparison. A forced-stream comparison does
not establish global distributional parity or a production performance result.
