# Paired leaflets and pod development

A profile with `AMAPSim.ExpandingBlade@1`, `AMAPSim.BranchPosture@1` and
`AMAPSim.VeinedBlade@1` can add a division model and a pod set independently.
The following blocks fit inside a schema 2 template.

## Paired leaflets

```toml
[templates.organs.Leaf.division]
model = "AMAPSim.DividedBlade@2"
leaflet_pairs = 2
terminal_leaflet = false
simple_nodes = 0
rachis_share = 0.51
leaflet_aspect = 0.46
leaflet_spread_deg = 65.0
leaflet_drop_deg = 16.0
```

This example creates four leaflets. For a trifoliate leaf, select one pair
and a terminal leaflet. To keep the first main-stem node simple, set
`simple_nodes = 1`. Two opposite simple leaves there still require two leaf
sites in the FPA. This setting only changes the division of existing leaves.

The shape model supplies a length scale and a nominal span, in cm.
`rachis_share` allocates a fraction of that length to the rachis above the
petiole. If present, the terminal leaflet takes the remainder. With no
terminal leaflet, the last pair is inserted at the rachis tip. Lateral
leaflet lengths are derived from half the span, tapered along the rachis.
The aspect ratio is leaflet width over length. Inclination, sweep, and
curvature change the projected dimensions. A leaf retains just one botanical
identity, with `LeafletCount` on its detailed visual node. Its mesh area
and the approximate pipe demand based on `area_fraction` can differ.

Version 1 retains its original mandatory terminal leaflet and
`terminal_share`. To reproduce that layout in version 2, use
`terminal_leaflet = true`, `simple_nodes = 0` and set `rachis_share` to
one minus the old `terminal_share`.

## Pods above or below ground

```toml
[templates.organs.Cluster.cluster]
model = "AMAPSim.PodSet@1"
bearer_age = 2
first_cluster_rank = 1
last_cluster_rank = 5
fruit_count = 1
first_bloom = 3.1
bloom_lag = 0.67
bloom_duration = 0.62
stalk_time = 1.3
stalk_cm = 16.0
burial_cm = 4.5
burial_spread_cm = 1.65
filling_time = 2.9
pod_length_cm = 3.6
pod_width_cm = 1.4
seed_count = 2
```

Each visible internode in the specified physiological age class and inclusive
local rank interval can bear `fruit_count` flowers. Flowering starts at the
later of `first_bloom` and bearer emission plus `bloom_lag`, on the development
clock. Flowers are replaced by extending stalks after `bloom_duration`.
Filling begins after `stalk_time`. Mature pods have `Expansion == 1`.

* With `burial_cm = 0.0`, a pedicel carries a hanging pod.
* With positive burial depth, a peg grows towards the target under the
  plant-local z = 0 plane. Its length is capped by `stalk_cm`. If it cannot
  reach the target, the peg remains visible without a fruit. The pod grows
  horizontally at that depth. Use a side view without an opaque ground mesh
  to inspect the peg and fruit below ground.
  The optional half-range `burial_spread_cm` defaults to zero. A positive
  value varies the target by a uniform draw fixed by plant seed, bearer ID
  and pod index. The minimum depth must accommodate the full pod radius.

These are deterministic visual organs on an existing FPA bearer. Seed count
controls the number of swellings. No separate seed, yield, soil resistance,
pollination, or abscission events are modelled. The plant-local plane is
independent of scene transforms and any added ground mesh. The blocks above
demonstrate parameters and do not establish field calibration.

```julia
scene = profile_geometry(plant)
pods = filter(p -> p.part == :Fruit, profile_parts(plant; scene))
supporting_sites = unique(p.source_id for p in pods)
```

See [the tests](../../test/test-profile-pods.jl) for flower timing, peg
reach, source identities and preservation of the development trace.
