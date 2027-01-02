# Growth films as calibration checks

## Separate the clocks

Record the clock origin, units, range and conversion in the profile and report. Identify whether a date is a site emission in AMAPSim, tip appearance, a collar, terminal emergence or harvest. A mean date for a phenological stage is a different observation from a visit at a fixed age. State the convention for months and the base temperature if known. Show any pre-observation extrapolation. Match the first and last emitted ranks of each axis against the dated records before choosing a film range.

For each matched site put these quantities in a table.

| Quantity | Check |
| --- | --- |
| Source axis, order, basal rank, leaf and bearer IDs | Confirm identities on the simulation tree before using visual parts. |
| Earliest available time | Later of leaf and supporting internode emission times, converted to the observation clock. |
| Target tip date, collar date and first non-empty mesh | Quantify delay due to a late site separately from the sampling interval and the chosen expansion law. |
| Retained parts and loss | A remaining sheath is evidence of a source, even if the blade is gone. A dry blade is visible. Define functional status separately. |
| Terminal organs | Check a frame just before and just after the terminal site. Record whether fruit number and timing are observed, imposed or generated. |

Preserve zero-length compressed internodes. Sum internode lengths along the axis and add only the local sheath for a collar in an overlapping set. Use integrated lengths along curved organs, chord lengths for straight distances, and projected heights for height observations. Measure the pseudostem separately from the highest vertex. Never infer a unique emission clock from a functional leaf count alone.

For views constrained by a target date and an available site, use `CalibrationGrowth.onset_lag(target, available; onset, first_seen)`. The helper resolves the contribution of the late site, any further modeled delay and the residual until the first non-empty sample. Sampling, coarse meshes and detection thresholds can all affect this last term. Pass `missing` if no sample is yet visible. Do not equate missing dates with zero.

## Replay the image grid

The callback runs on one growing individual. Keep only scalar measurements or detached copies. AMAPSim checks the event table and summary around every observation and at the endpoint against direct growth. The independent replay uses the same seed. It tests the implementation, without validating the biological clock.

```julia
using AMAPSim
p = read_profile(joinpath(pkgdir(AMAPSim),"examples","profiles","maize.toml"))
times = range(1.,10.; length=19)
rows = profile_series(p,times; seed=2026) do i,plant
    profile_dimensions(plant; azimuths=0:60:300)
end
@show last(rows).result.height_m last(rows).result.parts
```

By default `row.age` remains in development units. Pass `ages=times .* conversion` or an independently documented age vector for an explicit clock. `row.leaves` is the simulator's `leaf_count`. The callback return is in `row.result`. For an attribution audit, include `scripts/growth.jl` from the skill folder. With assemblies that label **every mesh** (TilleringCulm, SheathingRosette), call `CalibrationGrowth.contributors(plant,scene)` in the callback. It checks every source ID and counts each contributing botanical owner once, by symbol. Mixed native scenes may lack this metadata. Inspect their topology directly.

Save the trace alongside the film with units in the headers. Check finite vertices, minimum z, constant framing over the full trajectory, first emergence, senescence and reproductive geometry. Use a single conversion to metres at export. Calibrate shadows only after checking contacts. Record seed, versions, camera, sample count, frame range, pauses and any crop or change in speed. Decode the final video and compare its frame count and key images to the trace. Keep the display clock tied to the same parameters that generated the meshes.

## Sympodial growth

A repeating interval between clusters can arise from successive determinate axes. Record each terminal bearer, successor ID and birth time, first successor internode, and visible cluster separately. Check a date between bud birth and extension. Simulate beyond the displayed horizon to distinguish a recurrent rule from a finite drawing. Test the loss of a relay, the effect of two candidates, and the rank used for leaf expansion across a junction. Use an ordinary FPA for initiation. Keep a visual cluster clock conditional on an actual bearer. If the FPA changes node IDs, equal seeds alone cannot guarantee paired organ noise. Compare traceable ranks and dates, or disable variation to isolate the structural effect.

## Green area and physical loss

1. Establish whether the observation is a fresh scan, a flattened blade outline, a green fraction, all blades still present, or a gap fraction including stems. Keep discrepancies between block totals and sums by axis. Flag rows where green exceeds total. Repeat scores on a coherent subset without changing the source.
2. Record first exposure, end of extension, growth arrest, progression of a dry front, blade loss and complete axis removal separately. Clock values called senescence can mark either the beginning or end. In an arrested shoot, only a part of the final length may be exposed. A dry tip can reach its visible base before the entire blade is dry.
3. Measure a one-sided mesh separately from a length-by-width integral of the flattened contour. For a strip with uniform longitudinal steps, [blade_areas](../scripts/lamina.jl) clips triangles at the dry front. Supply the actual number of vertices across a section (9 detailed or 5 compact for tillering blades). Exclude midribs, sheaths and back faces. A fraction of length does not generally equal a fraction of area.
4. Compute the largest possible effect of removing all previously arrested shoots. Check the residual on both sides of peak area. Separate still-growing shoots destined to regress from those already arrested, and inspect surviving children of stopped axes. A bound that reverses the residual later is a poor replacement for a timed mechanism.
5. Test a new clock against a direct observable (e.g. cumulative dry fractions by rank, including fallen leaves). Keep dimensions fixed first. If fitting a size factor, hold out a whole date and report leave-one-axis and block sensitivity, heights, counts, total and green area and at least two projections. Equal areas can give different silhouettes. A factor conditional on known shoot fate is not a prediction of that fate.

## Match the organ sample

1. Reproduce the reference sample from raw points. Keep the coordinate origin, point order and names of the axes. Test plausible filters on individual tips, collars and complete axes against the published count, spread and orientation. Report the alternatives when their predictions differ. A cutoff in a photograph may concern a different trait from the one measured in 3D.
2. Compare the number of contributing shoots, blades per shoot and length per blade before comparing a cumulative length. Reweighting the simulated mean at each rank by observed counts isolates a size contrast conditional on those counts. Keep unmatched categories and a free run. Align by stage as a sensitivity check when the campaigns differ.
3. Use `profile_parts(plant; scene)` to map pieces to sources. For a single regular strip use [measure_blades](../scripts/blades.jl) with PlantGeom's `lamina_metrics`. Verify the number of vertices per section, the unit conversion and that the mesh excludes the petiole and vein tube. Compare the actual midrib arc to the model's length at a partially expanded stage. A stored length can already be the exposed fraction of the mature length. Do not apply expansion twice or subtract the sheath again. A point-to-point chord shortens a curved leaf.
4. On grasses, partition area into ligulated blades, the next blade and higher ranks. Compare green and total area with identical selection. The ranks used to score leaf stage need not define the destructive harvest. Bound what changing exposure can explain at fixed collars, then replay any timing hypothesis with the same events, stops, widths and sampling dates. Verify independent stage groups and oblique cover.
5. On pinnate leaves, keep the taper of the individual leaflet separate from size variation along the rachis. Use `UniformCrown` for repeated fronds with known end ratios, or `PinnateCohorts` when positions and dimensions vary by insertion. Check the lowest point of each frond throughout replacement of the crown. A posture chosen to avoid the floor is a visual hypothesis. Recheck area and height before reusing it.

## Transferred branch cohorts

1. Count bearing plants, eligible parent buds, emerged branches, active branches at each visit and surviving reproductive shoots separately. Compare the full input with the subset the engine accepted. A mean count per plant can exceed one. State whether a frequency is conditional on a parent.
2. Link each recipient to its dimension and phenology keys. Compare complete vectors of times, lengths, widths and fates within each plant. Different identifiers can encode the same template. Check the expected emergence cohort when the primary counterpart is missing. Replicated templates provide no independent evidence of size.
3. Keep potential rank, last tabulated fractional rank, completed collars and exposed length at arrest separate. Audit both interpolation endpoints. Flag a concentration of identical final expansion fractions. Compare clamping with extrapolating the last regular interval only when the sequence supports it. Keep the date of arrest fixed and verify rank ordering. Check terminal leaf stage against observations before interpreting a lower area error as better development.
4. Compare the dimensions of fully expanded organs at matched basal ranks and fates before transferring a published reduction. Applying a second reduction to an already reduced template can conceal a timing error. Bound how much the group could explain by excluding its area analytically, then repeat with survivors alone. Check whether measurements by group add to the plot total.
5. Test changes to timing, count and size separately. Keep the previous width, emergence and placement controls. If possible compare direct rank observations, projected cover, and area on the same dates. For an oblique projection, test convergence in the number of azimuths and report whether field directions are known.

## Thermal clocks on tillers

First decode one whole family from the source. Distinguish the axillary leaf rank, the next sheath used for visibility, the array index and any rank-zero interpolation anchor. For example, an axis named Ti may attach to leaf i while its tip exits a tube measured at i + 1. Check both the mother ID and bearer rank on the simulated topology. A prophyll can require a separate basal convention. Never create an extra green leaf to shift an index.

Trace the first internode, emitted leaf, scheduled tip, first nonzero blade, collar and stop on each axis. A field count can include the established main stems before any mesh appears. Record that observation rule separately. Changing a bearer may leave emergence unchanged when a later date still limits exposure. Recompute the trace after moving one date and check the effects on expansion duration, senescence, heading and visibility after arrest.

Keep the source table's time origin, potential rank, ligule, stop, loss and complete senescence dates. Some sources specify the end of drying where a profile expects the start. State the assumed duration and count cases clipped by growth arrest. Align by potential final leaf number on each axis before pooling observations from the top. For every time series compare a production event, a visible tip and the field definition of active growth. Inspect an offset at rank zero separately. A good match of the final fertile count can conceal a shifted tillering peak.

## Check both ends of each blade

1. On a continuous simulation, record axis, basal rank, node ID and the emitted phyllotaxy. Restrict pairs to consecutive ranks on a common axis. Use level, oblique and overhead views at the same age. A near-vertical blade has an ill-conditioned horizontal azimuth.
2. On the mesh, record the first midrib segment and the collar-to-tip chord separately. Project each into the plane normal to the local axis, then into the horizontal plane. Compare the signed component along the expected phyllotactic plane and the unsigned angle between projected vectors. Report small spans and the number of eligible pairs. A curved tip can cross the culm plane even when the base emerges on the intended side.
3. For a table of paired profiles use [DeployingPosture](../../../examples/profiles/README.md#following-an-emerging-blade). Estimate the directions together on a common arc-length grid. Independent extrapolation of marginal elevation and drop can reverse an insertion through the vertical. Document frame, units and any bounds. Audit which rank and date were actually used on regressing tillers. The number of formed leaves can be smaller than the potential number.
4. Check the outlet of the enclosing sheath, physical sheath tip, ligule time and first visible tip separately. Before adjusting size, compare canopy cover, tissue area and projected inclination using the same cohorts. State the minimum projected span and the selection of digitised leaves. Keep other seasons and transferred rank rules explicit. Hold out entire plants when fitting a distribution. Reusing the same experiment for measurement and fitting reduces the strength of the check.

## Maturity and management

Choose an observable endpoint before fitting. Separate full fruit dimensions,
colour, viable seeds, a harvest date, a threshold girth and a mature crown.
Report the last observed stage when extrapolating beyond it. Distinguish height
of a plant from that of the measured organ and fruit count from yield.
For below-ground organs inspect a section or turn the ground off. Check how
far the stalk can reach and how large each fruit is when first visible.

For perennial crops, record the parent axis, rank, whorl position and age at
each cut. Preserve an untreated replay with the same FPA and seed. Compare a
sample just before and just after the cut and a later stage. For programmed
cuts, compare direct growth to a stepped replay with the exact dates omitted.
Check event cancellation and that the removed subtree never reappears. Report
the surviving cohort ages. Distinguish preprogrammed shoot emergence from
activation by injury. Shared seeds do not guarantee paired draws after the
event sequence diverges. Test the reproductive stage at cutting too.

Repeat a rank-based intervention over several seeds. Keep the matched
untreated value, number of selected axes, remaining stem ages and final
leaf area for each pair. A rule can match several bearers. Equal numbers of
cuts can remove very different fractions of a crown. Report the median and
range of within-pair changes as sensitivity to the simulation seed. To
attribute a loss to excision, measure the selected subtrees at the cut
before comparing later growth. Keep these tests separate from field validation.

Measure the base of the living crown, retained limbs and branch lengths in
addition to total height. Test a delay after axis end separately from a light
or competition mechanism. For foliage sprays count FPA sites and displayed
blades separately. The grouped mesh is unsuitable for individual blade
measurements. Check at least one adult rendering for bare axes, too few
branch orders, crown overlap, repeat patterns and hidden fruit. Keep the
failed control and the source of each change.

## Adult axes

Use [the woody census](../../../examples/profiles/ranked-crown.md) at a
juvenile stage, a matched target and beyond the intended horizon.

1. Cross-tabulate bearing order, initial physiological age and rank of
   insertion. Count shoots with internodes separately from unexpanded buds,
   leaf products, visible sites and displayed blades. Check whether terminal
   wood actually emits leaves. Extending an FPA can require moving the leaf
   product, changing its references and raising the depth limit.
2. Match comparable individuals by a measured state such as trunk node
   count or dominant height. Report which traits were used for matching.
   Distinguish planted stands, isolated trees, grafts and cut stems. Include
   a separate hypothesis for reiteration when a vertical relay can produce
   another tier. Compare the first tier too. A changed FPA can consume
   random draws differently even with the same seed.
   Check angular gaps between members of a whorl on both the original axis
   and the relay. The legacy plagiotropic insertion mode 2 uses bearer
   rank at branching order 2 and above (zero-based). This can collapse
   multiple members at one rank into the same heading. When the evidence
   supports an absolute direction, test mode 4 on the relevant class.
3. Compare leaf area and branch counts by order and by height, branch
   length dispersion within trees, live crown base, paired azimuths and
   inclinations. Specify the angle convention and distinguish measured
   directions from reconstructed ones. Compare maximum projected spread
   with that statistic in the observations. Mean width is a different target.
4. Fit local rank and age effects separately when possible. Replay multiple
   seeds and earlier ages. Keep unfavourable residuals. Record the last new
   internode on the leader and each branch type, then test past the maximum.
   Check the leader's length limit and each production's final rank separately.
   Continued abscission after a hard production limit can empty the entire
   crown. Bound the profile's advertised range and avoid interpreting that
   result as natural self-pruning.
5. Change the FPA for initiation and axis identity. Use the optional
   ranked crown for posture. Compare events on identical FPAs to verify that
   posture alone preserves topology. A group of blades on one site is a
   rendering approximation and cannot validate the abundance of fine shoots.

## Branching by cohort

1. Reconstruct the supporting chain from each child through its bearing
   axis to the latter's insertion on its own parent. Distinguish that
   rank from the site number on the bearer. Distinguish time since bearer
   birth, physiological age, age of a site and whole-plant stage.
   Check whether the observation index starts at the base, excludes
   unoccupied sites or restarts at a flush. For a secondary, its own
   `BearerAxisInternodeIndex` gives the local site on the primary.
   The primary's index gives its rank on the trunk.
2. Keep a denominator of all observed internodes, including empty sites.
   Count eligible sites, initiated children, occupied sites, multiple
   children per site and developed axes separately. Measure adjacent
   occupied pairs within axes. For state persistence, control for local
   gradients, individuals and actual boundaries of growth units if known.
3. Identify which FPA transition is in use. Verify the starting state,
   transition rows, positional resets, axillary count and per-slot
   probability. A Markov chain can be effectively deterministic. Failure
   to observe a branch does not identify a hidden state. At fixed
   probability q per slot and m independent slots in an active state of
   probability π, expected emissions are π m q and occupancy is
   π (1 − (1 − q)^m), before later dormancy or losses.
4. Fit a constant, an age effect, a rank effect and their combination with
   matched dormancy. Compare persistent and independent states at the same
   target marginal rate and number of slots. Use the existing
   [bearer rule](../../../examples/profiles/bearer-branching.md) for
   conditional emission. Check the FPA dormancy kernel before interpreting
   a zero trial count. Positive test probability below one with zero
   trials selects a geometric waiting law. Zero both probability and
   trial count, and check other lags, for a no-wait control.
   If the residual follows local internode rank, compare
   `AMAPSim.BearerBranching@2` with a neutral site curve at matched
   bearer age, bearer rank and delay. Site is one-based, continuous
   across growth units. Plot the simulated and observed distributions
   by site and stage. Repeated destructive samples can have different
   numbers of basal axes. Check cohort composition and loss before
   interpreting a decrease as a change in initiation probability.
   Audit reconstructed observations before fitting an emission or
   transition probability. Try to recover every occupied rank solely
   from the number of children on a bearer and the slot count (for
   example, ranks 1, 1, 2, 2 and so on). Check source labels, repeated
   default dimensions, other cohorts and raw field records. Agreement
   between tables and an exported tree checks the conversion only.
   If positions look imputed, retain credible bearer totals, flag the
   site distribution, multiplicity and adjacency together and repeat
   the fit without them. Re-estimate hidden-state persistence on the
   same admissible cohorts. Record the alternative interpretation.
5. Reserve entire trees or a stage before fitting. State which patterns
   have already influenced the parent calibration. Re-run the complete
   topology with new simulation seeds. Verify active branch counts,
   insertion zones, secondary lengths, tertiary counts and foliage.
   A total can be right when the upper and lower cohorts compensate.
   Bootstrap trees within each stage, preserving all sites of a sampled
   tree together. Report sensitivity to extreme individuals.
6. Measure time from branch initiation to the first realised internode
   separately from time between first and last observed emissions. Both
   are conditional on emergence. At a finite harvest, active shoots are
   right-censored. Inspect both tails of the metamer count distribution
   before shortening all axes. Compare a fixed growth-unit limit against
   stochastic arrest using the existing FPA bud-survival mechanism.
   Check its unit, test order, the fate of surviving descendants and
   the delay before pruning. Varying local rhythm also changes the
   duration of a dormancy specified in tests. Report any inferred
   timing as a hypothesis unless repeated observations constrain it.

## Individual variation in branching

1. Retain the identity of the plant, bearing axis, parent and insertion
   rank. Include bearers with zero branches and empty sites. Reconcile
   totals with the source. Never join different destructive harvests by
   a reused row or plant number. Compute expected counts at measured
   support and compare fixed stage with individual stage before attributing
   dispersion to vigor.
2. Measure plant-to-plant dispersion within a stage. Separately count
   productive bearers, neighbours, multiple sites and the fraction of
   pairs of distinct children on the same bearer. For counts nᵢ with
   total N the fraction is Σ nᵢ(nᵢ−1) / [N(N−1)]. It is undefined
   below two children. Show both an equal-plant mean and a ratio of sums.
   Record the largest plant's contribution to the denominator.
3. Use the [version 3 rule](../../../examples/profiles/bearer-branching.md)
   to compare plant-only, axis-only and combined effects with a zero
   control, holding exposure and hidden-state parameters fixed. Compare
   axes at the same parent site to nearby insertions on the same parent.
   For paired bearers compare absolute count differences within ranks
   with those across adjacent ranks using the same four axes. Check the
   rank gradient and exposed lengths. Test a shared insertion effect
   by transferring variance from the axis while keeping total variance
   fixed. Only compare within the same parent.
4. Report latent shares separately from variance in measured counts.
   If re-estimating Markov transitions, keep a fixed-chain comparison.
   A shared effect can increase slot multiplicity at constant marginal
   rate. Test the final choice in the growth engine. Hold out a whole
   cohort, refit after omitting influential individuals, and report
   sampling variability for cohorts as small as the observed ones.
   Resample whole trees and keep paired seeds together across stages.
   A sparse extreme tail rarely identifies a unique variance component.

## Growth of the bearing axis

1. Decompose a total site error by successively imposing the observed
   main-axis stage and the actual set of bearer positions. Keep the same
   clock in each calculation. Compare the remaining error against the
   uncertainty in time since the last main-axis emission. An early missing
   pair can outweigh a small rhythm error on many branches.
2. Fit counts by local exposure using all observed axes, including those
   without children. Distinguish stochastic realization, tests per growth
   unit, local rhythm and terminal limits. Compare a flat clock with a
   small number of phases in [AxisGrowth](../../../examples/profiles/axis-growth.md).
   Recheck observed maxima and run the complete architecture, including
   the hidden branching chain, on paired seeds. Track children, their
   lengths, bearer occupancy and dispersion alongside total sites.
3. Before interpreting an axis effect, compare opposite branches at
   the same parent site and adjust for differences in opportunity. Pair
   individual internodes at homologous ranks to estimate local allometry.
   Hold out an entire harvest. Exclude still expanding organs in both
   groups, document the cut and test sensitivity. Report conditional
   prediction with measured dimensions separately from the joint
   distribution under simulation. Resample whole plants.
4. An external signal must be available before the decision. Record its
   units, integration window, reference, scaling, clipping and update
   dates. Compare a neutral input and the original random effects. A
   terminal diameter, remaining leaf area or terminal branch count
   cannot establish past carbon availability. A future assimilation model
   needs a separate carbon budget and longitudinal validation.

## Lower crown

1. Match cultivar, site, treatment, management and sampling windows across
   publications and archives. Cross-check totals and identifiers. Overlapping
   cohorts count once. Distinguish bearing nodes from axes, including opposite
   pairs, and specify whether the apex has rank zero or one.
2. Check internode length by rank from both ends, first branch rank and
   height, total path length and basal diameter. Flag imputed lengths,
   interpolated taper and vertical stems imposed by reconstruction. Use FPA
   expansion, position and diameter functions first. Verify their actual
   outputs, reset following classes and disable duplicate scene taper.
3. Separate inclination of the first segment, chord and tip. State the
   reference frame, age, parent size, branch length and height stratum.
   For an empirical length response, compare the simple rank rule against
   `RankedCrown@2`. Distinguish a reconstruction convention from measured
   curvature. Reserve independent trees or a harvest for checking.
4. Separate bare basal sites, internal gaps, terminal loss, fully bare axes
   and missing observations. Report direct leaves separately from descendant
   foliage. Compare the number of sites, occupied pairs, solitary blades and
   area per blade. Check whether measured area uses the same convention as
   estimated and triangulated area. Compute LAI only with documented ground
   area. Avoid inferring abscission or axis death dates from one inventory.
5. For `LeafLongevity@2`, check marginal survival, within-site dependence
   and between-site dependence separately. Test fixed quantiles across
   snapshots. Replay on observed supports, then simulate complete plants
   with matched seeds. Compare secondary counts, fruit load and event tables
   as well as silhouette. Attribute changes to the correct layer. See
   [worked examples](../../../examples/profiles/ranked-crown.md).
6. For external checks match the observation unit before aggregating.
   Keep external genotypes and treatments separate. A cumulative mortality
   over an interval needs an at-risk denominator and a time scale. For a
   constant hazard the probability per equal step is `1-(1-P)^(1/n)`.
   Never apply the full cumulative fraction at each growth event.
   The proportion of dead apices can fall as new axes appear. It estimates
   prevalence in an open population. Record whether the wood remains and
   whether living axes were sampled preferentially.
7. Diagnose a leaf area deficit in sequence by branching order. Decompose
   the count into axes per tree, sites per axis and occupied leaf positions
   per site. Then check area per blade and triangulation with identical
   leaf IDs. Test changes to one rule at a time on the same seeds. Retain
   errors by stage, especially when errors on two orders cancel.

## Foliage on arrested axes

1. Audit field annotations on very short axes. Keep unexpanded buds,
   missing lengths, explicitly bare shoots and dead apices separate. Report
   the full denominator and repeat the calculation without ambiguous axes.
   Record whether a site is counted from the base or the tip and whether
   the terminal site is zero or one. Check this convention at every harvest.
   If nearly every lateral sits on consecutive basal sites, check original
   field labels, gaps, pair ordering and reconstruction flags. An ordinal
   identifier can look like an insertion rank. Flag uncertain positions,
   refit without the suspect harvest and keep its counts separate.
2. Cross-tabulate time since last emission, tip status and remaining blades.
   Track the delay from initiation to the first site separately. An empty
   leaf record cannot establish apex death, wood loss or leaf replacement.
   A one-time census cannot date any of those events.
3. Compare a fixed lifetime, newer local sites, newer sites on the parent
   and a higher reference with `LeafLongevity@3`. Pick the reference on
   training trees. Plot leaf occupancy from the tip by axis length. Test
   monotonicity on dated simulations, including young axes on old branches.
   Inspect what happens if both axes stop. A good fit to censuses need not
   give a realistic lifespan beyond the observed stages.
4. Evaluate both the region before the first green blade on the parent and
   a fixed insertion window independent of foliage. Separate changes in
   the number of eligible sites, occupied sites, axes per occupied site,
   sites per axis and green blades per site. Compare the observed support
   with freely simulated branches at the same main-axis stage.
5. Hold out entire trees or harvests. Resample trees and pair simulation
   seeds. Report site and axis dependence separately. Match retained leaf
   IDs to generated scenes and compare event histories before attributing
   a change to survival. Changing branching may shift subsequent draws
   even with the same seed. Check several stages and the whole crown.
   If a tip effect seems necessary, use information available at emission.
   Switching groups when the current axis crosses a length threshold can
   bring fallen leaves back. Check terminal gaps as well as mean occupancy.

## Blade dimensions and triangle areas

1. Trace the field definition to a single leaf ID. Check both ends of the
   midrib, petiole, scaling, zeros and missing values. Cross-check raw
   lengths against the digitised objects where possible. Label each of
   length, width, area and shape as measured, reconstructed or assumed.
   A width derived from an area equation cannot validate that equation.
2. On occupied sites, compare a constant, an expansion curve by distance
   from the tip and a mature length by stable cohort. Reserve full harvests
   or trees. Compare errors by rank, tree and stage. Check overlap before
   attributing differences among harvests to season. Record whether those
   harvests previously informed other parameters.
3. For single blades, test `CohortBlade` only if insertion rank plus local
   site is a useful proxy for birth order. Follow the same leaves as the
   parent grows, the local tip advances or the axis stops. Reject artefacts
   such as shrinkage from reassigned cohorts. Cross-sectional size gradients
   alone cannot identify expansion duration or final length.
4. Replay the area law alone on the old lengths. Then change dimensions
   on the same leaves and rerun development with paired seeds. Check counts,
   distribution tails, primaries versus descendants, whole-plant area,
   ground area for LAI, fruit, pipe scaling and event history. Separate
   errors due to the size rule, the set of occupied sites and random effects.
   Resample trees as units. A good total can hide offsetting errors.
5. For each blade ID compare one-sided triangle area with the nominal
   target at both mesh resolutions. Exclude petioles and veins. If using
   `match_mesh_area`, check attainable values, very small leaves, peak
   widths and all unmodified orders separately. Distinguish a mesh
   consistency check from independent validation of an allometry.

For simple expanding blades, use `blade_area_budget(plant; foliage_detail=:full)`
from `scripts/blades.jl`, then repeat with `:canopy`. Compare paired IDs by
physiological age. If mesh errors are material and the area target is sound,
try `AreaMatchedBlade@1` with `area_match_ages`. For pinnate leaves, keep the same
leaflets and recompute the area at several longitudinal resolutions before
interpreting changes in crown area as leaf production or loss.

## Phase, persistence and renewal

1. Before using a measured predictor in a growth law, compare its distribution
   at the same sites in the free model. A final internode length assigned at
   emission may be a poor proxy for a measured, expanding internode. Check
   the fitted relation with observed inputs, then simulate both variables.
   Remove any shared residual already representing the same effect. Follow
   individual leaf IDs across transitions to detect shrinkage.
2. Compare the absolute and relative dispersion of homologous branches over
   time. Test an early difference that persists in centimetres against a
   persistent multiplier on every subsequent growth unit. Hold out entire
   individuals with all their visits. Report sensitivity to the start and
   end of the effect. Do not equate an inferred axis effect with carbon supply.
3. If an adult crown disappears, check whether the main axis exhausted its
   authored growth units. Follow births and losses through renewal. Compare
   the same chronological time and the first passage through the reference
   height or node count. A plateau can allow branches to age at constant
   height. Recheck diameter, crown base and live area before extending a fit.
4. For branching, stratify by bearer insertion rank. Freeze the intervention
   before testing new random seeds. Check active sites, multiplicity, length,
   retention and total area, including a spatial window defined independently
   of leaf loss. Fresh simulations quantify sampling variability. They cannot
   replace independent measured trees.
5. Before shortening senescent leaf retention, match the same organ IDs
   across observations. For a proposed irreversible loss, bound how much
   initial area can be removed within the error budget at the next date.
   Count leaves that disappear anyway first. For the others, sort by
   initial area per unit of future area, allowing one fractional removal
   for an optimistic upper bound. Recheck dates on either side. An apparent
   lifetime can also arise from interpolating the stock of green leaves
   after emission stops. Separate this constructed lag from observations.
6. For wrapped organs, record the anatomical landmarks of the core,
   envelope and stalk separately. Distinguish unfolded width from external
   diameter. Perturb one input at a time and test overlap across sections
   before inferring the number of layers from a side view.

## Initial size and later growth

1. Match the same trees and branch identifiers across visits. Reconcile
   initial size, paired increments and final size on means. Report medians
   of individual increments separately. Repeat with stable branch counts.
   Keep stock per tree distinct from records repeated on each branch.
2. Record fork formation, first visible wood, successive growth-unit
   starts, tests per unit, realised internodes and length per internode.
   Exclude the last unfinished unit. Treat nodes gained between two
   visits as interval data unless flush boundaries were observed.
3. Perturb onset, rhythm, tests, success probability and length separately.
   Check the FPA windows for leaves and lateral sites when changing the
   number of tests. Compare occupancy and new shoots per free site at
   fixed times and at matched bearer sizes. A shifted clock can change
   which cohort sheds leaves during an inventory.
4. Separate variation among plant means from dispersion among branches
   within each plant. Resample whole plants. Compare early and persistent
   [shared length effects](../../../examples/profiles/axis-growth.md#shared-variation-in-internode-length)
   on fresh seeds. Check total length, crown size, topology, area and
   foliage turnover. A shared residual does not identify a resource effect.
5. If initial size selects a trajectory, label later errors as conditional.
   Compare with an unconditioned forecast. Keep the first census out of
   forecast scores and verify that gains on one trait transfer to others.

## Successive units and local expansion

1. Tabulate the ancestor growth unit, the internode's local site and the
   age since physical emission separately. Count sites on each axis at
   each visit, including defoliated sites. An internode and its two leaves
   count once when estimating a stem mean. For a joint leaf analysis show
   how requiring retained blades changes that sample. Flag invalid lengths.
   Preserve tree identity and resample trees with their complete axes.
2. Fit potential size on mature positions and inspect residuals by stage,
   unit and position within the unit. When only cross sections exist,
   ratios of mean lengths at increasing distances from the apex are a
   provisional rank curve. They confound expansion with changing potential
   size. Reserve a stage or plants before estimation and record previous
   uses. Do not infer a duration from static ranks alone.
3. For single expanding blades, compare the original profile with a
   rank-only `Axis.coordination` and at least one independently motivated
   elapsed-time scenario. Reuse existing cohort fractions. Check growing
   and stopped tips separately. A time floor affects every tip. Compare
   tip and interior dimensions, whole-axis length, petiole placement,
   live area by order, mesh area and stand LAI on the same support.
   Follow stable organ IDs across visits. If a length decreases, inspect
   the FPA target and the expansion fraction separately.
4. For a change across flushes, count actual `GrowthUnitIndex` values
   before changing `Axis.growth`. Check the FPA cap, site count and
   terminal fate. In `AxisGrowth@2` separate rate, mean length and
   between-axis dispersion. Test a permanent effect, its removal one
   unit earlier or later and the original profile. Pair random draws
   within a model. When the stochastic stream changes, quantify that
   contribution separately. A shared axis residual is a statistical
   hypothesis even if an external driver is available.
5. Test identifiability with a two-by-two comparison. Change the
   emission rate alone, internode length alone, both and neither. At the
   same time, two variants may have the same height, crown base and
   crown length. Count trunk sites, retained branches and live leaf area
   to distinguish them. Repeat on the complete tree if an isolated axis
   was used to check the clock. For a transient axis effect, refit its
   amplitude for each candidate duration on the same training trees.
   If several durations fit equally well, compare subsequent increments
   on held-out axes and report the remaining ambiguity.
6. For dimensions alone verify event equality, repeated views, unchanged
   live lengths for detached expansion and conserved insertion geometry.
   For a rate change report the first divergent event, the first passage
   through a common size, and the fates of laterals beyond the old stop.
   Keep the reference available when improvement in one target comes at
   the expense of another. See `examples/profiles/coordination.md` and
   `examples/profiles/axis-units.md`.

## Transferring between architectures

1. Name the first axis above the graft or fork. Record its orientation,
   physiological age, origin and time in the observation window. Trace
   each descendant relative to that axis. A plagiotropic scion can be a
   candidate analogue of a scaffold on a seedling. Test this assumption.
   Keep the rootstock, trunk, basal reiterations and ontogenetic clock
   separate. Use `scripts/orders.jl` to check realised order, including
   leaves on the last order when an age class repeats.
2. Count opportunities and new shoots within each measured growth unit.
   Record the rank origin and the date when it was observable. Recompute
   tip ranks as the unit extends. An interval frequency needs a duration
   and a risk set before it can become a per-step probability. Separate
   the number of flushes, time since emergence, and length per flush.
   Test rate and dimensions separately and together. Check the long tail
   and repeat the contrast with one vote per tree.
3. For leaf direction, specify the insertion and tip landmarks, reference
   tangent, rotation sign, side and maturity. Keep observed and reconstructed
   bearings separate. Compare the unit chord to the local internode tangent.
   Use `LocalLeafDirection` for weighted joint directions on simple leaves.
   Label marginal quantiles with assumed weights as a sensitivity study.
   Check source IDs, event history, area and projected area separately.
   Summed triangle projections still include overlap.
4. Compare the same individuals at each inventory. Count all leaf sites
   before changing retention. If even the total site count falls short,
   investigate initialisation and emission. Record gains, losses and the
   fraction of trees declining. Compare an isolated depth change with the
   original trajectory before combining it with an orientation change.

## Matching repeated inventories

1. Reconcile tree, axis and treatment IDs across releases. Check whether a
   total is repeated on each axis row. Match sites independently of order in
   the table. For one-based ranks on an axis with N nodes, test both r and
   N + 1 - r against the **same recorded insertions**. Use N at the
   inventory that defined the ranks. Retain the crosswalk and unresolved
   cases. Avoid using a later inventory of the same experiment as a new
   validation population.
2. Keep the rank within a growth unit separate from cumulative node rank
   and distance along the whole bearing axis. Check where each production
   restarts and which sites the FPA makes eligible. Plot occupied sites per
   zone, daughter length and foliage of the whole subtree. Include bare
   nodes in the denominator. Check an unusual rendering against multiple
   axes and seeds.
3. For each interval, freeze the initial list of unoccupied sites and their
   ranks. Count first visible shoots on those sites separately from shoots
   on new nodes. Report bud creation, first internode emission and successive
   growth units. Compare delays in model time and field intervals. Track
   young sites censored by the end of observation. A tree-level flush flag
   alone cannot identify the interval between flushes on a particular axis.
4. An attached-leaf fraction measures occupancy. Estimating both a birth
   probability and a lifetime from that same fraction can count loss twice.
   Reconcile visible organ IDs at successive dates. Check that the change
   equals entries minus exits, including any reappearances. Snapshots miss
   organs born and lost between visits. Take the median of within-tree
   changes separately from the change in medians. Test sensitivity to actual
   observation intervals. Keep stock, wood growth and placement diagnostics
   together when comparing parameters fitted on separate trees.

## Comparing crowns

- Show both complete crowns before applying a common rank mask. Report
  expanding, open, senescent and hidden organs separately. Track a fixed
  organ through opening. Rank one may still carry folded leaflets.
- Match stage, length, endpoints and angle convention. Compare the tangent
  at insertion, the trajectory along arc length and the distal segment.
  Separate a point tangent from a chord over several segments. Label
  photographs with the viewing direction and parts hidden by other leaves.
- Vary distributed mass, unloaded curvature, stiffness and leaflet opening
  separately. Keep the solver fixed. Check other ranks and ages, projected
  and total surface, tip height and horizontal reach. A second simulator is
  a useful sensitivity reference. Reserve independent observations for
  deciding whether to adopt a change.

## Waiting for another growth unit

For FPA branches selected by the end-of-unit delayed scan, test
[conditional bud break](../../../examples/profiles/bearer-branching.md#axillary-bud-break-across-growth-units).
Keep the FPA state, eligibility, number of slots, lifetime and growth rates
fixed for this comparison. Use immediate release, a fixed wait and a mixture.
Report the conditional hazards and the implied fractions among selected buds.
Final release requires that the bearer reaches the corresponding unit.

Check the time of selection, the release unit on the original bearer,
the child's first visible internode and the first visible leaf separately.
Look for scheduled axes whose birth time is later than the census date.
Track their IDs so that a first visible shoot is not mistaken for a newly
made branching decision.
Freeze the list of sites at the first census. Tabulate new visible laterals
on those sites and on extensions separately. Within each zone, report
counts and denominators, including axes with no new laterals. A better
spatial distribution can accompany a lower initial stock or an excessively
late peak in foliage. Check both stock and turnover on the same individuals.
A delay measured in days or child tests cannot be converted to bearer
growth units without a clock for that bearer.

## Shared release waves

1. Define the initially free sites on old wood at each visit. Count the
   first visible woody daughter separately from selection, release and
   dormancy. Report how many selected buds are still waiting or scheduled
   without wood. Adding them to the new shoots gives an optimistic bound
   for that inventory with selections held fixed.
2. Measure cross-arm clustering. For counts x on arms, let T be their
   sums by tree and N their total. The fraction of ordered pairs on
   distinct arms of one tree is (sum T(T−1) − sum x(x−1)) / (N(N−1)).
   Divide this fraction for new shoots by the fraction for free sites.
   Flag undefined ratios. Report counts alongside the ratio. Remove the
   largest contributor and repeat with allocation stratified by zone.
3. Use matched tree and arm IDs to measure persistence across visits.
   Check whether the same tree or arm is active twice. Match sampling
   effort before interpreting a lack of repeat activity. A nearly empty
   simulation can match that absence for the wrong reason.
4. Compare a seed-specific clock, persistent plant effects on selection,
   and [shared release waves](../../../examples/profiles/bearer-branching.md#sharing-a-release-wave)
   separately. Count actual simultaneous closures. Use one time per
   tree when matching stage, so the arms cannot be artificially
   realigned. Compare at fixed dates too. Preserve measurements of
   the other traits and run a zero-share replay.

## Selection and neighboring sites

1. Tabulate the states of the relevant lateral production on closed
   growth units. A Markov chain starting in an absorbing eligible state
   can pass every site. Verify the initial distribution and transition
   rows in each zone. Use the production-specific site ledger when
   several rules share a phytomer. Treat open units as censored.
2. Compare independent and persistent states with the same stationary
   eligibility and conditional slot probability. Check both occupancy
   and actual transitions. At fixed exposure also calculate the expected
   marginal after the age, cumulative rank and within-unit factors.
   Change one curve at a time and inspect the same wood at both censuses.
3. Count adjacent pairs on the original sequence. Occupied or missing
   ranks break runs. With F free sites, Y new shoots and E adjacent
   free pairs, uniform allocation within the bearer gives an expectation
   E Y(Y−1)/(F(F−1)) for F ≥ 2 and zero otherwise. Repeat conditional
   on totals within each zone. For a free pair spanning two zones the
   probability is the product of their two rates. Repeat after excluding
   influential trees and uncertain records.
4. Compare [temporary shared selection](../../../examples/profiles/bearer-branching.md#sharing-selection-at-a-growth-unit-end)
   and shared release separately. A common shift can cluster shoots
   without raising their marginal probability. Check the fraction of
   empty waves, occupancy before and after the interval, simulated leaf
   gains and losses and performance on older bearers. Avoid interpreting
   a contrast between plots as a longitudinal age response.

## Tracking sites on growing bearers

1. Keep the cumulative internode rank, the realised rank since the start of
   the growth unit and the FPA test counter. Check the FPA production window
   before testing a [local selection curve](../../../examples/profiles/bearer-branching.md#selection-within-each-growth-unit).
   A closed first test can recur far along an old axis. Compare the original
   window, an open window with unchanged probabilities and a graded opening.
2. Cross the site hypotheses with the same break schedules. Report occupied
   fractions at the first census, then new appearances per previously free
   site. Separate waiting buds, committed axes and first visible wood in the
   simulation. Two censuses alone rarely identify both probabilities.
3. Keep stable axis and site identifiers over at least two intervals where
   possible. Compute zones once from the initial size and again from the
   size at the start of each interval. Cross-tabulate these labels on the
   same sites. A formerly distal site can enter the middle zone through
   elongation alone. Keep new extensions and previously used sites separate.
4. Report missing visits, censored axes, interval lengths and the largest
   tree contribution. Repeat the comparison on the same bearers across
   visits. Check foliage turnover, crown dimensions and counts by order
   before retaining a position effect.
