# An FPA delayed slot has passed both the Markov scan and the axillary
# probability gate. Keep its original site and proposed initialization, but
# allocate no axis, apical state, event or geometry until it actually breaks.
struct _AxillaryBud{T<:Real}
    phytomer_id::UInt64
    growth_unit::Int
    set_time::T
    production::Int
    nature::Int
    child_order::Int
    slot::Int
    slot_count::Int
    initialization::DelayedBranchInitialization
    age::Float64
    position::Float64
    strength_position::Float64
    zone::Int
    law::Symbol
end

function _bud_break_schedule(status, production)
    hasproperty(status, :axillary_buds) || return nothing
    rule = status.bearer_branching::BearerBranching
    return production == rule.production ? rule.bud_break_probabilities : nothing
end

# A returning bud and a new one share the closing wave even if they have
# different ages. Key the draw independently of axis, visit and event order.
function _release_probability(p, share, seed, production, time)
    (iszero(share) || iszero(p) || isone(p)) && return p
    wave = reinterpret(UInt64, Float64(time))
    z = randn(Xoshiro(UInt64[seed, 0x72656c65617365, production, wave]))
    return _slot_probability(p, _AxillaryVigor(1., sqrt(share)*z, sqrt(1 - share)))
end

# Opportunities are counted on the bearing apex. Only committed GU ends
# call this function. Do not retry the FPA selection or advance its chain.
function _offer_axillary_bud!(plans, bud::_AxillaryBud{T}, phytomer, internode,
                              state, rng, status, axis, time, environment, schedule) where {T}
    delay = state.growth_unit_index - bud.growth_unit
    if !isnothing(schedule) && !sample_bernoulli(rng, _release_probability(
        schedule[delay + 1], status.bearer_branching.bud_break_share,
        status.random_seed, bud.production, time))
        if !state.ended && delay + 1 < length(schedule)
            waiting = get!(status.axillary_buds, state.bud_id) do
                _AxillaryBud{T}[]
            end
            push!(waiting, bud)
        end
        return
    end

    # Resolve dynamic category/environment at release, retaining the original
    # age, production, zone, position and slot of the supporting unit.
    parameters = status.amapsim_parameters
    lateral = parameters.lateral_productions[bud.production]
    label = _delayed_branching_state_label(bud.initialization.branch_type)
    resolved = _resolve_child_axis_initialization(
        status, rng, axis, state, bud.initialization;
        growth_unit_physiological_age=bud.age + 1,
        position=bud.strength_position, zone=bud.zone, branching_type=Symbol(label),
        lateral_production=bud.production, slot=bud.slot, time, environment,
    )
    order = _child_reiteration_order(parameters, axis, bud.age,
                                      resolved.initialization.physiological_age)
    isnothing(order) && return
    push!(plans, (;
        phytomer, bearer_internode=internode, lateral_index=bud.production,
        nature=bud.nature, child_order=bud.child_order, reiteration_order=order,
        slot=bud.slot, slot_count=bud.slot_count,
        branch_type=bud.initialization.branch_type, branching_label=label,
        emission=(; age=bud.age, position=bud.position, zone=bud.zone, law=bud.law),
        birth_time=time, category=resolved.category, initialization=resolved.initialization,
        initiation_context=resolved.context,
        bud_set_time=isnothing(schedule) ? nothing : bud.set_time,
        bud_break_delay=delay,
        child_state=_initialize_lateral_bud_state(
            rng, parameters, T, resolved.initialization,
            _product_at_birth(lateral, resolved.initialization.physiological_age),
        ),
    ))
    return
end

function _revisit_axillary_buds!(plans, state, rng, status, axis, time, environment, context, schedule)
    # Detach the old list before failed slots can enqueue themselves again.
    waiting = pop!(status.axillary_buds, state.bud_id, nothing)
    isnothing(waiting) && return
    for bud in waiting
        phytomer = _registered_node(context, bud.phytomer_id)
        isnothing(phytomer) && continue
        _ancestor_with_symbol(phytomer, AMAPSIM_MTG_SYMBOLS.axis) === axis || continue
        occupied = any(MultiScaleTreeGraph.children(phytomer)) do child
            symbol(child) === AMAPSIM_MTG_SYMBOLS.axis &&
                child[:LateralProductionIndex] == bud.production && child[:WhorlSlot] == bud.slot
        end
        occupied && continue
        internode = _require_internode_bearer_product(phytomer, "delayed")
        _offer_axillary_bud!(plans, bud, phytomer, internode, state, rng,
                             status, axis, time, environment, schedule)
    end
    return
end
