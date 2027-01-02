---
name: amapsim-calibration
description: Calibrate, add or revise a plant species, cultivar or architectural variant in AMAPSim.jl and PlantGeom. Use for FPA and TOML models, photographs, measured axes, literature, sparse evidence, growth checks and reproducible illustrated reports. Also applies to French requests for a calibration d’espèce or a maquette AMAPSim.
---

# Calibrate a plant with AMAPSim

Deliver a usable species folder and a reasoned account of what the evidence supports. A visual demonstration, a reconstruction at a known stage and a predictive growth model have different tests. State which one you are building. Keep analysis, fitting, simulation and report generation in Julia. Use Makie for plots and overlays.

## Start with the plant

For woody plants beyond the juvenile stage, [audit adult axes](references/growth.md#adult-axes) before tuning the mesh. Use `scripts/orders.jl` to check the realised hierarchy and the limits of the growth clock.
For grafts or changes of axis type, [map homologous axes and local frames](references/growth.md#transferring-between-architectures) before importing orders, rates or angles.
For lateral emissions, [separate eligibility, dormancy and multiplicity](references/growth.md#branching-by-cohort). [Audit rank direction and cohort turnover](references/growth.md#matching-repeated-inventories) before fitting a spatial trend.
For new shoots on old wood, [test release over successive growth units](references/growth.md#waiting-for-another-growth-unit) and distinguish bud selection from visible outgrowth.
For bursts across several arms, [test temporary and persistent effects](references/growth.md#shared-release-waves) on the same plants and intervals.
For runs of adjacent branches, [separate the Markov scan from shared selection](references/growth.md#selection-and-neighboring-sites) before changing an age curve.
For a peak in the middle of a branch, [check how sites move between zones](references/growth.md#tracking-sites-on-growing-bearers) before attributing it to a local branching preference.
For clustered shoots, [compare variation among plants, axes and shared insertions](references/growth.md#individual-variation-in-branching). Test sensitivity to individual plants before inferring a vigor effect.
Before sharing effects between traits, [separate the number of bearers, their growth and local allometry](references/growth.md#growth-of-the-bearing-axis).
For transplants, [separate the initial stock, field openings and surviving organs](references/evidence.md#early-cohorts-and-transitions). Test the size law and removal schedule separately on the realised plant.
For a bare stem or open lower crown, [check first insertion, posture and leaf retention](references/growth.md#lower-crown) on the same support before removing branches.
When laterals stop growing, [check foliage by distance from the tip](references/growth.md#foliage-on-arrested-axes) and compare age, local rank and ancestor rank at fixed insertion sites.
For a deficit in the upper crown, [separate vertical surface from visible returns](references/evidence.md#height-bands-and-occlusion) and test the component lengths and the local opening sequence.
For a partially hidden organ or a stiffness hypothesis, [check the endpoints, visibility and applied load](references/organ-endpoints.md) before adding length or fitting an elastic modulus.
For missing foliage in a volume, [bound reach and trace visible returns to the contributing ranks](references/spatial-reach.md) before tuning orientation or emergence.
For 3D scan fragments, [separate local inclination, curved length and bending](references/evidence.md#partial-axis-trajectories) on common support. Use [path_shape](scripts/path_shape.jl) with a physical span and an explicit vertical.
For unfolding leaves, [separate the bending law at rest from the loaded shape](references/evidence.md#opening-and-unloaded-bending) and track the same organ across opening and rank transitions.
For a crown comparison, [check the display mask and opening stage](references/growth.md#comparing-crowns) before changing mechanical parameters.
For a leaf area discrepancy, [audit blade dimensions and triangle areas](references/growth.md#blade-dimensions-and-triangle-areas) before tuning emergence, survival or blade size.
When changing growth rules, [check phase, persistence and renewal](references/growth.md#phase-persistence-and-renewal) at fixed time and again at comparable architecture.
For successive flushes, [separate the unit, site and elapsed clocks](references/growth.md#successive-units-and-local-expansion) before fitting organ dimensions.
For long-lived framework branches, [compare initial size and later growth](references/growth.md#initial-size-and-later-growth) before changing axillary release or adding a plant effect.

1. Locate the user's checkout, its active project, existing examples and data permissions. Find the closest **architecture** in `examples/profiles` or the user's dossiers. For a graft, separate rootstock, scion, axis identity and management history. A plagiotropic shoot can inform local rules without determining the seedling trunk or first fork.
2. Describe the branching orders, growth units, meristem fate, delays, phyllotaxy and event clock. Identify one plot or measurement that would disprove the proposed architecture. Choose a first observable stage. Reserve whole individuals, sites or ages for testing before fitting when possible.
3. Choose evidence **per decision**. Follow [evidence and tests](references/evidence.md). Prefer a platform's published trait table over remeasuring photographs. Verify units, definitions, missing observations, viewing directions and aggregation in the actual table. Distinguish model inputs from observations. A different cultivar can test plausibility, with its own limits.
4. Leave photo search and selection to the agent or observer outside AMAPSim. Accept a short external observation with source, stage, viewpoint, measurement and uncertainty. No image library or per-photo code is required. Use [projected measurements](references/photometry.md) only when useful. A render can test the tool and cannot independently validate its own model.
5. Create or extend one [reproducible dossier](references/dossier.md). Keep a baseline, data or authorised extracts, FPA, TOML, decision record, figures and report together. Prefer a shared Julia driver and a declarative case over a new script. Keep restricted material outside public repositories. Record access terms and checksums for unavailable originals when known.

## Build and challenge the smallest useful model

- With the repository's version-2 profiles use `read_profile`, `inspect_profile`, `available_models` and `describe_model`. Check the documentation in `docs/src/44-native-toml.md` and the worked coffee example under `docs/src/49-coffee-tutorial.md` before inventing new APIs. Resolve AMAPSim via `pkgdir(AMAPSim)` in Julia.
- Put development and the appearance of botanical sites in the FPA. Map the actual product names. A view can expand, orient or subdivide an emitted organ. A petiole, rachis and leaflets can share one source leaf. A display-only fruit needs an existing bearer and an explicit assumption about its timing. Do not silently substitute mesh counts for biological emissions.
- Reuse registered models in the profile TOML. Use `with_parameter` for controlled view variants, then `write_profile` to a new file beside its matching FPA. Two views of one plant share the simulation. Generate separate plants for independent draws. Keep stochastic geometry independent of the simulator's event stream.
- Pilot a real plant with a recorded seed, using `generate_plant`, `advance_to!` and `profile_geometry`. Verify counts, units, rank conventions and visible parts before scaling. Compare `event_table` before and after a geometry change. For FPA changes rerun the architecture. A passing schema check or identical events is an engineering check.
- For a sequence, follow [clocks and site identity](references/growth.md). Use `profile_series` on the actual frame grid and `profile_dimensions` for height and projected widths. See `examples/profiles/series.jl`. Check first and last sites, compressed ranks, lags and regression per axis. A regressing parent can carry a surviving child. Check source identities with `scripts/growth.jl`. Count contributing sources, visible blades and functional leaves separately. Compare the total silhouette and the measured organ using separate definitions.
- Reuse PlantGeom's `OrganMeshBuilder` for tubes, laminae and ellipsoids. Choose AMAPSim models by organ arrangement. Check what happens when the bearer never appears. For dense foliage try `foliage_detail=:canopy` on simple broad leaves and compare with full meshes before using the approximation for measurements.
- Check silhouettes at a common scale, rank profiles, paired differences, missing organs and age changes. Compare a simple baseline with the candidate on the same support. Report failed transfers. Check model area against the triangulated single face and perturb mesh resolution when fitting meshes. Use centimetres for native woody/grass geometry and metres for the current detached pinnate crown. Confirm in the checked-out exporter before conversion.
- For a series, build a stage table before fitting. Separate reference, fit and check images. Keep one plant or ambiguous photo group together. Prefer original pixels and published measurements over dimensions read from a laid-out plate. Simulate the same organ mask under plausible cameras and perturb the stage match. Keep a separate profile when transfer across cultivars or viewpoints remains uncertain. Show the closest failed alternative.
- For preview use `plantviz(p; ground=:auto)` with a compatible PlantGeom. Use the existing prepared scene if the user added ground. Check minimum height before rendering. An opaque floor can hide intersections. For studio output see `examples/profiles/README.md` for the separate RayMakie and Hikari project.

## Close the loop on every calibration

For a claim of maturity or a management scenario, [define the endpoint and
replay the intervention](references/growth.md#maturity-and-management). Include
the terminal meristem state, visible reproductive stage or production criterion,
and compare kept versus removed axes on the same initial architecture.

Before inferring a size or emergence law, [match the organ sample](references/growth.md#match-the-organ-sample).
Use `profile_parts` to link surfaces to emitted sites. Check the original
workbook's counts and a second measurement before applying a sampling rule.
Report a conditional fit with imposed ranks separately from a free prediction.

When a shoot group contributes excess area, [trace the source of each branch](references/growth.md#transferred-branch-cohorts) before reducing its frequency or dimensions. Check donor identity, incomplete rank tables and exposed length at arrest against counts and leaf stages.

When checking senescence, [separate expansion arrest, drying and loss](references/growth.md#green-area-and-physical-loss). Compare total and green area on the same cohorts. Recheck cover at independent viewing angles before adopting an area correction.

When consecutive leaves appear to emerge on one side, [trace the blade in the culm frame](references/growth.md#check-both-ends-of-each-blade). Check signed emergence, orientation of the developed tip and the camera view separately before changing phyllotaxy.

For a recovering crown, [separate green lifetime from emissions and dry stock](references/spatial-reach.md#predicting-green-frond-retention). Test future dates and omitted treatments before adopting a rule.

Before freezing a long trajectory, [check the site horizon, individual posture and transfer](references/spatial-reach.md#freezing-a-growth-series). Recheck the event clock after extending the FPA.

For an apparent phase error, [audit competing observations](references/evidence.md#diagnose-projections-with-multiple-observables) before fitting a delay. Check [borne ranks and first exposure](references/growth.md#thermal-clocks-on-tillers). Preserve the earlier profile and test the proposed correction against variables excluded from fitting.

For a continuing apparent stem, test whether axillary successors account for the observed rank sequence. Compare the [recurrent FPA example](../../examples/profiles/sympodium/README.md) with a single-axis control. For grasses, check [the posture and outline tables](../../examples/profiles/README.md#measured-grass-leaves), active axes and one-sided area before changing widths to match a photograph. Measure [periodic stand cover](references/stand.md) on the same population when field data exist. Keep separate seeds for individual variation and placement, paired across variants. Report the alternatives even when no variant wins on all responses.

Write the report in the user's language. Include the observable target, sources, assumptions, effective values, units, uncertainty, evidence figures, residuals or visual alternatives, conditions held fixed, predictions, failures and the Julia replay command. For external image estimates cite the observation record. For local measurements include an overlay when permitted. Show each fitted law against data and identify its implementation or label it a candidate. Audit the dossier before calling it reviewed.

Each iteration should identify what worked, what was missing, what was redundant and the smallest package change that would resolve an observed limitation. Keep species constants in profiles. Add generic developmental mechanisms to AMAPSim and reusable geometric or mechanical operators to PlantGeom only when justified. Preserve failed cases as tests where practical.

When a calibration teaches a reusable lesson, update the relevant reference or script and its tests **in this same skill** before finishing the task. Recheck a different architecture when the rule is meant to transfer. Keep species-specific findings in the dossier. Report which rules changed. Never publish private measurements, reports or correspondence as part of this feedback loop.
