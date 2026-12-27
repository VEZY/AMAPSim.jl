# 4. Test predictions on other plants

Before adding more mechanisms, write down what would make you reject the
current one. Choose a tolerance in the units of the observation. Reserve
whole trees or plots for evaluation. Two branches on the same trunk share a
developmental history.

## Compare distributions

The following example uses three seeds to show the procedure. Use enough
replicates to stabilize the mean and spread of the quantity of interest.

```@example repeat
using AMAPSim
path = joinpath(pkgdir(AMAPSim), "test", "fixtures", "native_originals", "merisier.fpa")
function observe(seed)
    tree = generate_plant(path; stage=2, seed, outputs=:none)
    s = only(summary_table(tree))
    (; seed, axes=s.axis_count, phytomers=s.developed_phytomer_count)
end
observations = observe.(1:3)
```

Count the same entities in the field and the simulation. A lateral production
used for a leaf may itself introduce an axis into the graph. Filter by
production and role before comparing woody branch counts. Compare
within-tree positions and between-tree differences separately.

| Disagreement | First check |
|---|---|
| Correct height, too few nodes | Separate extension from internode length |
| Correct branch count, wrong branch zone | Counting base, rank direction, production window and transition probabilities |
| Correct locations, laterals too short | Birth time and dormancy before changing length |
| Correct skeleton, excessive projected area | Blade outline, expansion, inclination and survival |

Repeat each model on the same seed list. Changing a branching rule can change
later draws even with a common seed. Report the full set of results.
The [coffee evaluation](53-coffee-growth-and-geometry.md) shows a useful
mismatch in the number of developed secondary branches. Reproducing C++
output tests implementation fidelity. Independent plants test biological
predictions.

For a worked case, [fit branch diameter on nine Rubi trees and predict
the tenth](@ref rubi-calibration). Keeping all the branches of one tree
together lets you test how well the relationship transfers between trees.

Save your observation sheet, the workshop project, exported FPA, engine,
revisions, time mapping and seed list together. See
[run manifests and export](60-input-output.md) and [the parameter catalogue](catalogue.md).
