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

## Validate what will be used

Partition by individual first, then test transfer by age, treatment or site. If there are too few plants, use leave-one-plant-out where identifiable or say the test is in-sample. Preserve held-out groups when refitting. Report uncertainty at plant level. Compare free output with conditional output separately. A total can be right while its components are wrong.

Show at least one plot on the **actual simulated geometry** when possible. Check the same support in the data and the view. Report triangulation settings, variation with resolution, leaf-area units, plant height, spread with and without foliage, occlusion and intersections. For an image sequence, hold the camera and scale fixed. For time differences preserve one simulation and persistent organ identity. Only compare reference photos with permission.

Set confidence for the stated target, not for the species. Low covers untested assumptions, tenuous transfer or severe ambiguity. Medium can mean an identified estimate with limited sample or restricted transfer. High needs independent support in the declared domain. Explain the rating, failure conditions and the next observation that could overturn it.

## Diagnose projections with multiple observables

When two accounts of one experiment disagree, keep separate targets. Match cultivar, treatment, year, units, sowing versus emergence, temperature origin and counting rule. Check shared dates against another observable. Digitise observations separately from simulated lines and perturb both pixel coordinates. Preserve competing matches at closely spaced visits. Two publications of one experiment help audit transcription but provide only one experiment.

For a timing discrepancy, replay the unchanged sample, then change attachment alone, first exposure alone and the entire calendar separately. Compare the rise and decline. Refit with consecutive date blocks held out and report errors on those blocks. Keep excluded individuals separate when a shift restores chronological order. Changing the set of individuals and the clock together confounds both effects. Compare [vertical and oblique projections](stand.md) with leaf area on the same plants and report the tissue mask for each.

Prefer a matched treatment for destructive leaf area, overhead cover and observed active axes. Report replicate dates, exclusions, density, spacing and whether the same material supplied parameters. A different cultivar panel tests portability. For side views, compare projected area divided by squared height, perimeter divided by height, and twice area divided by perimeter and height. These distinguish a short visible contour from a narrow silhouette only conditionally on segmentation, viewing angle and resolution. Repeat across plausible pixel scales before changing dimensions.

Trace the error from event clocks to organ surface to projected union. Hold architecture fixed and cross posture with outline and drying. Check individual effects with different seeds between plants and paired seeds between variants. Separate the placement seed from organ variation. Compare full and compact geometry, doubled pixel density and a second plot layout. Report whether camera masks select green tissue, all plant parts or shadows. Record unknowns where the acquisition protocol is incomplete. An improvement on one projection does not establish a correct leaf area or field population.
