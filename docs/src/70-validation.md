# [Validation and reference evidence](@id validation)

AMAPSim separates ordinary package regression tests from historical executable
evidence. This keeps `Pkg.test()` hermetic while preserving a reproducible path
to compatibility claims.

## Current evidence layers

| Layer | Current local result | What it establishes |
| --- | --- | --- |
| Core package | 1,259 assertions pass across exhaustive local shards | Parameter, stochastic-law, event, topology, PlantSimEngine lifecycle, botanical, geometry, output, metadata, and extension-boundary regressions; unfiltered runs that exceeded the fixed reporting window are not counted as results |
| CairoMakie extension | 5 assertions pass in an isolated environment | Weak-dependency activation, headless figure creation, and geometry keyword forwarding |
| Legacy harness support code | 21 Python 3.11 tests pass | Case validation, output validation, raw comparison, MTG summary, structural comparison, and opt-in geometry-envelope tolerance behavior without Docker or AMAPStudio |
| External legacy capture | Two independent runs each for `mod_Rauh` and `Merisier` | The archived executable and pinned container produce validated LineTree, OPF, and MTG outputs for the recorded commands |
| Julia-to-legacy reference comparison | Not yet claimed | Requires a scientifically matched Julia stage, promoted summaries, and approved tolerances |

The first three layers run without the archived executable or proprietary
assets. External capture is opt-in and remains outside package tests. A passing
kernel test or successful legacy capture is not, by itself, a whole-plant
equivalence result.

## Legacy capture boundary

The scripts under `reference/legacy/` run the archived amd64 `gaspp` executable
in a read-only, network-disabled Docker container. Source inputs and runtime
libraries are mounted read-only; raw outputs and complete manifests are written
only to an explicit external directory.

The verified 2026-08-04 captures returned the historical status `1`, which the
harness accepts only when every requested output, format header, dependency,
and fatal-log check passes. The two runs of each case differed only in the MTG
generation timestamp on the first line. Raw files were retained unchanged, so
their byte-level comparison correctly remained unequal.

The compact verification record is
`reference/legacy/verification/2026-08-04.toml`. It records hashes and
classifications, not redistributable inputs or outputs. The source revision of
the archived binary remains unknown, so these cases establish executable
behavior rather than source-to-binary identity.

## Derived structural summaries

Create a separate summary from an external raw MTG:

```sh
python3 reference/legacy/docker/summarize_mtg.py \
  /external/capture/run-1/raw/plant.mtg \
  /external/capture/plant-summary.json
```

The summary retains the raw file hash and legacy file, age, and seed headers.
Its structural hash excludes the volatile timestamp and source filename and
covers node counts, legacy axis states, growth-unit step bounds, and coordinate
and diameter ranges. It never rewrites the MTG.

MultiScaleTreeGraph can parse the legacy FORM-A files, but their hierarchy is
not AMAPSim.jl's native schema. The public [`read_plant`](@ref) function
therefore continues to require a native `Scene/Plant/Axis/...` output instead
of silently treating `P/B/U/Z/E` as equivalent.

## Common structural comparison

After generating a scientifically matched Julia run manifest, compare the
shared hierarchy:

```sh
python3 reference/legacy/docker/compare_structures.py \
  /external/capture/plant-summary.json \
  /external/julia-run/run.toml \
  /external/comparison/structure-comparison.json
```

The comparison uses these explicit mappings:

| Legacy MTG | Julia run-manifest summary |
| --- | --- |
| `P` | one selected plant |
| `B` | `axis_count` |
| `U` | `growth_unit_count` |
| `Z` | `zone_count` |
| `E` | `internode_count` |
| `DEATH = 0` | `active_axis_count` |
| `DEATH = 1` | `ended_axis_count` |
| `DEATH = 2` | `dead_axis_count` |
| missing or unknown `DEATH` | `pruned_axis_count + other_axis_state_count` |

For a multi-plant Julia manifest, select one plant explicitly with
`--plant-index`. The report gives each signed difference and returns success
only when all common metrics match.

By default the comparator deliberately excludes public stage, development
time, legacy `STEP` interpretation, exact random draws, Julia-only annual-
shoot, growth-cycle, test-site and bud levels, and geometry. Those omissions
are named in every report rather than hidden behind a single pass/fail flag.

After calling [`build_geometry!`](@ref), write the Julia manifest with
`include_geometry=true` and pass an explicitly reviewed tolerance:

```sh
python3 reference/legacy/docker/compare_structures.py \
  /external/capture/plant-summary.json \
  /external/julia-run/run-with-geometry.toml \
  /external/comparison/structure-and-geometry.json \
  --geometry-absolute-tolerance 0.01
```

This opt-in layer compares complete and incomplete internode-row counts and
the extrema of the legacy `E`-row fields. Inspection of the historical writer
establishes the exact mapping: `XX`, `YY`, and `ZZ` are internode tip
coordinates, while `Dia` is the top diameter. The tolerance uses the model's
coordinate and diameter units; the tool intentionally provides no default.
The report still excludes per-internode correspondence and mesh comparison.

## Fixture promotion

Do not copy an exploratory result into `test/`. A promoted reference artifact
needs a separate review that records:

1. case definition, parameter and resource hashes;
2. executable, image, package inventory, and effective command;
3. seed and raw exit-status classification;
4. immutable raw-output hashes and storage location;
5. the exact canonicalization or summarization schema;
6. redistribution permission and the deliberately committed subset;
7. accepted exact fields, statistical metrics, tolerances, and exclusions.

Raw outputs remain immutable. Canonical or summarized artifacts are separate
derived files and are never regenerated automatically by package tests.

## Equivalence strategy

Use exact deterministic comparisons for source rules, event order, topology
mutations, and forced branch cases. Use stochastic ensembles for ordinary
sampling when matching the historical random generator is not an accepted
requirement. Geometry validation proceeds from dimensions and transformations
to coordinates, then meshes and images, so a rendering difference cannot hide
a botanical topology error.

Whole-plant claims remain blocked until the public stage/Time contract can map
the legacy `-x` age to a Julia simulation horizon. That decision is intentionally
separate from the structural comparison tooling described here.

The native OPF integration is tested independently of matched-stage parity. It
checks missing-geometry rejection, atomic publication, embedded OPF 2.0 output,
single- and multi-plant native topology IDs and sibling indices, per-plant
primitive dimensions and geometry, and centimetre-preserving mesh bounds after
`write_plant`/`read_plant`. PlantGeom's
shared OPF suite passes 99 assertions, including uppercase legacy sections,
missing `shapeBDD`, configurable coordinate scaling, and index round-trips.
Both authentic captured OPFs parse through PlantGeom at scale one; this proves
format readability, not scientific equivalence to a Julia simulation.

[`geometry_table`](@ref) supplies the deterministic internode base, tip,
direction, and length rows underlying the manifest summary. The current test
suite validates its schema, stable ordering, multi-plant identity, missing-
geometry policy, zero-length behavior, and invalid-measure errors. The envelope
comparator is diagnostic infrastructure, not a legacy-geometry parity claim;
that claim still requires a reviewed matched input, stage, tolerance policy,
and, for stronger comparisons, explicit organ correspondence.
