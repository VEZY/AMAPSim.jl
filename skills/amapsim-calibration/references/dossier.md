# One folder per calibrated variant

The worker is optional tooling on top of the package API, not a second plant format. The model still reads the FPA and version-2 TOML alone. Run commands with an environment containing this AMAPSim checkout. Use a Makie backend such as CairoMakie for figures. Do not copy private inputs into a public example.

From the package root, choose a starting architecture and a **new** destination. Here `PROJECT` is the Julia environment path, `CASE` is the new dossier and `S` is `skills/amapsim-calibration/scripts`.

```sh
julia --project="$PROJECT" "$S/dossier.jl" init examples/profiles/coffee.toml "$CASE"
julia --project="$PROJECT" "$S/dossier.jl" paths "$CASE"
```

This copies the starting profile and its FPA and retains a baseline in `data/parent.fpa`. It does not infer a new species or evidence. Set the profile ID, species, filenames, relative architecture source, products and parameters. Update `profile` in `decisions.toml` if renamed. When intentionally editing an FPA, check the diff to the parent, refresh the architecture SHA-256 in the copied profile, and rerun `paths`. Use the parser and the package's named parameters to interpret a line. Line numbers are specific to a given version. A different FPA layout requires a new baseline with a documented transformation. For an original architecture without a parent, remove `parent_fpa` and document the new rules explicitly in the architecture decision and report.

Maintain `data/`, `figures/`, Julia analysis and test scripts, a decision ledger, report, results and any access record in the folder. Put manifests and source revisions in the dossier or link a shared versioned Julia project. Make the report reproducible with one Julia entrypoint. Record fit and evaluation seeds, inputs, outputs, stage, mesh and renderer settings and comparison to the previous version. Never overwrite the accepted profile automatically after fitting. Export a candidate with its own matching FPA and compare it before promotion.

## Decision record

The profile remains authoritative for values and approved origins. In the native TOML, set the provenance of each effective parameter including defaults. Choose `measured`, `derived`, `fitted`, `transferred`, `assumed` or `user` as supported by AMAPSim. For a photograph use `derived` or `assumed` as appropriate in the native file and `image` in the ledger. Explain inherited origins separately if the locally supported claim differs.

The separate `decisions.toml` can group paths that share the same reasoning. Cover each effective leaf, model selection, architecture, and changed FPA line once. Include reasons for retained assumptions. A fragment for one rule follows.

```toml
profile = "species.toml"
parent_fpa = "data/parent.fpa"
scope = "One vegetative flush, side view"
access = "private"
report = "report.md"
files = ["fit.jl"]

[[decision]]
paths = ["organs.Axis.branch.insertion_spread_deg"]
method = "image"
confidence = "low"
source = "Tree A, view 2, young axis, trace IDs 1–8"
why = "Use the observed spread as a starting range for a posture sensitivity test."
limit = "A single projection cannot identify 3D insertion. Check a second view."
evidence = ["data/marks.toml", "figures/overlay.png", "fit.jl"]
```

Use access `private`, `restricted` or `public` and methods `measured`, `derived`, `fitted`, `literature`, `image`, `transferred` or `assumed`. Use confidence `low`, `medium` or `high`. For fitted and locally measured image rules cite data or an access record under `data/`, a Julia script and a figure. Include relied-on local files in `evidence` or `files`, with paths relative to the dossier. Access metadata grants no permission to publish.

For observations made elsewhere by an agent or person, keep `method = "image"` and use the following fields in the decision alongside `paths`, `source`, `why`, `limit` and `confidence`. These illustrative values refer to one observation. The source note can be a short Markdown document. No photo collection is required.

```toml
workflow = "external"
stage = "First flowering"
observable = "Side view, width / height = 0.55"
uncertainty = "0.48 to 0.65 across plausible viewpoints"
evidence = ["data/observations.csv"]
```

```sh
julia --project="$PROJECT" "$S/dossier.jl" record "$CASE"
julia --project="$PROJECT" "$S/dossier.jl" check "$CASE"
```

Use `record` only after reviewing the candidate. Keep the prior snapshot under version control or in a separate folder. `check` re-reads the profile and detects gaps, duplicates, broken references and drift in the recorded files. Hashes prove file identity only. They do not prove a source is correct or covers its claim. When inputs change, first run `check`, explain the drift, rerun fits and compare old and new predictions on the same held-out support. Never silently refresh a failed check.

To include the effective settings in a Markdown report, call `CalibrationDossier.appendix(io, dir)` after including the helper. Write a new report into a temporary buffer if it is itself in the ledger. See the [worked coconut case](../../../examples/calibration/pb121/) and [coffee tutorial](../../../docs/src/49-coffee-tutorial.md).

## Variants and the first report

One ledger owns one principal profile. Set `report = "report.md"` at top level to hash the final report **only at review time**. Keep it out of `files` so the appendix can be built before the first report exists. Geometry-only comparisons may additionally declare the exact changed values by path.

```toml
[[view]]
profile = "upright.toml"
changes = ["organs.Axis.branch.upturn_deg"]
why = "Compare a 42 degree rise with the original 7 degrees at fixed seed."
```

The audit checks effective value differences, architecture source name, FPA digest and products. Verify event parity in the Julia experiment itself. If the FPA changes, keep the recalibrated candidate separate, list the candidate files in `files` and review it as a new primary profile before adopting it.
