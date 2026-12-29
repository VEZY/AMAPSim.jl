"""
    AMAPSim.BearerBranching(; branch_production, bearer_age_knots,
        bearer_age_factors, bearer_rank_knots, bearer_rank_factors,
        branch_site_knots=nothing, branch_site_factors=nothing)

Scale one lateral production's axillary probability at an eligible site.
`rule(age, rank)` returns a multiplier in [0, 1]. Age is time since birth
of the bearing axis. Rank is that axis's one-based insertion rank on its
own parent, or zero for the main axis. When both site vectors are supplied,
use `rule(age, rank, site)`. Site is the one-based internode index of the
candidate on the bearing axis. All curves interpolate linearly with flat
ends. One point specifies a constant factor.

The existing FPA Markov or semi-Markov process decides eligibility first.
Each slot then uses the scaled probability, with no additional random draw.
"""
struct BearerBranching
    production::Int
    age::ParameterCurve
    rank::ParameterCurve
    site::Union{Nothing,ParameterCurve}

    function BearerBranching(; branch_production, bearer_age_knots, bearer_age_factors,
                              bearer_rank_knots, bearer_rank_factors,
                              branch_site_knots=nothing, branch_site_factors=nothing)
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
        site = if isnothing(branch_site_knots) && isnothing(branch_site_factors)
            nothing
        else
            c = curve(branch_site_knots, branch_site_factors, true)
            first(c.positions) >= 1 || throw(ArgumentError("Site ranks start at one"))
            c
        end
        new(branch_production, curve(bearer_age_knots, bearer_age_factors, false),
            curve(bearer_rank_knots, bearer_rank_factors, true), site)
    end
end

function (m::BearerBranching)(age::Real, rank::Integer, site::Union{Nothing,Integer}=nothing)
    age >= 0 && rank >= 0 || throw(ArgumentError("Negative bearer age or rank"))
    factor = valueat(m.age, age) * valueat(m.rank, rank)
    if !isnothing(m.site)
        !isnothing(site) && !(site isa Bool) && site >= 1 ||
            throw(ArgumentError("Expected the positive site rank on the bearer"))
        factor *= valueat(m.site, site)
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

function _axillary_factor(status, lateral_index, axis, time, site)
    hasproperty(status, :bearer_branching) || return 1.0
    m = status.bearer_branching::BearerBranching
    m.production == lateral_index || return 1.0
    attrs = MultiScaleTreeGraph.node_attributes(axis)
    # The initial axis has neither a bearing internode nor a birth event.
    rank = something(get(attrs, :BearerAxisInternodeIndex, nothing), 0)
    birth = something(get(attrs, :BirthTime, nothing), zero(time))
    return m(max(zero(time), time - birth), rank, site)
end
