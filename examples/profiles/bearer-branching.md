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
