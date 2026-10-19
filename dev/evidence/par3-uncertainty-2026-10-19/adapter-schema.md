# Offline cohort adapter schema

`dev/evaluate_distribution_validation.jl` reads already extracted TOML
observations. It imports SHA/TOML and the separate uncertainty module, starts no
process and performs no simulation or MTG/OPF extraction. The supported protocol
status is `final_proposal_pending_review`; every report has
`scientific_acceptance = false`, including synthetic examples that satisfy the
numerical criteria. A later frozen protocol needs its own reviewed admission
contract.

In a project Kaimon session:

```julia
include(joinpath(pkgdir(AMAPSim), "dev", "evaluate_distribution_validation.jl"))
report = DistributionValidationEvaluation.evaluate_cohorts(
    "/external/protocol.toml", "/external/observation-index.toml";
    phase=:calibration,
)
DistributionValidationEvaluation.write_report("/external/new-report.toml", report)
```

The two-argument `load_observations(observations_path, protocol_path)` validates
one explicit file. Reports require a new destination outside the package;
existing files and symlinks are refused. The CLI accepts only `--protocol`,
`--index`, `--phase` and `--output`, each with a value. There is no execution mode.
With the currently supported pending proposal, `phase=:holdout` is refused
before opening the index. The single-file loader may read a cohort TOML to
identify its phase, but refuses holdout before opening any source/preflight or
capture artifact. It does not provide a pending-proposal holdout evaluator.

## Routing and observation files

All schemas below have `schema_version = 1`. An index has
`kind = "distribution_observation_index"`, the exact `protocol_sha256`, and
`[[cohorts]]` rows with `profile_id`, `phase`, `engine`, `path`, `sha256`.
Phases are `calibration`/`holdout`; engines are `cpp`/`julia`.

The adapter selects the requested phase using this index **before resolving,
checking existence, hashing or reading any observation file**. A calibration
index may list nonexistent holdout files. Only selected cohorts must be
complete. Duplicate or unknown routing identities are invalid. Reference paths
are normalized POSIX relative paths below their containing file's directory;
symlink components are rejected when a selected reference is opened.

Each cohort file has `kind = "distribution_observations"` and these headers:

- `profile_id`, `phase`, `engine`, `stage`, `protocol_sha256`;
- `fpa_sha256`, `bundle_sha256`, matching the declared profile;
- `axis_state_contract = "raw_only"`;
- `export_level_projection = "global_max_children_before_visibility_filter"`;
- `export_projection_scope = "unsimplified_topology"`;
- `source_receipt = { path = "source.toml", sha256 = "..." }`.

Each `[[observations]]` row contains one `seed`, a `preflight_receipt`
path/SHA reference, a `metrics` table with exactly `axis_count`, `element_count`,
`growth_unit_count`, `zone_count`, `growth_cycle_count`, and an
`exported_levels = { U = true, C = false, Z = true }` table. Counts are
nonnegative integers; flags are strict booleans. Suppressed levels require
zero exported rows. Different masks between plants are permitted. C++ need not
invent the hidden `maximum_children`; Julia's original manifest retains that
separate observable.

The exact planned seeds are required independently for each engine, profile
and phase. The four engine/phase seed lists must be disjoint and exclude the
protocol's prior reserves. Missing, duplicate, extra or misidentified plants
are rejected. Values are never aligned by equal seed labels or filled with zero.

## Retained evidence chain

A source receipt has `kind = "distribution_source_receipt"`,
`status = "validated"`, `engine`, `engine_identity_sha256`,
`extractor_sha256`, and two `[[artifacts]]` records (`role`, `path`, `sha256`).
One role is `extractor`; its bytes must match the protocol's extractor pin.
A `pending` extractor blocks admission. The other role is:

- `engine_binary` for C++: its bytes match the archived binary/engine pin;
- `julia_source_inventory` for Julia: its bytes match the protocol's inventory
  pin. The inventory has `kind = "julia_source_identity"`,
  `engine_identity_sha256` and `[file_sha256]`. The identity is SHA256 of the
  UTF-8 concatenation of sorted `relative_path<TAB>sha256<LF>` lines.

A preflight receipt has `kind = "distribution_preflight_receipt"`,
`status = "validated"`, the cohort headers, `seed`,
`source_receipt_sha256`, and exactly matching `metrics`/`exported_levels`.
C++ also records both simplification integers explicitly as zero.
Its `[[captures]]` records have `capture_id`, `process_exitcode`, `termsignal`,
`harness_exitcode`, plus `raw` and `normalized` path/SHA references.

Receipt schemas, statuses, seed/stage/input/source/protocol bindings and all
referenced artifact hashes are checked. C++ exit 0/1 requires harness 0 and
signal 0; Julia requires exit 0, harness 0 and signal 0. C++ has two technical
captures per plant. Julia repeats the first and last declared seed of each
partition; the others have one capture. Raw paths and capture IDs cannot be
reused across selected plants. Normalized hashes agree within each plant's
repeats. Identical hashes across distinct plants are allowed.

This verifies the retained chain and consistency of already extracted values.
It does **not** rerun raw normalization/extraction, authenticate a live private
bundle/runtime, or prove that an extractor was executed. Those responsibilities
remain with the separately pinned upstream producer/preflight and its review.
The Julia inventory identifies historical sources, not the current checkout,
Julia version or environment. The final proposal keeps real extractors pending
until that upstream chain is implemented and reviewed.

## Evaluation scope

Only calibration is admitted under the current pending proposal. B/E/U/Z are the fixed required
metrics; C is evaluated diagnostically and cannot change `criteria_satisfied`.
No branching-order C or semantic DEATH metric is evaluated. Technical repeats
verify integrity and never increase sample size. Numeric parameters and
`iid_samples`/`independent_streams` come from the supplied protocol; assumptions
default to false in the final proposal and cannot be inferred from seed labels.
The synthetic tests use their own explicitly marked test artifacts/protocols,
including a different CDF margin and median-only check for the small positive
case. They provide no evidence about actual Rauh/Merisier distributions.
