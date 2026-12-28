# Managed woody plants

The FPA emits stems, lateral axes and leaf sites. A management schedule can remove
living axes. The geometry models below describe what is visible on the surviving
sites. All clocks refer to development time in the FPA.

## Cut a branch or schedule a thinning

Add this table to a copy of `cacao.toml` beside its FPA. It removes the second
member of a four-way fork and later removes proximal secondary branches.

```toml
[templates.organs.Axis.management]
model = "AMAPSim.AxisThinning@1"
cuts_enabled = true
cut_times = [9.8, 15.0]
cut_ages = [2, 3]
cut_first_ranks = [30, 1]
cut_last_ranks = [30, 9]
cut_slots = [2, 0]
```

One column entry per rule. Select the initial physiological age of lateral axes,
the inclusive local rank range on their bearer and the one-based whorl slot.
Slot zero selects all slots. A rule applies to **all** matching bearers.
Times must be positive and sorted. At each time AMAPSim first develops the
plant through the boundary, then processes the rules in file order. A rule
without matching axes is a no-op. No removed bud retains a queued event.

```julia
profile = read_profile("managed.toml")
control = with_parameter(profile, "organs.Axis.management.cuts_enabled", false)
a = generate_plant(profile; stage=10, seed=2026)
b = generate_plant(control; stage=10, seed=2026)
cuts = management_table(a)
branch = only(cuts).axis_id
prune_axis!(b, branch)  # manual cut at 10 on the second plant
advance_to!(a, 16)
advance_to!(b, 16)
```

Use the profiled advancement API throughout. Direct calls on the underlying
simulation bypass the schedule. Manual cuts remove one lateral axis with all
its descendants. This also invalidates the current geometry. Regenerate other
views sharing that simulation before using them again. Avoid selecting an ID
from a different trajectory once a cut has changed subsequent development.
The management log records successful cuts separately from the native event
trace. It counts every descendant axis in the AMAPSim hierarchy, including
axes for lateral products. Use bearer ranks to count stems. A basal shoot
must have its own FPA production. The model contains no wound-induced bud
release, compensation or carbon feedback.

## Foliage and fruit

* `Leaf.longevity` uses `AMAPSim.LeafLongevity@1`. Give `leaf_lifetimes` by
  bearer physiological age. The last entry extends to higher ages. Zero means
  indefinite. `leaf_fall_time` and `leaf_fall_duration` control whole-plant
  fall. Set both to zero to disable it. The earliest applicable deadline
  wins, including existing trunk retention rules.
* `Leaf.spray` uses `AMAPSim.FoliageSpray@1` for explicitly unresolved terminal
  foliage on an axis class. One active site carries a twig and a single mesh
  containing several blades. Check `DisplayedBladeCount` on its Leaf node.
  It requires prescribed stem dimensions and simple expanding foliage.
  Native export and detailed display then have different levels of detail.
* `Axis.bearing` uses `AMAPSim.WoodBearing@1`. It selects the physiological ages
  of internodes and their minimum rank, then checks the age of the wood at
  flowering. The formation of flowers and fruits uses a separate random stream.
  `SourceID`, `BloomTime` and `FlowerSlot` identify one site and cohort across views.
  Fruit size and retention are illustrative until calibrated. These visual
  parts never contribute to yield, the event queue or light competition.

```toml
[templates.organs.Leaf.longevity]
model = "AMAPSim.LeafLongevity@1"
leaf_lifetimes = [4.1, 8.5]
leaf_fall_time = 0.0
leaf_fall_duration = 0.0

[templates.organs.Axis.bearing]
model = "AMAPSim.WoodBearing@1"
bearing_ages = [1, 2]
bearing_first_rank = 7
bearing_age_min = 4.0
bearing_age_max = 99.0
bloom_onset = 10.0
bloom_period = 4.0
bloom_spread = 1.4
bloom_duration = 0.5
fruit_duration = 2.0
ripe_duration = 1.45
bloom_probability = 0.24
set_probability = 0.085
flowers_per_site = 3
flower_diameter_cm = 1.75
fruit_length_cm = 19.0
fruit_width_cm = 8.5
fruit_mode = "ribbed"
```

Choose `berry` or `ribbed` as the fruit mode. Flowering, filling and ripe
retention must fit within one period at each site. This model cannot represent
simultaneous cohorts on a single internode. Check a flower close-up and the
last fruiting cohort before accepting a new profile.
