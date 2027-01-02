"""
    AMAPSim.BearerBranching(; branch_production, bearer_age_knots,
        bearer_age_factors, bearer_rank_knots, bearer_rank_factors,
        branch_site_knots=nothing, branch_site_factors=nothing,
        unit_site_knots=nothing, unit_site_factors=nothing,
        plant_vigor_share=0.0, axis_vigor_share=0.0, whorl_vigor_share=0.0,
        selection_wave_share=0.0, bud_break_probabilities=nothing, bud_break_share=0.0)

Scale one lateral production's axillary probability at an eligible site.
`rule(age, rank)` returns a multiplier in [0, 1]. Age is time since birth
of the bearing axis. Rank is that axis's one-based insertion rank on its
own parent, or zero for the main axis. When both site vectors are supplied,
use `rule(age, rank, site)`. Site is the one-based internode index of the
candidate on the bearing axis. All curves interpolate linearly with flat
ends. One point specifies a constant factor.

With the optional unit-site curve, call `rule(age, rank, site, unit_site)`.
The fourth argument counts realised internodes from one at the base of
each growth unit. Its factor multiplies the cumulative site factor at
selection, once, regardless of the FPA scan direction or any later wait.

The existing FPA Markov or semi-Markov process decides eligibility first.
The optional shares allocate latent normal variance to the plant, bearing
axis and axes at a common insertion on their parent. For delayed scans at
growth-unit ends, `selection_wave_share` additionally shares variance across
the plant at one exact theoretical closing time for this production.
The four selection shares must sum to less than one. The callable
rule returns the deterministic multiplier. At simulation time the probit
adjustment applies to the resulting per-slot probability, preserving its
marginal at fixed exposure. The vigor effect consumes no event-stream draws.

For the FPA end-of-growth-unit delayed scan, an optional nonempty vector
of conditional break probabilities acts on each selected axillary slot.
Entry 1 applies at the original decision, entry 2 at the end of the next
growth unit on that same bearer, and so on. The first success creates
one lateral axis. A slot still dormant after the last entry expires.
The FPA child dormancy kernel then applies from the actual birth time.
Immediate, cycle-delayed and traumatic scans retain their own schedules.

`bud_break_share` allocates a fraction of latent probit variance to one
plant-wide draw per production and exact theoretical closing time. This
changes joint release within a wave while preserving each conditional
probability at fixed exposure. It is independent of the selection shares.
"""
struct BearerBranching
    production::Int
    age::ParameterCurve
    rank::ParameterCurve
    site::Union{Nothing,ParameterCurve}
    unit_site::Union{Nothing,ParameterCurve}
    plant_vigor_share::Float64
    axis_vigor_share::Float64
    whorl_vigor_share::Float64
    selection_wave_share::Float64
    bud_break_probabilities::Union{Nothing,Vector{Float64}}
    bud_break_share::Float64

    function BearerBranching(; branch_production, bearer_age_knots, bearer_age_factors,
                              bearer_rank_knots, bearer_rank_factors,
                              branch_site_knots=nothing, branch_site_factors=nothing,
                              unit_site_knots=nothing, unit_site_factors=nothing,
                              plant_vigor_share=0.0, axis_vigor_share=0.0, whorl_vigor_share=0.0,
                              selection_wave_share=0.0, bud_break_probabilities=nothing, bud_break_share=0.0)
        branch_production isa Integer && !(branch_production isa Bool) &&
            branch_production > 0 || throw(ArgumentError("Expected a positive lateral production index"))
        function curve(x, y, rank)
            x isa AbstractVector && all(z -> z isa Real && !(z isa Bool) &&
                isfinite(z) && z >= 0 && (!rank || z isa Integer), x) ||
                throw(ArgumentError("Supply nonnegative ages and nonnegative integer ranks"))
            y isa AbstractVector && all(z -> z isa Real && !(z isa Bool) && 0 <= z <= 1, y) ||
                throw(ArgumentError("Bearer factors must be in [0,1]"))
            ParameterCurve(Float64[x...], Float64[y...]; interpolation=:linear)
        end
        function site_curve(knots, factors)
            isnothing(knots) && isnothing(factors) && return nothing
            c = curve(knots, factors, true)
            first(c.positions) >= 1 || throw(ArgumentError("Site ranks start at one"))
            return c
        end
        site = site_curve(branch_site_knots, branch_site_factors)
        unit_site = site_curve(unit_site_knots, unit_site_factors)
        all(x -> x isa Real && !(x isa Bool) && 0 <= x < 1,
            (plant_vigor_share, axis_vigor_share, whorl_vigor_share, selection_wave_share)) ||
            throw(ArgumentError("Selection shares must be in [0,1)"))
        plant, axis = Float64(plant_vigor_share), Float64(axis_vigor_share)
        whorl = Float64(whorl_vigor_share)
        wave = Float64(selection_wave_share)
        plant + axis + whorl + wave < 1 || throw(ArgumentError("Selection shares must sum to less than one"))
        bud_break_share isa Real && !(bud_break_share isa Bool) &&
            0 <= bud_break_share < 1 && Float64(bud_break_share) < 1 ||
            throw(ArgumentError("bud_break_share must be in [0,1)"))
        !iszero(bud_break_share) && isnothing(bud_break_probabilities) &&
            throw(ArgumentError("A shared release needs bud_break_probabilities"))
        if !isnothing(bud_break_probabilities)
            bud_break_probabilities isa AbstractVector && !isempty(bud_break_probabilities) &&
                all(x -> x isa Real && !(x isa Bool) && 0 <= x <= 1, bud_break_probabilities) ||
                throw(ArgumentError("Supply conditional bud break probabilities in [0,1]"))
            bud_break_probabilities = Float64[bud_break_probabilities...]
        end
        new(branch_production, curve(bearer_age_knots, bearer_age_factors, false),
            curve(bearer_rank_knots, bearer_rank_factors, true), site, unit_site, plant, axis, whorl,
            wave, bud_break_probabilities, Float64(bud_break_share))
    end
end

function (m::BearerBranching)(age::Real, rank::Integer, site::Union{Nothing,Integer}=nothing,
                              unit_site::Union{Nothing,Integer}=nothing)
    age >= 0 && rank >= 0 || throw(ArgumentError("Negative bearer age or rank"))
    factor = valueat(m.age, age) * valueat(m.rank, rank)
    if !isnothing(m.site)
        !isnothing(site) && !(site isa Bool) && site >= 1 ||
            throw(ArgumentError("Expected the positive site rank on the bearer"))
        factor *= valueat(m.site, site)
    end
    if !isnothing(m.unit_site)
        !isnothing(unit_site) && !(unit_site isa Bool) && unit_site >= 1 ||
            throw(ArgumentError("Expected the positive site rank in the growth unit"))
        factor *= valueat(m.unit_site, unit_site)
    end
    return clamp(factor, 0.0, 1.0)
end

function _check_bearer_rule(m::BearerBranching, parameters)
    prod = parameters.lateral_productions
    m.production in eachindex(prod) || throw(ArgumentError("Unknown branch_production"))
    selected = prod[m.production]
    selected.organ_symbol === :Internode && all(p -> last(p) === :Internode, selected.by_initial_age) ||
        throw(ArgumentError("branch_production must select an internode-producing rule"))
    return m
end

struct _AxillaryVigor
    factor::Float64
    shift::Float64
    residual_sd::Float64
end

# Key the normal deviates independently of the event stream. No mutable
# cache on a shared profile, and revisiting an axis always gives the same shift.
function _selection_shift(m, seed, time)
    wave = reinterpret(UInt64, Float64(time))
    return sqrt(m.selection_wave_share) * randn(Xoshiro(UInt64[seed, 0x73656c656374, m.production, wave]))
end

function _vigor_factor(m::BearerBranching, factor, seed, axis_id, parent_id, rank, time=nothing)
    a, b, c = m.plant_vigor_share, m.axis_vigor_share, m.whorl_vigor_share
    plant = iszero(a) ? 0.0 : randn(Xoshiro(UInt64[seed, 0x706c616e74]))
    axis = iszero(b) ? 0.0 : randn(Xoshiro(UInt64[seed, 0x61786973, axis_id]))
    whorl = iszero(c) ? 0.0 : randn(Xoshiro(UInt64[seed, 0x77686f726c, parent_id, rank]))
    shift = sqrt(a)*plant + sqrt(b)*axis + sqrt(c)*whorl
    d = isnothing(time) ? 0.0 : m.selection_wave_share
    iszero(d) || (shift += _selection_shift(m, seed, time))
    return _AxillaryVigor(factor, shift, sqrt(1 - (a+b+c+d)))
end

_slot_probability(p, factor::Real) = p * factor
function _slot_probability(p, vigor::_AxillaryVigor)
    q = p * vigor.factor
    (iszero(q) || isone(q)) && return q
    return cdf(Normal(), (quantile(Normal(), q) + vigor.shift) / vigor.residual_sd)
end

function _axillary_factor(status, lateral_index, axis, time, site, phytomer; at_unit_end=false)
    hasproperty(status, :bearer_branching) || return 1.0
    m = status.bearer_branching::BearerBranching
    m.production == lateral_index || return 1.0
    attrs = MultiScaleTreeGraph.node_attributes(axis)
    # The initial axis has neither a bearing internode nor a birth event.
    rank = something(get(attrs, :BearerAxisInternodeIndex, nothing), 0)
    birth = something(get(attrs, :BirthTime, nothing), zero(time))
    unit_site = isnothing(m.unit_site) ? nothing : phytomer[:GrowthUnitInternodeIndex]
    factor = m(max(zero(time), time - birth), rank, site, unit_site)
    wave = at_unit_end && !iszero(m.selection_wave_share)
    if hasproperty(status, :axis_growth) && haskey(attrs, :AxisGrowthSignal)
        g = _axis_growth(status, axis)
        signal = attrs[:AxisGrowthSignal]
        if !isnothing(g) && !iszero(g.branch_response) && !isnothing(signal)
            shift = g.branch_response * signal
            # An external growth signal replaces the stable vigor terms only.
            if wave
                return _AxillaryVigor(factor, shift + _selection_shift(m, status.random_seed, time),
                                      sqrt(1 - m.selection_wave_share))
            end
            return iszero(shift) ? factor : _AxillaryVigor(factor, shift, 1.)
        end
    end
    !wave && iszero(m.plant_vigor_share + m.axis_vigor_share + m.whorl_vigor_share) && return factor
    # A main axis has its own group at rank zero.
    parent_id = something(get(attrs, :BearerAxisID, nothing), node_id(axis))
    return _vigor_factor(m, factor, status.random_seed, node_id(axis), parent_id, rank, wave ? time : nothing)
end
