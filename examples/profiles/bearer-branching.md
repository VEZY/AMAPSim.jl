# Branching by age, bearer rank and local site

Each FPA lateral production defines a process along the bearing axis. Its
Markov or semi-Markov state determines which sites can branch. A separate
axillary probability controls individual slots. Use the optional
`AMAPSim.BearerBranching@1` rule to change that probability during development.

For instance, add this block to the [coffee example](coffee.toml). The
numbers illustrate how to configure the rule. They are not measurements.

```toml
[templates.organs.Axis.branching]
model = "AMAPSim.BearerBranching@1"
branch_production = 2
bearer_age_knots = [0.0, 1.0, 2.0]
bearer_age_factors = [0.1, 1.0, 0.4]
bearer_rank_knots = [10, 20]
bearer_rank_factors = [1.0, 0.2]
```

* `branch_production` is the one-based index in the architecture's lateral
  productions. Check `inspect_profile(p).architecture.products`. Choose
  a production that emits internodes. A profile can target one production.
* At a candidate secondary on a primary branch, **rank** is the insertion
  rank of that primary on the trunk, counted from the base. This differs
  from the candidate's own position along the primary. A main axis has rank
  zero. On a relay, use the immediate parent of the bearer.
* **Age** is elapsed virtual time since birth of that bearing axis, including
  any initial dormancy. For the main axis the clock starts at zero.
  Use the branch decision time, including the theoretical growth-unit end
  for delayed scans. Do not use the requested final horizon, chronological
  age in days, or the FPA physiological age class.
* Both tables interpolate linearly with constant endpoints. One knot with
  factor 1 disables that effect. At age 1.5 and rank 15 the factors above
  are 0.7 and 0.6. An eligible slot with FPA probability 0.5 then emits
  with probability 0.21. FPA zeros remain zero.

The plant can also have only the Axis.branching block and no geometry models.
Supply provenance for every parameter when documenting a calibration. Use
`with_parameter(profile, "organs.Axis.branching.bearer_rank_factors", [1., 1.])`
to compare a neutral rank effect, then generate a fresh plant. A live plant
cannot exchange development rules by editing its detached geometry.

## Local insertion site

Use `AMAPSim.BearerBranching@2` to apply a third factor at the candidate
internode. Change the model reference in the same block and add both
site arrays. For example, the following profile suppresses the first
two sites, enables the original probability at sites 3 to 8, then reduces
it to a quarter by site 12.

```toml
[templates.organs.Axis.branching]
model = "AMAPSim.BearerBranching@2"
branch_production = 2
bearer_age_knots = [0.0, 1.0, 2.0]
bearer_age_factors = [0.1, 1.0, 0.4]
bearer_rank_knots = [10, 20]
bearer_rank_factors = [1.0, 0.2]
branch_site_knots = [2, 3, 8, 12]
branch_site_factors = [0.0, 1.0, 1.0, 0.25]
```

Site is counted from 1 at the base of the bearing axis. It continues
across growth units and cycles regardless of FPA counting direction.
It is the `BearerAxisInternodeIndex` a new child would receive.
At age 1.5, bearer rank 15 and site 10, linear interpolation gives a
local multiplier of 0.625. With FPA probability 0.5 the per-slot
probability becomes 0.5 × 0.7 × 0.6 × 0.625 = 0.13125.

All three factors are separable. Two sites of the same age on different
bearers receive the same site multiplier at the same local rank.
For a neutral comparison keep the site knots and set all their factors
to one. Existing `@1` profiles keep their original parameter list and
manifest.

## Julia interface

```julia
using AMAPSim
path = joinpath(pkgdir(AMAPSim), "examples", "profiles", "coffee.toml")
p = read_profile(path)
rule = AMAPSim.BearerBranching(;
    branch_production=2,
    bearer_age_knots=[0., 1., 2.], bearer_age_factors=[0.1, 1., 0.4],
    bearer_rank_knots=[10, 20], bearer_rank_factors=[1., 0.2])
@assert rule(1.5, 15) ≈ 0.42
x = generate_plant(p.template.parameters; stage=3, seed=7, branching=rule)
settings = only(run_manifest(x)["plants"])["bearer_branching"]
local_rule = AMAPSim.BearerBranching(;
    (Symbol(k)=>v for (k,v) in settings)...,
    branch_site_knots=[2, 3, 8, 12], branch_site_factors=[0., 1., 1., 0.25])
@assert local_rule(1.5, 15, 10) ≈ 0.2625
```

The same keyword is available on `build_model` for FPA parameters. The
rule is stored on the plant's simulation status. The original parameters
are untouched. Omission preserves legacy behaviour and random draws.

## State persistence and observation

The FPA still runs the original state transition before each eligible
axillary draw. This applies to immediate, delayed, cycle-delayed and
traumatic production. A blocked draw does not change the sampled state
into the unbranched state. Versions 1 and 2 have no random stream of
their own.

A hidden-state example uses two of the three delayed states. With initial
probabilities (0.5, 0.5, 0) and transition rows (0.9, 0.1, 0) and
(0.1, 0.9, 0), half the positions are active in expectation. Set the
conditional slot probability to twice its previous value, provided the
result is at most 1, to keep expected emissions comparable to an always
active chain. Account for state resets and other eligibility conditions.
With multiple slots the expected number of axes and probability of an
occupied site are different quantities. Dormancy also separates initiated
and developed axes. Check all three on the actual topology.

## Shared variation in the propensity to branch

Use version 3 to correlate the per-slot decisions on a plant, a bearing
axis, or a group of bearing axes attached to the same parent internode.
For example, consider secondary axes emitted by a primary. The plant
effect applies to all its primaries. The axis effect is common to all
eligible sites on one primary. The whorl effect is shared by primaries
at the same insertion on the same trunk. It also applies if these
primaries differ in birth time. The main axis forms a group on its own.

```toml
[templates.organs.Axis.branching]
model = "AMAPSim.BearerBranching@3"
branch_production = 2
bearer_age_knots = [0.0]
bearer_age_factors = [1.0]
bearer_rank_knots = [0]
bearer_rank_factors = [1.0]
branch_site_knots = [1, 5, 15]
branch_site_factors = [0.1, 0.6, 0.2]
plant_vigor_share = 0.05
axis_vigor_share = 0.15
whorl_vigor_share = 0.10
```

These illustrative shares are fractions of **latent normal variance**.
They do not measure biomass, percentages of the observed count variance
or a causal effect of resource competition. The first two shares are
required in a version 3 profile. The whorl share defaults to zero.
All three default to zero in the Julia constructor. Each must be
nonnegative and the sum strictly below one.

Let `p` be the FPA per-slot probability times the three deterministic
factors. For shares `a, b, c` in the order shown above, compute the
conditional probability before the usual Bernoulli trial as

```math
\Phi\left(\frac{\Phi^{-1}(p) + \sqrt{a} Z_P +
    \sqrt{b} Z_A + \sqrt{c} Z_W}{\sqrt{1-a-b-c}}\right).
```

Here Φ is the standard normal CDF. The independent standard normals
stay constant within their groups. Adding the residual normal for the
slot gives unit variance. At a fixed eligible site the marginal
probability is therefore still `p`. The probabilities zero and one are
preserved exactly. Count distributions, multiple occupied slots and
neighbouring sites can all change. Conditioning on the surviving sites
of a growing plant can also change the realised mean.

The simulation keys separate Xoshiro draws by plant seed and level.
The axis key also includes its node ID. The whorl key includes the
parent axis ID and insertion rank. The draws do not advance the FPA
generator. Use distinct plant seeds to sample different plants.
Changing topology can change node IDs and subsequent event draws, so
matching the seed across profiles need not match individual axes.
Set the three shares to zero to recover version 2 events and manifest.
With nonzero shares, `run_manifest` records them alongside the curves.
Calling the rule directly returns only the deterministic multiplier.
Changing these parameters requires regenerating the plant.

## Axillary bud break across growth units

Select a woody **delayed** FPA production. The following example replaces
the branching block in the coffee profile. It uses neutral age and rank
factors to isolate the effect of waiting.

```toml
[templates.organs.Axis.branching]
model = "AMAPSim.BearerBranching@4"
branch_production = 2
bearer_age_knots = [0.0]
bearer_age_factors = [1.0]
bearer_rank_knots = [0]
bearer_rank_factors = [1.0]
bud_break_probabilities = [0.4, 0.5, 1.0]
```

The same keyword is available in `AMAPSim.BearerBranching`. The two site
tables and the three vigor shares from version 3 are optional in version 4.
Use a fresh plant for each schedule.

1. At the end of a growth unit, the original Markov or semi-Markov scan
   selects sites. The FPA slot probability, adjusted by the bearer rule,
   selects individual buds once. A rejected slot never enters the pool.
2. Each **selected** bud breaks with probability 0.4 at this closure. Each
   bud still waiting has probability 0.5 at the next closure of that same
   bearing axis. All remaining buds break one closure later. If the axis
   completes all three units, the expected fractions are 40%, 30% and 30%.
   These are illustrative values. Each observation of a plant, time step,
   cycle within a unit or flush on a different axis leaves this clock alone.
3. Success uses the original phytomer, whorl slot, production, zone and
   proposed branch type. Dynamic category selection and child initialization
   run at release. The child's own FPA dormancy and time to first internode
   follow. During the wait there is no child axis or scheduled child event.
4. Failure on the last opportunity expires the bud. Terminal bearers have
   no future closures. Removing a bearer also discards its pending buds.
   The first entry may be zero. A singleton `[1.0]` preserves the old
   event sequence. A singleton `[0.0]` suppresses the delayed production.

Read `BudSetTime`, `BudBreakDelay` (completed additional growth units)
and `BirthTime` on released axes. Their `BranchingType` retains the FPA
label. The FPA scan uses the theoretical end time. The scheduler may have
already created an axis with a future `BirthTime` at the observation date.
Check the timestamp as well as the phytomer state. Classify visible shoots
by first internode emission.
Immediate, cycle-delayed and traumatic productions keep their own clocks.
For non-degenerate probabilities the extra draws can change later events
in the seeded simulation. Compare distributions over multiple plants.

## Selection within each growth unit

Version 5 adds a multiplier at the **realised internode rank within the
current growth unit**. Rank starts at one at the base of each unit. A
reverse scan keeps this numbering. Missing developmental tests do not
count as internodes. The FPA production window and its Markov or
semi-Markov process still govern which slots are eligible.

```toml
[templates.organs.Axis.branching]
model = "AMAPSim.BearerBranching@5"
branch_production = 2
bearer_age_knots = [0.0]
bearer_age_factors = [1.0]
bearer_rank_knots = [0]
bearer_rank_factors = [1.0]
branch_site_knots = [4, 8]
branch_site_factors = [0.5, 1.0]
unit_site_knots = [1, 2, 3]
unit_site_factors = [0.0, 0.6, 1.0]
bud_break_probabilities = [0.7, 1.0]
```

In this illustration, the sixth internode on an axis is the second
internode of a new growth unit. Its cumulative multiplier is 0.75 and
its local multiplier is 0.6. For an eligible slot with FPA probability
0.4 the selection probability is 0.18. Vigor, when enabled, acts on this
product. A factor at the first rank cannot reopen a closed FPA test.
Both unit arrays are required. Knots are positive increasing integers.
Factors in [0, 1] interpolate linearly with constant endpoints.

In Julia use `rule(age, rank, site, unit_site)` with a
`BearerBranching` constructed with the two unit keywords. Selection
applies to immediate, delayed, cycle-delayed and traumatic productions.
Only the end-of-unit delayed scan can put the selected bud on a waiting
schedule. Its optional schedule defaults to `[1.0]`. For the example,
70% of selected buds break at the first opportunity. The remaining 30%
break at the next closure if the bearer survives. The site factors
are applied only once, at selection. Releasing a bud preserves its
original insertion. The manifest includes both unit arrays.

## Sharing a release wave

Use version 6 to test whether several axes on one plant release buds
together. This example replaces the branching section of the coffee
profile. The coefficients illustrate the mechanism.

```toml
[templates.organs.Axis.branching]
model = "AMAPSim.BearerBranching@6"
branch_production = 2
bearer_age_knots = [0.0]
bearer_age_factors = [1.0]
bearer_rank_knots = [0]
bearer_rank_factors = [1.0]
bud_break_probabilities = [0.7, 0.6, 1.0]
bud_break_share = 0.5
```

Both schedule and share are required. The cumulative and within-unit
site curves remain available with neutral defaults. The Markov scan,
site factors and optional vigor shares still select the slots. Only
selected buds reach the release step.

At each theoretical growth-unit end, buds of this production on the
same plant share a standard normal draw Z. This includes buds still
waiting from older units. The key uses the plant seed, production and
exact closing time converted to Float64. Adjacent times and equal unit
indices on asynchronous axes do not form a common wave. Use different
seeds for independent plants.

For conditional probability p and share s in [0, 1), a slot opens with
probability Φ((Φ⁻¹(p) + √s Z) / √(1 − s)) given Z. Each slot keeps its own
Bernoulli trial. Zero and one remain certain. Averaging over Z recovers
p for a fixed set of exposed buds. In this example the expected fractions
are 70%, 18% and 12% if all three opportunities occur. The share describes
latent variance. Correlation between observed counts also depends on the
number of sites, survival and the observation dates.

The draw has its own random stream. A zero share reproduces independent
release with the same seed. A positive share can change later events
through different release decisions. The run manifest records a nonzero
share. Revisiting a plant in smaller steps leaves the wave key unchanged.

## Sharing selection at a growth-unit end

Version 7 adds a temporary component to **selection**. Use it when arms
of a plant can set many buds together in one flush and few in the next.
The following illustrative profile shares selection and keeps release
independent. Remove the schedule for immediate release after selection.

```toml
[templates.organs.Axis.branching]
model = "AMAPSim.BearerBranching@7"
branch_production = 2
bearer_age_knots = [0.0]
bearer_age_factors = [1.0]
bearer_rank_knots = [0]
bearer_rank_factors = [1.0]
selection_wave_share = 0.5
bud_break_probabilities = [0.7, 0.6, 1.0]
bud_break_share = 0.0
```

In version 7, `selection_wave_share` is required. The schedule defaults
to `[1.0]` and `bud_break_share` to zero. A zero selection share reproduces
version 6 with the same schedule and release share. Earlier models and
the Julia constructor default to independent waves of selection.

1. The FPA sets eligibility. The axillary probability and site curves
   give a probability per eligible slot. Only the end-of-unit delayed
   scan adds a shared selection draw to the probit shift. Its variance
   plus the plant, axis and whorl vigor shares must sum to less than one.
   The remaining variance is independent between slots. At fixed exposure
   and averaging over all these draws, the original marginal is preserved.
2. The draw uses the seed, production and exact theoretical closing time
   as in version 6, with a separate random stream. It has no effect on
   the growth signal. An external axis signal with a nonzero branch
   response replaces stable vigor and retains the selection wave.
3. Newly selected slots join the release schedule. Older waiting buds
   skip selection. The release share has its own variance budget, so
   selecting together can still lead to releases at different times.
   The manifest records a nonzero selection share for replay.

To increase the average number of selected sites on a particular
cohort, use the age or site curves. Sharing a draw mainly changes
variation between plants and waves. Check the realised count on each
cohort and the subsequent number of shoots with visible internodes.
