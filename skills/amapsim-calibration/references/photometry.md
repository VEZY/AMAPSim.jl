# Projected measurements from images

Use these estimates for preliminary constraints or for comparing a simulated
view to a photograph taken from a known direction. Keep measurements of real
plants and renders in separate series. A render can test the annotation method.
It cannot validate the profile that produced it.

## Record landmarks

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
