# Native light–carbon–growth qualification — 29 October 2026

The experimental native architecture engine now receives carbon from real
ArchimedLight and PlantBiophysics applications in PlantSimEngine. The default
package runtime and interactive viewer are unchanged. No dependency package
was modified for this milestone.

Implementation: `73d21bd` adds signed-loss settlement; `bc1e804` adds the
physiological composition. The maintained [example](../../../examples/ecophysiology/native_growth.jl),
[guide](../../native/PHYSIOLOGY.md) and
[benchmark](../../../benchmark/native_physiology_benchmark.jl) describe the path.
Executable candidate hashes are recorded independently of documentation commits.

## Accepted scope

The interval order is opening realized geometry → ArchimedLight → ordinary
Leaf FvCB/Medlyn → signed plant carbon supply → native development and potential
dimensions → construction demand/allocation → realized expansion. New organs
first photosynthesize in the following interval. Stems shade the scene without
requiring stem PSE Objects. Complete typed plant IDs and native organ slots
identify radiative owners and independent carbon banks.

Atmospheric leaf temperature, surface CO₂ and VPD are imposed. This is not
Monteith energy balance. The diamond lamina conversion, native-unit conversion,
solid-frustum biomass demand, density and construction cost are explicit
demonstration hypotheses, not calibrated species traits. The reference native
mode remains available independently.

Positive and negative **net** leaf exchanges are accumulated separately. The
shared ledger pays negative exchange before new construction and preserves
initial reserve + positive exchange = remaining reserve + construction + paid
negative exchange. It rejects unpayable losses rather than inventing debt or
remobilization. These totals are not gross photosynthesis or total respiration.

## Kaimon validation

**7,848 targeted assertions passed, with no failures or errors.**

| Accepted group | Assertions |
| --- | ---: |
| Signed-loss settlement, Float32/64 | 80 |
| Existing organ growth | 226 |
| Existing coupled modes | 3,048 |
| Existing organ-demand bridge | 2,252 |
| Existing local developmental clocks | 138 |
| Surface units and signed integration | 25 |
| Merisier, abundant / limited reserve | 622 / 86 |
| Rauh, abundant / limited reserve | 940 / 86 |
| Two plants, ownership, cuts and empty-scene cleanup | 326 |
| Interrupted-exchange retry guards | 13 |
| Literal guide recipe and second profile | 6 |

The original Rauh/Merisier cases use four one-hour exchanges to developmental
age 2, seed 1. Tests include a zero-irradiance interval, separate balances for
plants with IDs `1` and `Symbol("1")`, overlapping native organ IDs, opening
geometry and analytic diamond area, naturally removed leaves, management cuts
and release of the last radiative scene/cache. Opening Status references allow
the test to inspect exchange accepted before an organ's later natural removal.

At equal developmental controls, every changing botanical arena field, future
event queue and native RNG agrees with direct native reference advancement.
Actual geometry follows the chosen expansion law and is not asserted equal to
nominal potential geometry. This is not a new independent C++ qualification.

Repeated accepted light epochs cannot credit carbon twice. The radiation guard
also rejects an interval whose preceding native advance did not complete,
including a failed architectural preflight after physiology. This is not global
PSE rollback: discard a simulation after any exchange exception. Boundary cuts
between steps affect the next opening light calculation; `management_cuts`
commands in this composition apply during its later architectural phase.

The accepted assertion total excludes exploratory repeats, rejected setup/test
versions and benchmark `@assert`s. This is a focused gate, not a full package
suite, hosted CI run or biological calibration. See
[accepted-validation-summary.json](accepted-validation-summary.json) and the
three accepted `*-marker.toml` files.

## Small end-to-end timings

Medians of three fresh warm runs per profile, four one-hour exchanges to age 2,
initial reserve 1 gC, with no output history or display. One earlier observation
per profile is excluded from warm medians. Julia 1.13.1, O2, one compute thread,
one interactive control thread and one GC thread; no other task-owned Julia
child was active during measurement.

| Profile | Living organs / projected leaves at end | CPU, four steps | Wall, four steps | Radiative geometry, nested wall | Light solver, nested wall | Cumulative allocations |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Merisier | 71 / 25 | 26.989 ms | 32.395 ms | 3.651 ms | 3.120 ms | 31.865 MB |
| Rauh | 195 / 54 | 60.149 ms | 60.049 ms | 6.090 ms | 14.447 ms | 47.081 MB |

All warm stepping samples record **zero compilation and recompilation**.
The geometry and light clocks include their own GC; they do not isolate
photosynthesis from the remaining native/PSE work. Separate medians need not
sum to one representative execution. Allocated bytes are cumulative allocation,
not peak RSS or retained memory. Three observations support only a bounded
small-case measurement, not a large-tree or long-run retention claim.

Fresh setup, including FPA parsing and native-model construction, and PSE
preparation are outside the four-step timing. Their median wall times are
7.702 / 4.682 ms for Merisier and 3.592 / 3.865 ms for Rauh.

The first Merisier observation spends 7.107 s in setup, 21.534 s preparing PSE
and 35.750 s stepping. Recorded compilation is respectively 7.093, 21.501 and
35.660 s. Loading packages and including source files occur outside these
clocks, so this is **not complete cold-start latency**. Rauh's first observation
shares that process and compiler caches; the two are not independent cold starts.
Initial JIT remains a separate optimization target.

All timed runs check complete botanical/RNG equality and carbon conservation
outside the measured step. Light and physiology add work absent from the
architecture-only C++ timing; no C++ speed ratio or improvement over the older
Monteith visualizer is claimed. Full per-step observations and first/warm rows
are in [merisier-performance.toml](merisier-performance.toml),
[rauh-performance.toml](rauh-performance.toml) and
[performance-summary.json](performance-summary.json).

## Source provenance and process cleanup

[qualified-source-pins.json](qualified-source-pins.json) records verified loaded
paths, versions, registry tree provenance and independently hashed source files:
AMAPSim 0.1.0, PSE 0.15.1 at `592307c`, ArchimedLight 0.2.0, PlantBiophysics
0.18.1, GeometryBasics 0.5.13, MTG 0.16.0 and PlantGeom 0.20.0. MTG and PlantGeom
are source snapshots with recorded original commits, not live Git checkouts.
This gate uses the existing experimental PSE boundary checkout. The older
ecophysiology environment's different PSE pin was not freshly resolved and
qualified as shipped. No current PR/CI/merge state is inferred from that pin.

[final-source-sha256.json](final-source-sha256.json) pins 42 native, test, example,
benchmark and input files. The final physiological and performance executable
sources are unchanged since execution. The earlier regression gate did not
load the optional physiology module that was subsequently completed. Three
unchanged transitive inputs were additionally pinned during the final audit;
[source-verification.json](source-verification.json) identifies them. The guide's
literal code hash is recorded in `performance-marker.toml`.

Every task child had an independent **600 s** controller timer. All 12 children
are stopped, their timers closed, and the controller and user's viewer preserved.
The sum of observed launch-to-cleanup intervals across all attempts is
**1,057.09 s**, including rejected setup/test versions and overlapping validation
children. It is neither aggregate wall elapsed nor a claim that the whole
milestone used 600 s. [cleanup.json](cleanup.json) contains the stop proofs.
