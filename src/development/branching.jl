# Identify the local curve used by the two-state Markov branching draw.
function _branching_probability_law(family, transition)
    previous = transition.previous_branched
    suffix = isnothing(previous) ? :initial_probability :
        previous ? :branched_state_probability : :unbranched_state_probability
    return Symbol(family, :_, suffix)
end

# The delayed draw combines the stay and destination curves into one categorical distribution.
_delayed_inspection_law(previous) = isnothing(previous) ? :delayed_initial_state_0_probability :
    Symbol(:delayed_state_, Int(previous), :_stay_probability)

"""One transition of the immediate two-state branching process."""
struct ImmediateMarkovTransition
    previous_branched::Union{Nothing,Bool}
    initial_probability::Float64
    state_reset::Bool
    branch_probability::Float64
    branched::Bool
end

"""One transition of the two-state cycle-delayed Markov process."""
struct CycleDelayedMarkovTransition
    previous_branched::Union{Nothing,Bool}
    initial_probability::Float64
    state_reset::Bool
    branch_probability::Float64
    branched::Bool
end

"""One transition of the two-state traumatic branching Markov process."""
struct TraumaticMarkovTransition
    previous_branched::Union{Nothing,Bool}
    initial_probability::Float64
    state_reset::Bool
    branch_probability::Float64
    branched::Bool
end

"""Initial vigor and rhythm sampled for a cycle-delayed child branch."""
struct CycleDelayedBranchInitialization
    reference_age::Float64
    physiological_age::Float64
    rhythm::Float64
    absolute_jump::Bool
end

"""Initial vigor and rhythm sampled for a traumatic child branch."""
struct TraumaticBranchInitialization
    reference_age::Float64
    physiological_age::Float64
    rhythm::Float64
    absolute_jump::Bool
end

"""Three states of the delayed branching automaton."""
@enum DelayedBranchState::UInt8 begin
    DelayedUnbranched = 0
    DelayedType1 = 1
    DelayedType2 = 2
end

"""One transition of the delayed three-state Markov process."""
struct DelayedMarkovTransition
    previous_state::Union{Nothing,DelayedBranchState}
    state_probabilities::NTuple{3,Float64}
    state::DelayedBranchState
end

"""Initial vigor and rhythm sampled for a delayed child branch."""
struct DelayedBranchInitialization
    branch_type::DelayedBranchState
    reference_age::Float64
    physiological_age::Float64
    rhythm::Float64
    absolute_jump::Bool
end

"""Current state and remaining stock for delayed semi-Markov branching."""
struct DelayedSemiMarkovState
    state::Union{Nothing,DelayedBranchState}
    remaining_positions::Int

    function DelayedSemiMarkovState(
        state::Union{Nothing,DelayedBranchState}=nothing,
        remaining_positions::Integer=0,
    )
        0 <= remaining_positions <= typemax(Int) || throw(DomainError(
            remaining_positions,
            "delayed semi-Markov residence stock must be non-negative and fit in Int",
        ))
        isnothing(state) && !iszero(remaining_positions) && throw(ArgumentError(
            "an uninitialized delayed semi-Markov state cannot have residence stock",
        ))
        return new(state, Int(remaining_positions))
    end
end

"""One emitted state and updated residence stock from the delayed process."""
struct DelayedSemiMarkovTransition
    previous_state::DelayedSemiMarkovState
    state_probabilities::NTuple{3,Float64}
    current_state::DelayedBranchState
    emitted_branch::Bool
    next_state::DelayedSemiMarkovState
end

"""Current state and remaining stock for immediate semi-Markov branching."""
struct ImmediateSemiMarkovState
    branched::Union{Nothing,Bool}
    remaining_positions::Int

    function ImmediateSemiMarkovState(
        branched::Union{Nothing,Bool}=nothing,
        remaining_positions::Integer=0,
    )
        0 <= remaining_positions <= typemax(Int) || throw(DomainError(
            remaining_positions,
            "semi-Markov residence stock must be non-negative and fit in Int",
        ))
        isnothing(branched) && !iszero(remaining_positions) && throw(ArgumentError(
            "an uninitialized semi-Markov state cannot have residence stock",
        ))
        return new(branched, Int(remaining_positions))
    end
end

"""Current state and remaining stock for traumatic semi-Markov branching."""
struct TraumaticSemiMarkovState
    branched::Union{Nothing,Bool}
    remaining_positions::Int

    function TraumaticSemiMarkovState(
        branched::Union{Nothing,Bool}=nothing,
        remaining_positions::Integer=0,
    )
        0 <= remaining_positions <= typemax(Int) || throw(DomainError(
            remaining_positions,
            "traumatic semi-Markov residence stock must be non-negative and fit in Int",
        ))
        isnothing(branched) && !iszero(remaining_positions) && throw(ArgumentError(
            "an uninitialized traumatic semi-Markov state cannot have residence stock",
        ))
        return new(branched, Int(remaining_positions))
    end
end

"""One emitted state and updated stock from traumatic semi-Markov branching."""
struct TraumaticSemiMarkovTransition
    previous_state::TraumaticSemiMarkovState
    current_branched::Bool
    emitted_branch::Bool
    next_state::TraumaticSemiMarkovState
end

function _surface_control_curve(surface::ParameterSurface, reference_age::Real)
    ages = surface.physiological_ages
    reference_age <= first(ages) && return first(surface.curves)
    reference_age >= last(ages) && return last(surface.curves)
    upper = searchsortedfirst(ages, reference_age)
    ages[upper] == reference_age && return surface.curves[upper]
    lower = upper - 1
    surface.interpolation == PreviousStep && return surface.curves[lower]
    return surface.curves[upper]
end

function _next_surface_control_position(
    surface::ParameterSurface,
    reference_age::Real,
    position::Real,
)
    curve = _surface_control_curve(surface, reference_age)
    length(curve.positions) == 1 && return 9_999.0
    next_index = searchsortedlast(curve.positions, Float64(position)) + 1
    return next_index <= length(curve.positions) ? curve.positions[next_index] : 9_999.0
end

"""
    advance_immediate_semimarkov_state(
        rng, branching, reference_age, position,
        state=ImmediateSemiMarkovState(); policy=StandardSampling(),
    )

Advance the immediate semi-Markov branching state by one position. When its
residence stock expires, the two states alternate. The initial probability
selects the first emitted state, the corresponding shifted residence law is
sampled, one is added as in the reference, and the stock is capped at the next
positional probability control point. The returned state's `branched` field is
the decision for the current position.
"""
function advance_immediate_semimarkov_state(
    rng::AbstractRNG,
    branching::ParameterGroup,
    reference_age::Real,
    position::Real,
    state::ImmediateSemiMarkovState=ImmediateSemiMarkovState();
    policy::AbstractSamplingPolicy=StandardSampling(),
)
    isfinite(reference_age) || throw(ArgumentError("reference age must be finite"))
    isfinite(position) || throw(ArgumentError("branching position must be finite"))
    branched = state.branched
    stock = state.remaining_positions
    if stock <= 0
        source_state = if isnothing(branched)
            initially_branched = sample_bernoulli(
                rng,
                valueat(
                    branching.immediate_initial_probability,
                    reference_age,
                    position,
                );
                policy=policy,
            )
            !initially_branched
        else
            branched
        end
        branched = !source_state
        if branched
            trial_parameter = branching.immediate_unbranched_residence_trial_count
            stay_parameter = branching.immediate_unbranched_state_probability
            minimum_parameter = branching.immediate_unbranched_minimum_residence
        else
            trial_parameter = branching.immediate_branched_residence_trial_count
            stay_parameter = branching.immediate_branched_state_probability
            minimum_parameter = branching.immediate_branched_minimum_residence
        end
        stay_probability = valueat(
            stay_parameter,
            reference_age,
            position,
        )
        stock = sample_shifted_count(
            rng,
            valueat(trial_parameter, reference_age, position),
            1 - stay_probability,
            valueat(minimum_parameter, reference_age, position);
            policy=policy,
        )
        stock == -1 && (stock = 999_999)
        stock = Base.Checked.checked_add(stock, 1)
        next_control = _next_surface_control_position(
            stay_parameter,
            reference_age,
            position,
        )
        gap = _truncate_parameter_integer(
            next_control - position,
            "semi-Markov control-point gap",
        )
        gap >= 0 || throw(DomainError(
            gap,
            "semi-Markov control-point gap cannot be negative",
        ))
        stock = min(stock, gap)
    end
    stock = max(Base.Checked.checked_sub(stock, 1), 0)
    return ImmediateSemiMarkovState(branched, stock)
end

advance_immediate_semimarkov_state(
    rng::AbstractRNG,
    zone::LateralProductionZone,
    reference_age::Real,
    position::Real,
    state::ImmediateSemiMarkovState=ImmediateSemiMarkovState();
    kwargs...,
) = advance_immediate_semimarkov_state(
    rng,
    zone.branching,
    reference_age,
    position,
    state;
    kwargs...,
)

"""
    advance_traumatic_semimarkov_state(
        rng, branching, reference_age, position,
        state=TraumaticSemiMarkovState(); policy=StandardSampling(),
    )

Advance the source traumatic semi-Markov state by one bearer position. Expired
states alternate. The unbranched residence uses the source's sampled shifted
law. The source assigns the sampled branched residence to a different member
array, leaving the local scan stock equal to one; this observable one-position
branched residence is deliberately preserved. Both states remain capped at the
next control point of their corresponding stay-probability surface.
"""
function advance_traumatic_semimarkov_state(
    rng::AbstractRNG,
    branching::ParameterGroup,
    reference_age::Real,
    position::Real,
    state::TraumaticSemiMarkovState=TraumaticSemiMarkovState();
    policy::AbstractSamplingPolicy=StandardSampling(),
)
    isfinite(reference_age) || throw(ArgumentError("reference age must be finite"))
    isfinite(position) || throw(ArgumentError("branching position must be finite"))
    branched = state.branched
    stock = state.remaining_positions
    if stock <= 0
        branched = isnothing(branched) || !branched
        if branched
            stay_parameter = branching.traumatic_unbranched_state_probability
            stock = 1
        else
            trial_parameter = branching.traumatic_branched_residence_trial_count
            stay_parameter = branching.traumatic_branched_state_probability
            minimum_parameter = branching.traumatic_branched_minimum_residence
            stay_probability = valueat(
                stay_parameter,
                reference_age,
                position,
            )
            stock = sample_shifted_count(
                rng,
                valueat(trial_parameter, reference_age, position),
                1 - stay_probability,
                valueat(minimum_parameter, reference_age, position);
                policy=policy,
            )
            stock == -1 && (stock = 999_999)
            stock = Base.Checked.checked_add(stock, 1)
        end
        next_control = _next_surface_control_position(
            stay_parameter,
            reference_age,
            position,
        )
        gap = _truncate_parameter_integer(
            next_control - position,
            "traumatic semi-Markov control-point gap",
        )
        gap >= 0 || throw(DomainError(
            gap,
            "traumatic semi-Markov control-point gap cannot be negative",
        ))
        stock = min(stock, gap)
    end
    emitted_branch = branched && stock > 0
    next_stock = max(Base.Checked.checked_sub(stock, 1), 0)
    return TraumaticSemiMarkovTransition(
        state,
        branched,
        emitted_branch,
        TraumaticSemiMarkovState(branched, next_stock),
    )
end

advance_traumatic_semimarkov_state(
    rng::AbstractRNG,
    zone::LateralProductionZone,
    reference_age::Real,
    position::Real,
    state::TraumaticSemiMarkovState=TraumaticSemiMarkovState();
    kwargs...,
) = advance_traumatic_semimarkov_state(
    rng,
    zone.branching,
    reference_age,
    position,
    state;
    kwargs...,
)

"""
    sample_immediate_markov_state(
        rng, branching, reference_age, position, previous_branched=nothing;
        previous_branching=nothing, previous_position=nothing,
        previous_initial_probability=nothing,
        policy=StandardSampling(),
    )

Advance the legacy immediate Markov process at one test position. The initial
branch probability is used when no previous state is available. Otherwise an
unbranched state uses one minus its stay probability, and a branched state uses
its stay probability. When the initial-probability surface differs between the
current and previous sites at the current physiological age, the old state is
discarded before sampling, as in the reference implementation. The previous
site therefore needs both its zone-specific branching parameters and position.
The older `previous_initial_probability` keyword remains accepted for callers
that already evaluated the previous site; it cannot be combined with the
site-coordinate keywords.
"""
function sample_immediate_markov_state(
    rng::AbstractRNG,
    branching::ParameterGroup,
    reference_age::Real,
    position::Real,
    previous_branched::Union{Nothing,Bool}=nothing;
    previous_branching::Union{Nothing,ParameterGroup}=nothing,
    previous_position::Union{Nothing,Real}=nothing,
    previous_initial_probability::Union{Nothing,Real}=nothing,
    policy::AbstractSamplingPolicy=StandardSampling(),
)
    xor(isnothing(previous_branching), isnothing(previous_position)) && throw(
        ArgumentError(
            "previous branching parameters and position must be provided together",
        ),
    )
    if !isnothing(previous_initial_probability) &&
       (!isnothing(previous_branching) || !isnothing(previous_position))
        throw(ArgumentError(
            "previous_initial_probability cannot be combined with previous site coordinates",
        ))
    end
    initial_probability = _validate_probability(valueat(
        branching.immediate_initial_probability,
        reference_age,
        position,
    ))
    resolved_previous_initial_probability = if !isnothing(previous_initial_probability)
        _validate_probability(previous_initial_probability::Real)
    elseif isnothing(previous_branching)
        nothing
    else
        _validate_probability(valueat(
            previous_branching.immediate_initial_probability,
            reference_age,
            previous_position::Real,
        ))
    end
    state_reset = !isnothing(previous_branched) &&
                  !isnothing(resolved_previous_initial_probability) &&
                  initial_probability != resolved_previous_initial_probability
    effective_previous_branched = state_reset ? nothing : previous_branched
    probability = if isnothing(effective_previous_branched)
        initial_probability
    elseif effective_previous_branched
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
        effective_previous_branched,
        initial_probability,
        state_reset,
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
    sample_cycle_delayed_markov_state(
        rng, branching, reference_age, position, previous_branched=nothing;
        previous_initial_probability=nothing, policy=StandardSampling(),
    )

Advance the source's active cycle-delayed Markov process. It has the same
two-state transition shape as immediate branching but uses the cycle-delayed
probability surfaces. A change in its positional initial probability resets
the old state before sampling.
"""
function sample_cycle_delayed_markov_state(
    rng::AbstractRNG,
    branching::ParameterGroup,
    reference_age::Real,
    position::Real,
    previous_branched::Union{Nothing,Bool}=nothing;
    previous_initial_probability::Union{Nothing,Real}=nothing,
    policy::AbstractSamplingPolicy=StandardSampling(),
)
    initial_probability = _validate_probability(valueat(
        branching.cycle_delayed_initial_probability,
        reference_age,
        position,
    ))
    validated_previous_initial_probability = if isnothing(previous_initial_probability)
        nothing
    else
        _validate_probability(previous_initial_probability)
    end
    state_reset = !isnothing(previous_branched) &&
                  !isnothing(validated_previous_initial_probability) &&
                  initial_probability != validated_previous_initial_probability
    effective_previous_branched = state_reset ? nothing : previous_branched
    probability = if isnothing(effective_previous_branched)
        initial_probability
    elseif effective_previous_branched
        valueat(
            branching.cycle_delayed_branched_state_probability,
            reference_age,
            position,
        )
    else
        1 - valueat(
            branching.cycle_delayed_unbranched_state_probability,
            reference_age,
            position,
        )
    end
    branched = sample_bernoulli(rng, probability; policy=policy)
    return CycleDelayedMarkovTransition(
        effective_previous_branched,
        initial_probability,
        state_reset,
        Float64(probability),
        branched,
    )
end

sample_cycle_delayed_markov_state(
    rng::AbstractRNG,
    zone::LateralProductionZone,
    reference_age::Real,
    position::Real,
    previous_branched::Union{Nothing,Bool}=nothing;
    kwargs...,
) = sample_cycle_delayed_markov_state(
    rng,
    zone.branching,
    reference_age,
    position,
    previous_branched;
    kwargs...,
)

"""
    sample_traumatic_markov_state(
        rng, branching, reference_age, position, previous_branched=nothing;
        previous_initial_probability=nothing, policy=StandardSampling(),
    )

Advance the source traumatic Markov process at one bearer position. Its
two-state transition uses the dedicated traumatic initial and stay-probability
surfaces. A positional change in initial probability resets the previous state
before sampling.
"""
function sample_traumatic_markov_state(
    rng::AbstractRNG,
    branching::ParameterGroup,
    reference_age::Real,
    position::Real,
    previous_branched::Union{Nothing,Bool}=nothing;
    previous_initial_probability::Union{Nothing,Real}=nothing,
    policy::AbstractSamplingPolicy=StandardSampling(),
)
    initial_probability = _validate_probability(valueat(
        branching.traumatic_initial_probability,
        reference_age,
        position,
    ))
    validated_previous_initial_probability = if isnothing(previous_initial_probability)
        nothing
    else
        _validate_probability(previous_initial_probability)
    end
    state_reset = !isnothing(previous_branched) &&
                  !isnothing(validated_previous_initial_probability) &&
                  initial_probability != validated_previous_initial_probability
    effective_previous_branched = state_reset ? nothing : previous_branched
    probability = if isnothing(effective_previous_branched)
        initial_probability
    elseif effective_previous_branched
        valueat(
            branching.traumatic_branched_state_probability,
            reference_age,
            position,
        )
    else
        1 - valueat(
            branching.traumatic_unbranched_state_probability,
            reference_age,
            position,
        )
    end
    branched = sample_bernoulli(rng, probability; policy=policy)
    return TraumaticMarkovTransition(
        effective_previous_branched,
        initial_probability,
        state_reset,
        Float64(probability),
        branched,
    )
end

sample_traumatic_markov_state(
    rng::AbstractRNG,
    zone::LateralProductionZone,
    reference_age::Real,
    position::Real,
    previous_branched::Union{Nothing,Bool}=nothing;
    kwargs...,
) = sample_traumatic_markov_state(
    rng,
    zone.branching,
    reference_age,
    position,
    previous_branched;
    kwargs...,
)

"""
    sample_cycle_delayed_branch_initialization(
        rng, branching, bearer_reference_age, position;
        current_reference_age=bearer_reference_age,
        policy=StandardSampling(),
    )

Sample the initial vigor and rhythm for a cycle-delayed child. Negative jumps
are absolute. A zero jump uses the bearer reference age plus one, while a
relative result that does not advance beyond the current bearer vigor falls
back to that current vigor plus one. Ages below one use the source's `99999`
inhibition sentinel.
"""
function sample_cycle_delayed_branch_initialization(
    rng::AbstractRNG,
    branching::ParameterGroup,
    bearer_reference_age::Real,
    position::Real;
    current_reference_age::Real=bearer_reference_age,
    policy::AbstractSamplingPolicy=StandardSampling(),
)
    isfinite(bearer_reference_age) || throw(ArgumentError(
        "bearer reference age must be finite",
    ))
    isfinite(current_reference_age) || throw(ArgumentError(
        "current bearer reference age must be finite",
    ))
    raw_jump = valueat(
        branching.cycle_delayed_minimum_jump,
        bearer_reference_age,
        position,
    )
    jump = _truncate_parameter_integer(raw_jump, "cycle-delayed branch minimum jump")
    absolute_jump = jump < 0
    jump == typemin(Int) && throw(ArgumentError(
        "absolute cycle-delayed branch jump does not fit in Int",
    ))
    jump = abs(jump)
    minimum_age = iszero(jump) ? Float64(bearer_reference_age + 1) : Float64(jump)
    variation = sample_shifted_count(
        rng,
        valueat(
            branching.cycle_delayed_jump_variation_count,
            bearer_reference_age,
            position,
        ),
        valueat(
            branching.cycle_delayed_jump_variation_probability,
            bearer_reference_age,
            position,
        ),
        0;
        policy=policy,
    )
    physiological_age = minimum_age + variation
    if iszero(physiological_age) ||
       (!absolute_jump && physiological_age <= current_reference_age + 1)
        physiological_age = Float64(current_reference_age + 1)
    end
    physiological_age < 1 && (physiological_age = 99_999.0)
    rhythm = Float64(valueat(
        branching.cycle_delayed_initial_rhythm,
        bearer_reference_age,
        position,
    ))
    isfinite(rhythm) || throw(ArgumentError(
        "cycle-delayed branch rhythm must be finite",
    ))
    rhythm >= 0 || throw(DomainError(
        rhythm,
        "cycle-delayed branch rhythm cannot be negative",
    ))
    return CycleDelayedBranchInitialization(
        physiological_age - 1,
        physiological_age,
        rhythm,
        absolute_jump,
    )
end

sample_cycle_delayed_branch_initialization(
    rng::AbstractRNG,
    zone::LateralProductionZone,
    bearer_reference_age::Real,
    position::Real;
    kwargs...,
) = sample_cycle_delayed_branch_initialization(
    rng,
    zone.branching,
    bearer_reference_age,
    position;
    kwargs...,
)

"""
    sample_traumatic_branch_initialization(
        rng, branching, growth, bearer_reference_age, position;
        current_reference_age=bearer_reference_age,
        policy=StandardSampling(),
    )

Sample the initial vigor and rhythm for a traumatic child. Negative jumps are
absolute. A zero jump follows the reference-axis progression rule, and a
relative result that does not advance past the bearer falls back to its current
vigor plus one. Physiological ages at one or below use the source's `99999`
inhibition sentinel.
"""
function sample_traumatic_branch_initialization(
    rng::AbstractRNG,
    branching::ParameterGroup,
    growth::ParameterGroup,
    bearer_reference_age::Real,
    position::Real;
    current_reference_age::Real=bearer_reference_age,
    policy::AbstractSamplingPolicy=StandardSampling(),
)
    isfinite(bearer_reference_age) || throw(ArgumentError(
        "bearer reference age must be finite",
    ))
    isfinite(current_reference_age) || throw(ArgumentError(
        "current bearer reference age must be finite",
    ))
    raw_jump = valueat(
        branching.traumatic_minimum_jump,
        bearer_reference_age,
        position,
    )
    jump = _truncate_parameter_integer(raw_jump, "traumatic branch minimum jump")
    absolute_jump = jump < 0
    jump == typemin(Int) && throw(ArgumentError(
        "absolute traumatic branch jump does not fit in Int",
    ))
    jump = abs(jump)
    minimum_age = if iszero(jump)
        progression = _validate_probability(valueat(
            growth.reference_axis_progression_probability,
            bearer_reference_age,
        ))
        Float64(bearer_reference_age + 1 + (progression == 1))
    else
        Float64(jump)
    end
    variation = sample_shifted_count(
        rng,
        valueat(
            branching.traumatic_jump_variation_count,
            bearer_reference_age,
            position,
        ),
        valueat(
            branching.traumatic_jump_variation_probability,
            bearer_reference_age,
            position,
        ),
        0;
        policy=policy,
    )
    physiological_age = minimum_age + variation
    if iszero(physiological_age) ||
       (!absolute_jump && physiological_age <= bearer_reference_age + 1)
        physiological_age = Float64(current_reference_age + 1)
    end
    physiological_age <= 1 && (physiological_age = 99_999.0)
    rhythm = Float64(valueat(
        branching.traumatic_initial_rhythm,
        bearer_reference_age,
        position,
    ))
    isfinite(rhythm) || throw(ArgumentError(
        "traumatic branch rhythm must be finite",
    ))
    rhythm >= 0 || throw(DomainError(
        rhythm,
        "traumatic branch rhythm cannot be negative",
    ))
    return TraumaticBranchInitialization(
        physiological_age - 1,
        physiological_age,
        rhythm,
        absolute_jump,
    )
end

sample_traumatic_branch_initialization(
    rng::AbstractRNG,
    zone::LateralProductionZone,
    growth::ParameterGroup,
    bearer_reference_age::Real,
    position::Real;
    kwargs...,
) = sample_traumatic_branch_initialization(
    rng,
    zone.branching,
    growth,
    bearer_reference_age,
    position;
    kwargs...,
)

function _delayed_probability_triplet(first_probability, second_probability)
    first_probability = _validate_probability(first_probability)
    second_probability = _validate_probability(second_probability)
    # VitisCore's cumulativeLaw applies the values as ordered cumulative
    # thresholds. Authentic files may therefore let a later value exceed the
    # remaining mass; all subsequent states are then unreachable.
    first_probability == 1 && return (1.0, 0.0, 0.0)
    first_probability == 0 && second_probability == 1 && return (0.0, 1.0, 0.0)
    remaining_after_first = 1 - first_probability
    second_probability = min(second_probability, remaining_after_first)
    remaining_probability = remaining_after_first - second_probability
    return (
        Float64(first_probability),
        Float64(second_probability),
        Float64(remaining_probability),
    )
end

"""
    sample_delayed_markov_state(
        rng, branching, reference_age, position, previous_state=nothing;
        policy=StandardSampling(),
    )

Advance the legacy delayed three-state Markov process. The returned probability
tuple is always ordered as `(unbranched, delayed type 1, delayed type 2)`, even
though the C++ transition table expresses some rows as stay, return-to-zero,
and residual probabilities.
"""
function sample_delayed_markov_state(
    rng::AbstractRNG,
    branching::ParameterGroup,
    reference_age::Real,
    position::Real,
    previous_state::Union{Nothing,DelayedBranchState}=nothing;
    policy::AbstractSamplingPolicy=StandardSampling(),
)
    probabilities = if isnothing(previous_state)
        _delayed_probability_triplet(
            valueat(
                branching.delayed_initial_state_0_probability,
                reference_age,
                position,
            ),
            valueat(
                branching.delayed_initial_state_1_probability,
                reference_age,
                position,
            ),
        )
    elseif previous_state == DelayedUnbranched
        _delayed_probability_triplet(
            valueat(
                branching.delayed_state_0_stay_probability,
                reference_age,
                position,
            ),
            valueat(
                branching.delayed_state_0_to_1_probability,
                reference_age,
                position,
            ),
        )
    elseif previous_state == DelayedType1
        source_probabilities = _delayed_probability_triplet(
            valueat(
                branching.delayed_state_1_stay_probability,
                reference_age,
                position,
            ),
            valueat(
                branching.delayed_state_1_to_0_probability,
                reference_age,
                position,
            ),
        )
        (
            source_probabilities[2],
            source_probabilities[1],
            source_probabilities[3],
        )
    else
        source_probabilities = _delayed_probability_triplet(
            valueat(
                branching.delayed_state_2_stay_probability,
                reference_age,
                position,
            ),
            valueat(
                branching.delayed_state_2_to_0_probability,
                reference_age,
                position,
            ),
        )
        (
            source_probabilities[2],
            source_probabilities[3],
            source_probabilities[1],
        )
    end
    sampled_index = sample_categorical(
        rng,
        collect(probabilities);
        policy,
    )
    return DelayedMarkovTransition(
        previous_state,
        probabilities,
        DelayedBranchState(sampled_index - 1),
    )
end

sample_delayed_markov_state(
    rng::AbstractRNG,
    zone::LateralProductionZone,
    reference_age::Real,
    position::Real,
    previous_state::Union{Nothing,DelayedBranchState}=nothing;
    kwargs...,
) = sample_delayed_markov_state(
    rng,
    zone.branching,
    reference_age,
    position,
    previous_state;
    kwargs...,
)

function _delayed_semimarkov_transition_probabilities(
    branching,
    reference_age,
    position,
    previous_state,
)
    if isnothing(previous_state)
        return _delayed_probability_triplet(
            valueat(
                branching.delayed_initial_state_0_probability,
                reference_age,
                position,
            ),
            valueat(
                branching.delayed_initial_state_1_probability,
                reference_age,
                position,
            ),
        )
    elseif previous_state == DelayedUnbranched
        to_type_1 = _validate_probability(valueat(
            branching.delayed_state_0_to_1_probability,
            reference_age,
            position,
        ))
        return (0.0, Float64(to_type_1), Float64(1 - to_type_1))
    elseif previous_state == DelayedType1
        to_zero = _validate_probability(valueat(
            branching.delayed_state_1_to_0_probability,
            reference_age,
            position,
        ))
        return (Float64(to_zero), 0.0, Float64(1 - to_zero))
    else
        to_zero = _validate_probability(valueat(
            branching.delayed_state_2_to_0_probability,
            reference_age,
            position,
        ))
        return (Float64(to_zero), Float64(1 - to_zero), 0.0)
    end
end

function _delayed_residence_parameters(branching, state)
    state == DelayedUnbranched && return (
        branching.delayed_state_0_residence_trial_count,
        branching.delayed_state_0_stay_probability,
        branching.delayed_state_0_minimum_residence,
    )
    state == DelayedType1 && return (
        branching.delayed_state_1_residence_trial_count,
        branching.delayed_state_1_stay_probability,
        branching.delayed_state_1_minimum_residence,
    )
    return (
        branching.delayed_state_2_residence_trial_count,
        branching.delayed_state_2_stay_probability,
        branching.delayed_state_2_minimum_residence,
    )
end

"""
    advance_delayed_semimarkov_state(
        rng, branching, reference_age, position,
        state=DelayedSemiMarkovState(); policy=StandardSampling(),
    )

Advance the delayed three-state semi-Markov process by one bearer position.
When residence expires, the next state is sampled from the source transition
row, its shifted residence law is sampled and capped at the next stay-
probability control point, and the current position consumes one stock unit.
"""
function advance_delayed_semimarkov_state(
    rng::AbstractRNG,
    branching::ParameterGroup,
    reference_age::Real,
    position::Real,
    state::DelayedSemiMarkovState=DelayedSemiMarkovState();
    policy::AbstractSamplingPolicy=StandardSampling(),
)
    isfinite(reference_age) || throw(ArgumentError("reference age must be finite"))
    isfinite(position) || throw(ArgumentError("branching position must be finite"))
    current_state = state.state
    stock = state.remaining_positions
    probabilities = if stock <= 0
        transition_probabilities = _delayed_semimarkov_transition_probabilities(
            branching,
            reference_age,
            position,
            current_state,
        )
        sampled_index = sample_categorical(
            rng,
            collect(transition_probabilities);
            policy,
        )
        current_state = DelayedBranchState(sampled_index - 1)
        trial_parameter, stay_parameter, minimum_parameter =
            _delayed_residence_parameters(branching, current_state)
        stay_probability = _validate_probability(valueat(
            stay_parameter,
            reference_age,
            position,
        ))
        stock = sample_shifted_count(
            rng,
            valueat(trial_parameter, reference_age, position),
            1 - stay_probability,
            valueat(minimum_parameter, reference_age, position);
            policy,
        )
        stock == -1 && (stock = 999_999)
        stock = Base.Checked.checked_add(stock, 1)
        next_control = _next_surface_control_position(
            stay_parameter,
            reference_age,
            position,
        )
        gap = _truncate_parameter_integer(
            next_control - position,
            "delayed semi-Markov control-point gap",
        )
        gap >= 0 || throw(DomainError(
            gap,
            "delayed semi-Markov control-point gap cannot be negative",
        ))
        stock = min(stock, gap)
        transition_probabilities
    else
        current_state_index = Int(current_state::DelayedBranchState) + 1
        ntuple(index -> index == current_state_index ? 1.0 : 0.0, 3)
    end
    emitted_branch = current_state != DelayedUnbranched && stock > 0
    next_stock = max(Base.Checked.checked_sub(stock, 1), 0)
    next_state = DelayedSemiMarkovState(current_state, next_stock)
    return DelayedSemiMarkovTransition(
        state,
        probabilities,
        current_state,
        emitted_branch,
        next_state,
    )
end

advance_delayed_semimarkov_state(
    rng::AbstractRNG,
    zone::LateralProductionZone,
    reference_age::Real,
    position::Real,
    state::DelayedSemiMarkovState=DelayedSemiMarkovState();
    kwargs...,
) = advance_delayed_semimarkov_state(
    rng,
    zone.branching,
    reference_age,
    position,
    state;
    kwargs...,
)

"""
    sample_delayed_branch_initialization(
        rng, branching, growth, bearer_reference_age, position, branch_type;
        current_reference_age=bearer_reference_age,
        policy=StandardSampling(),
    )

Sample the initial vigor and rhythm for delayed branch type 1 or 2. Negative
jumps are absolute. A zero jump follows the legacy reference-axis progression
fallback, and results at physiological age one or below use the source's
`99999` inhibition sentinel.
"""
function sample_delayed_branch_initialization(
    rng::AbstractRNG,
    branching::ParameterGroup,
    growth::ParameterGroup,
    bearer_reference_age::Real,
    position::Real,
    branch_type::DelayedBranchState;
    current_reference_age::Real=bearer_reference_age,
    policy::AbstractSamplingPolicy=StandardSampling(),
)
    branch_type == DelayedUnbranched && throw(ArgumentError(
        "an unbranched delayed state has no child initialization",
    ))
    isfinite(bearer_reference_age) || throw(ArgumentError(
        "bearer reference age must be finite",
    ))
    isfinite(current_reference_age) || throw(ArgumentError(
        "current bearer reference age must be finite",
    ))
    jump_parameter, variation_count_parameter, variation_probability_parameter,
    rhythm_parameter = if branch_type == DelayedType1
        (
            branching.delayed_type_1_minimum_jump,
            branching.delayed_type_1_jump_variation_count,
            branching.delayed_type_1_jump_variation_probability,
            branching.delayed_type_1_initial_rhythm,
        )
    else
        (
            branching.delayed_type_2_minimum_jump,
            branching.delayed_type_2_jump_variation_count,
            branching.delayed_type_2_jump_variation_probability,
            branching.delayed_type_2_initial_rhythm,
        )
    end
    raw_jump = valueat(jump_parameter, bearer_reference_age, position)
    jump = _truncate_parameter_integer(raw_jump, "delayed branch minimum jump")
    absolute_jump = jump < 0
    jump == typemin(Int) && throw(ArgumentError(
        "absolute delayed branch jump does not fit in Int",
    ))
    jump = abs(jump)
    minimum_age = if iszero(jump)
        progression = _validate_probability(valueat(
            growth.reference_axis_progression_probability,
            bearer_reference_age,
        ))
        Float64(bearer_reference_age + 1 + (progression == 1))
    else
        Float64(jump)
    end
    variation = sample_shifted_count(
        rng,
        valueat(variation_count_parameter, bearer_reference_age, position),
        valueat(variation_probability_parameter, bearer_reference_age, position),
        0;
        policy,
    )
    physiological_age = minimum_age + variation
    if iszero(physiological_age) ||
       (!absolute_jump && physiological_age <= bearer_reference_age + 1)
        physiological_age = Float64(current_reference_age + 1)
    end
    physiological_age <= 1 && (physiological_age = 99_999.0)
    rhythm = Float64(valueat(
        rhythm_parameter,
        bearer_reference_age,
        position,
    ))
    isfinite(rhythm) || throw(ArgumentError("delayed branch rhythm must be finite"))
    rhythm >= 0 || throw(DomainError(
        rhythm,
        "delayed branch rhythm cannot be negative",
    ))
    return DelayedBranchInitialization(
        branch_type,
        physiological_age - 1,
        physiological_age,
        rhythm,
        absolute_jump,
    )
end

sample_delayed_branch_initialization(
    rng::AbstractRNG,
    zone::LateralProductionZone,
    growth::ParameterGroup,
    bearer_reference_age::Real,
    position::Real,
    branch_type::DelayedBranchState;
    kwargs...,
) = sample_delayed_branch_initialization(
    rng,
    zone.branching,
    growth,
    bearer_reference_age,
    position,
    branch_type;
    kwargs...,
)

"""
    reiteration_order(
        topology, axis_initial_reference_age, bearer_reference_age,
        child_physiological_age, parent_reiteration_order,
    )

Classify a new branch using the source reiteration rule. A child whose one-based
physiological age is at most the bearer's zero-based reference age plus two is
reiterative. Return `0` for a non-reiterative child, the incremented reiteration
order for an allowed reiteration, or `nothing` when the configured maximum
reiteration order inhibits it. The maximum is indexed by the parent axis's
initial reference age, as in the source.
"""
function reiteration_order(
    topology::ParameterGroup,
    axis_initial_reference_age::Real,
    bearer_reference_age::Real,
    child_physiological_age::Real,
    parent_reiteration_order::Integer,
)
    isfinite(axis_initial_reference_age) || throw(ArgumentError(
        "axis initial reference age must be finite",
    ))
    isfinite(bearer_reference_age) || throw(ArgumentError(
        "bearer reference age must be finite",
    ))
    isfinite(child_physiological_age) || throw(ArgumentError(
        "child physiological age must be finite",
    ))
    axis_initial_reference_age >= 0 || throw(DomainError(
        axis_initial_reference_age,
        "axis initial reference age cannot be negative",
    ))
    parent_reiteration_order >= 0 || throw(DomainError(
        parent_reiteration_order,
        "parent reiteration order cannot be negative",
    ))
    parent_reiteration_order <= typemax(Int) || throw(ArgumentError(
        "parent reiteration order does not fit in Int",
    ))
    child_physiological_age <= bearer_reference_age + 2 || return 0
    maximum_order = _truncate_parameter_integer(
        valueat(
            topology.maximum_reiteration_order,
            axis_initial_reference_age,
        ),
        "maximum reiteration order",
    )
    maximum_order >= 0 || throw(DomainError(
        maximum_order,
        "maximum reiteration order cannot be negative",
    ))
    parent_order = Int(parent_reiteration_order)
    parent_order >= maximum_order && return nothing
    return Base.Checked.checked_add(parent_order, 1)
end

"""
    is_immediate_state_reset_position(
        topology, reference_age;
        test_index_within_growth_unit,
        test_index_within_cycle,
        test_index_on_axis,
    )

Return whether the legacy immediate-branching automaton starts a new state at
the current realized test position. Topology unit zero resets on the first
position of each growth unit, unit one on the first position of each growth
cycle, and every other value only on the first position of the axis.

The indices are the one-based indices of the current test position, matching
AMAPSim.jl's bud state rather than the zero-based C++ cursor.
"""
function is_immediate_state_reset_position(
    topology::ParameterGroup,
    reference_age::Real;
    test_index_within_growth_unit::Integer,
    test_index_within_cycle::Integer,
    test_index_on_axis::Integer,
)
    function current_index(value, name)
        validated = _validate_development_count(value, name)
        validated > 0 || throw(DomainError(
            value,
            "$name must identify a current one-based test position",
        ))
        return validated
    end
    growth_unit_index = current_index(
        test_index_within_growth_unit,
        "growth-unit test index",
    )
    cycle_index = current_index(
        test_index_within_cycle,
        "growth-cycle test index",
    )
    axis_index = current_index(test_index_on_axis, "axis test index")
    counting_unit = _truncate_parameter_integer(
        valueat(topology.topology_counting_unit, reference_age),
        "topology counting unit",
    )
    return iszero(counting_unit) ? growth_unit_index == 1 :
           counting_unit == 1 ? cycle_index == 1 : axis_index == 1
end

is_immediate_state_reset_position(
    parameters::AMAPSimParameters,
    reference_age::Real;
    kwargs...,
) = is_immediate_state_reset_position(
    parameters.axis.topology,
    reference_age;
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

"""
    is_outside_apical_production_window(
        current_axis_internode_count,
        current_scope_internode_count,
        bearer_axis_internode_index,
        production_end,
    )

Return whether an existing immediate branch has fallen behind the floating
apical production window. `production_end` is the legacy maximum distance from
the current tip. `current_scope_internode_count` limits removal to the current
growth unit, growth cycle, or axis, according to the topology-counting unit.
"""
function is_outside_apical_production_window(
    current_axis_internode_count::Integer,
    current_scope_internode_count::Integer,
    bearer_axis_internode_index::Integer,
    production_end::Real,
)
    axis_count = _validate_development_count(
        current_axis_internode_count,
        "current axis internode count",
    )
    scope_count = _validate_development_count(
        current_scope_internode_count,
        "current topology-scope internode count",
    )
    bearer_index = _validate_development_count(
        bearer_axis_internode_index,
        "bearer axis internode index",
    )
    bearer_index > 0 || throw(DomainError(
        bearer_axis_internode_index,
        "bearer axis internode index must be one-based",
    ))
    bearer_index <= axis_count || throw(DomainError(
        bearer_axis_internode_index,
        "bearer axis internode index cannot exceed the current axis count",
    ))
    window_end = _truncate_parameter_integer(
        production_end,
        "apical production-window end",
    )
    legacy_distance = Base.Checked.checked_add(
        Base.Checked.checked_sub(axis_count, bearer_index),
        1,
    )
    return legacy_distance <= scope_count && legacy_distance > window_end
end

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

"""Initial physiological age and rhythm sampled for an immediate child axis."""
struct ImmediateBranchInitialization
    reference_age::Float64
    physiological_age::Float64
    rhythm::Float64
    absolute_jump::Bool
end

"""
    sample_immediate_branch_initialization(
        rng, branching, bearer_reference_age, position;
        current_reference_age=bearer_reference_age,
        growth_unit_ended=false,
        policy=StandardSampling(),
    )

Sample the initial vigor and rhythm of an immediate child branch. The returned
`reference_age` is AMAPSim's zero-based parameter age; `physiological_age` is
the corresponding one-based legacy and MTG value.

A negative minimum jump requests an absolute target. A zero jump falls back to
the bearer age, using its post-growth-unit reference age when the event ended a
growth unit. Non-absolute results cannot start below the bearer's current
reference age.
"""
function sample_immediate_branch_initialization(
    rng::AbstractRNG,
    branching::ParameterGroup,
    bearer_reference_age::Real,
    position::Real;
    current_reference_age::Real=bearer_reference_age,
    growth_unit_ended::Bool=false,
    policy::AbstractSamplingPolicy=StandardSampling(),
)
    isfinite(bearer_reference_age) || throw(ArgumentError(
        "bearer reference age must be finite",
    ))
    isfinite(current_reference_age) || throw(ArgumentError(
        "current bearer reference age must be finite",
    ))
    raw_jump = valueat(
        branching.immediate_minimum_jump,
        bearer_reference_age,
        position,
    )
    jump = _truncate_parameter_integer(raw_jump, "immediate branch minimum jump")
    absolute_jump = jump < 0
    jump == typemin(Int) && throw(ArgumentError(
        "absolute immediate branch jump does not fit in Int",
    ))
    jump = abs(jump)
    minimum_age = if iszero(jump)
        base_age = growth_unit_ended ? current_reference_age : bearer_reference_age
        Float64(base_age + 1)
    else
        Float64(jump)
    end
    variation = sample_shifted_count(
        rng,
        valueat(
            branching.immediate_jump_variation_count,
            bearer_reference_age,
            position,
        ),
        valueat(
            branching.immediate_jump_variation_probability,
            bearer_reference_age,
            position,
        ),
        0;
        policy=policy,
    )
    physiological_age = minimum_age + variation
    current_physiological_age = Float64(current_reference_age + 1)
    if iszero(physiological_age) ||
       (!absolute_jump && physiological_age <= current_physiological_age)
        physiological_age = current_physiological_age
    end
    physiological_age < 1 && (physiological_age = 99_999.0)
    rhythm = Float64(valueat(
        branching.immediate_initial_rhythm,
        bearer_reference_age,
        position,
    ))
    isfinite(rhythm) || throw(ArgumentError("immediate branch rhythm must be finite"))
    rhythm >= 0 || throw(DomainError(
        rhythm,
        "immediate branch rhythm cannot be negative",
    ))
    return ImmediateBranchInitialization(
        physiological_age - 1,
        physiological_age,
        rhythm,
        absolute_jump,
    )
end

sample_immediate_branch_initialization(
    rng::AbstractRNG,
    zone::LateralProductionZone,
    bearer_reference_age::Real,
    position::Real;
    kwargs...,
) = sample_immediate_branch_initialization(
    rng,
    zone.branching,
    bearer_reference_age,
    position;
    kwargs...,
)
