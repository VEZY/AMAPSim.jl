# Archived AMAPSim reference harness

This directory contains a reproducible Docker harness for running the archived
Linux64 `gaspp` executable. It is a controlled reference environment for future
AMAPSim.jl validation, not a Julia implementation and not a redistribution of
AMAPStudio.

Only the Docker recipe, runner support code, case and promotion-proposal
metadata, and this documentation belong in the repository before a separate
fixture-scope review. AMAPStudio executables, libraries, parameter files,
symbol files, and raw/generated outputs remain external.

The runner and comparison support code has a hermetic unit suite that requires
Python 3.11 or newer but does not use Docker, AMAPStudio, or the network:

```sh
python3 -m unittest discover -s reference/legacy/tests -v
```

The current suite passes 142 tests.

The [PAR-3 observation report](../../dev/evidence/par3-2026-10-19/README.md)
records the current realized-organ contract and refreshed diagnostics. Earlier
numerical reports below are historical snapshots, not current acceptance.

CI runs only this support-code suite. Building the image and executing `gaspp`
remain explicit local reference-capture operations.

## Canonicalize and audit a promotion candidate

The legacy MTG writer places a wall-clock generation timestamp on line 1.
Create a new derived file that removes only that strictly recognized field and
records both file hashes, the converter version, and the excluded value:

```sh
python3 reference/legacy/docker/canonicalize_mtg.py \
  /external/capture/run-1/raw/plant.mtg \
  /external/candidate/run-1/canonical.mtg \
  /external/candidate/run-1/canonicalization.json
```

The converter rejects an empty input, an unrecognized first line, or any path
that would overwrite the raw MTG. Running it again with the same paths and
input is byte-stable. Run it independently for both captures; the canonical
hashes must agree.

The proposal files under `promotion/` pin the exact two-run capture hashes,
normalization manifests, schema-5 structural summary, mesh summary, intended
private-fixture purpose, and selected payload policy. Audit one against the
external capture, derived candidate directory, verification snapshot, and
read-only AMAPStudio source tree:

```sh
python3 reference/legacy/docker/audit_promotion.py \
  reference/legacy/promotion/mod_rauh_age14_seed1.toml \
  /external/capture/mod-rauh-final \
  /external/candidates/mod_rauh_age14_seed1 \
  reference/legacy/verification/2026-08-04.toml \
  /external/candidates/mod_rauh_age14_seed1/audit.json \
  --input-root /external/AMAPSTUDIO-source
```

The audit hashes every selected source input and raw output, validates the two
run manifests and comparison, verifies the image and `gaspp`, checks the
canonical MTGs and normalization records, and ties the structural and mesh
summaries back to their raw MTG and OPF. It writes only the requested audit
report and never copies a fixture into `test/fixtures`.

The 2026-08-04 Rauh and Merisier candidates both pass this technical audit.
Their proposed Git payloads are 3,172,640 and 3,583,548 bytes respectively:
the complete staged input bundle, one canonical MTG, one normalization
manifest, and the compact mesh summary. The 12,036,334-byte Rauh and
13,032,253-byte Merisier schema-5 diagnostic summaries remain external and are
hash-pinned by the proposals. These results establish provenance,
repeatability, and size; they do not complete fixture-scope review, copy any
private data, or establish scientific acceptance.

After a capture, create a compact deterministic summary without changing the
raw MTG:

```sh
python3 reference/legacy/docker/summarize_mtg.py \
  /external/capture/run-1/raw/plant.mtg \
  /external/capture/plant-summary.json \
  --opf /external/capture/run-1/raw/plant.opf
```

The OPF is optional. Without it, the summary records physiological-age capture
as unavailable. A supplied OPF must share the MTG filename stem, and its
`parameter_file` attribute must match the MTG header when that attribute is
present. Summary schema 5 keeps the raw file hashes and run headers
separately from a
structural hash over common legacy botanical counts, axis states, growth-unit
step bounds, coordinate/diameter ranges, and counts stratified by global
branching order. The historical FORM-A writer places every `B/U/Z/E` row in the
ENTITY-CODE column corresponding to its axis order, so this stratum does not
infer order from coordinates. The summary also counts every nonprimary axis by
the positive one-based local `E` position on its immediate bearer axis. This
complete bearer-rank stratum includes lateral axes at every branching order;
it is neither geometric height nor a whole-plant primary-axis rank. Schema 3
introduced source-ordered `E` rows on
the unique order-0 axis with a derived contiguous one-based
`axis_internode_index`; it does not reuse the `E` label because that label
restarts within legacy zones. Schema 4 retains that field and also records
every legacy-visible axis. Its recursive `axis_path` consists of
`bearer E index, child rank` pairs, where child rank is local to one bearer
position rather than the volatile whole-plant `B` number. The raw `B` index is
retained only as provenance. The summary deliberately does not convert the
hierarchy into the richer Julia MTG schema. Promotion of any generated summary
still requires the same provenance and redistribution review as every other
derived reference artifact.

The reader accepts omitted `U`/`Z` levels when a consistent `CLASSES` table
explicitly omits those symbols. It records zero exported rows and
`export_level_compression` metadata, without reconstructing logical growth
units or zones. `P/B/E` remain required; a declared level with missing rows is
still rejected. The deterministic global-U control in the PAR-3 report
demonstrates why an absent exported level cannot be read as an absent organ.

When a companion OPF is supplied, schema 5 also counts axes by the raw
`<phyAge>` value on their first own growth unit. Descendant `<branch>` elements
are excluded while reading one axis, so a child's value cannot be assigned to
its bearer. Some legacy-visible axes have no own OPF growth unit and therefore
no recorded `<phyAge>`; the summary reports their number as unobserved instead
of inferring an age from class, birth time, or order. The raw MTG/OPF pair does
not expose the delayed, immediate, cycle-delayed, or traumatic ramification
mechanism. Branch type consequently remains unavailable unless a future
instrumented legacy summary records it directly.

Once AMAPSim.jl has generated a run manifest for the scientifically matched
case, compare only the hierarchy shared by both formats:

```sh
python3 reference/legacy/docker/compare_structures.py \
  /external/capture/plant-summary.json \
  /external/julia-run/run.toml \
  /external/comparison/structure-comparison.json
```

For a multi-plant Julia manifest, add `--plant-index N`. The command returns
zero only when the common plant, axis, growth-unit, zone, legacy `E` element,
and axis-state counts match. Current manifests use their `legacy_mtg_*`
summary fields:
these exclude nature-2 axes and their descendants because the historical
`OutputMtgAmapsim` writer skips those axes and records them as organ features
on bearer internodes instead. They also exclude initialized scaffolds and
newly created axes without an own realized internode because the historical
writer enters a borne branch only when its geometry contains at least one
element. Controlled archived exports establish that legacy `E` counts realized
internodes. Current `legacy_mtg_element_count` follows that contract; older
manifests counted attempted tests, including unrealized positions. The manifest
records the definition under `legacy_mtg_observation_contract`. Own GU/Zone
containers are candidates before global writer-level compression, which remains
an open observation gate.
Older manifests without these fields remain readable, but their unfiltered
axis metrics are not suitable for cases containing nature-2 or untested
axes. The report explicitly excludes stage/clock interpretation, random-draw
parity, Julia-only hierarchy scales, and geometry comparison by default. It
does not make those unresolved equivalence claims implicitly.

When both inputs supply the newer strata, the report also compares axis,
growth-unit, zone, `E` element, and axis-state counts for each global branching
order. Julia run manifests store them under `legacy_mtg_branch_orders`; their
totals must reproduce the corresponding global `legacy_mtg_*` fields. A schema-
1 legacy summary or older Julia manifest remains accepted for global comparison
and names branching-order comparison as unavailable.

The comparator also supports an explicitly declared projection of the global
writer mask for unsimplified topology. Under
`legacy_mtg_observation_contract`, the manifest must declare
`export_level_projection = "global_max_children_before_visibility_filter"` and
`export_projection_scope = "unsimplified_topology"`. The plant table must supply
all three `legacy_mtg_export_levels` entries, named `growth_unit`,
`growth_cycle`, and `zone`. Each entry has its exact `symbol` (`U`, `C`, or `Z`),
a nonnegative integer `maximum_children`, and a boolean `exported` equal to
`maximum_children > 1`.

This view requires all three summary fields
`legacy_mtg_export_growth_unit_count`, `legacy_mtg_export_growth_cycle_count`,
and `legacy_mtg_export_zone_count`, plus `legacy_mtg_export_branch_orders`.
Order rows keep the ordinary count keys and additionally require
`growth_cycle_count`. B/E retain `legacy_mtg_axis_count` and
`legacy_mtg_element_count`; candidate GU/Zone counts remain intact. Projected
order totals must equal their global values, and a suppressed level must have
zero exported rows globally and in every order. Partial or orphan projection
data are rejected, without falling back to candidates. Manifests without any
projection declaration or data retain the historical comparison path.

In that explicit view, `growth_cycle_count` compares global raw C rows; a
missing global C key in the raw summary means zero exported C rows. It does
not reconstruct hidden cycles. C by branching order remains explicitly
unavailable because the existing legacy summarizer does not capture those
strata; Julia's projected cycle strata are checked for internal consistency
only. An ensemble must use one projection rule and scope throughout the
selected cohort. Candidate/projected mixtures are rejected, while the realized
maxima and exported masks may differ between seeds. A projected ensemble
report records the rule and scope under `legacy_mtg_export_projection`.

Current Julia manifests also provide `legacy_mtg_bearer_ranks`,
`legacy_mtg_physiological_ages`, and `legacy_mtg_branch_types`. Bearer-rank
rows exclude the unique primary axis, so their total must equal
`legacy_mtg_axis_count - 1`; the other two complete Julia strata reproduce the
global legacy-visible axis total. Bearer-rank metrics use names such as
`bearer_rank.12.axis_count`, and categories absent from either complete input
are zero-filled. Physiological-age metrics use names such as
`physiological_age.61.axis_count`. A partial legacy OPF capture compares only
ages explicitly present in that capture; an absent age is unknown, not zero.
Current Julia manifests describe initial axis age, so the comparator reports
it unavailable against the archived first-own-GU age. Use
`--axis-state-contract raw_only` to retain raw `DEATH` histograms without
assigning active/ended/dead semantics: controlled exports show both normal end
and physiological death with code 1. The older `historical_012` mode remains
available as an explicitly unverified assumption.
Branch-type metrics such as `branch_type.delayed_type_1.axis_count` are
schema-ready, but are included only when both summaries contain directly
recorded branch-type rows. Current uninstrumented legacy captures therefore
report branch-type comparison as unavailable.

In the historical 2026-08-04 same-horizon comparison, Rauh had 9,612 lateral axes on both
sides and all 157 zero-filled union-rank metrics matched. Merisier had 1,374
legacy and 1,305 Julia lateral axes; 27 of 301 union-rank metrics matched and the
maximum absolute count difference is 41. These are single-seed structural
diagnostics using the earlier observation contract, not current parity or
accepted ensemble thresholds. See the PAR-3 report for refreshed values.

After reconstructing every Julia internode, opt into the legacy-compatible
geometry summary when writing the run manifest:

```julia
build_geometry!(topology; parameters)
write_run_manifest("run.toml", model; include_geometry=true)
```

Then add an explicitly reviewed absolute tolerance to compare the legacy `E`
row tip-coordinate and top-diameter envelopes:

```sh
python3 reference/legacy/docker/compare_structures.py \
  /external/capture/plant-summary.json \
  /external/julia-run/run.toml \
  /external/comparison/structure-and-geometry-comparison.json \
  --geometry-absolute-tolerance 0.01
```

The tolerance is expressed in the model's coordinate and diameter units and
must be selected for the declared case; the tool supplies no scientific
default. This optional check compares complete/incomplete internode counts and
the minima and maxima of `XX`, `YY`, `ZZ`, and `Dia`.

For a stronger coordinate check, select a separate reviewed tolerance for
every developed internode on the primary axis:

```sh
python3 reference/legacy/docker/compare_structures.py \
  /external/capture/plant-summary.json \
  /external/julia-run/run.toml \
  /external/comparison/primary-axis-geometry.json \
  --primary-axis-geometry-absolute-tolerance 0.01
```

The comparator uses the unique global-branching-order-0 axis. Legacy `E` rows
receive one-based indexes in source order; Julia rows use their persisted
`AxisInternodeIndex`, and the unindexed initialization scaffold is excluded.
Every `XX`, `YY`, `ZZ`, and `Dia` value is checked. Passing reports retain the
maximum absolute difference per field; failing reports additionally retain
every indexed field mismatch. This option requires complete, contiguous rows
in both inputs and still excludes the separate lateral-axis and mesh layers.

To inspect lateral axes, request the larger opt-in Julia manifest explicitly:

```julia
write_run_manifest(
    "run-with-lateral-geometry.toml",
    model;
    include_geometry=true,
    include_lateral_geometry=true,
)
```

Then select a separate case-specific tolerance:

```sh
python3 reference/legacy/docker/compare_structures.py \
  /external/capture/plant-summary.json \
  /external/julia-run/run-with-lateral-geometry.toml \
  /external/comparison/lateral-axis-geometry.json \
  --lateral-axis-geometry-absolute-tolerance 0.01
```

The comparator reconstructs the same recursive bearer path from Julia's
`BearerAxisInternodeIndex` and the MTG child order among legacy-visible siblings.
It excludes nature-2 subtrees and axes with no developed test position on both
sides. Axis paths and internode indexes must correspond before coordinate
tolerances are evaluated: missing axes, extra axes, and developed positions
without realized Julia geometry remain explicit report entries. The key never
uses Julia node IDs or legacy whole-plant `B` numbers. This is a diagnostic
correspondence contract, not an accepted species-level tolerance or a mesh
equivalence claim.

In the authentic same-horizon diagnostics, Rauh matches all 9,612 lateral-axis
paths and all 46,185 realized lateral internode indexes, while retaining 627
legacy developed positions without realized Julia geometry as explicit
unmatched rows. Merisier has 96 common lateral paths, with 1,278 legacy and
1,209 Julia paths unmatched because of the independently documented seed-1
higher-order structural residual. All 6,781 internode indexes on its common
paths pair. Coordinate differences remain too large to record an accepted
lateral tolerance in either case.

For mesh-level diagnostics, summarize the raw legacy OPF without rewriting it:

```sh
python3 reference/legacy/docker/summarize_opf.py \
  /external/capture/plant.opf \
  /external/capture/plant-mesh-summary.json \
  --coordinate-scale 1.0 \
  --coordinate-unit cm
```

The summarizer materializes shared OPF reference meshes by applying tapering and
each instance transform, then records geometry, vertex, and triangle counts plus
whole-scene XYZ bounds. Request the corresponding Julia data without writing a
large diagnostic OPF:

```julia
write_run_manifest(
    "run-with-mesh-summary.toml",
    model;
    include_geometry=true,
    include_mesh_summary=true,
)
```

Compare the two summaries with an explicit case-specific bound tolerance:

```sh
python3 reference/legacy/docker/compare_meshes.py \
  /external/capture/plant-mesh-summary.json \
  /external/julia-run/run-with-mesh-summary.toml \
  /external/comparison/mesh-comparison.json \
  --bounds-absolute-tolerance 0.1
```

Geometry count and XYZ bounds are required. Vertex and triangle totals remain
diagnostic unless `--require-exact-discretization` is selected. The native
stage-2 Rauh round-trip matches 194 materialized meshes, 3,104 vertices, 3,104
triangles, and every bound endpoint exactly, validating the two summary paths.
The authentic Rauh and Merisier reports retain geometry-count gaps of 627 and
4,315 instances and bound differences up to 70.807 cm and 17.858 cm
respectively, so no mesh acceptance threshold is currently recorded.

## Compare reviewed seed ensembles

`compare_ensembles.py` evaluates a criterion that was fixed before examining
the holdout results. It consumes one index of compact legacy MTG summaries and
one index of Julia run manifests. Every indexed path must be normalized,
relative to its index, and remain below that index directory. The tool hashes
the criterion, both indexes, and every sample; verifies the embedded parameter,
horizon, and seed provenance; and requires both sample sets to contain exactly
the declared calibration and holdout seeds by default.

Use `--partition calibration` to evaluate calibration before generating or
opening a holdout. Both indexes must then contain only calibration samples;
a complete or mixed index is rejected before any sample is read. The analogous
`--partition holdout` evaluates a dedicated holdout index. Partial reports set
`accepted = null` and `global_acceptance_evaluated = false`; their command status
reports only whether the selected partition's thresholds pass. The default
`--partition all` requires both partitions and evaluates global acceptance.

For archived executable evidence, first run
`docker/audit_ensemble_provenance.py --help` and authenticate the legacy index
against its capture manifests and original input bundle. This separate
preflight requires explicit FPA, bundle, executable, container-image and runtime
library pins. It checks raw outputs and logs, independently reconstructs each
schema-5 summary from its MTG/OPF, and verifies the declared repeats. Its new
output directory contains byte-identical summaries, a standard index and a
provenance receipt. Use that index in the comparison; the preflight itself
does not evaluate scientific acceptance. Pin digests use SHA-256 of the compact,
sorted JSON object mapping inventory paths to their SHA-256 strings.

The criterion schema is TOML. These values illustrate the format only and are
not accepted Merisier thresholds:

```toml
schema_version = 1
case_name = "synthetic_age20"
legacy_parameter_file = "example.fpa"
legacy_age = 20
julia_parameter_sha256 = "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
julia_development_time = 20.0
calibration_seeds = [1, 2, 3, 4]
holdout_seeds = [101, 102, 103, 104]
confidence_level = 0.95
quantiles = [0.1, 0.5, 0.9]

[[metrics]]
name = "branching_order.2.axis_count"
max_symmetric_relative_mean_difference = 0.10
max_quantile_symmetric_relative_difference = 0.15
max_ecdf_distance = 0.30

[[metrics]]
name = "bearer_rank.12.axis_count"
max_symmetric_relative_mean_difference = 0.10
max_quantile_symmetric_relative_difference = 0.15
max_ecdf_distance = 0.30
```

Each sample index names its kind and keeps paths relative:

```toml
schema_version = 1
case_name = "synthetic_age20"
kind = "legacy"
files = [
  "legacy/seed-1.json",
  "legacy/seed-2.json",
  "legacy/seed-3.json",
  "legacy/seed-4.json",
  "legacy/seed-101.json",
  "legacy/seed-102.json",
  "legacy/seed-103.json",
  "legacy/seed-104.json",
]
```

The Julia index uses `kind = "julia"` and may declare `plant_index` when each
manifest contains several plants. Run the comparison without Docker or
AMAPStudio:

```sh
python3 reference/legacy/docker/compare_ensembles.py \
  /external/ensemble/criterion.toml \
  /external/ensemble/legacy-index.toml \
  /external/ensemble/julia-index.toml \
  /external/ensemble/comparison.json
```

For every declared metric, each partition records means, sample standard
deviations, normal-approximation mean confidence intervals, configured
quantiles, symmetric relative mean and quantile differences, and the
two-sample empirical-CDF supremum distance. The command succeeds only when
every declared threshold passes separately in calibration and holdout.
Unknown criterion keys are rejected so a misspelled threshold cannot silently
weaken the gate.

The evaluator covers the global structural metrics shared by
`compare_structures.py`, the same metrics at any declared global branching
order, complete local bearer-rank metrics such as
`bearer_rank.12.axis_count`, directly observed physiological-age metrics such as
`physiological_age.322.axis_count`, and branch-type metrics such as
`branch_type.immediate.axis_count` when both inputs contain that stratum.
Missing categories are zero only for a complete stratum. They remain
unavailable for a partial legacy physiological-age capture, and current raw
legacy MTG/OPF files do not expose branch type. The tool also excludes pairwise
same-seed random-draw identity, per-internode geometry, and meshes.
The `axis_state_contract` criterion field defaults to `"historical_012"` for
compatibility with earlier reports, but that interpretation of `DEATH` is
explicitly unverified. New archived-binary PAR-3 comparisons use
`axis_state_contract = "raw_only"`: raw global and branching-order histograms
remain in the report, while semantic active/ended/dead/other metrics are
unavailable. Naming one of those metrics in a `raw_only` criterion is an error,
including on a missing branching-order category. For a single structural
comparison, pass `--axis-state-contract raw_only`. Controlled archived exports
produce `DEATH=1` after both normal termination and physiological mortality.
Current Julia manifests also declare that their physiological-age stratum is
the axis's initial age. This differs from the archived OPF's first own
growth-unit age, so the structural comparator reports that stratum as
unavailable instead of comparing the two definitions. The realized-element
scope excludes empty own axes, growth units and zones; raw writer level
compression remains separate. Historical geometry paths retain their declared
test-rank convention for source-oracle regressions and do not establish
archived-writer path equivalence.
Consequently, it is ready for a reviewed criterion but does not by itself close
Merisier ensemble acceptance. The seed partitions and biologically meaningful
thresholds still need to be agreed before the holdout cases are run.

## Prerequisites

- Docker with amd64 emulation when the host is not x86-64 (Docker Desktop on
  Apple Silicon provides this);
- a local directory containing sibling `AMAPSTUDIO/` and
  `AMAPSTUDIO-source/` trees;
- enough external writable space for two copies of each case's outputs.

Set `AMAPSTUDIO_ROOT` to the parent of the two trees. The scripts contain no
machine-specific AMAPStudio path:

```sh
export AMAPSTUDIO_ROOT=/path/to/AMAPSTUDIO-parent
```

The expected paths below that root are:

```text
AMAPSTUDIO/ext/linux64/gaspp
AMAPSTUDIO-source/jeeb/trunk/samples/amapsim/
```

## Build

Build the image for the archived binary's architecture:

```sh
reference/legacy/docker/build_image.sh
```

The Dockerfile pins Debian 12 slim by digest:

```text
debian@sha256:7b140f374b289a7c2befc338f42ebe6441b7ea838a042bbd5acbfca6ec875818
```

It also pins the directly requested Debian packages to the amd64 versions
resolved on 2026-08-04: `binutils=2.40-2`, `file=1:5.44-3`,
`libxml2=2.9.14+dfsg-1.3~deb12u6`, and `python3=3.11.2-1+b1`.
The manifest records every installed package and version, including transitive
dependencies. An exact top-level version can eventually disappear from a live
Debian mirror; if that occurs, use a dated Debian snapshot without changing the
recorded versions silently.

Set `AMAPSIM_REFERENCE_IMAGE` to override the local image tag for both build
and execution.

## Run and repeat

The runner defaults to two independently staged runs. The output root must not
already exist, which prevents accidental overwrites:

```sh
reference/legacy/docker/run_case.sh \
  reference/legacy/cases/mod_rauh_age14_seed1.toml \
  /private/tmp/amapsim-reference/mod-rauh

reference/legacy/docker/run_case.sh \
  reference/legacy/cases/merisier_age20_seed1.toml \
  /private/tmp/amapsim-reference/merisier
```

Pass a third positive integer to change the run count. The byte-for-byte
comparison currently compares `run-1` and `run-2`; all requested runs are kept.

For each run, the container:

1. validates the case definition;
2. copies only the selected sample bundle from the read-only source mount into
   `/work/case` on a fresh writable tmpfs;
3. hashes every staged resource;
4. inspects `gaspp`, its core libraries, and the requested output plugins with
   `file`, `readelf`, and `ldd`;
5. runs `gaspp` from the staged directory with an explicit `.fpa`, age, seed,
   `-g`, `-gl`, `-a`, and output prefix;
6. validates output companions and format headers;
7. hashes every untouched raw output and writes `manifest.json` beside it.

## Security and write boundaries

Reference execution uses `--platform=linux/amd64`, `--network=none`,
`--read-only`, `--cap-drop=ALL`, `no-new-privileges`, a PID limit, and the host
user's numeric UID/GID. Both AMAPStudio trees and the case definition are
mounted read-only. Only two tmpfs mounts and the explicit external output
directory are writable. `LD_LIBRARY_PATH` is set explicitly to
`/amapstudio/ext/linux64`.

Each manifest also records the selected `/proc/self/mountinfo` entries,
effective UID/GID and capability mask, `NoNewPrivs` and seccomp status, visible
network interfaces, and cgroup PID limit so these runtime boundaries can be
audited rather than inferred only from the host script.

The external installation and source trees must still be treated as
read-only outside this harness. A successful run manifest records the exact
staged inputs; it does not authorize redistribution.

## Output layout

```text
OUTPUT_ROOT/
  comparison.json
  run-1/
    manifest.json
    stdout.log
    stderr.log
    harness_exit_status.txt
    raw/
      ... untouched gaspp outputs ...
  run-2/
    ...
```

Each manifest records the effective argv and shell rendering, raw `gaspp` exit
status, elapsed time, log hashes, Docker client/server versions, image name and
content ID/digest, requested platform, container architecture, kernel and C
library information, exact OS package inventory, `gaspp` hash, `file` and
`readelf` output, resolved libraries and hashes, every staged input hash, and
every raw output hash and size.

`comparison.json` compares raw output hashes only. If a file differs it records
both hashes and sizes plus the first differing byte offset and line number. It
also recognizes a sole MTG generation-timestamp difference, names that field,
and hashes the content after the timestamp line in memory. It is a separate
derived diagnostic and never rewrites either raw run. The comparison still
returns nonzero when the raw byte hashes differ, even if the only difference is
identified volatile metadata.

## Exit status and validation

The historical AMAPStudio integration reports that a successful `gaspp` run
may return status 1. This harness always preserves the raw status. Status 0 is
accepted only when all requested outputs, format checks, logs, and dependencies
validate. Status 1 is classified separately as
`success_with_validated_status_1` and is accepted under the same complete
validation. Every other combination fails. Status 1 is never translated to
success on its own.

LineTree validation requires non-empty `.lig`, `.brc`, and `.inf` companions
and the expected metadata fields in `.inf`. OPF validation requires an XML
declaration and `<opf` element. MTG validation requires the `FORM-A` `CODE` and
`CLASSES` headers.

## Compatibility evidence and provenance limits

An amd64 probe of the mounted runtime on 2026-08-04 reported `gaspp` as an ELF
64-bit x86-64 dynamically linked executable for Linux 2.6.24, with interpreter
`/lib64/ld-linux-x86-64.so.2` and build ID
`1cf45d88e4b6d6f93487095adc29cb2f5345f258`. Its direct archived dependencies
are `libVitisCore.so.0`, `libAmapSimMod.so.0`, and `libMIRScript.so.0`; standard
C, C++, math, dynamic-loader, and GCC runtime libraries resolve from the pinned
Debian base. The LineTree and MTG plugin closures also resolve from those two
sources. The OPF closure initially reported `libxml2.so.2 => not found`; the
pinned Debian `libxml2` package resolves it and its standard transitive closure.
Every actual run repeats and records this inspection before execution.

The bundled `gaspp` binary has not yet been tied to a specific legacy source
revision, so its source revision is recorded as unknown. These cases are newly
defined with explicit commands and seeds. They are not claimed to reproduce
the shipped `mod_Rauh_14.opf` or `merisier_20_1-1.mtg`; those archived outputs
lack a demonstrated complete command and binary provenance.

AMAPStudio inputs, binaries, plugins, symbols, and generated outputs must not
be committed or redistributed without explicit permission. Keep exploratory
results in `/private/tmp` or another external directory.

## Verification snapshot: 2026-08-04

The final local image was amd64 with content ID
`sha256:cae1ecaf847ab713472dc02d00414163ccec8a31b469465793f3748818d072cc`.
The mounted `gaspp` SHA-256 was
`8d768744edbd4677f96d27c723e34d4b104be81fb001797fa49bb0fe3c4c6603`.

Both `mod_rauh_age14_seed1` and `merisier_age20_seed1` were run twice in
fresh external directories. All four runs returned raw status 1 and were
classified `success_with_validated_status_1`: LineTree, OPF, and MTG outputs
were present, non-empty, and passed their format checks, logs contained no
known fatal marker, and no required library was missing.

For each case, five of six raw files were byte-identical. Only the MTG differed:
line 1 contains the wall-clock generation timestamp. The separate comparison
artifact identified that field, and the complete MTG content after line 1 was
byte-identical for each pair. The raw MTG files were preserved unchanged, so
the strict raw comparison correctly remained false and the wrapper returned
nonzero after preserving the successful runs.

Full content fingerprints of the AMAPStudio installation and source trees were
identical before and after all reference executions:

```text
AMAPSTUDIO         137491799153d2b3558255b7706155a2485b06d7310d5335f7a412ab78884395
AMAPSTUDIO-source  53b6bfbe637693d4e73cc363079741c4963e2d2e6d3f1c7a5e05bddeb6c83013
```

The compact, non-redistributable evidence fingerprints and classifications
from this verified capture are recorded in
`verification/2026-08-04.toml`. Complete manifests and raw outputs remain
external; the committed verification file is not a substitute for them when a
fixture is promoted.

## Add a case

Add a TOML file under `cases/` with:

```toml
case_name = "example_age10_seed1"
source_bundle = "relative/path/below/AMAPSTUDIO-source"
fpa = "example.fpa"
age = 10
seed = 1
output_modes = ["linetree", "opf", "mtg"]
output_prefix = "example_reference"
```

For a self-contained directory, omit `bundle_files` and every regular file is
staged. For a bundle sharing a directory with unrelated samples, add an exact
`bundle_files = [...]` list. Paths must be normalized relative paths, symlinks
are rejected, and the `.fpa` must be among the staged files.

Optional integer fields `topology_simplification` and
`geometry_simplification` accept values 0 through 3 and emit explicit `-S…`
and `-s…` flags. Omitting them preserves the archived executable's defaults;
unknown fields are rejected to catch misspellings. The default topology mode
can share stochastic topology between branches, so comparisons must state the
selected mode. The explicit `*_unsimplified` diagnostic cases use both values
0 under the prospectively committed PAR-3 amendment.

The wrapper mounts the host `run_case.py` read-only over the pinned image's
entry point. Captures record its SHA256 and reject a producer changed during
execution. Authenticate that hash along with the image, binary and runtime
closure; image identity alone does not pin the mounted producer.
