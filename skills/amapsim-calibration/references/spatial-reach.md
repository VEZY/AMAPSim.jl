# Reach and visibility of upper foliage

Use this check before fitting angles or changing the growth clock to fill a
region of a measured canopy. Apply it in the local frame of each plant.

1. State the target volume, voxel size, mask order and reference point.
   Keep the counts inside and outside it, height quantiles and continuous
   distances. Test alternative origins, thresholds, rotation and omission
   of entire stations. Check direction peaks at several smoothing scales.
   A series of peaks separated by the expected divergence supports a
   phyllotactic hypothesis. It cannot identify ranks or prove the origin
   of each return.
2. Bound reach before fitting a bend. For every path from the insertion
   to a surface point, sum the available arc lengths along that path,
   including the appropriate *partial* length of each bearer, and allow for
   width and thickness. Do not append the longest blade to the tip unless
   it actually originates there. With unknown orientation, use a lower bound
   on distance to each voxel box, not just its centre. Only classify a box
   as unreachable when the lower bound exceeds the upper bound for **all**
   paths and admissible origins. Verify the envelope against realised mesh
   vertices and a finer discretisation. Recompute for alternative insertion
   heights and organ inventories. An optimistic bound rules out a mechanism
   at fixed dimensions, without identifying which dimension to change.
3. Label mesh triangles by persistent organ, rank, deployment status and
   part. Carry the label of the nearest intercept through the same virtual
   scanner as in calibration. Share each occupied voxel between contributing
   organs with total weight one. Report the effect of replacing only the
   target ranks while keeping their neighbours and occluders fixed. Mark
   such substitutions as counterfactual diagnostics. Confirm any proposed
   calibration on whole plants with their own clocks and geometry.
4. Distinguish the interval between consecutive completions, the duration
   of one unfolding, time since the last completion and elongation. Intersect
   plausible intervals and phases with dated count constraints. Compare at
   common dates and common counts, crossing fixed duration in calendar time
   with fixed duration in developmental intervals. Check which ranks really
   changed. Keep alternate interpretations of discordant records.
5. For each plant, compare the count, height, radial distribution, angular
   pattern and contributions by rank. Report any rotation optimised on the
   observations. An overlap of normalised shapes discards the absolute count.
   Cross insertion height, exposed petiole length, intrinsic bend, added
   load and stiffness before interpreting a better fit. Keep individual
   identities unassigned unless independently established.

## Audit a shortfall in the first open ranks

- Keep site, rank and developmental time distinct. To test a set of observed organs on one date, use site-indexed `PinnateLengths@1` factors. Keep the unobserved, expanding leaves unchanged in a first contrast and test them separately. A list of site overrides is a diagnostic for those organs. A predictive law needs validation over time.
- Anchor a recent measured rank by identity if dates allow it, then propagate **joint** successive differences or residuals. Use earlier contiguous blocks to predict the next ones and verify the bias before extrapolating. Show how much the anchor alone improves predictions. Do not combine independent maxima into a fictitious plant.
- Recheck sections, fresh load, endpoint radius and local flexion after a length change. Compare total blade area above the threshold, counts inside the observation window and simulated hits beyond it. Longer leaves can increase area outside a fixed cylinder while contributing no returns inside.
- Compare a rotation about the attachment to a lateral excursion integrated along the bearer (`PetioleDeparture@1`). Preserve the enclosed run, arc lengths, tangent at the junction, organ identities and load. Inspect both signs and the height cost. Check for surface folds along adjacent mesh rings. Keep the terminal moment calculation in its actual plane. Never equate a translated plane with torsion.
- Fit one azimuth per fragment, repeat on the best-supported segment and compare with disjoint stations and virtual radial controls. A direction supported above an occlusion does not identify a hidden connection. Test an alternative common centre on fragments held out from estimating it. Report both the chosen axis and the optimistic best axis when ranks are unknown.

## When the deficit concerns distal leaflets

- Count occupied voxels by organ *and* actual attachment position, including spacing and grouping. Split mixed voxels across hits. Check the dominant cohorts by removing each scanner station and by changing the registration convention.
- Bound reach using spheres centred at loaded insertion points with radius equal to arc length. Test intersection with voxel boxes. Keep one azimuth per crown, then separately report what changes if azimuth is refitted. A contact is a necessary condition under the assumed axes. A blade cannot occupy every contact simultaneously.
- Distinguish the projected azimuth, the transverse plane, the 3D angle with the tangent and elevation in world coordinates. Verify the projection and inverse on paired observations. Compare by position, rank and population before transferring a shape. With `PinnaProfile`, weights follow permanent insertion sites. They cannot represent a changing rank law by themselves.
- Separate a fixed mass experiment from a second calculation with interval loads proportional to the change in summed length × width. Recompute the equilibrium in the latter. Audit the arc length on the mesh, the first direction and the change to the terminal direction at two resolutions. Compare intermediate blade positions before importing a bending routine.
- Check whether a gain in the target shell merely moves material from the central zone or out of the scan cylinder. Track height quantiles, occupied voxels above a lower threshold, leaf area, count and width of connected components on a second specimen. Report when observation identity or age makes transfer indeterminate.

## From sectors to possible supporting axes

- Fit one rotation per crown on the training views, using the stem frame of the observations for both scanners and plant. Enumerate handedness and plausible rank offsets. Show how many rank assignments have the same angular residual before using axis lengths or loads to choose among them.
- Use the remaining stations to measure positional agreement in both directions. Keep a separate count of occupied voxels by zone. Include the central region and a lower altitude as diagnostics. Repeated splits of the same acquisition assess sensitivity to the view, not biological generalisation.
- Compute connected components independently of the sector cut points at more than one linking radius. Cross-tabulate actual simulated contributing organs by sector. A sector can contain several leaves and one leaf may cross several sector boundaries. Treat a visible ridge as a geometric target until its connection to the supporting axis is established.
- Separate a longer wait before unfolding from a longer unfolding phase. Match the count and phase of fully open leaves when changing the number of simultaneous expanding leaves. Report any difference in emitted events, simulated age, area and stiffness. Test the same posture adjustment at later ranks before treating it as an individual trait.
- If extra organs appear in the modelled envelope, remove the experimental change on one cohort at a time without deleting the organs. Recompute the mechanics and the occluded first returns. Keep that analysis separate from selection or validation based on predefined scenarios.

## Freezing a growth series

- Record the first and last observed ages, origin of calendar time, initial stock, open organs versus retained organs and any extrapolation. Match the insertion of the measured rank to its permanent site. A spatial gradient along a stem at one date rarely gives its growth rate over time.
- When extending an FPA, check actual emission times at the first, intermediate and last sites. If the number of sites changes the emission interval, rescale all clocks in development units, including fruit onset and expansion. Compare events, rank, length and phase on a common date grid. Extend an increasing juvenile allometry through its anchor before allowing a mature plateau. Flag the plateau and test against other stands.
- Estimate persistence of posture across ranks with whole trees held out. Repeat with groups held out when sample size permits. Record the length fractions used for proximal and distal chords, angle origin and plane. A cross-sectional estimate across leaves does not measure ageing of one organ. Keep a neutral profile when the individual is unknown.
- For pinnate crowns, try `Leaf.frond_posture` with unit spans, zero deviations, then independent spans and opposite deviations. Compare changes in loaded bending on the original chords, alone and together. Recheck area, retained organs, stem and clusters. A measured angular difference under gravity is not a rest-shape coefficient. Check support rotations before attributing a discrepancy to ground contact.
- For simulated scans, lock orientation on the calibration stations. Report paired diagnostics per plant on the other stations and the direct transfer before changing local allometry. Held-out views of one tree are conditional checks. Keep unresolved identities explicit. Do not select one shared clock by pooling opposing residuals.
- Archive the native profile, its FPA and checksums, applied code revisions, calendar and conversion, evidence by parameter, rendered frame ledger and limitations. Check first, intermediate and terminal frames, decode the complete movie and verify masks, clipping and fruit visibility. A reproductive display needs separate evidence before use as a yield model.

### Replaying green crown counts

Record whether the inventory begins at emergence or at full opening. Both
`UniformCrown@2` and `PinnateCohorts@2` accept `rank_at_full_opening`. Check
how many rank-zero spears remain visible. Sum open and total blade area
separately. For an inventory-derived area or LAI, identify the upscaling
formula and planting density. Agreement with a product of fitted inputs
checks the bookkeeping, not independent prediction.

When using `FrondPruning` to replay the exits from a stock of green leaves,
report the initial and final constraints, implied losses, intervening
interpolation and rounding. An exit can mean senescence, removal or a
different census definition. Verify that a removed site never returns.
Transfer the stock change to other groups using only their initial data.
Compare the errors of per-leaf geometry and crown area. Keep observed
bunches in a snapshot separate from the annual number of new bunches.

## Predicting green frond retention

Use `Leaf.frond_longevity` when testing a lifetime hypothesis. Document the
rank-one event, observed or assumed emission rate, prehistory, temperature
or stress forcing and its time units. Integrate exposure separately for
each frond. Begin early enough to simulate the initial census and increase
the size cap to verify it never controls the result. Check monotone loss
of identities, identical emission histories and surviving axillary fruit.

Reserve later censuses and whole treatments before fitting. With a fixed
opening cadence, a change in green stock constrains the number leaving
the green pool. A dry stock also depends on detachment and management.
Keep it as a separate observation. Cross-check digitized figures against
tables at overlapping dates. If their levels differ, infer any common
offset from calibration dates only and retain the uncorrected analysis.
Evaluate sensitivity to the phase of the census and the opening cadence.
Show the effect of extending the observation window. Describe which
weather and emission values are known retrospectively.

Report the errors due to green counts, representative leaf area and
rounding separately. Measure one-sided open leaflet meshes and record
spears separately. A total computed from count and reference area, or
an index obtained by multiplying by density, shares its inputs with the
calibration. Seek independent measurements for validation.
