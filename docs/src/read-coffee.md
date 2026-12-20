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

## 1. Follow the growing tip

On a shoot with scaly buds, a band of bud-scale scars beside several short
internodes can mark a previous restart. Trace the axis through the band.
If the same apex resumed extension, the system is **monopodial**. A pause
is compatible with that diagnosis. When the tip stops permanently and a
lateral repeatedly takes over, the succession of shoots is **sympodial**.
An isolated relay after injury can occur on a normally monopodial tree.

Try the two illustrated histories above, then select **Faint mark**.
The two bands on the first twig
delimit three stretches of extension. Several flushes can occur within one
year. Assign calendar dates only when a local marker or an independently
established rhythm supports them. See [Barthélémy and Caraglio (2007),
figures 4–5 and 9–10](https://doi.org/10.1093/aob/mcl260) and
[Caraglio (2015), pp. 47–48](https://amapstudio.cirad.fr/_media/formation/caraglio_architecturevegetale-2015.pdf#page=47).

## 2. Read the base of a lateral shoot

Look closely where the lateral joins its parent. A long first internode
without scale scars often suggests **immediate** development. A tight cluster
of scars and short basal internodes may indicate a bud that rested before
extending, or **delayed** development. Compare several intact junctions of
the same kind. Where bark has obscured the evidence, record **unknown**.

The **Timing** panel runs the simple [branching model](branching-lab.md)
in WebAssembly. Both histories give the leader three nodes. Immediate
branching produces one, two and three visible laterals over successive
flushes. Delayed branching gives zero, one and two. You can also
[compare the Julia diagrams](axes.md). This exercise assumes one possible
lateral per node. Coffee adds a second position.

## 3. Describe the architectural unit

For an unpruned young Arabica tree, start with **Roux’s model**. The upright
trunk keeps its apex, extends continuously and bears plagiotropic branches.
Flowering is lateral on the branches. Seasonal changes in extension rate
can still occur. The scaly twig in step 1 illustrates a different growth
rhythm. Its marks cannot be used to assign years to a coffee stem.
See [CIRAD’s description of Roux’s model](https://greenlab.cirad.fr/GLUVED/html/P2_GLab/App/GLapp_study_001v0.pdf#page=2).

In **Axes**, reveal each category in turn. Use **Top view** to check how
successive pairs alternate. The architectural unit describes which kinds
of axes recur and what each can produce. For the vegetative example we use
three [physiological ages](37-axis-categories.md) for wood.

| What to trace | Rule retained in the coffee example | Check on the skeleton |
|---|---|---|
| Orthotropic trunk (PA1) | One continuing apex, opposite leaves, successive pairs rotated by 90° | Count trunk metamers from the base, starting at 1 |
| Primary branch (PA2) | A lateral can start immediately in either of two positions at an eligible node | Record zero, one or two realized axes at each rank |
| Secondary branch (PA3) | A lateral on a primary can extend after a delay | Record its parent and its rank on that parent |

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
