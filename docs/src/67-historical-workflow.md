# [Historical botanical editing workflow](@id historical-botanical-workflow)

To adjust a merisier, a botanist could open its FPA, choose a physiological
age, change an internode dimension at that age and inspect a simulated branch.
The **Reference Axis View** brought several such choices together in one table.
This page tracks the controls needed to reproduce that workflow in Julia.

## Try a reference-axis edit

With the `examples/reference_axis` project active in Julia, load the example
and start its local server. The default FPA is a merisier.

```julia
using AMAPSim
include(joinpath(pkgdir(AMAPSim), "examples", "reference_axis", "run.jl"))
server = serve_reference_axis()
```

Open the address printed by Julia. Under **Control ages**, select a diameter
cell to open its curve at that physiological age. Click a control point on
the graph, enter a diameter in centimetres and choose **Update point**.
To insert a point, select a position between the existing points and choose
**Add point**. The table shows the effects across ages.

Under **Architectural simulation**, leave **Stages to display** on **Range**
and set **Start stage** to `0` and **End stage** to `2` to keep views at
0, 1 and 2. To inspect just a few stages, choose **Specific stages** and
enter an increasing **Stage list** such as `0, 3, 4`. Enter a seed and click
**Simulate**. In both modes the plant grows from stage 0 to the last
requested stage. **Displayed stage** lets you switch between the snapshots
you chose to keep.

**Skeleton** shows the organ centrelines. Select **Organ surfaces** under
**Geometry** to see organ shapes and thickness. The table and graph show the
numerical diameter.

Pass an FPA or a version 2 workshop project (`.axis.toml`) to
`serve_reference_axis(path)`. The workshop stores botanical roles in
`product_symbols`. This table is empty until you assign a role. AmapSimEdit
CFG files use separate version numbers. Both CFG v1 and v2 are supported.
To embed the workshop in a Bonito application, use
[`reference_axis_editor`](@ref). Close the local server with `close(server)`
when finished.

To grow the same project in Julia with the roles you selected, pass the
workshop dictionary to the generator.

```julia
using AMAPSim
project = read_reference_axis_project("my_plant.axis.toml")
tree = generate_plant(project.parameters; stage=2, product_symbols=project.product_symbols)
```

The resulting [MTG nodes](@ref inspecting-products) have their own botanical
symbols. The original FPA inside the project stays unchanged.

## Which window did what?

| Historical interface | User action | Source in the archived application |
|---|---|---|
| AMAPstudio **Xplo**, AmapSim module | Select an FPA, age, output interval, seed, geometric and topological simplification and optional plug-ins. Xplo launches the C++ `gaspp` program and reads the resulting OPF. | In `jeeb/trunk/src/jeeb/xplo/module/amapsim/`, see `gui/AmapSimRelay.java` line 87, `model/AmapSimInitialParameters.java` line 42 and `model/AmapSimModel.java` lines 141 and 210. |
| AMAPstudio **Simeo**, AmapSim module | Choose FPA files from a table, set each plant's age and random seed, add the selected plants to a scene, then choose a target age for evolution. | In `jeeb/trunk/src/jeeb/simeo/module/amapsim/`, see `extension/itemchooser/FpaFileChooser_en.properties` line 12 and `gui/SimEvolutionDialog.java` line 92. |
| **AmapSimEdit** (Qt), botanical parameter editor | Create or open an FPA, edit botanical laws and compare their values across physiological ages. The **Reference axis Structure** command opens **Reference Axis View**. | In the C++ archive under `amapsim/AmapSimEdit/`, see `parameter.ui` line 8461, `parameter.ui.h` line 3557 and `axetableform.ui` line 23. |

## The reference axis

A row represents a **physiological age**, the developmental state of a bud.
The table builds its row list from the ages at which the displayed laws have
control points. Each row can have a botanical name. A user can add a law as a
column, compare values across ages, edit a point, or open a surface to inspect
how the law varies with position. Lateral-production columns identify the
production, its zone and the branching mechanism. The code for constructing
the table, opening a cell and editing its values is in `axetableform.ui.h`
at lines 145, 325, 501, 575 and 596.

Naming an age annotates the table. The growth-unit differentiation laws
determine when the bud changes state. A simulation horizon describes how far
to grow the plant, and a branch order describes its position in the branching
hierarchy. In a native Julia template, the modeller can also define named
axis categories and explicitly assign an initial physiological age to each.
[Axis categories](37-axis-categories.md) · [Units and developmental time](43-parameter-units.md)

The legacy editor writes two files. The **FPA** carries the model's numerical
laws. The sibling **CFG** stores editor configuration, including a count of
named ages followed by one `age label` record per name. The remainder of that
line is the label and may contain spaces. A second count introduces the
selected custom columns and their display names. An FPA on its own therefore
supplies the numerical ages and laws, while recovery of the original labels
requires the matching CFG. Use **Import calibration table (CFG)** after opening the matching FPA. The table shows active branching mechanisms by production and zone, followed by custom columns in their saved order. Click a stored value to open its law at that physiological age. Surface cells open at bearer position 1, the position shown by Qt. Legacy widgets without a matching law are marked **Unavailable**. Its mode flag also identifies the Qt presentation
when the FPA laws fit both modes. Saving the workshop as TOML keeps the
mode and its alternative calibration with the edited FPA bytes. Exporting an FPA gives the numerical model on its own.
See `parameter.ui.h` lines 1550 and 1608 and `axetableform.ui.h` lines 901
and 948.

## Following the bud through successive growth units

On a new single-axis plant, set the simple age increment to 2 at FPA age 1.
With a probability of 1, each new growth unit advances two physiological
ages. With intermediate probabilities, successive growth units can occupy
the same age. The table shows the ages of the first six units at simulation
stage 6, with seed 1. Each row starts from the same single-axis template.
Both the historical Julia replay and the C++ executable read the edited FPAs.

| Calibration | Physiological ages of the six growth units |
|---|---|
| Simple, probability 0 | 1, 1, 1, 1, 1, 1 |
| Simple, probability 0.25 | 1, 1, 3, 5, 5, 7 |
| Simple, probability 1 | 1, 3, 5, 7, 9, 11 |
| Semi-Markov, one growth unit of residence, absolute target 7 at age 1, then increments of 2 | 1, 7, 9, 11, 13, 15 |

The simple form writes both the original progression laws and the equivalent
residence and destination laws used by the engine (AmapSimEdit
`parameter.ui.h`, version 2 writer). In semi-Markov mode, a positive
destination value is an increment, and a negative value encodes an absolute
FPA age. The workshop presents these as two named choices. If an FPA admits
both interpretations, a fresh FPA import opens the simple form. A saved
workshop project records the modeller's choice explicitly.

## Lateral production on a bearer

The original Qt form stores two positional surfaces for each zone-dependent
law of a lateral production, one for each zone. Its four branching pages
cover immediate, delayed, cycle-delayed and traumatic development. The
production-wide laws specify the product's nature, the number and probability
of axillary sites, and the production window. In the Julia workshop,
**Across the production** exposes those shared curves. **Preformed zone** and
**Neoformed zone** select the corresponding zone on the bearer. For a given
branching process, each surface takes the physiological age of the bearer and
the developmental position as inputs. Both coordinates start at 1 in the FPA.

At a selected age, view the law across positions or switch the plot to view
it across ages at one chosen position. The modeller can edit a control point,
add a new age slice and set the interpolation between ages or within a slice.
The **Markov** or **Semi-Markov** selection applies to the whole production
across both zones. In the archived engine, delayed and traumatic branching
share a model flag. The Qt form writes four switches in a different order
from the engine's dispatch. The workshop follows the engine and preserves the
unused fourth flag. See `AmapSimEdit/lp.ui.h` lines 16, 1019 and 3765 and
`VitisModels/AmapSimMod/RamifEngineAMAP.cpp` lines 237, 443, 698 and 1002.

**Duplicate production** creates a named copy of the selected production,
including its two zones, branching models and laws. The copy is immediately
selected for editing. Both the original and the new production are active in
subsequent simulations.

The segment-count table and the **Lateral production** menu share a selection.
A production row highlights its organs and opens its laws for editing. The
**Founding axis** row selects the founder, which has its own reference-axis
curves. If an organ has no recorded production, it appears under **Unspecified origin**.

With the original merisier, select **feuilles**, **Neoformed zone**,
**Immediate** and **Initial branching probability**. Change the
control point at age 1, position 1 from 1 to 0. Check **Compare with starting model** and simulate at seed 1 and stage 2 with **Historical AMAPsim (LP64)**, the default engine in the workshop example. The edited model produces 24
leaf segments, compared with 25 in the original. The segment counts on the
founding axis (27) and from the short shoot and flower production (19) are
the same in both runs. In the changed-sites table, follow rank 11 on the
founding axis to the short shoot, then rank 6 on the short shoot to the
missing immediate leaf. Display the original to see that leaf in purple and
the other segments of the selected production in orange. Click the leaf to
open either initial-dimension curve at physiological age 601, the initial
age of the axis that owns the segment. Its bearer has initial age 237.
The C++ method `BrancAMAP::computeInitialLengthDiameter` uses that owning
axis age for FPA laws 115 and 116. The fourteenth internode of the founding
axis gives a second example. Its growth unit is at physiological age 2,
while the initial-dimension curves still use age 1.

### Checking a calibration against the C++ merisier

We ran four versions of the archived `merisier.fpa` in the historical
Julia workshop and the C++ executable using seed 1 and stage 2. Each edit starts from
the original FPA. In the positional edits, age and position are both 1.
Counts refer to realized, living segments by the production that created
their axis.

| Merisier FPA | Founding axis | Short shoots and flowers | Leaves |
|---|---:|---:|---:|
| Original | 27 | 19 | 25 |
| Leaf axillary probability at age 1 set to 0 | 27 | 57 | 0 |
| Initial immediate probability in the preformed zone set to 0 | 27 | 19 | 25 |
| Initial immediate probability in the neoformed zone set to 0 | 27 | 19 | 24 |

The independent C++ run and historical Julia replay matched all 296
segments by physical bearer rank, whorl slot and internode rank within
each axis. The distal endpoints matched exactly in all four runs. The
largest difference on any base coordinate was 1.5 × 10⁻⁸ cm. The largest
upper diameter difference was 6.0 × 10⁻⁸ cm. For reproduction, the C++
build recipe is in `dev/evidence/native-core-2026-10-28/cpp-build-provenance.json`.
The original FPA records edited in the second, third and fourth rows are
on file lines 969, 1034 and 1137, respectively. With that audit executable,
run the following command for each saved FPA and read the `axes` and
`organs` arrays from its `BENCH_JSON` output.

```sh
gaspp-frame-audit merisier.fpa 2 1 -S0 -s0 -omerisier-stage-2
```

The geometry calibration can be checked on the same tree. At FPA age
601 and position 1, set the length multiplier (law 94) to half its
original value and the diameter multiplier (law 95) to three quarters.
Assign drawing symbol 3 at age 601 and export the FPA. At stage 2 with
seed 1, both the C++ executable and the historical Julia replay produced
71 segments, including 25 leaves. Each leaf measured 11 cm along its axis
and had a 13.5 cm transverse scale at both ends, compared with 22 cm and
18 cm in the original. The drawing symbol determines how the mesh uses
that transverse scale.

**Julia architecture (PlantSimEngine)** uses Xoshiro and reconstructs MTG
geometry. With the same FPA and seed, its global axillary edit produces 19
short-shoot segments, and its neoformed edit removes the leaf at ranks 9
and 6. Suppressing one production changes the random draws available to the
others. The historical workshop provider supports zero to three lateral
productions using the legacy internode representation.

## Coverage of the authoring workflow

The historical tabs allowed revisiting any previous choice. The following
sequence gives a practical order for building and checking a new plant.
The Julia column distinguishes the existing model from the remaining editing
work.

| Step | Historical control | Julia coverage and next editing task |
|---|---|---|
| 1. Start a model | **New** supplies defaults. **Open** and **Save As** allow an architectural template or species FPA to serve as the starting point. | **New plant** offers the original new-plant settings, including the first production `LP1`, or a single founding axis. Users can also open a species FPA or a saved project and return to the preceding draft. |
| 2. Establish the reference axis | Set the initial physiological age and ceiling. Inspect or name the control ages in **Reference Axis View**. | **Control ages → Table columns** adds or removes one-dimensional axis laws and saves their order in the workshop project. Click a value to open the corresponding curve at that age. Import the matching CFG to restore the Qt table layout, named ages and production-specific links. Save the project to keep the layout. |
| 3. Define branch behaviour | **Branch** covers shape, insertion, dimension and pruning, proleptic dormancy and sympodial growth. | **Branches** groups the laws for these five steps at a chosen physiological age. Set the insertion type, position counting or dormancy behaviour by name. Open the corresponding curve or the age-by-position survival surface to edit its values. Import the matching CFG to restore the nine Branch switches. Turning a section off hides its laws and uses the Qt defaults for simulation and FPA export. Turning it back on restores its calibration. Save the workshop project to preserve both the switch state and the original curves. |
| 4. Describe each growth unit | Select internode distribution for the main and additional cycles, simple or semi-Markov metamorphosis, and polycyclism. The semi-Markov form sets residence parameters and up to five weighted transitions. | **Shoot development** opens the preformed and neoformed laws for the first cycle, the second cycle and the shared cycles 3–5. **Polycyclism** edits the conditional cycle-count distribution at a chosen age. **Metamorphosis** switches between the simple probability/increment laws and semi-Markov residence with up to five weighted destinations. Users can choose an increment or an absolute age and see its arrival age and share. The project saves the alternative calibration. |
| 5. Size and represent organs | **Organ** sets initial length and diameter in centimetres, their changes through time, and the graphical symbol by age. | **Organs** assigns a drawing symbol by age and opens the dimension and maturation curves. **Axis surfaces** edits the length and diameter multipliers and the survival probability by age and position. The project keeps the imported drawing library. Creating new meshes and materials remains open. |
| 6. Define lateral production | Choose a production and its enabled zones, then configure immediate, delayed or traumatic production. The legacy form also contains a cycle-delayed page. | Users can add a fresh production or duplicate one, edit its two zones, branching processes and flags, and assign a botanical role for PlantSimEngine. A project stores these roles by production index, alongside its own FPA. Removing a production and updating its references still needs a control. |
| 7. Check the plant, then run a series | Test an isolated axis at a chosen initial physiological age. Inspect the complete plant at a chosen chronological age and seed. Selecting a branch in the 3D preview can take the modeller back to its parameters. | Click an organ to open its initial dimensions, position-dependent multipliers or drawing symbol at the coordinates used by the selected engine. The plant stays at the same stage and camera angle. Direct links to the branching laws that produced a specific organ remain open. |

The original Qt widgets are in `parameter.ui` at lines 774 (plant), 1594
(branch), 4797 (growth unit), 5211 (simple metamorphosis), 5443 and 6335
(semi-Markov transitions and residence) and 7879 and 8112 (organ dimensions).
See `lp.ui.h` line 2535 for the branching pages and `simulation.ui.h` line
141 for selection in the 3D preview. For the Julia equivalents, see
[Parameterization workflow](42-parameterization-workflow.md),
[Growth and branching](25-growth-and-branching.md) and
[Native scene editor](66-native-editor.md).
