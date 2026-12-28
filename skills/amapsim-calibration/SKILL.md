---
name: amapsim-calibration
description: Calibrate, add or revise a plant species, cultivar or architectural variant in AMAPSim.jl and PlantGeom. Use for FPA and TOML models, photographs, measured axes, literature, sparse evidence, growth checks and reproducible illustrated reports. Also applies to French requests for a calibration d’espèce or a maquette AMAPSim.
---

# Calibrate a plant with AMAPSim

Deliver a usable species folder and a reasoned account of what the evidence supports. A visual demonstration, a reconstruction at a known stage and a predictive growth model have different tests. State which one you are building. Keep analysis, fitting, simulation and report generation in Julia. Use Makie for plots and overlays.

## Start with the plant

1. Locate the user's checkout, its active project, existing examples and data permissions. Find the closest **architecture** in `examples/profiles` or the user's dossiers. For a graft, separate rootstock, scion, axis identity and management history. A plagiotropic shoot can inform local rules without determining the seedling trunk or first fork.
2. Describe the branching orders, growth units, meristem fate, delays, phyllotaxy and event clock. Identify one plot or measurement that would disprove the proposed architecture. Choose a first observable stage. Reserve whole individuals, sites or ages for testing before fitting when possible.
3. Choose evidence **per decision**. Follow [evidence and tests](references/evidence.md) for measurements, published parameters, mixed evidence or no data. For photographs use [projected measurements](references/photometry.md), `scripts/photometry.jl` for traces and `scripts/photo_comparison.jl` for bounds, matched projections and group splits. A render is useful for testing the tool, never independent evidence for its own model.
4. Create or extend one [reproducible dossier](references/dossier.md). Keep a baseline, data or authorised extracts, a Julia driver, FPA, TOML, decision record, figures and report together. Keep restricted inputs and derived material outside public repositories until sharing rights are clear. Record access terms and checksums for unavailable originals.

## Build and challenge the smallest useful model

- With the repository's version-2 profiles use `read_profile`, `inspect_profile`, `available_models` and `describe_model`. Check the documentation in `docs/src/44-native-toml.md` and the worked coffee example under `docs/src/49-coffee-tutorial.md` before inventing new APIs. Resolve AMAPSim via `pkgdir(AMAPSim)` in Julia.
- Put development and the appearance of botanical sites in the FPA. Map the actual product names. A view can expand, orient or subdivide an emitted organ. A petiole, rachis and leaflets can share one source leaf. A display-only fruit needs an existing bearer and an explicit assumption about its timing. Do not silently substitute mesh counts for biological emissions.
- Reuse registered models in the profile TOML. Use `with_parameter` for controlled view variants, then `write_profile` to a new file beside its matching FPA. Two views of one plant share the simulation. Generate separate plants for independent draws. Keep stochastic geometry independent of the simulator's event stream.
- Pilot a real plant with a recorded seed, using `generate_plant`, `advance_to!` and `profile_geometry`. Verify counts, units, rank conventions and visible parts before scaling. Compare `event_table` before and after a geometry change. For FPA changes rerun the architecture. A passing schema check or identical events is an engineering check.
- For a sequence, follow [clocks and site identity](references/growth.md) and run `scripts/growth.jl` on the actual frame grid. Check the first and last sites of each axis, compressed or regressing ranks and time lags. Count contributing sources, visible blades and functional leaves separately. Reconcile paper headings with the methods and text before converting units.
- Check silhouettes at a common scale, rank profiles, paired differences, missing organs and age changes. Compare a simple baseline with the candidate on the same support. Report failed transfers. Check model area against the triangulated single face and perturb mesh resolution when fitting meshes. Use centimetres for native woody/grass geometry and metres for the current detached pinnate crown. Confirm in the checked-out exporter before conversion.
- For a series, build a stage table before fitting. Separate reference, fit and check images. Keep one plant or ambiguous photo group together. Prefer original pixels and published measurements over dimensions read from a laid-out plate. Simulate the same organ mask under plausible cameras and perturb the stage match. Keep a separate profile when transfer across cultivars or viewpoints remains uncertain. Show the closest failed alternative.
- For preview use `plantviz(p; ground=:auto)` with a compatible PlantGeom. Use the existing prepared scene if the user added ground. Check minimum height before rendering. An opaque floor can hide intersections. For studio output see `examples/profiles/README.md` for the separate RayMakie and Hikari project.

## Close the loop on every calibration

Write the report for the user in their language. Include the observable target, sources, assumptions, effective values, units, uncertainty, evidence figures, residuals or visual alternatives, conditions held fixed, predictions, failures and the exact Julia replay command. Include an image with landmarks for image estimates. Show each fitted law against data and identify its implemented path or label it a candidate. Audit the dossier before calling it reviewed.

Each iteration should identify what worked, what was missing, what was redundant and the smallest package change that would resolve an observed limitation. Keep species constants in profiles. Add generic developmental mechanisms to AMAPSim and reusable geometric or mechanical operators to PlantGeom only when justified. Preserve failed cases as tests where practical.

When a calibration teaches a reusable lesson, update the relevant reference or script and its tests **in this same skill** before finishing the task. Recheck a different architecture when the rule is meant to transfer. Keep species-specific findings in the dossier. Report which rules changed. Never publish private measurements, reports or correspondence as part of this feedback loop.
