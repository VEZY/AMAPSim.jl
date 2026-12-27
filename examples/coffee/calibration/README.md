# Calibrate Rubi coffee

Choose the question you want to answer. The first two exercises use the
numbers in this repository. Only the last one needs individual field files.

| Question | Input | Run |
| --- | --- | --- |
| What length multiplier matches mean leaf area? | Published S3 mean and 20 simulated trees | `RubiLeaves.fit()` |
| Which curve fits the mean branch diameters? | 20 groups of branches | `RubiGrouped.fit()` |
| Can the fitted law predict the diameter on a tree left out of calibration? | Ten original S3 trees or their verified tables | `RubiReplay.replay(source)` |

## Fit the diameter curve with Julia

Start Julia in this directory. This exercise uses only the standard library.
For a standalone copy, take `grouped.jl`, `diameters.jl`, `grouped_tests.jl`
and `branch_means.csv` together.

```julia
include("grouped.jl")
models = RubiGrouped.fit()
models.section
include("grouped_tests.jl")
```

To try your own groups, use `RubiGrouped.fit("my_groups.csv")`. Supply
the same three columns and units as in the example, with decimal points.

Open `branch_means.csv`. The first group contains 12 branches. Their
mean supported area is 3.90 cm² and their mean basal diameter is 1.70 mm.
Each row represents up to 12 branches sorted by area. The last row has
nine. The same means and counts drive the
[interactive plot](../../../docs/src/54-coffee-calibration.md).

The fit weights each mean by its group size. Put `x = area_cm2 / 100`.
The starting diameter is 1.45 mm. Coefficients and exponents below are
rounded. RMSE is the root mean squared error in the fitted group means.

| Model in mm | Group RMSE in mm |
| --- | ---: |
| `D² = 1.45² + 4.07965 x` | 0.71567 |
| `D² = 1.45² + 10.64633 x^0.51655` | 0.16841 |
| `D = max(1.45, 3.62678 x^0.22239)` | 0.17233 |

Keep the grouping in mind. Averaging hides differences between branches
and removes tree identities. The exponent fitted to the 237 individual
branches with equal weight per tree is 0.5270. The individual-tree errors
in the tutorial answer a different question about prediction.

## Calibrate leaf area in AMAPSim

Start a Julia session in the `examples/ecophysiology` project. With that
project active, run `import Pkg; Pkg.instantiate()` once. The examples below
locate their files through the local AMAPSim package.

```julia
using AMAPSim
folder = joinpath(pkgdir(AMAPSim), "examples", "coffee", "calibration")
include(joinpath(folder, "leaf_area.jl"))
fit = RubiLeaves.fit()
fit.scale
```

The example keeps the architecture, emergence times and sampled variation
of the 20 trees with seeds 2026–2045. It scales mature blade lengths by one
factor, computes area with the Rubi length equation and finds the factor
that matches the S3 mean. It then grows the same 20 trees again with the
adjusted trait distribution. The mean changes from 1.57403 m² to 1.56 m²
with a factor of 0.99519.

Try another target and inspect one tree with the fitted rule.

```julia
trial = RubiLeaves.fit(target_m2=1.4)
tree = RubiLeaves.grow_coffee(3; seed=2026,
    leaf_trait_distributions=RubiLeaves.leaf_rules(trial.scale))
```

This changes one assumption while leaving the gallery defaults intact.
A target of 1.4 m² is a sensitivity test. Matching a single mean does
not validate the model's leaf retention or variability.

## Reproduce the tree-by-tree analysis

Use the same Julia environment for both ZIP and tar inputs.
Set `RUBI_SOURCE` to an authorized local copy of either input, outside the
checkout. Keep the individual data private pending redistribution terms.

```julia
using AMAPSim
folder = joinpath(pkgdir(AMAPSim), "examples", "coffee", "calibration")
include(joinpath(folder, "replay.jl"))
result = RubiReplay.replay(ENV["RUBI_SOURCE"])
```

A single run accepts the original `opf_coffeeATPPP.zip`, a ZIP containing
the ten unchanged irrigated S3 OPFs, or `rubi-s3-v1.tar`. It regenerates
20 paired simulations and the emission histories, fits the foliage and
diameter laws on nine trees at a time, and compares every aggregate with
[`s3.mjs`](../../../docs/src/assets/rubi/s3.mjs). No field records enter
the website. Temporary inputs are removed when the call returns.

Expect 237 retained branches, 538.5 standing leaves and about 615.94
estimated emissions per tree. The power law gives 0.552 mm held-out RMSE
with current foliage and 0.555 mm including estimated losses. The latter
uses the observed foliage of the omitted tree. The fully simulated
alternative in the tutorial uses only its architecture.

Floating-point results are checked with tolerances of `1e-5` relative
and `1e-6` absolute. Counts and field names must match. The returned
`byte_identical` flag separately checks exact serialization. Pass
`output="/path/to/new/s3.mjs"` to save a verified copy. Use a new path.
To run the checks in a fresh session, include `runtests.jl` from this
folder. It skips the individual-tree run when `RUBI_SOURCE` is unset.

### Build the local artifact

With `RubiReplay` loaded, point `zip` at the original files and choose a
private destination outside the repository.

```julia
zip = ENV["RUBI_SOURCE"]  # original ZIP
bundle = RubiReplay.pack(zip, joinpath(dirname(zip), "rubi-s3-v1.tar"))
RubiReplay.replay(bundle.path)
```

The extractor checks the ten OPF contents against a single fingerprint.
The [artifact manifest](Artifacts.toml) checks the tree hash of the four
CSV files. It has no download URL. If the matching artifact is already
installed locally, `RubiReplay.replay()` can read it without a path.
The example does not install a copy in the Julia depot.

| Field table | What it contains |
| --- | --- |
| `axes-s3.csv` | 455 axes with parent information in the identifier, order, metamer count, basal diameter (mm) and supported area (m²) including daughter shoots. The fit sets aside 41 primary bases equal to 9 mm. |
| `troncs.csv` | 228 stem internodes with ranks from both ends, length (cm), recorded width and reconstructed end diameters (mm). The reconstructed profile cannot validate taper. |
| `sites3.csv` | 3,190 metamers with two possible leaf positions each, positive blade count and summed area (cm²). |
| `individus.csv` | Ten tree totals used to audit counts and areas. This table uses semicolons and decimal commas. |

The three simulated inputs are `trunk_sim.csv` (rank, length in cm and
diameters in mm), `paired.csv` (volume in cm³ and dry wood mass in g) and
`emissions.csv` (emergence in model horizons, offset from developmental
birth, mature length in cm and area in cm²). The leaf emergence time is
the later of leaf and bearer emergence. To refit from existing tables, call
`RubiReplay.calibrate(field_dir, sim_dir)` with the directories containing
the four field tables and the three simulation tables respectively.

## Evidence and data access

- [Pérez Molina, 2018, table 2, PDF pp. 105–106](https://locus.ufv.br/bitstreams/be1cdf4c-2e3c-433c-9aae-e91ee0bbc71c/download#page=105)
  supplies the Rubi MG1192 means transcribed in [rubi.csv](rubi.csv).
  Each row represents a different destructive harvest. S1 precedes
  treatment separation. Later rows use the irrigated series. Model
  horizon 3 is a structural match to S3 at 352 days after planting.
- [The methods, PDF pp. 84–86](https://locus.ufv.br/bitstreams/be1cdf4c-2e3c-433c-9aae-e91ee0bbc71c/download#page=84)
  describe the allometry and OPF reconstructions. The original archive
  supplied separately by Jean Dauzat includes both Rubi and IAPAR 59.
  Only ten Rubi S3 reconstructions contribute to this artifact.
  In those files the 638 leaf records per tree include empty positions.
- [branch_means.csv](branch_means.csv) contains the grouped AMAPSim
  analysis of those ten trees. These group means are derived results,
  distinct from the means in the thesis. The raw OPFs and individual
  tables have no confirmed public deposit or redistribution license.
  The package license covers the example code. A future data release
  needs its own citation, version, terms and verified download.

The [UFV original-file inventory](https://locus.ufv.br/server/api/core/bundles/83ec162f-5dcd-48ed-beeb-a9e5476ad266/bitstreams?size=100)
lists the thesis PDF. A separate [Zenodo study by Mielke et al.](https://doi.org/10.5281/zenodo.3774686)
provides a CC BY 4.0 leaf-area dataset and R code for 563 leaves. It
models area from length times width. It supplies no OPF trees and plays
no part in this calibration.
