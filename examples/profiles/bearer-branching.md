# Branching by local age and insertion rank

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
```

The same keyword is available on `build_model` for FPA parameters. The
rule is stored on the plant's simulation status. The original parameters
are untouched. Omission preserves legacy behaviour and random draws.

## State persistence and observation

The FPA still runs the original state transition before each eligible
axillary draw. This applies to immediate, delayed, cycle-delayed and
traumatic production. A blocked draw does not change the sampled state
into the unbranched state. The rule has no random stream of its own.

A hidden-state example uses two of the three delayed states. With initial
probabilities (0.5, 0.5, 0) and transition rows (0.9, 0.1, 0) and
(0.1, 0.9, 0), half the positions are active in expectation. Set the
conditional slot probability to twice its previous value, provided the
result is at most 1, to keep expected emissions comparable to an always
active chain. Account for state resets and other eligibility conditions.
With multiple slots the expected number of axes and probability of an
occupied site are different quantities. Dormancy also separates initiated
and developed axes. Check all three on the actual topology.
