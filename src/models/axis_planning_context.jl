# This policy is retained in the private plant Status, not in MTG attributes.
# A context is created lazily within one delayed-branch planning invocation.
struct _IndexedAxisPlanning end

struct _AxisPlanningSite{N}
    growth_unit::N
    growth_cycle::N
    zone::Union{Nothing,N}
end

mutable struct _AxisPlanningContext{N}
    axis::N
    by_rank::Dict{Int,N}
    sites::Dict{Int,_AxisPlanningSite{N}}
    initialized::Bool
    indexable::Bool
end

_AxisPlanningContext(axis::N) where {N} = _AxisPlanningContext{N}(
    axis, Dict{Int,N}(), Dict{Int,_AxisPlanningSite{N}}(), false, true,
)

function _axis_planning_context(status, axis)
    enabled = hasproperty(status, :axis_planning_runtime) &&
              status.axis_planning_runtime isa _IndexedAxisPlanning
    return enabled ? _AxisPlanningContext(axis) : nothing
end

function _ensure_axis_planning_index!(context::_AxisPlanningContext)
    context.initialized && return context
    for phytomer in _axis_owned_nodes(context.axis, AMAPSIM_MTG_SYMBOLS.phytomer)
        rank = get(MultiScaleTreeGraph.node_attributes(phytomer), :AxisInternodeIndex, nothing)
        rank === nothing && continue
        if rank isa Integer && 0 < rank <= typemax(Int)
            # The scan returns the first matching node in preorder, including
            # on externally edited graphs with a duplicate rank.
            get!(() -> phytomer, context.by_rank, Int(rank))
        elseif !(rank isa Integer)
            # Preserve the original query's behavior and error timing for
            # arbitrary edited attributes (e.g. missing or fractional ranks).
            context.indexable = false
        end
    end
    context.initialized = true
    return context
end

_adjacent_axis_phytomer(axis, phytomer, direction, ::Nothing) =
    _adjacent_axis_phytomer(axis, phytomer, direction)

function _adjacent_axis_phytomer(axis, phytomer, direction, context::_AxisPlanningContext)
    context.axis === axis || throw(ArgumentError("axis planning context belongs to another axis"))
    current_index = _validate_development_count(
        phytomer[:AxisInternodeIndex], "current physical branching-site index",
    )
    adjacent_index = iszero(direction) ? current_index - 1 : current_index + 1
    adjacent_index > 0 || return nothing
    _ensure_axis_planning_index!(context)
    context.indexable || return _adjacent_axis_phytomer(axis, phytomer, direction)
    return get(context.by_rank, adjacent_index, nothing)
end

function _axis_planning_site(context::_AxisPlanningContext{N}, phytomer::N) where {N}
    return get!(context.sites, node_id(phytomer)) do
        growth_unit = _normalization_scope(phytomer, AMAPSIM_MTG_SYMBOLS.growth_unit)
        growth_cycle = _normalization_scope(phytomer, AMAPSIM_MTG_SYMBOLS.growth_cycle)
        zone = nothing
        current = phytomer
        while current !== nothing
            symbol(current) == AMAPSIM_MTG_SYMBOLS.axis && break
            if symbol(current) == AMAPSIM_MTG_SYMBOLS.zone
                zone = current
                break
            end
            current = parent(current)
        end
        _AxisPlanningSite{N}(growth_unit, growth_cycle, zone)
    end
end

_planning_scope(phytomer, scope_symbol, ::Nothing) = _normalization_scope(phytomer, scope_symbol)

function _planning_scope(phytomer, scope_symbol, context::_AxisPlanningContext)
    site = _axis_planning_site(context, phytomer)
    scope_symbol == AMAPSIM_MTG_SYMBOLS.growth_unit && return site.growth_unit
    scope_symbol == AMAPSIM_MTG_SYMBOLS.growth_cycle && return site.growth_cycle
    scope_symbol == AMAPSIM_MTG_SYMBOLS.axis && return context.axis
    return _normalization_scope(phytomer, scope_symbol)
end

_planning_zone(phytomer, ::Nothing) = _ancestor_with_symbol(phytomer, AMAPSIM_MTG_SYMBOLS.zone)

function _planning_zone(phytomer, context::_AxisPlanningContext)
    zone = _axis_planning_site(context, phytomer).zone
    # Reuse the original error when a compressed/edited path has no Zone.
    return zone === nothing ? _ancestor_with_symbol(phytomer, AMAPSIM_MTG_SYMBOLS.zone) : zone
end

_planning_reference_age(phytomer, fallback::Float64, ::Nothing) =
    _geometry_reference_age(phytomer, fallback)

function _planning_reference_age(phytomer, fallback::Float64, context::_AxisPlanningContext)
    growth_unit = _axis_planning_site(context, phytomer).growth_unit
    # Only topology is cached. Scientific values remain live, with the same
    # validation and arithmetic as the ordinary geometry-age accessor.
    return _geometry_reference_age_in_scope(growth_unit, fallback)
end
