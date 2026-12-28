# Projected measurements from images

Use these estimates for preliminary constraints or for comparing a simulated
view to a photograph taken from a known direction. Keep measurements of real
plants and renders in separate series. A render can test the annotation method.
It cannot validate the profile that produced it.

## Start with the observer's summary

The agent or observer can work outside the repository. Accept a table or
note giving the source, stage, cultivar if known, scale or ratio, view,
uncertainty and role in the decision. Use the external observation workflow
in [the dossier](dossier.md). A qualitative observation supports an assumption.
A fitted relationship still requires a Julia fit and an evaluation figure.

For platform data, check whether heights, widths and mask areas are per
view, plant or genotype. The ratio of means can differ from a mean ratio.
Match the sampled azimuths. Opposite orthographic views have identical
outlines, so six camera positions need not be six independent observations.
Flag impossible ranges before fitting. Do not equate thermal and calendar
time without a conversion or explicitly labelled stage correspondence.

## Optional local landmark analysis

Use one TOML file per image. Keep the unmodified image if permissions allow.
Otherwise record a retrievable reference with its checksum and access terms.
Save the oriented analysis copy with any crop, correction and resampling
documented. Mark the pixels on that exact copy. Use short organ IDs which
include axis, rank and organ type. Give repeated views of one plant the same
plant ID and separate filenames. Record the age or phenological stage, camera
pose, treatment, genotype, observer and missing organs in the species dossier.

```toml
kind = "photo"
plant = "tree-03"
stage = "120 days after planting"
source = "Trial B, camera 2, 2026-03-16, private"
image = "data/side.png"
radius_px = 2.5

# Optional. Omit the entire scale table unless it applies to every trace.
[scale]
a = [12, 45]
b = [12, 245]
length_cm = 20.0
coplanar = true

[[trace]]
id = "A1 node 8 branch"
axis_tip = [203, 121]
path = [[205, 200], [263, 176], [330, 158]]
```

- Coordinates are one-based pixel centres `[column, row]`, origin at top left.
  The first path point is the insertion. Place `axis_tip` along the local bearer
  towards the apex. The first path segment approximates the emerging organ's
  tangent. Record its span consistently by organ type. Use subsequent points
  along the visible centreline for projected arc length. Stop at an occlusion
  and flag the partial length. Avoid inferring points inside a hidden organ.
- Estimate `radius_px` from repeated pointing or state an assumed tolerance.
  Every segment must exceed twice this radius. Change the view or mark a longer
  baseline if needed, recording the effect on tangent estimation.
- Only use a ruler at the same depth in a plane parallel to the sensor after
  checking perspective and distortion. Otherwise remove the scale. In an
  oblique view, compare reprojected geometry with the same landmarks and
  camera instead of setting true 3D angles from these values.

## Reproduce the figure and estimates

From the repository root with a Julia environment containing CairoMakie active,
run the following commands. Supply `--project=PATH` as needed.

```sh
julia skills/amapsim-calibration/scripts/photometry.jl side.toml
julia skills/amapsim-calibration/tests/photometry.jl
```

The script writes `side-overlay.png` and `side-measures.toml` beside the
annotation, replacing earlier outputs with those names. Check the overlay for
tangent direction and tracing errors. The output records image and annotation
SHA-256 digests. Copy `image_sha256` to the TOML header to freeze that image.
For simulated inputs use `kind = "simulation"`. In Julia, include the script and
call `Photometry.runfile(path)` to return the output paths and measured rows.

Every triple reports the estimate then conservative lower and upper bounds
for **pointing only**. A segment of length d pixels can shift by at most 2r in
length and arcsin(2r/d) in direction, assuming each endpoint is within radius r.
We sum length errors along the path and angle errors for the two directions.
The unsigned angle ranges from 0° along the bearer to 180° back towards its
base. `path_over_axis` divides by the marked bearer segment. Compare this ratio
across plants only if the denominator spans equivalent landmarks. Centimetres
appear only with an explicit scale. Both ratios propagate denominator error.

These bounds exclude landmark ambiguity, curvature between points, perspective
and biological variation. Use several plants per stage where possible. Keep
different views of one individual together when splitting training and testing
data. For a law inferred from several stages, plot the digitized values and
fitted curve alongside representative marked images. Report the sample size
in individuals, the stage interval and any extrapolation. A point measurement
on a single view supports an assumption at that stage.

## Compare a growth series

1. Make a row for every camera, subject, stage and organ. Include the source URL,
   access terms, original dimensions and hash, crop in original coordinates, visible
   landmarks, occlusion flags, stage evidence, cultivar, growing conditions and role.
   A sequence of destructive samples differs from a time series on one plant. Keep
   the source calendar separate from the model clock. Match a visible transition,
   then perturb the selected model age and report how the conclusion changes.
2. Check EXIF orientation, pixel aspect and the transform of photos placed in a
   PDF. A layout can stretch a panel differently along its two axes. Recover the
   embedded image or a verified isotropic export, and point on that file. Keep
   attribution, permission and modification notes for every derivative. If a tip
   is clipped, its span is a lower bound. If a neighbour covers the base, use a
   visible local segment or another view. Prefer an original measurements table
   over a low-resolution illustration. Keep summary ratios and individual
   measurements distinct.
3. Pick one observable and its support before searching parameters. A height
   measured from the ground, a full bounding box, and an envelope restricted to
   fruits can all differ. Exclude the same attachments from both views. Use a
   fixed camera for before/after renders. Label separately reframed vignettes.
   Use multiple camera directions for unknown poses. State whether predictions
   are medians, means, or ratios of means. A 2D fit usually leaves several
   combinations of shape, count, stage and camera pose plausible.
4. Reserve a plant, plot or source before fitting. If identity is ambiguous,
   group conservatively and state which identities could overlap. Multiple ears
   on one stem or different views of a plant are correlated. Report the number
   of groups and per-observation residuals, plus the same error on a baseline.
   Other cultivars and sites test transfer. A match on one organ or one date
   gives no evidence about the rest of the trajectory. Check the first and last
   dates, sensitivity to pointing and camera, and any parameter at a grid edge.
   Do not promote a change that relies solely on a chosen pose or makes a second
   stage worse without investigating. Keep tentative transfers as named variants.

### Small Julia example

```julia
include("skills/amapsim-calibration/scripts/photo_comparison.jl")
const PC = PhotoComparison
rows = [(group="pot1", role="fit"), (group="pot2", role="check")]
@assert PC.check_split(rows) == 1
# One-based coordinates in the original image, y down.
box = PC.extent([15,20], [45,30], [35,14], [42,24]; radius=1)
observed = box.hw                  # value, lower, upper for height / width
angle = PC.turn([20,62], [22,30], [32,12]; radius=2)
mesh_vertices = [(0.,0.,0.), (1.,2.,3.), (0.,2.,0.)]
predicted = [PC.projected(mesh_vertices, PC.camera(a,0)).hw.value for a=0:15:165]
```

`turn` takes three **successive** points. Use a point on the supporting organ
below the junction, the junction, and the tip. This differs from the forward
axis reference in `Photometry.measure`. The two extreme projected angles are
unsigned. Check direction separately. `camera` is orthographic and z-up. The
first angle rotates the image x axis in the horizontal plane. The second tilts
the camera above the ground. A half turn suffices for unsigned spans or turns
at zero elevation. At nonzero elevation, sample a full turn unless the observed
pose restricts the range. Use explicit perspective calibration for close views
with substantial depth. Run `julia skills/amapsim-calibration/tests/photo_comparison.jl`.

### When the photographed organs were chosen for visibility

Selecting the two outermost organs favours near-profile views. A median over
all azimuths can bias a fitted angle upwards. Try `PC.register` on a separate
part of the image. For example, register the bearing of two supporting axes
before measuring their distal bends. Hold the distal landmarks out of the
camera search. Compare the registered projection with the all-azimuth result.
Keep the residuals of the supporting axes and the view convention. Multiple
poses can have the same residual. The search returns the first minimizer in
the supplied order. Large residuals can indicate an architectural mismatch.
If the check set informed a change to the protocol, label the comparison
exploratory and seek new individuals before claiming an independent test.

```julia
supports = [[(0,0,0), (1,0,1)], [(0,0,0), (0,1,1)]]
pose = PC.register(supports, [0.,45.])
project = PC.camera(pose.angle)
```
