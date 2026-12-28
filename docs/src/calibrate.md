# Calibrate your first plant

Start by [reading the marks on a shoot](read-coffee.md). In this exercise
we have already established that the same apex resumes after each pause,
the leader has one potential lateral per node and a flush defines a stage.

Use three fictional plants to fit the [branching model](branching-lab.md).
Predict a fourth plant after three flushes of growth. Adjust one rule
at a time or choose **Use estimate** to follow the worked solution.

```@raw html
<link rel="stylesheet" href="assets/branching/calibration.css">
<section id="calibration-lab" aria-label="Guided calibration">
  <p id="fit-status" role="status">The live exercise needs JavaScript and WebAssembly GC. The worked steps below also work offline in Julia.</p>
  <div id="fit-activity" hidden>
    <div class="fit-work">
      <div class="fit-figure">
        <svg id="fit-plot" viewBox="0 0 310 258" role="img" aria-label="Plant after three flushes"></svg>
        <div class="fit-legend"><span>Leader</span><span>Order 1</span><span>Order 2</span></div>
      </div>
      <div class="fit-control">
        <div id="fit-progress" aria-live="polite"></div>
        <fieldset>
          <legend>Grow the main axis</legend>
          Each leader has three internodes. Reach the dashed line.
          <label for="fit-length">Internode <output id="fit-length-value" for="fit-length"></output></label>
          <input type="range" min="0.5" max="2" step="0.1" value="1" id="fit-length">
        </fieldset>
        <fieldset hidden>
          <legend>When does a bud open?</legend>
          The first node appears in flush 1. Its side shoot appears in flush 2.
          <label><input type="radio" name="fit-timing" value="1" checked>Without resting (syllepsis)</label>
          <label><input type="radio" name="fit-timing" value="0" id="fit-delayed">After a rest (prolepsis)</label>
        </fieldset>
        <fieldset hidden>
          <legend>Follow the lower branch</legend>
          A shoot emerged on the first side branch during flush 3. Which rule allows it?
          <label><input type="radio" name="fit-order" value="1" checked>Only the leader branches</label>
          <label><input type="radio" name="fit-order" value="2" id="fit-third">Side shoots also branch</label>
        </fieldset>
        <fieldset hidden>
          <legend>Set the insertion angle</legend>
          The first branch makes an angle of 44°, 48° or 52° with its parent. Try the mean.
          <label for="fit-angle">Angle <output id="fit-angle-value" for="fit-angle"></output></label>
          <input type="range" id="fit-angle" min="20" max="80" step="1" value="60">
        </fieldset>
        <fieldset hidden>
          <legend>Check a new plant</legend>
          Compare the prediction with plant D. The orange segment shows where the tree differs.
          <a href="branching-lab.html?example=fit#branching-lab">Explore the fitted tree in 3D</a>
        </fieldset>
        <div aria-live="polite" aria-atomic="true">
          <div id="fit-metric"></div>
          <div class="fit-readings"><div>Observed<b id="fit-observed"></b></div><div>Simulated<b id="fit-predicted"></b></div></div>
          <div id="fit-feedback"></div>
        </div>
      </div>
    </div>
    <div class="fit-nav">
      <button id="fit-back" type="button">Back</button>
      <button id="fit-estimate" type="button">Use estimate</button>
      <button id="fit-next" type="button">Next step</button>
    </div>
  </div>
</section>
<script type="module" src="assets/branching/calibration.mjs"></script>
```

[Download the measurements](assets/calibration.csv) ·
[Download the fitted plant](assets/tree-fitted.fpa)

Each dot ends a visible internode. The diagram shows the tree after
three flushes. We set aside plant D and use only A, B and C to fit the model.

## Run the result in Julia

[Install AMAPSim](@ref install-amapsim) once. Run the following blocks in
order in the same Julia environment. A version 2 FPA file stores growth and
geometry rules. A seed selects one individual. The exercise uses
deterministic rules so you can check each change by hand.

```@example fit
using AMAPSim
assets = joinpath(pkgdir(AMAPSim), "docs", "src", "assets")
file = joinpath(assets, "tree-fitted.fpa")
plant = generate_plant(file; stage=3, seed=1, outputs=:none)
build_geometry!(plant)
length(geometry_table(plant))
```

Expect **seven** internodes. Now reconstruct the fit from the measurements.
If you prefer editing controls, open the [local workshop](@ref first-plant-workshop),
choose **Julia architecture (PlantSimEngine)**, seed 1 and stage 3. Use
**Skeleton** and **Open FPA or project** for the files below.

## 1. Mark the main axis and its pauses

Trace one growing tip through three periods of extension, called **flushes**.
Each stretch produced in a single flush is a **growth unit**.
Mark its resting buds and count the internodes between successive rests.
Check that the same tip resumes growth (**monopodial growth**). If a
lateral takes over repeatedly, investigate **sympodial growth** and
record the relays. Here each flush adds one internode to the
leader. We use **one stage per flush** for these plants.

| Plant | Leader length | First visible lateral | Order 1 shoots | Order 2 shoots | First insertion |
|---|---:|---:|---:|---:|---:|
| A | 3.9 cm | Flush 2 | 2 | 1 | 44° |
| B | 4.2 cm | Flush 2 | 2 | 1 | 48° |
| C | 4.5 cm | Flush 2 | 2 | 1 | 52° |

Start with [the main axis alone](assets/tree-axis.fpa). Fit one common
internode length by dividing total leader length by total internode count.
Measure along the stem. A vertical height would underestimate the length of
a leaning shoot.

```@example fit
lines = readlines(joinpath(assets, "calibration.csv"))
columns = Symbol.(split(first(lines), ','))
records = [NamedTuple{Tuple(columns)}(Tuple(split(line, ','))) for line in lines[2:end]]
fit = filter(r -> r.group == "fit", records)
total(field) = sum(r -> parse(Float64, getproperty(r, field)), fit)
length_cm = round(total(:leader_cm) / total(:main_segments); digits=2)
```

The nine internodes average **1.4 cm**. The first model uses this length
on all orders. To test that assumption later, measure branches separately.
For a species with several internodes per flush, [fit the count per unit](axes.md)
before changing length.

## 2. Compare two dates of bud break

Follow the axillary bud at node 1. In this example it rests during
flush 1 and produces its first internode in flush 2.
Try [immediate branching](assets/tree-immediate.fpa) (**syllepsis**) and
[delayed branching](assets/tree-delayed.fpa) (**prolepsis**) at the same three stages.
Count an axis as a visible shoot only when it has at least one internode.

Here each frame covers an entire flush. In the [node-by-node comparison](read-coffee.md)
two steps make up one flush. The step when a side shoot first becomes
visible depends on both the rest period and the observation interval.

```@example fit
function measure(tree)
    nodes = snapshot_table(tree; attributes=(:Order,))
    orders = Dict(r.node_id => r.attr_Order for r in nodes if r.symbol == :Axis)
    segments = geometry_table(tree)
    visible = unique(r.axis_id for r in segments)
    leader = sum(r.geometric_length for r in segments if orders[r.axis_id] == 0)
    (; leader_cm=round(leader; digits=2), axes=length(orders),
       order1=count(id -> orders[id] == 1, visible),
       order2=count(id -> orders[id] == 2, visible), segments=length(segments))
end

function trial(model, stage)
    path = joinpath(assets, "tree-$model.fpa")
    tree = generate_plant(path; stage, seed=1, outputs=:none)
    build_geometry!(tree)
    measure(tree)
end
[(stage, trial("immediate", stage).order1, trial("delayed", stage).order1)
 for stage in 1:3]
```

The last two columns count visible laterals. Immediate growth gives 1, 2, 3.
Delayed growth gives **0, 1, 2**, matching the observations. Both files
start a bud at every eligible node. If some sites never branch, record the
unbranched sites too and [estimate their frequency](axes.md).

## 3. Add a branch on a branch

The leader has order 0. A shoot on the leader has order 1. A shoot on that
branch has order 2. On A, B and C the lowest lateral carries one visible
order 2 shoot. Let a lateral branch in turn by changing the maximum order
from 1 to 2. Keep the delay. [Open this intermediate file](assets/tree-tertiary.fpa).

```@example fit
[(name, trial(name, 3)) for name in ("delayed", "tertiary")]
```

There are now seven axes but only **four extended axes**, including the
leader. Three axes are waiting for their first internode. This distinction
matters when your field crew counts only visible shoots.

## 4. Set dimensions and reopen the model

Measure the angle between the first segment of the lateral and the parent
tangent at the insertion. Keep later bending separate. Calculate the mean
of the three angles and edit a fresh copy of the third-order parameters.

```@example fit
angle_deg = total(:insertion_deg) / length(fit)
params = read_parameters(joinpath(assets, "tree-tertiary.fpa"))
geometry = params.axis.geometry
geometry.initial_organ_length.values[1] = length_cm
geometry.initial_organ_insertion_angle.values[2] = angle_deg * AMAPSim.LEGACY_DEGREE_TO_RADIAN
fitted = generate_plant(params; stage=3, seed=1, outputs=:none)
build_geometry!(fitted)
prediction = measure(fitted)
```

In this file the insertion curve has two control points. The first keeps
the leader upright. The second sets the angle for the lateral category.
Julia stores radians internally. The editor uses degrees.

To keep your own edits, open `tree-tertiary.fpa` in the workshop. Under
**Control ages**, set **Initial organ length** at age 1 to **1.4** and the
**Initial insertion angle** at age 2 to **48**. Use **Update point** after each edit.
Choose **Project files → Export FPA** and keep a new copy. Reopen it with **Open FPA or project**.
The [fitted file](assets/tree-fitted.fpa) contains these two edits. An
in-memory change to `params` leaves the original file untouched.

```@example fit
reopened = read_parameters(file)
@assert reopened.axis.geometry.initial_organ_length.values == geometry.initial_organ_length.values # hide
@assert reopened.axis.geometry.initial_organ_insertion_angle.values ≈ geometry.initial_organ_insertion_angle.values # hide
@assert measure(plant) == prediction == (leader_cm=4.2, axes=7, order1=2, order2=1, segments=7) # hide
@assert [trial("delayed", s).order1 for s in 1:3] == [0, 1, 2] # hide
@assert [trial("immediate", s).order1 for s in 1:3] == [1, 2, 3] # hide
measure(plant) == prediction
```

To rotate the result, use `plantviz(plant)` in a session with a
[Makie backend](65-interactive-visualization.md). Save a 3D scene with
`write_plant("exercise.opf", plant)`. Keep the FPA and run settings to
repeat growth.

## 5. Predict a fourth plant

Before examining D, decide what would count as a useful prediction. For
this exercise allow 0.3 cm of leader length error and require the exact
number of developed order 2 shoots. Keep the fitted values fixed.

```@example fit
held = only(filter(r -> r.group == "check", records))
error_cm = prediction.leader_cm - parse(Float64, held.leader_cm)
extra = prediction.order2 - parse(Int, held.order2_shoots)
@assert isapprox(error_cm, 0.2) && extra == 1 # hide
(; error_cm=round(error_cm; digits=2), length_ok=abs(error_cm) <= 0.3,
   extra_order2_shoots=extra)
```

The model gives 4.2 cm against 4.0 cm recorded for D. It predicts one extra
shoot, hence seven segments against six. Revisit the marked site. Did
the bud remain dormant, die, or extend and shed its shoot? A single
visit cannot separate those mechanisms. Changing internode length cannot
fix this error.

## Take the method to your species

1. [Record individuals and potential sites](field.md). Sketch the architectural
   model, separate shoot categories and reserve whole plants for evaluation.
2. [Fit successive orders](axes.md). Measure node counts, timing and bud
   fate by age and rank. Keep one mechanism free at a time.
3. [Give organs shape](shape.md). Measure diameter, slenderness, leaf
   dimensions, inclination and curvature. Add bending or light responses
   only with observations that distinguish them.
4. [Test predictions](evaluate.md) on new individuals and multiple seeds.
   The [Arabica coffee example](49-coffee-tutorial.md) shows how to pursue
   a fit with real measurements and report what still disagrees.
