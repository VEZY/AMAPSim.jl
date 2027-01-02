# Growth units, axis inputs and leaf dimensions

Add this section to a **copy** of [coffee.toml](coffee.toml) next to
its FPA. These are illustrative values. Without this block the simulator
uses the original FPA timing and dimensions.

```toml
[templates.organs.Axis.growth]
model = "AMAPSim.AxisGrowth@1"
growth_age = 2
growth_unit_knots = [2, 4, 5]
growth_rate_factors = [1.0, 1.0, 0.75]
rate_response = 0.10
length_response = 0.05
blade_response = 0.0
```

The target is the **initial physiological age** of the axis. The first
unit and dormancy keep their FPA timing. At renewal, multiply the original
rhythm by the interpolated factor for the next unit. End values extend
flat. A single knot works too. The ratio applies to the starting rhythm
each time, so 0.75 at every renewal keeps a constant 25% reduction.
The FPA still specifies the maximum number of units and tests per unit.

## Supply a dimensionless input

```julia
using AMAPSim
import MultiScaleTreeGraph as M
p = generate_plant(read_profile("my-coffee.toml"); seed=2026)
advance_to!(p, 1.5)
axes = filter(M.traverse(p.result.topology.plant, identity)) do a
    M.symbol(a) === :Axis && a[:InitialPhysiologicalAge] == 2 && a[:PhytomerCount] > 0
end
id = M.node_id(first(axes))
AMAPSim.set_axis_signal!(p, id, 1.0)
advance_to!(p, 2.0)
AMAPSim.set_axis_signal!(p, id, nothing)
advance_to!(p, 3.0)
AMAPSim.axis_signal_table(p)
```

For input z each response b multiplies its target by exp(b z).
The rate changes when scheduling the next unit. An internode stores its
own length and blade factors at emission. Both blade dimensions take
the square root of the area factor. Existing internodes keep their
factors when the maturation curve is evaluated again. All coefficients
default to zero. Use a woody ExpandingBlade profile for blade effects.

A supplied value replaces the internal signal until changed. An explicit
zero is neutral. Passing `nothing` restores the fallback. Without an input,
the fallback is zero unless [shared branching effects](bearer-branching.md)
are enabled. In that case it is the sum of the plant, insertion and axis
normal effects divided by the square root of their total variance.

Set `branch_response` to a nonzero slope to also override the random effect
on the selected branching production when an external input is present.
The conditional slot probability becomes Φ(Φ⁻¹(p) + branch_response × z),
where p includes the branching curves. Zero and one remain fixed.
With a zero slope the branching rule runs independently. The hidden
state still decides site eligibility. A changed schedule or number of
branches can change subsequent event draws across the whole plant.

The input belongs to the live simulation shared by views. External
updates appear in the run manifest. Replay them in order at the same
times on a fresh plant with the same seed. A TOML profile alone does
not supply a time series. Only use information available at update time.
Input units, normalization and any assimilation or allocation model are
the caller's responsibility.

## Variability at the same site

Optional `length_log_sd` and `blade_log_sd` describe local scatter.
For independent standard normal draws u, v keyed by seed, axis and site,
let x = length_log_sd × u and y = blade_elasticity × x + blade_log_sd × v.
Length and blade area receive the additional multipliers exp(x − Var(x)/2)
and exp(y − Var(y)/2). This preserves both arithmetic means in expectation.
The two blades of a pair share the site term. Shape variation remains
independent per blade. Use positive length scatter for a nonzero elasticity.
These draws never advance the developmental event stream. Estimate the
elasticity from matched sites and allow for existing variation in leaf shape
when estimating residual scatter.

## Shared variation in internode length

Use this alternative growth block when measurements include several axes
per individual. The numbers illustrate the parameterization.

```toml
[templates.organs.Axis.growth]
model = "AMAPSim.AxisGrowth@3"
growth_age = 2
growth_unit_knots = [2]
growth_rate_factors = [1.0]
length_unit_knots = [1, 5, 6]
length_unit_factors = [1.0, 1.0, 1.0]
axis_length_log_sd = [0.15, 0.15, 0.0]
plant_length_log_sd = [0.20, 0.20, 0.0]
```

The length curves start at unit one on each target axis. Factors scale
the mean internode length. The two log standard deviations describe
independent variation across axes and across plants. Each uses one
standard normal draw z per axis or plant and multiplies length by
exp(σ z − σ²/2). Reusing the same plant seed reproduces the shared
draw. Use different seeds when sampling individuals.

All three curves interpolate linearly with flat ends. In the example
the first five units retain the random effects for life. New internodes
from unit six onwards receive neither effect. The plant term leaves
the developmental random stream and organ counts unchanged. A change
in length can still move a branch or alter crown dimensions.

For variation among axes alone use `AMAPSim.AxisGrowth@2` and omit
`plant_length_log_sd`. A vector of zeros in version 3 reproduces
version 2 with the same seed. The run manifest records both curves
when provided.
