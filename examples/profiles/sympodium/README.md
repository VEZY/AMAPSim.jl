# A continuing stem made of successive axes

This small tomato scenario exercises AMAPSim's normal FPA and profile APIs.
It contains public model parameters and illustrative assumptions. No custom
growth or geometry script is required.

```julia
using AMAPSim
import AMAPSim: MultiScaleTreeGraph as MTG

file = joinpath(pkgdir(AMAPSim),"examples","profiles","sympodium","tomato.toml")
rows = profile_series(file,[5.51,5.9,6.2,10.,20.]) do i,plant
    scene = profile_geometry(plant)
    nodes = collect(MTG.traverse(scene,identity))
    sites = filter(n -> MTG.symbol(n) === :Internode && !isnothing(n[:LeaderRank]), nodes)
    units = sort(unique(Int[n[:LeaderUnit] for n in sites]))
    (sites = [count(n -> n[:LeaderUnit] == u, sites) for u in units],
     fruit = count(n -> MTG.symbol(n) === :Fruit, nodes))
end
@assert rows[4].result == (sites=[9,3,3,1], fruit=11)
@assert rows[5].result.sites == [9,3,3,3,3,3,3,3,2]
```

[Thouet et al. (2008), Fig. 1A](https://pmc.ncbi.nlm.nih.gov/articles/PMC2528082/)
describe a terminal inflorescence and a successor arising from the axil of
the last leaf. This example fixes the primary shoot to nine phytomers and
subsequent sympodial units to three. The FPA sets one growth unit per axis,
a PA1 to PA2 transition and a recurring PA2 to PA2 transition on the last
phytomer. The first lateral rule creates an axis, while the third makes a
leaf. One unit of model time represents 1.635 sites. Both the common rate
and the 12° insertion are illustrative. Time is relative.

`Axis.leader` selects `AMAPSim.SympodialLeader@1` and the one-based lateral
rule index. Use a single continuing internode production on each terminal
site. Ambiguous successions and nonterminal bearers on the leader chain
are rejected. Only emitted axes can continue the chain. The view assigns
cumulative ranks for size transitions, retaining within-axis ranks off that
chain. At time 5.51 the first successor already exists without an internode.
A `Cluster.cluster` of type `AMAPSim.RelayCluster@1` uses that real successor
to anchor an optional raceme to the terminal bearer. Its delay starts at
the later of bearer emission and successor birth. Check the source IDs,
relay ID and birth time on the detached view. The simulator still owns
all botanical events. Flower initiation, fruit set and the subsequent
displacement of the subtending leaf are unresolved.

The internode length of 4 cm, nominal divergence of 137.5°, seven leaflets,
aspect ratio and scale come from the public
[Helios tomato settings](https://github.com/PlantSimulationLab/Helios/blob/e18f097906660e4affa84ea9a9dcdf28d4fbe6d4/plugins/plantarchitecture/src/PlantLibrary.cpp#L6139).
The TOML records per-parameter sources. Fruit count, colour, filling,
diameters and support posture illustrate a possible appearance. This is
an architecture example with no cultivar-level predictive validation.
See the [shared rendering instructions](../README.md) to play this folder.
