"""One transition of the immediate two-state branching process."""
struct ImmediateMarkovTransition
    previous_branched::Union{Nothing,Bool}
    branch_probability::Float64
    branched::Bool
end

"""
    sample_immediate_markov_state(rng, branching, reference_age, position,
                                  previous_branched=nothing;
                                  policy=StandardSampling())

Advance the legacy immediate Markov process at one test position. The initial
branch probability is used when no previous state is available. Otherwise an
unbranched state uses one minus its stay probability, and a branched state uses
its stay probability.
"""
function sample_immediate_markov_state(
    rng::AbstractRNG,
    branching::ParameterGroup,
    reference_age::Real,
    position::Real,
    previous_branched::Union{Nothing,Bool}=nothing;
    policy::AbstractSamplingPolicy=StandardSampling(),
)
    probability = if isnothing(previous_branched)
        valueat(branching.immediate_initial_probability, reference_age, position)
    elseif previous_branched
        valueat(
            branching.immediate_branched_state_probability,
            reference_age,
            position,
        )
    else
        1 - valueat(
            branching.immediate_unbranched_state_probability,
            reference_age,
            position,
        )
    end
    branched = sample_bernoulli(rng, probability; policy=policy)
    return ImmediateMarkovTransition(
        previous_branched,
        Float64(probability),
        branched,
    )
end

sample_immediate_markov_state(
    rng::AbstractRNG,
    zone::LateralProductionZone,
    reference_age::Real,
    position::Real,
    previous_branched::Union{Nothing,Bool}=nothing;
    kwargs...,
) = sample_immediate_markov_state(
    rng,
    zone.branching,
    reference_age,
    position,
    previous_branched;
    kwargs...,
)

"""
    is_immediate_production_position(global_parameters, reference_age, position)

Return whether immediate branching may be evaluated at `position`. A basal
production direction uses the inclusive one-based legacy start/end values
converted to zero-based positions. An apical direction always evaluates the
current tip; removal of branches that leave the floating window is a separate
topology operation.
"""
function is_immediate_production_position(
    global_parameters::ParameterGroup,
    reference_age::Real,
    position::Real,
)
    isfinite(position) || throw(ArgumentError("branching position must be finite"))
    direction = _truncate_parameter_integer(
        valueat(global_parameters.delayed_branch_counting_direction, reference_age),
        "branch production counting direction",
    )
    !iszero(direction) && return true
    start_position = valueat(global_parameters.production_start, reference_age) - 1
    end_position = valueat(global_parameters.production_end, reference_age) - 1
    isfinite(start_position) && isfinite(end_position) || throw(ArgumentError(
        "branch production bounds must be finite",
    ))
    return start_position <= position <= end_position
end

is_immediate_production_position(
    lateral::LateralProductionParameters,
    reference_age::Real,
    position::Real,
) = is_immediate_production_position(
    lateral.global_parameters,
    reference_age,
    position,
)

"""Sampled axillary slots for one immediate-branching whorl."""
struct AxillaryWhorlResult
    requested_slot_count::Int
    occurrence_probability::Float64
    emitted_slots::Vector{Int}
end

"""
    sample_axillary_whorl(rng, global_parameters, reference_age;
                          policy=StandardSampling())

Sample each one-based axillary slot independently in its legacy order. Slot
identity is retained because it later determines whorl geometry and stable
branch indices.
"""
function sample_axillary_whorl(
    rng::AbstractRNG,
    global_parameters::ParameterGroup,
    reference_age::Real;
    policy::AbstractSamplingPolicy=StandardSampling(),
)
    requested_slot_count = _truncate_parameter_integer(
        valueat(global_parameters.axillary_count, reference_age),
        "axillary slot count",
    )
    requested_slot_count >= 0 || throw(DomainError(
        requested_slot_count,
        "axillary slot count cannot be negative",
    ))
    occurrence_probability = _validate_probability(valueat(
        global_parameters.axillary_probability,
        reference_age,
    ))
    emitted_slots = Int[]
    sizehint!(emitted_slots, requested_slot_count)
    for slot in 1:requested_slot_count
        sample_bernoulli(rng, occurrence_probability; policy=policy) &&
            push!(emitted_slots, slot)
    end
    return AxillaryWhorlResult(
        requested_slot_count,
        Float64(occurrence_probability),
        emitted_slots,
    )
end

sample_axillary_whorl(
    rng::AbstractRNG,
    lateral::LateralProductionParameters,
    reference_age::Real;
    kwargs...,
) = sample_axillary_whorl(
    rng,
    lateral.global_parameters,
    reference_age;
    kwargs...,
)
