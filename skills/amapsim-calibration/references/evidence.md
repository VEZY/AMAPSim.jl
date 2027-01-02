# Choose evidence for a specific rule

## A ladder of claims

| Available support | Defensible result | Figure and check |
| --- | --- | --- |
| Repeated observations of individuals | Transition rates, lags, expansion or loss if the same site is identified | Show aligned trajectories, residuals by stage, unseen plants and a withheld age |
| Destructive harvests or 3D reconstructions | Distributions by stage, rank and axis class | Keep cohorts separate. Cross-validate by plant. Compare chamber, treatment and site effects before transferring |
| A published law or summary | Transfer within its stated domain, with explicit unit conversion | Cite authors, year, DOI or stable link, table, equation, sample, and the transformed target. Plot the source curve at the adopted values. Keep SE distinct from individual SD |
| Agent or observer summaries of photographs | Projected lengths, ratios, directions, counts or bounds | Cite the source note and its uncertainty. A matching annotated view is optional. See [photometry](photometry.md) |
| Automated phenotyping | Measured trait distributions at stated stages and viewpoints | Check the data dictionary against actual values. Compare measurements computed on the same support and show dispersion at each stage. |
| Individual tables from another simulator | A tested transfer of model inputs | Match counts and identifiers, list rejected cases and keep a separate comparison against real observations. |
| Few traits, related species or a botanical description | Constrained prototype | Distinguish borrowed laws from species anchors. Show low, central and high scenarios at fixed camera and seed |
| No species measurements or images | Illustrative architectural hypothesis | State the architectural analogue, assumed scale and unsupported choices. Show alternative postures and the observations that would change the design |

Prefer primary datasets, existing local records and open sources. Search beyond the initial reference when research is in scope. Log unsuccessful searches briefly. Do not equate references to the same experiment with replication. Resolve conflicting sources by cultivar, treatment, age, definition and protocol before pooling. Save the original field names, units, filters, exclusions, extraction date and a checksum. A value from an OPF mesh, a recorded attribute and a field measurement can be three different quantities.

For an unmeasured species, start with the fewest defensible rules. If only a relative shape is known, choose a clearly marked nominal scale, preserve dimensionless ratios, test ranges and give the result low confidence. Do not fabricate points, confidence intervals, stages or references. No-data mode still needs a decision record, a Makie figure and a rerunnable model. For incomplete material such as a single scion, report an axis analysis with explicit missing requirements instead of inventing a whole-plant profile.

## Check whether the example plant represents its cohort

1. Start with one reproducible plant. Where individual records exist, rerun
   the same pipeline on each usable architecture. Retain the identifiers,
   failure reasons and denominators. A missing parent, reversed clock or
   entire excluded group can bias an apparent agreement.
2. Measure at least two complementary features. For example, projected width
   divided by height describes the outline. The union of visible triangles
   divided by the enclosing rectangle measures how much of it is occupied.
   The same width can hide a large deficit in the area of leaves.
3. Use a single definition and observation clock throughout. Separate the
   ratio of mean measurements from the mean of per-view ratios. Group views
   within a plant before comparing individuals. Label any mismatch between
   simulated individuals, plant means and genotype means.
4. Report a central interval, actual sample size and the fraction of cases
   outside it at each stage. Check camera orientation and mesh resolution
   before attributing the difference to organ size. A panel from another
   trial is a plausibility check. Avoid tuning a cultivar to that panel
   unless the transfer can be justified independently.

## Check the downloaded observations

1. Keep the source identifier, revision, rights, original checksum and local SHA-256. Open the payload and check its schema. Mark a restricted file as metadata only. Record the selected subset and the reason for selecting it.
2. Name the experimental unit and stable keys before counting samples. A measured plant, its point cloud, its reconstructed graph, and several stochastic reconstructions share one identity. Keep all versions in one partition. Compare overlapping exports on typed keys and values. Reject duplicate keys that would join events from different years.
3. Check one hand-labelled organ from root to tip. Verify vertex identifiers, coordinate units after import, branch order, and whether a count refers to one side or both. Recompute lengths and triangle areas from the mesh. Compare like tissues and state whether petioles, stems, spears or non-green surfaces enter either measure. Check axes against radii and diameters before using a projected area.
4. Separate the plant age at observation, the serial position at organ formation and the current rank from the apex. Record whether the newest open organ is rank zero or one and whether the count starts at germination or planting. Test an offset against paired dates before changing a rate. A law compared with a table from the same trial is an internal check.
5. Inspect time increments, identical runs across replicates, overlapping cycles and missing events. A cut, a break and a natural loss are different outcomes. A lag between spear appearance and leaf opening is different from the interval between consecutive openings. Report the number of plants underlying each lag. Preserve unpaired observations for censoring analyses.

## Transfer parameter vectors across model versions

Match the length, unit and direction of each vector to its reader and the
first and last organs generated. Check multiline arrays for truncation.
For an allometry, convert the slope as well as both variables and reconstruct
the predictions for each input. A numerical match to a commented formula
suggests a possible origin. Check the code path separately. Distinguish potential
dimensions from organ expansion, visible diameters from mechanical sections,
and per-side counts from whole-organ counts. If the ordering remains unknown,
replay both directions while holding events and the random seed fixed.
Compare the resulting dimensions, areas and counts. Keep both runs as
sensitivity analyses until the direction is supported by identifiers.

## Compare the same individuals and anatomical support

Use [the Julia sampling helpers](../scripts/samples.jl) with vectors of
observations grouped by plant. Call `check_partitions(train_ids, test_ids)`
on the highest unit that must stay together, such as genotype, province or
plot. The check fails for overlaps or an empty partition. Keep a record of
plant groups with missing traits. Exclude these only from the affected metric.

- If the target is a typical plant, call `plant_distribution(groups)`. Each
  plant contributes one unit of mass divided equally among its eligible
  organs. Report the mean, quantiles, spread within plants and spread of
  individual means. For measurements of a pooled organ population, justify
  the weights separately. Distinguish an improved distribution from an
  improved prediction of a particular individual's mean.
- Before inferring death or loss from repeated surveys, intersect IDs across
  dates and compute changes within survivors of the sampling scheme. Count
  missing individuals separately. Report an empty intersection explicitly.
- For a grass leaf, record the date at which both the blade and its bearer
  exist. If expansion starts then, check that the simulated leaf count at the
  intended stage agrees with the visible mesh. Compare all candidate clocks
  with the same observation operator.
- For a woody canopy, distinguish the lowest visible blade point, the
  insertion of the lowest primary carrying foliage in its descendants and
  the first attached woody branch. Check the field definition before
  estimating self-pruning. Measure diameter at the documented position along
  a segment, and branch angles in the local frame of the parent stem.
- Report signed errors by stage as well as a mean absolute error per organ.
  Cancellation can make a sum worse even when most individual errors fall.
  Summed rank medians need not describe simultaneous area.

## Fit in biological coordinates

Before fitting, cross-check the units in table headers against the methods, abstract and numerical magnitudes. A girth mistaken for a diameter introduces a factor of π. Report conflicting values, explain the adopted field and retain the alternative. If published area closely follows a shape factor times blade length, width and leaf count, check for shared inputs before treating area as independent evidence.

For a parameter table exported by another simulator, record the exact revision, plant and selection. Reconcile the original and selected counts of axes and ranks, including regressing axes. State which stages the selection changes. Holding out other rows of the simulator can test transfer inside that dataset. It provides no independent evidence of field accuracy.

Length alone can leave a reproductive organ much too narrow. When a projected area is available, check the silhouette of the matching parts (e.g. exclude awns if specified). Take the union of projected triangles to avoid counting overlaps twice. If the orientation is unknown, sweep side views around the organ axis, give the range and repeat at finer resolution. A width scale fitted to mean projected area is a constraint. Reserve another organ or view for checking, and identify any shared target.

Use [the Julia silhouette helper](../scripts/silhouette.jl) with world-space meshes from `PlantGeom.refmesh_to_mesh`. Pass orthogonal unit vectors, an origin and bounds padded in scene units. Example for parts of one organ in centimetres, using its axial direction as the vertical. Increase the window if clipping is reported.

```julia
using LinearAlgebra
include(joinpath(pkgdir(AMAPSim),"skills","amapsim-calibration","scripts","silhouette.jl"))
meshes = AMAPSim.PlantGeom.refmesh_to_mesh.(parts)
vertical = normalize(tip-base)
horizontal = normalize(cross(vertical,view_direction))
result = CalibrationSilhouette.silhouette(meshes; origin=base, horizontal, vertical,
    xlim=(-2,2), ylim=(-1,9), pixels_per_unit=100)
```

Here `result.area` is in cm². Plot `result.mask` with Makie and a data aspect ratio of one. With unknown orientation, disclose the rule for averaging projections, including angular steps. This helper implements orthographic projection only. For field photographs with perspective, see [photometry](photometry.md).

- Define organ identity, order versus physiological age, rank origin and direction, degree versus radian, insertion relative to the local bearer versus elevation, blade versus petiole, diameter versus radius, single-face versus projected area. Keep zeros, missing observations, empty sites, pruning scars and unexpanded organs distinct.
- Separate how many buds were eligible, initiated, emerged, elongated and retained. Count developed axes via unique owning axes of actual internodes. A missing rank attribute cannot establish absence. Reconcile those counts with denominators before optimising. Separate simulations of the same seed from replicated individuals.
- Fit the simplest useful baseline. Test rank, age or cohort only when observed. Show sample sizes, fitted equation, uncertainty, residuals and failures by class. Estimate dependence between opposite shoots and between successive internodes. Preserve decussation when pair lengths differ. Rigidly jittering all leaves can hide the wrong mechanism.
- Compare a shared model against stage-specific fits at common ranks. Missing overlapping ranks limit inference. A chronosequence does not identify individual growth. Do not map internal development time onto days without a clock test. Avoid inferring abscission from a single absent leaf.
- In grafted cacao the local shoot can have a basal cataphyll zone and a foliage zone. Keep graft position and genotype separate. Compare the sum of zone lengths to the direct growth-unit estimate, since a product of fitted means ignores covariance. Leaf inclination, shoot angle, flowering cushion occurrence and pod production need separate evidence.

## Diagnose changes across scales

- [Decompose the area error](area-attribution.md) before scaling a blade.
  Compare triangle sums with the field sampling method. For a compound
  leaf, count both sides explicitly. Convert a width measured at a known
  position into a maximum using the width profile at that position.
- Separate a conditional allometry that uses destructive fresh mass from a
  prediction by emergence index. Report the observed range and keep a plant
  together when holding out samples. A power law for juvenile organs needs
  new evidence before extrapolation to adult organs.
- For crowns, align serial insertion index, the start of opening and the
  first fully unfolded rank. Check the lowest leaflet separately from basal
  stubs and report the visible area lost to each retention threshold. A
  display cutoff does not establish a date of branch loss.
- Report height, first foliage height, crown depth and live area on the
  same trees. Check the area per metre of crown depth. Test extrapolation
  from multiple early cutoffs and distinguish these predictions from
  rechecking late ages inspected in a previous iteration.

## Validate what will be used

Partition by individual first, then test transfer by age, treatment or site. If there are too few plants, use leave-one-plant-out where identifiable or say the test is in-sample. Preserve held-out groups when refitting. Report uncertainty at plant level. Compare free output with conditional output separately. A total can be right while its components are wrong.

Show at least one plot on the **actual simulated geometry** when possible. Check the same support in the data and the view. Report triangulation settings, variation with resolution, leaf-area units, plant height, spread with and without foliage, occlusion and intersections. For an image sequence, hold the camera and scale fixed. For time differences preserve one simulation and persistent organ identity. Only compare reference photos with permission.

Set confidence for the stated target, not for the species. Low covers untested assumptions, tenuous transfer or severe ambiguity. Medium can mean an identified estimate with limited sample or restricted transfer. High needs independent support in the declared domain. Explain the rating, failure conditions and the next observation that could overturn it.

## Diagnose projections with multiple observables

When two accounts of one experiment disagree, keep separate targets. Match cultivar, treatment, year, units, sowing versus emergence, temperature origin and counting rule. Check shared dates against another observable. Digitise observations separately from simulated lines and perturb both pixel coordinates. Preserve competing matches at closely spaced visits. Two publications of one experiment help audit transcription but provide only one experiment.

For a timing discrepancy, replay the unchanged sample, then change attachment alone, first exposure alone and the entire calendar separately. Compare the rise and decline. Refit with consecutive date blocks held out and report errors on those blocks. Keep excluded individuals separate when a shift restores chronological order. Changing the set of individuals and the clock together confounds both effects. Compare [vertical and oblique projections](stand.md) with leaf area on the same plants and report the tissue mask for each.

Prefer a matched treatment for destructive leaf area, overhead cover and observed active axes. Report replicate dates, exclusions, density, spacing and whether the same material supplied parameters. A different cultivar panel tests portability. For side views, compare projected area divided by squared height, perimeter divided by height, and twice area divided by perimeter and height. These distinguish a short visible contour from a narrow silhouette only conditionally on segmentation, viewing angle and resolution. Repeat across plausible pixel scales before changing dimensions.

Trace the error from event clocks to organ surface to projected union. Hold architecture fixed and cross posture with outline and drying. Check individual effects with different seeds between plants and paired seeds between variants. Separate the placement seed from organ variation. Compare full and compact geometry, doubled pixel density and a second plot layout. Report whether camera masks select green tissue, all plant parts or shadows. Record unknowns where the acquisition protocol is incomplete. An improvement on one projection does not establish a correct leaf area or field population.

## Allometry, stem establishment and pruning

When a model transfers P = qR, compare the predicted P using measured R
and using simulated R. Confirm that P and R use the same landmarks and
distinguish a straight chord from a curved axis. For the same paired
sample, the magnitude of mean(P) − mean(q) mean(R) cannot exceed
sd(q) sd(R). Allow for rounding before rejecting compatibility. If the
bound fails, keep tables and digitised figures as separate targets.
Report sensitivity to rank and test each correction on withheld groups.

For palms distinguish nursery age from time in the field. Label bare
diameter, girth divided by π, height above ground and inclusion of old
leaf bases. Check whether stem height refers to a numbered insertion.
Compare the whole trajectory and the opening count at half diameter.
Agreement at the plateau gives little information about early thickening.

Count openings and exits independently. Record missing exits, imputed
opening dates and gaps within a crown. Test paired interventions without
changing the rank clock or the fruit window. Inspect the rachis and
leaflets below the soil plane separately, including the area of partial
triangles. Contrast posture at fixed rank with removal at fixed posture.
Verify that skipped stages do not resurrect leaves, and that removing
a blade keeps any fruit with its bearer unless harvest was specified.

### Relate field landmarks to the simulated mesh

- Reconstruct calendar age from planting and visit dates. Sum interval
  counts once per observed plant and visit. Do not count repeat leaf
  rows as additional openings. Check the first and last intervals and
  report nursery time separately. A fixed phyllochron is a sensitivity.
- Identify the landmarks at both ends of each measurement. Record
  insertion, visible emergence, junction and tip separately. Check for
  systematic differences between competing height fields within each
  family. A spatial gradient along a crown is not a time series. Compare
  it with the time when the same phytomer reaches the reference rank.
- Before scaling a ratio, hold the measured denominator fixed and match
  the rank distribution. Repeat with the simulated denominator. Examine
  the same leaf at successive visits before calling an apparent change
  in exposed length growth. Hold out entire trees and later visits.
- Use within-tree slopes, counts by landmark and individual landmark
  substitutions. Check both basal and terminal angles on an independent
  curve with a measured origin and length. Score the final mesh again
  after contact, including the fraction of leaves needing a correction,
  correction angles, partial triangle areas and any infeasible stages.
- Compare relative blade widths at the sampled positions before using
  area alone. Test maximum width, integral, folded mesh area and whole
  crown surface separately. Verify both diameters of the junction ring
  in the rendered geometry. Keep a reference run of the source model
  and document units, rank indexing, defaults and parameter overrides.
- For terminal directions, score the last segment, the preceding one
  and chords over the same physical distances across meshes. Inspect
  jumps, load-step clipping and signed perturbations of initial twist
  before fitting stiffness. A zero-twist control can suppress a failure
  mode while masking real variation. Keep it as a diagnostic unless
  independent measurements support the change.

## Rotation of compound leaves

- Locate the insertion on the stem, the petiole–rachis junction and the
  terminal section separately. A measured slope under load is a proxy for
  initial roll. Record instrument axes, sign looking direction, compass
  versus mathematical azimuth and any conversion to local rotation. Test
  the instrument on a tilted surface if the projection is ambiguous.
- Pair sections within the same leaf. Report signed values, absolute
  amplitudes, zeros and the within-leaf difference. Separate rank, plant
  age and distance along a leaf. Normalised distances can inform a shape
  hypothesis. They cannot establish an angle scale without a length model.
- Check zero and small perturbations of both signs, equal bilateral loads,
  reversed loads and normal offsets. Refine both the axis and load steps.
  Log torques, clipping, end stiffness and the contribution of the last
  interval. Recheck bending, ground contact, actual triangle orientation
  and projected area before accepting an apparent improvement.
- For empirical profiles, withhold whole plants and test clustering and
  handedness separately from amplitude. Keep random assignments attached
  to a phytomer as its rank changes. Report the first observed rank,
  tail assumptions and the age range. Label cross-campaign combinations
  as sensitivity trials unless there are matched observations.

## Check the section law before transferring a modulus

- Recover the test fixture, gauge length, lever, tare and angle unit.
  Record whether the fitted quantity was a torque–angle slope, a
  rigidity or a modulus derived using a particular section model.
- Cross the old and new section laws with the old and new load arms.
  Repeat with rigidity preserved at the stations and between them.
  A constant-modulus comparison tests sensitivity. A defensible material
  update requires the original measurement and its geometric convention.
- Check the torsion constant on simple sections and against an independent
  solution. Distinguish the assumed contour, its raster and the anatomy.
  Compare triangle-weighted centres with measured projected silhouettes.
  State assumptions about density, folding, offsets and the unloaded path.
- Keep same-leaf and cross-campaign evidence separate. Where possible,
  score the sign and normalized progression on leaves with paired
  measurements. Report the range over alternative load donors separately
  from uncertainty across recipient trees. A closer amplitude mean can
  coincide with worse signed errors. Preserve the existing empirical
  profile until a mechanism predicts the held-out observables.

### Refit mechanical properties from a loading test

- Join a specimen to its own geometry by campaign, date, plant, organ rank
  and section. Check the sequence numbers inside each cycle before removing
  exact repeats. A later reading at the same load may be the unloading
  branch. Keep date mismatches and missing returns visible.
- Reproduce a documented example with the original units, instrument
  offset, arm or wheel radius, free span, regression direction and section
  discretization. Report the measured slope, torque stiffness and effective
  material modulus separately. Compare the loading and return fits on
  exactly the same complete specimens.
- Record where the jaws sit relative to the measured sections. For a
  constant torque, compliance integrates the reciprocal of local torsional
  rigidity. Vary taper and jaw placement before adding a positional trend
  to a material parameter. Check how far the measured support extends
  towards the tip.
- Distinguish insertion, clamp and tip. A centreline alone does not measure
  cross-section roll. Test zero and tiny signed rotations with measured,
  mirrored and symmetrized loads. Check for discontinuities and clipping.
  Check chord length against arc length before fitting stiffness.
- Hold out the same plant across both the rig and the field. Keep a
  same-specimen conditional replay separate from prediction. Show errors
  per organ alongside the mean shape. Count reused loads as scenarios
  and report sensitivity to the unmeasured distal geometry.
- For bending tests, identify both the loading heads and the gauge
  location. Use the actual load split and the unit-load moment at the
  gauge when integrating compliance. Keep a flat displacement series
  unidentifiable, and distinguish a final unloaded reading from a
  paired return to the first applied force. Compare initial orientation
  and local stiffness perturbations separately before interpreting a
  tip-height residual as a distal material effect.
- For an unloaded axis, record the clamp, tangent footprint, material
  stations and load history. A detached organ still carries its own weight.
  Compare each cut end to the same material point before cutting. Do not
  stitch points from successive cuts into an unloaded centreline. Track
  support motion and rotation, residual loads and recovery time.
- Fit initial inclination, distributed rest curvature and stiffness as
  competing hypotheses. Remove each validation plant from all mechanical
  benches as well as geometry fits. Inspect paired differences, numerical
  resolution and sensitivity directions. Check held-out local tangents,
  tip positions, bending and signed twist independently. Rotation around
  the tangent requires transverse markers or a material frame. A good
  centreline fit cannot validate twist. Label shapes proposed after looking
  at validation residuals as exploratory until tested on new material.
- Treat organ rank as a relative age proxy until opening dates or a
  validated emission clock are linked. Confirm which end of the sequence
  is youngest. Compare insertion and terminal angles on the same organs,
  including the within-plant trend of their difference. Show coverage of
  terminal readings by rank and test whether the base angle differs among
  organs with an available tip. Sparse accessible tips can bias age laws.
- For a rank-dependent parameter, refit a constant control and a monotone
  alternative on identical training plants. Hold out entire genotypes or
  campaigns as well as plants. Keep any empirical tip template out of the
  load calculation if it was fitted on the test observations. An angular
  improvement need not transfer to chord directions on another survey.
  In a laser scan, match plot, tree, date and rank independently of fit.
  Bright points alone cannot establish the identity or roll of an organ.
- When a change in section geometry alters twist, cross it with loading
  at constant total mass. Hold the rest law fixed first, then refit it in
  the same training folds. Check for boundary estimates and compensating
  parameters. Compare balanced and asymmetric loads at zero input roll.
  Separate roll at a measured section, longitudinal change in roll,
  phyllotactic handedness and the initial condition used by the solver.
- Unmatched donor loads are alternative scenarios on the same organ.
  Report error per scenario, error of the ensemble forecast and a
  distribution score against held-out empirical baselines. Preserve
  dependence within trees and test sensitivity to donor selection.
- Keep juvenile clocks distinct. Record germination, planting, already
  present sites, cumulative openings and surviving organs. Test the
  allometry index separately from adding or removing nursery organs.
  Audit inherited library defaults for prior fits on the target trial.
- For terrestrial scans, keep the acquisition frame and sensor provenance.
  Check registration against independent objects and targets. Test
  rotations of symmetric frames, leave out stations and perturb the soil
  datum and crop. Show discarded returns, match masks, angular sampling
  and occlusion on simulated meshes, and report upper quantiles separately
  from maxima. Never identify a plant from agreement with its prediction.
  Repeated views of a plant do not increase the biological sample size.
  To separate global direction from shape, compare chord elevation and
  signed normal displacement at the same fractional arclength.

## Early cohorts and transitions

- Freeze the opening convention and origin of each count. Recover the
  fixed site from cumulative openings minus current rank plus one. Test
  index shifts independently of physically including pre-existing leaves.
  Separate plant age, observation dates, appearance and full expansion.
  Label inferred initial stock and any simulated loss schedule explicitly.
- Fit potential size on fully expanded organs. Compare a local law with
  the inherited curve and with a transfer from another trial. Hold out
  whole trees and later visits. For pinnate crowns, `Leaf.allometry`
  can join an early line to a complete reference table. Check field
  indices on the MTG, including a cut and the first sites on the join.
  Test the serialized profile on reserved leaves, not only the raw fit.
- Check continuity and changes to other traits, including leaflet number,
  width, area, mass and the last affected cohort still present. Report
  target-dependent approximations such as rectangular area computed from
  the measured lengths and widths. Avoid treating them as independent data.
  Compare virtual and real scans at matched resolution and censoring,
  including the mass of returns in height bands as well as the tip height.

## Height bands and occlusion

- State which segment is measured, including whether the basal section
  is hidden. Compare longer axes at fixed blade dimensions, the same
  perturbation with dependent allometries and changes of posture alone.
  Preserve the measured length and the developmental history as controls.
- Compare opening, expansion and orientation at a named insertion. If an
  organ has reached full length, accelerating extension can be neutral
  at that visit. Test another phase. When adding expanding organs, match
  the opened count and identify any change in underlying emission time.
  An angular progress variable need not equal a fraction of open leaflets.
- Use `scripts/height_area.jl` to clip triangles at fixed elevations.
  Track one-sided area, including occluded surfaces, by organ and rank.
  Then simulate the observation process. Keep the nearest return per ray
  in an opaque model. Allocate a voxel shared by parts only once and
  verify the sum of contributions after masking. Report both counts
  and proportions, since a changed denominator can reverse the result.
- Split each height band by distance to the axis, perturb the estimated
  centre and compare multiple views. A correct total can coexist with
  too few returns near the apex and too many near the outer boundary.
  Do not infer leaf area or a causal mechanism from voxel occupancy.

## Partial axis trajectories

- Record the scanner frames, units, ground, base position and vertical. Check
  the sensitivity of central occupancy to radius, re-centring and removal of
  individual stations. A vertical fitted to equipment is a proxy. Distinguish
  the initial crop centre from the plant axis. Report a radial distribution
  alongside any binary central classification.
- Keep insertion, organ junction and distal endpoint as separate landmarks.
  Make an observability table for each under the actual height masks. Verify
  retroreflectors against the acquisition protocol and independent views.
  A bright return alone cannot identify a landmark. Check that removing
  artificial structures has not also erased the organ of interest.
- Reconstruct locally from disjoint sets of views. Match overlapping sections
  in 3D. Save both reconstructions, their disagreement, all rejections and the
  line actually compared. Repeated splits of the same acquisition do not
  produce independent specimens. Mark guided traces as exploratory. Distinguish
  nearby foliage from an axis by scanning a labelled synthetic plant, hiding
  the labels for extraction, and scoring geometry against the same organ.
  Report misses as well as precision, including a different set of geometries.
- Pass ordered 3D points in consistent units to [path_shape](../scripts/path_shape.jl).
  Compare equal physical spans at both ends and compare variants over the
  same visible interval. Report arc, chord, local elevations, signed decline
  and 3D turn separately. A visible end is not necessarily a biological end.
  Do not calibrate an insertion angle or an entire organ length from a middle
  section. Test a straight segment against a curve on held-out views.
- Perturb length, initial direction, endpoint direction and the distribution
  of turning along the arc independently. A change to the initial tangent
  with fixed tip direction also changes bending. Preserve the organ clock
  and check unaffected geometry. Loaded shapes alone do not identify
  rest curvature, stiffness, loads or torsion. Keep hypotheses separate
  from accepted calibration and record which data were already fitted.

## Opening and unloaded bending

- Identify which model supplies the tangent at the end of the petiole.
  Distinguish the inclination to the vertical from a relative angle at the
  joint. Record the solver mode explicitly. A prescribed path specifies
  the entire axis and cannot independently validate a mechanical model.
- Follow a persistent phytomer ID across opening. Use the existing opening
  clock, record any nonzero initial value and test full opening and the next
  change of rank. Compare fixed and opening-dependent distributions of
  turning at equal length, basal tangent and total turning in the prescribed
  or unloaded state. In a loaded state, let the terminal angle respond.
- For a rest-shape hypothesis, cross amplitude, distribution and load.
  Include a straight unloaded control, verify zero-amplitude equivalence,
  record added loads separately from organ mass, compare against the
  solver before ground correction, and revisit mature organs. Check event
  identity and the coordinates of organs outside the intervention.
- Repeat virtual scans before and after the target phase. Report central
  and outer counts, continuous radii and height quantiles together. Test
  thresholds, view poses and mesh resolution. Reusing the same station
  set, varying the model family or shifting the phase adds no independent
  validation plants. Keep any parameter supported only at one phase
  explicitly exploratory.
