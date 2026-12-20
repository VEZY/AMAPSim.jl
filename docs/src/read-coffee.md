# Read a coffee tree before fitting it

Two stems look straight. Did one tip build the whole stem, or did several
shoots take turns? Start with the marks you can still see. Then use an
Arabica coffee tree to reconstruct the sequence of branching events.

```@raw html
<link rel="stylesheet" href="assets/branching/reading.css">
<section id="reading-lab" aria-label="From a twig to a coffee tree">
  <div id="read-status" role="status">The interactive plates need JavaScript. Follow the same five observations below.</div>
  <div id="read-activity" hidden>
    <div id="read-steps" role="group" aria-label="Choose an observation"></div>
    <div id="read-question">
      <strong id="read-heading" role="heading" aria-level="2"></strong>
      <div id="read-prompt"></div>
    </div>
    <div id="read-choices" role="group" aria-labelledby="read-heading"></div>
    <div id="read-plate">
      <div id="read-plot"></div>
      <small id="read-source"></small>
    </div>
    <div id="read-timeline">
      <button type="button" id="read-play">Replay</button>
      <input id="read-stage" type="range" min="0" max="3" step="1" value="3">
      <output id="read-position" for="read-stage"></output>
      <button type="button" id="read-top" aria-pressed="false" hidden>Top view</button>
    </div>
    <div id="read-answer" aria-live="polite" aria-atomic="true">
      <strong id="read-result"></strong>
      <div id="read-note"></div>
    </div>
    <a id="read-bud-link" href="branching-lab.html?example=bud#branching-lab" hidden>Follow this bud in 3D</a>
    <div id="read-import" hidden>
      <label for="read-file">Optional · Compare a local S3 count table. The file stays in this browser.</label>
      <input id="read-file" type="file" accept=".csv,text/csv">
      <span id="read-message" role="status"></span>
      <button type="button" id="read-clear" hidden>Remove data</button>
    </div>
    <div id="read-controls">
      <button type="button" id="read-back">Back</button>
      <button type="button" id="read-next">Next</button>
    </div>
  </div>
</section>
<script type="module" src="assets/branching/lesson.mjs"></script>
```

[Download the practice field sheet](assets/branching/trace-sheet.csv).
Hide the last three columns and read the fictional twig A from its tip
towards its base. Which junction suggests a relay? Where did growth probably
resume? Which mark would you leave unresolved?

## 1. Follow the growing tip — monopodial or sympodial?

The **shoot apical meristem** is the growing tissue at the tip. On a shoot
with scaly buds, a band of bud-scale scars beside several short internodes
can mark a previous restart. Trace the axis through the band.

**Monopodial growth** means that the same tip keeps building the axis,
even if it pauses. In **sympodial growth**, each tip stops and a lateral
shoot takes over. Each stretch built by one tip is a **module**.
An isolated relay after injury can occur on a normally monopodial tree.

Try the two illustrated histories above, then select **Faint mark**.
The two bands on the first twig
delimit three stretches of extension. Several flushes can occur within one
year. Assign calendar dates only when a local marker or an independently
established rhythm supports them. See [Barthélémy and Caraglio (2007),
figures 4–5 and 9–10](https://doi.org/10.1093/aob/mcl260) and
[Caraglio (2015), pp. 47–48](https://amapstudio.cirad.fr/_media/formation/caraglio_architecturevegetale-2015.pdf#page=47).

## 2. Follow one axillary bud — syllepsis or prolepsis?

A **node** is where a leaf attaches to the stem. An **internode** is the
stretch between two nodes. Look in the angle between a leaf and the stem
(the **leaf axil**) to find the **axillary bud** that can form a side shoot.

Select **Timing** above and press **Replay**. Both drawings follow the bud
at node 1. Watch the numbered nodes on the main stem and count only the
green internodes on that one side shoot.

| Main stem | Immediate branching (syllepsis) | Delayed branching (prolepsis) |
|---|---|---|
| Node 1 | The lateral starts developing. No internode yet. | The bud rests. |
| Node 2 | The lateral produces its first internode. | The bud finishes its rest. No internode yet. |
| Node 3 | The lateral adds its second internode. | The lateral produces its first internode. |

With **syllepsis**, the lateral meristem develops without a rest. It still
takes time to produce an internode. With **prolepsis**, it rests first.
Look for a long first internode (a **hypopodium**) in the first case, or
scale scars and short basal internodes in the second. Check several intact
junctions. If the marks are ambiguous, record **unknown**.

The [AMAPSim model](https://amapstudio.cirad.fr/_media/soft/amapsim/ann_bot_2007.pdf#page=4)
schedules a new axis and its first growth test separately. Here the two
axes have the same rhythm. Each produces one internode per active step.
A **growth unit** spans two steps, so waiting until the end of the first
unit costs the bud at node 1 one step. The delay can be longer or shorter
in a real plant.

Choose **G · Follow one bud** in the [3D branching lab](branching-lab.md).
The [workshop examples](axes.md) instead show one whole flush per frame.
Several events can then appear in the same picture.

## 3. Describe the architectural unit

For an unpruned young Arabica tree, start with **Roux’s model**. The upright
(**orthotropic**) trunk keeps its apex, extends continuously and bears
sideways-growing (**plagiotropic**) branches.
Flowering is lateral on the branches. Seasonal changes in extension rate
can still occur. The scaly twig in step 1 illustrates a different growth
rhythm. Its marks cannot be used to assign years to a coffee stem.
See [CIRAD’s description of Roux’s model](https://greenlab.cirad.fr/GLUVED/html/P2_GLab/App/GLapp_study_001v0.pdf#page=2).

In **Axes**, reveal each category in turn. Use **Top view** to see how
successive opposite pairs turn through a quarter turn (**decussate
phyllotaxy**). The architectural unit describes which kinds
of axes recur and what each can produce. For the vegetative example we use
three [physiological ages](37-axis-categories.md) for wood.

| What to trace | Rule retained in the coffee example | Check on the skeleton |
|---|---|---|
| Orthotropic trunk (PA1) | One continuing apex, opposite leaves, successive pairs rotated by 90° | Count trunk metamers from the base, starting at 1 |
| Primary branch (PA2) | A lateral can start without rest (syllepsis) at either of two positions | Record zero, one or two realized axes at each rank |
| Secondary branch (PA3) | A lateral on a primary can extend after a rest (prolepsis) | Record its parent and its rank on that parent |

The coffee panels replay a separate simulation. In **Axes**, stop at node 8
and reveal the primaries. An open circle marks the new primary at that rank. At node 9
its first internode is visible. The two axes grow at slightly different
rates, so events in one frame need not be simultaneous.
[Dauzat et al. (2013), figure 2](https://www.alice.cnptia.embrapa.br/alice/bitstream/doc/979008/1/buildingfoundations.pdf#page=2)
compare young primary branches with the stem above their insertion.

A vertical replacement shoot may have the same developmental role as the
original trunk even though it has a different branching order. Record its
origin before assigning an age. Replacements, flowers and higher woody
orders lie outside this example.

## 4. Recover relative time from a single crown

Count the trunk metamers above a branch. If the branch started with its
supporting node, every later trunk metamer marks another interval available
for branch development. A delayed branch spent part of that time waiting.

In **Rank**, follow the orange branches on the simulated tree. The trunk has
24 metamers. Compare the two counts below.

| Insertion rank from the base | Later trunk metamers | Metamers on each primary |
|---|---:|---:|
| 8 | 24 − 8 = 16 | 17 |
| 18 | 24 − 18 = 6 | 6 and 6 |
| 22 | 24 − 22 = 2 | No primary recorded |

The lower branch had ten additional trunk emission intervals. Its own
emission rhythm determines how many metamers it produced. On measured
trees, plot the number of metamers per branch against the number of trunk
metamers above its insertion. Compare slopes within a cultivar, treatment
and stage. [Matsunaga et al. (2016), table 1 and figure 2](https://link.springer.com/article/10.1186/s40064-016-3762-4#Fig2)
show how this relationship varies across ages and planting arrangements.

Use intact marks for the sequence of events. A dated pruning cut or a
known seasonal boundary can anchor that sequence in time. Where the
duration of a rest remains ambiguous, mark a subset of buds and revisit
them. Record the last closed and first open observations as an interval.

## 5. Check variation before fitting lengths

**Spread** compares the [20 simulated plants](53-coffee-growth-and-geometry.md)
with the [published Rubi means](50-coffee-architecture-review.md). All
20 trunks reach 24 metamers. Developed secondary axes range from 5 to 22.
The simulations can therefore differ in branching while sharing the same
trunk count. Compare the spread and association of counts on whole plants
before changing internode length to correct a height discrepancy.

The coffee panels replay woody axes exported from AMAPSim at horizon 3.
The **Axes** slider stops at successive trunk emission events for seed
`2026`. The drawing uses schematic lengths and inclinations. Switching layers
reveals axes of the same simulation. Horizon 3 is a structural comparison
with S3, a destructive sample at 352 days after planting. The simulated
horizon has no fitted conversion to days.

### Optional comparison with individual plants

Use the **Spread** file chooser for the ten irrigated Rubi reconstructions
at S3. Supply an unquoted, semicolon-separated CSV with these column names.
Additional columns are ignored.

```text
groupe;id;metameres_tronc;axes_primaires;axes_secondaires
```

Each row represents one tree. Only group `P3_Ru_i` is selected. Use unique
IDs, report integer counts, and check whether an initiated branch with no
extended internode was included. The graph reports sample standard deviations
across plants. The published standard error describes uncertainty in a mean.
The browser reads counts locally and forgets them on reset or reload.

## Turn the observations into rules

Write down the axis categories, the allowed fates of each bud and the evidence
for each transition. Sketch the skeleton with equal internode lengths.
Check the rank of the first branches, gaps in pairs and the distribution of
secondaries. Then measure lengths, diameters and angles within each category.

Continue with [coffee rules and parameters](52-coffee-parameterization.md)
or [fit a small tree from a field sheet](calibrate.md). To plan a survey
of another species, use the [field protocol](field.md).
