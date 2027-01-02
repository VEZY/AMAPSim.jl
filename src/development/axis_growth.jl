struct _UnitLengths
    factors::ParameterCurve
    log_sd::ParameterCurve
    plant_log_sd::Union{Nothing,ParameterCurve}
end

function _unit_lengths(knots, factors, log_sd, plant_log_sd=nothing)
    all(isnothing, (knots, factors, log_sd, plant_log_sd)) && return nothing
    knots isa AbstractVector && !isempty(knots) &&
        all(k -> k isa Integer && !(k isa Bool) && 1 <= k <= typemax(Int), knots) ||
        throw(ArgumentError("Length knots must be growth unit indices starting at one"))
    valid(x) = x isa Real && !(x isa Bool) && isfinite(Float64(x))
    factors isa AbstractVector && all(x -> valid(x) && Float64(x) > 0, factors) ||
        throw(ArgumentError("Unit length factors must be finite and positive"))
    valid_sd(v) = v isa AbstractVector && all(x -> valid(x) && x >= 0, v)
    valid_sd(log_sd) && (isnothing(plant_log_sd) || valid_sd(plant_log_sd)) ||
        throw(ArgumentError("Axis log length standard deviations must be finite and nonnegative"))
    curve(values) = ParameterCurve(Float64[knots...], Float64[values...]; interpolation=:linear)
    return _UnitLengths(curve(factors), curve(log_sd),
                        isnothing(plant_log_sd) ? nothing : curve(plant_log_sd))
end

"""
    AMAPSim.AxisGrowth(; growth_age, growth_unit_knots, growth_rate_factors,
        rate_response=0., length_response=0., blade_response=0., branch_response=0.,
        length_log_sd=0., blade_log_sd=0., blade_elasticity=0.,
        length_unit_knots=nothing, length_unit_factors=nothing, axis_length_log_sd=nothing,
        plant_length_log_sd=nothing)

Rhythm relative to the FPA for upcoming growth units on axes of one initial
physiological age. The first unit and dormancy keep their FPA timing.
Use a constant factor at knot 2 or a piecewise linear curve with flat ends.
Response coefficients are log multipliers per unit of a dimensionless
axis signal, except for the external branching slope on the probit scale.
Optional local residuals couple blade area to internode length at the same
site. They are centered on the arithmetic scale and never drive branching.

Supply length knots, factors and axis deviations together for a length multiplier and an axis
log standard deviation varying by growth unit from unit 1. Both curves
interpolate linearly with flat ends. One standard normal deviate per axis
is shared across all units. Its effect on new lengths disappears where the
standard deviation reaches zero. Existing internodes retain their multipliers.
An optional `plant_length_log_sd` on the same knots adds an independent,
mean-preserving length effect shared across axes of the plant at the target age.
Its amplitude follows the local growth-unit index on each axis.
"""
struct AxisGrowth
    age::Int
    rate::ParameterCurve
    rate_response::Float64
    length_response::Float64
    blade_response::Float64
    branch_response::Float64
    length_log_sd::Float64
    blade_log_sd::Float64
    blade_elasticity::Float64
    unit_lengths::Union{Nothing,_UnitLengths}

    function AxisGrowth(; growth_age, growth_unit_knots, growth_rate_factors,
                        rate_response=0., length_response=0., blade_response=0., branch_response=0.,
                        length_log_sd=0., blade_log_sd=0., blade_elasticity=0.,
                        length_unit_knots=nothing, length_unit_factors=nothing,
                        axis_length_log_sd=nothing, plant_length_log_sd=nothing)
        growth_age isa Integer && !(growth_age isa Bool) && growth_age > 0 ||
            throw(ArgumentError("growth_age must be a positive integer"))
        growth_unit_knots isa AbstractVector && !isempty(growth_unit_knots) &&
            all(k -> k isa Integer && k >= 2, growth_unit_knots) ||
            throw(ArgumentError("Growth-unit knots count from the second unit"))
        growth_rate_factors isa AbstractVector &&
            all(x -> x isa Real && !(x isa Bool) && isfinite(x) && x > 0, growth_rate_factors) ||
            throw(ArgumentError("Growth rate factors must be finite and positive"))
        slopes = (rate_response, length_response, blade_response, branch_response,
                  length_log_sd, blade_log_sd, blade_elasticity)
        all(x -> x isa Real && !(x isa Bool) && isfinite(Float64(x)), slopes) ||
            throw(ArgumentError("Axis growth responses must be finite"))
        min(length_log_sd, blade_log_sd) >= 0 ||
            throw(ArgumentError("Log standard deviations must be nonnegative"))
        iszero(length_log_sd) && !iszero(blade_elasticity) &&
            throw(ArgumentError("blade_elasticity requires variation in internode length"))
        rate = ParameterCurve(Float64[growth_unit_knots...], Float64[growth_rate_factors...];
                              interpolation=:linear)
        lengths = _unit_lengths(length_unit_knots, length_unit_factors, axis_length_log_sd,
                                plant_length_log_sd)
        new(growth_age, rate, Float64.(slopes)..., lengths)
    end
end

function _axis_growth(status, axis)
    hasproperty(status, :axis_growth) || return nothing
    g = status.axis_growth::AxisGrowth
    return _axis_initial_physiological_age(axis) == g.age ? g : nothing
end

function _growth_signal(status, axis)
    attrs = MultiScaleTreeGraph.node_attributes(axis)
    input = get(attrs, :AxisGrowthSignal, nothing)
    !isnothing(input) && return input
    hasproperty(status, :bearer_branching) || return 0.
    m = status.bearer_branching::BearerBranching
    v = m.plant_vigor_share + m.axis_vigor_share + m.whorl_vigor_share
    iszero(v) && return 0.
    rank = something(get(attrs, :BearerAxisInternodeIndex, nothing), 0)
    parent = something(get(attrs, :BearerAxisID, nothing), node_id(axis))
    return _vigor_factor(m, 1., status.random_seed, node_id(axis), parent, rank).shift / sqrt(v)
end

function _growth_multiplier(slope, signal)
    scale = exp(slope * signal)
    isfinite(scale) && scale > 0 || throw(DomainError(scale, "Invalid axis response multiplier"))
    scale
end

function _next_unit_rhythm(status, axis, state)
    g = _axis_growth(status, axis)
    isnothing(g) && return state.rhythm
    rate = valueat(g.rate, state.growth_unit_index + 1)
    if !iszero(g.rate_response)
        rate *= _growth_multiplier(g.rate_response, _growth_signal(status, axis))
    end
    # state.rhythm is the original initialization coefficient. Never compound it.
    state.rhythm * rate
end

function _unit_length_factor(lengths::_UnitLengths, seed, axis_id, unit)
    factor = valueat(lengths.factors, unit)
    if !isnothing(lengths.plant_log_sd)
        plant_sd = valueat(lengths.plant_log_sd, unit)
        if !iszero(plant_sd)
            # One independent normal per plant, separate from the branching
            # signal and axis term. Do not advance the FPA event stream.
            zplant = randn(Xoshiro(UInt64[seed, 0x6c656e677468]))
            factor *= _growth_multiplier(1., plant_sd * zplant - plant_sd^2 / 2)
        end
    end
    sd = valueat(lengths.log_sd, unit)
    iszero(sd) && return factor
    # Key by axis alone within the run. Recomputing the same draw permits
    # stepwise simulation without storing or mutating RNG state on the MTG.
    z = randn(Xoshiro(UInt64[seed, 0x61786973, axis_id]))
    return factor * _growth_multiplier(1., sd * z - sd^2 / 2)
end

function _growth_at_emission!(attrs, status, axis, site, unit)
    g = _axis_growth(status, axis)
    isnothing(g) && return
    responds = !iszero(g.length_response) || !iszero(g.blade_response)
    signal = responds ? _growth_signal(status, axis) : 0.
    # Independent of the event stream and of the bearer-level effects.
    # Correct each lognormal mean, including the shared part of the area variance.
    x = y = 0.
    if !iszero(g.length_log_sd) || !iszero(g.blade_log_sd)
        rng = Xoshiro(UInt64[status.random_seed, 0x73697465, node_id(axis), site])
        x = g.length_log_sd * randn(rng)
        y = g.blade_elasticity * x + g.blade_log_sd * randn(rng)
    end
    if !iszero(g.length_response) || !iszero(g.length_log_sd) || !isnothing(g.unit_lengths)
        scale = _growth_multiplier(1., g.length_response * signal + x - g.length_log_sd^2 / 2)
        if !isnothing(g.unit_lengths)
            scale *= _unit_length_factor(g.unit_lengths, status.random_seed, node_id(axis), unit)
            isfinite(scale) && scale > 0 || throw(DomainError(scale, "Invalid length multiplier"))
        end
        attrs[:AxisLengthFactor] = scale
        attrs[:Length] *= scale
    end
    if !iszero(g.blade_response) || !iszero(g.blade_log_sd) || !iszero(g.blade_elasticity)
        variance = (g.blade_elasticity * g.length_log_sd)^2 + g.blade_log_sd^2
        attrs[:AxisBladeFactor] = sqrt(_growth_multiplier(1., g.blade_response * signal + y - variance / 2))
    end
end
