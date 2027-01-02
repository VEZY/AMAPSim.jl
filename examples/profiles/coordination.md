# Expanding a phytomer

Copy [coffee.toml](coffee.toml) beside its FPA and append this block. These
are demonstration fractions. The native FPA schedules the appearance of
sites. No new organ or growth unit is added by this option.

```toml
[templates.organs.Axis.coordination]
model = "AMAPSim.CoordinatedExpansion@1"
expansion_ages = [2]
internode_by_rank = [0.25, 0.8, 1.0]
blade_by_rank = [0.4, 0.9, 1.0]
internode_duration = 0.2
blade_duration = 0.35
```

A positive integer in `expansion_ages` selects the physiological age of
the supporting internode. Rank starts at zero newer sites at its local
tip. The clock continues across growth units on this axis. Losing leaves
does not reset it. Fractions must be positive, nondecreasing and end at
one. Each table can have its own number of ranks.

| Newer sites | Minimum internode length | Minimum blade and petiole lengths |
|---|---:|---:|
| 0 | 25% | 40% |
| 1 | 80% | 90% |
| 2 or more | 100% | 100% |

By default each duration is zero and only rank advances expansion.
Positive durations use virtual development time. For each organ the model
takes the larger of the rank fraction and a smoothstep curve starting at
the first fraction and reaching one at the stated duration. Age starts at
the latest emission time along the physical bearer chain. In the example a
tip internode with no new site still reaches 62.5% after 0.1 time units.
This rule also acts on growing axes. A duration is an upper bound on time
to maturity, even when the axis stops adding sites.

The model requires one undivided `ExpandingBlade` per leaf. On selected
classes, the fraction replaces the usual `expansion_time` curve for blade
and petiole length. Other classes keep the original behaviour. For classes
covered by [CohortBlade](ranked-crown.md), the existing
`expansion_by_rank` supplies the blade fractions. Omit `blade_by_rank`
when all selected classes have this rule. The cohort length and area laws
apply once. For other classes, blade width uses the usual width response
to the new fraction. If enabled, the pipe model uses the resulting areas.

```julia
using AMAPSim
import MultiScaleTreeGraph as M
p = read_profile("my-coffee.toml")
plant = generate_plant(p; seed=2026, stage=3)
before = event_table(plant)
scene = profile_geometry(plant; foliage_detail=:canopy)
tips = [n for n in M.traverse(scene, identity)
        if M.symbol(n) === :Internode && n[:NewerSites] === 0]
@assert !isempty(tips)
@assert all(n[:Length] ≈ n[:MatureLength] * n[:ExpansionFraction] for n in tips)
@assert isequal(before, event_table(plant))
```

Inspect `NewerSites`, `ExpansionAge` and `ExpansionFraction` on the
target internodes and leaves in the detached scene. `MatureLength` is the
unscaled internode dimension at the current FPA step, including any
[unit effect](axis-units.md). A changing FPA length law can still alter
that target. Attachments follow the expanding stem. The botanical MTG
retains its native lengths. This view does not feed back into resource
allocation, branching, shedding or the pace of growth.
