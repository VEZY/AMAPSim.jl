# Reference-axis workshop

Open an AMAPSim version 2 FPA, calibrate a physiological-age law and replay
several stages of the edited plant. The workshop uses Julia, Bonito and
WGLMakie with a local WebGL-capable browser.

![Merisier reference axis with the 1 cm diameter point selected at physiological age 25. The bud has one destination, at age 26.](workshop.png)

## Start the example

In Julia 1.12 or later, install AMAPSim and the two workshop packages once.
Skip the AMAPSim line if it is already installed in your environment.

```julia
import Pkg
Pkg.add(url="https://github.com/VEZY/AMAPSim.jl.git")
Pkg.add(["Bonito", "WGLMakie"])
```

Start the server from any folder in the same Julia environment.

```julia
using AMAPSim
include(joinpath(pkgdir(AMAPSim), "examples", "reference_axis", "run.jl"))
server = serve_reference_axis()
```

Open the local address printed by Julia. The default plant is the merisier
fixture. To use your own plant, pass the path to `serve_reference_axis(path)`
or choose **Open FPA or project** in the running workshop. Each open
browser session works on its own copy. Keep Julia running while editing.
When finished, close the server with `close(server)`.

To start a new species from an existing plant, open the template FPA or
workshop project, then choose **New plant → Use current model as a template** and give the plant a new name. The new project keeps the edited
laws, physiological-age names and any assigned roles. **Restore previous document** takes you back to the original draft.

## Build a plant from its founding axis

1. Select **New plant**, enter `My tree`, choose **Single axis** and click **Create plant**. You can also start with **AmapSimEdit defaults (LP1)** to obtain the original new-plant settings, including the first delayed branching production. `serve_reference_axis(nothing)` opens that configuration directly.
2. In **Founding axis and growth units**, set the initial physiological age and angle. Under **Shoot development**, choose the first cycle, the second cycle or the laws shared by cycles 3–5. Click a law to open its curve at the selected age. Under **Polycyclism**, enter the probabilities of two, three and four cycles for a polycyclic unit. The fifth class gets the remainder. The probability that the first unit is monocyclic is a separate law.
3. Under **Lateral productions**, use **Add a lateral production**, enter `Leaf blades`, then click **Add production**. A fresh production starts with zero axillary probability. In **Across the production**, set **Axillary probability** to `1` at bearer age `1` and click **Apply value**.
4. With the other founding and cycle settings at their defaults, choose **Range** under **Stages to display**. Set **Start stage** to `0`, **End stage** to `3` and **Seed** to `1`. Select **Compare with starting model** and click **Simulate**. At stage 3 the initial axis has three segments. The edited model has six, including three segments from the new lateral production.
5. To expose these organs to a leaf-scale model, open **Role in structure–function models**, choose **Leaf**, click **Save role**, then **Save project**. This choice identifies the organs for a functional model. Blade shape and surface area require their own parameterization.

![Founder settings and the conditional probabilities for two to five cycles in a growth unit](growth-cycles.png)

The optional native adapter also needs PlantSimEngine. Add it once with
`import Pkg` and `Pkg.add("PlantSimEngine")`. Load the saved project to
supply the edited parameters and botanical roles to the adapter.

```julia
using AMAPSim
project = read_reference_axis_project("My tree.axis.toml")
include(joinpath(pkgdir(AMAPSim), "dev", "native", "native.jl"))
include(joinpath(pkgdir(AMAPSim), "dev", "native", "pse.jl"))
plant = NativeAMAPPSE.NativePlant(:tree, project.parameters; seed=1, project.product_symbols)
```

Attach a process at `Many(scale=:Leaf)` in the scenario to operate on those organs.
The adapter exposes `Leaf` and `Internode` by default. Include additional roles
in the scenario’s `scales` mapping when using them in applications.
[PlantSimEngine adapter and application example](../../dev/native/PSE.md)

## Calibrate a law

1. If your plant has a matching legacy CFG, use **Import calibration table (CFG)** to recover its reference-axis columns and physiological-age labels. A CFG can have zero names. You can also enter a name under **Age label** and click **Save age label**.
2. Select a length or diameter cell under **Control ages** to open its law at that age in **Reference axis curves**. You can also select a law from **Curve** and type another **Physiological age**. The first FPA age is 1. **Point value** is in centimetres for length and diameter and in degrees for insertion angles.
3. Click a marker on the curve, edit its value and choose **Update point**. Click between markers or enter an age without a control point and choose **Add point** to insert one. Bold cells in the table identify control points. Other cells show interpolated or extended values.
4. Use **Delete point** to remove a control point. Each law needs at least one. To change how the model fills the interval between points, choose an interpolation mode and select **Apply interpolation**.
5. Select **Edit bud metamorphosis at the selected age** to follow a bud along the reference axis.

## Calibrate bud metamorphosis

In **Metamorphosis**, choose **Simple** and click **Apply mode**. At a chosen
physiological age, set the **Probability of changing age** and the **Age
increment**, then choose **Save simple settings**. The preview shows the age
the bud reaches when it changes. Open either curve to calibrate its variation
along the reference axis.

To describe several possible destinations for the same bud, choose
**Semi-Markov** and click **Apply mode**. Try this at physiological age 7:

1. Under **Residence at this age**, enter 2 trials, probability 0.75 and
   shift 1. The bud's residence is one growth unit plus the number of successes
   in two trials.
2. Select two destinations. For the first, set weight 1 and **Age increment**
   2. For the second, set weight 3 and **Absolute age** 21. When the residence
   ends, the bud can move to age 9 (25%) or age 21 (75%). The preview updates
   as you type. An absolute target below the current age leaves the bud at its
   current age.
3. Click **Save semi-Markov settings**. Changing the number of destinations
   applies that count across the reference axis. Residence parameters, weights
   and targets are edited at the selected age.
4. Switch to **Simple** to recover its settings. **Save project** preserves the
   active mode and its alternative calibration. Reopening the project and
   switching back to **Semi-Markov** restores the two destinations. **Export
   FPA** produces the numerical model that the simulation uses.

![Semi-Markov settings at age 7 with residence, weights, and the two arrival ages.](bud-metamorphosis.png)

## Calibrate a branch or organ

1. In **Branches**, select a branch development step and a physiological age.
   The insertion page lets you choose how the axis attaches to its bearer.
   On the dimension and pruning page, open the survival law to see how
   the probability changes along the axis. **Axis surfaces** shows the
   counting convention used at the selected age. Switch the slice direction
   to follow one position across ages.
2. With the original merisier, open **Organs**, enter physiological age
   `601`, choose drawing symbol `3` from the library and click **Save drawing
   symbol**. The original model uses symbol `4` at this age. **Save project**
   keeps the library with the FPA. **Export FPA** writes the numerical ID.
3. Simulate stage `2` with seed `1`. Select **Organ surfaces**, highlight
   **feuilles** and click a leaf. **Inspect drawing symbol** returns to its
   shape assignment. **Inspect length ratio** and **Inspect diameter ratio**
   open the two multipliers at the age and position used for that organ.
   The leaf's transverse scale multiplies the normalized mesh coordinates.
4. To keep frequently used curves side by side, use **Control ages → Table
   columns**. Click a table value to open the curve at its physiological
   age. **Save project** preserves the columns and their order.

## Change where the merisier bears leaves

1. Open a fresh `merisier.fpa`. Under **Lateral productions**, choose **feuilles**, **Neoformed zone**, **Immediate** and **Initial branching probability**.
2. Set **Bearer physiological age** and **Position on the bearer** to `1`. The curve for this age has a single positional control point, so its value extends to subsequent positions. Enter `0` under **Lateral law value** and click **Apply value**.
3. Under **Architectural simulation**, keep **Historical AMAPsim (LP64)**, **Whole plant** and **Range**, then set **Start stage** to `0`, **End stage** to `2` and **Seed** to `1`. Tick **Compare with starting model** and click **Simulate**. Switch **Displayed model** between the original and the edit to compare them at the same stage and spatial scale.

At stage 2, the original produces 25 leaf segments and the edit produces 24.
Select **feuilles** in the segment-count table to highlight the leaf production
and open it under **Lateral productions**. Selecting **Founding axis** highlights
the founding axis. To edit a different production, choose its row or use the
**Lateral production** menu. The names come from the FPA.
In the changed-sites table, read the bearer path from the founding axis.
Rank 11 identifies the internode bearing a delayed type-1 short shoot.
Rank 6 on that shoot identifies the missing immediate leaf in whorl slot 1.
Display the original to see that leaf in purple. Orange marks the other 24
leaf segments, which retain their botanical positions. Both runs show 27 segments on the founding axis and 19
from `rameaux_courts_et_fleurs`. Repeating the same edit in **Preformed zone**
on a fresh original gives 25 leaf segments at this stage.

Click that segment on the original skeleton. Its own axis starts at FPA age
601, while the short shoot bearing it starts at 237. **Open initial length curve** opens the length law at age 601 (22 cm). **Open initial diameter curve** opens the diameter law at that same age (18 cm in this FPA). These
are source parameters. The shape symbol supplies the blade representation.
You can return to **Simulation** to inspect another segment at the same stage.

![The original merisier at stage 2 with the missing leaf selected in blue. Its bearing path goes through ranks 11 and 6 and the two curve buttons open FPA age 601.](lateral-comparison.png)

To change the whole production, reopen the original, choose **feuilles**,
**Across the production** and **Axillary probability**. Set the age-1 value
to `0` and apply. This law already has value zero at its only later control
age (601) and uses step interpolation. The historical replay produces 84
segments, with 27 on the founding axis, 57 on the short shoots and zero from
the leaf production. Suppressing leaves changes which subsequent random
draws are available to the short shoots.

For a surface, **Slice direction** switches between position at a
fixed bearer age and bearer age at a fixed position. Select a control age or
position below the plot to edit that point. Adding a point at a new age
creates a positional curve with one point. Add further positions to give
that age its own profile.

![Leaf probability along the neoformed zone at physiological age 7, with linear interpolation from 0.625 at rank 4 to 0.25 at rank 8 and a value of 0.4375 at rank 6](lateral-law.png)

To try a variant alongside the existing production, expand **Duplicate production**, enter a name under **New production name**, then
choose **Create copy**. The selected copy starts with its own copies of
both zones, branching models and laws. Both productions participate in the
next simulation.

## Replay the architecture

Select **Whole plant** to start with the initial age in the FPA or
**Subtree** to try a different initial physiological age for the founding
axis in this run. Under **Stages to display**, choose the views to keep.

- **Range** is the default. Set **Start stage** and **End stage** to keep both
  bounds and every whole stage between them. Entering `3` and `5` gives
  views at 3, 4 and 5. Equal bounds give one view.
- **Specific stages** accepts a comma-separated **Stage list** in increasing
  order. Enter `0, 3, 4` to keep those three views. Use a decimal point for
  fractional stages, for example `2.5`.

Keep the seed fixed to compare edits and click **Simulate**. In either mode
the plant grows from stage 0 to the last stage you request. Selecting fewer
stages saves memory because the viewer keeps fewer snapshots. Use
**Displayed stage** to inspect the same individual at a common spatial scale.
Under **Geometry**,
**Skeleton** draws each organ's centreline and **Organ surfaces** shows its
shape and thickness. Clear **Show leaves** to inspect the branch structure.
After a law changes, calculate the stages again.

![Merisier with views requested at 0, 3 and 4. Stage 3 shows 97 leaf segments with shapes from merisier.headeropf.](organ-surfaces.png)

The merisier shown here uses the meshes from `merisier.headeropf`. Opening a
local FPA through `serve_reference_axis(path)` also loads a `.headeropf` of
the same name alongside it. In the browser, use **Import organ shapes
(.headeropf)** to attach that file to an FPA or a saved project. With no
shape file, supported FPA drawing profiles use schematic blades. The viewer
lists unbound symbol IDs and draws their organs as lines.

The example starts in **Historical AMAPsim (LP64)**. It uses the native Julia
implementation of the historical random generator and analytic geometry.
This implementation supports zero to three lateral productions using
the legacy internode representation. Under **Simulation engine**, choose
**Julia architecture (PlantSimEngine)** to run the public Julia model with
its Xoshiro generator and MTG geometry. Use the same engine for each side
of a calibration comparison. With the merisier edits above, the PlantSimEngine
run loses a leaf at ranks 9 and 6 for the neoformed edit and produces 46
segments for the production-wide edit. The historical run loses the leaf at
ranks 11 and 6 and produces 84 segments for the respective edits.

## Keep your edits

**Save project** downloads a version 2 `.axis.toml` containing the current FPA bytes,
the metamorphosis settings, age labels, the selected reference-axis columns, assigned botanical roles
and any imported organ shapes with their shared appearance settings. Reopen
this file to keep working on the same model. **Export FPA** downloads the numerical model for an AMAPSim
workflow that reads FPA. In the historical editor, the sibling CFG carries
the labels and view settings. The workshop imports age labels from version 1
and version 2 CFGs. Their mode flag distinguishes the two presentations
when both describe the same numerical FPA. The workflow checklist tracks mesh and material creation,
lateral production deletion and import of custom Qt columns.
[Historical editing workflow](../../docs/src/67-historical-workflow.md)

## Use the application from Julia

```julia
using AMAPSim, Bonito, WGLMakie
WGLMakie.activate!()
Bonito.browser_display()
display(reference_axis_editor("my-plant.fpa"))
```

This call opens the PlantSimEngine workshop. The example launcher
`serve_reference_axis` also supplies the historical replay.
