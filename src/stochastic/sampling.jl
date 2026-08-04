"""Sampling policy used by AMAPSim stochastic kernels."""
abstract type AbstractSamplingPolicy end

"""
    StandardSampling()

Use the standard distributions supplied by Distributions.jl. Randomness always
comes from the explicit `AbstractRNG` passed to a sampling function.
"""
struct StandardSampling <: AbstractSamplingPolicy end

function _validate_probability(probability::Real)
    isfinite(probability) || throw(ArgumentError("probability must be finite"))
    0 <= probability <= 1 ||
        throw(DomainError(probability, "probability must be between zero and one"))
    return probability
end

"""
    sample_bernoulli(rng, probability; policy=StandardSampling())

Sample a Bernoulli event. Probabilities zero and one are handled without
advancing `rng`.
"""
function sample_bernoulli(
    rng::AbstractRNG,
    probability::Real;
    policy::AbstractSamplingPolicy=StandardSampling(),
)
    return sample_bernoulli(rng, policy, probability)
end

function sample_bernoulli(
    rng::AbstractRNG,
    ::StandardSampling,
    probability::Real,
)
    probability = _validate_probability(probability)
    iszero(probability) && return false
    probability == one(probability) && return true
    return rand(rng, Bernoulli(probability)) == 1
end

"""
    sample_binomial(rng, trials, probability; policy=StandardSampling())

Sample the number of successes in `trials` independent Bernoulli events.
Degenerate cases are returned without advancing `rng`.
"""
function sample_binomial(
    rng::AbstractRNG,
    trials::Integer,
    probability::Real;
    policy::AbstractSamplingPolicy=StandardSampling(),
)
    return sample_binomial(rng, policy, trials, probability)
end

function sample_binomial(
    rng::AbstractRNG,
    ::StandardSampling,
    trials::Integer,
    probability::Real,
)
    trials >= 0 || throw(DomainError(trials, "the number of trials cannot be negative"))
    trials <= typemax(Int) || throw(ArgumentError("the number of trials is too large"))
    probability = _validate_probability(probability)
    (iszero(trials) || iszero(probability)) && return 0
    probability == one(probability) && return Int(trials)
    return rand(rng, Binomial(Int(trials), probability))
end

"""
    sample_negative_binomial(rng, successes, probability; policy=StandardSampling())

Sample the number of failures before `successes` successes. A probability of
one is deterministic; a probability of zero is rejected because the requested
number of successes would never be reached.
"""
function sample_negative_binomial(
    rng::AbstractRNG,
    successes::Integer,
    probability::Real;
    policy::AbstractSamplingPolicy=StandardSampling(),
)
    return sample_negative_binomial(rng, policy, successes, probability)
end

function sample_negative_binomial(
    rng::AbstractRNG,
    ::StandardSampling,
    successes::Integer,
    probability::Real,
)
    successes >= 0 ||
        throw(DomainError(successes, "the number of successes cannot be negative"))
    successes <= typemax(Int) ||
        throw(ArgumentError("the number of successes is too large"))
    probability = _validate_probability(probability)
    iszero(probability) && throw(
        DomainError(probability, "success probability must be positive"),
    )
    (iszero(successes) || probability == one(probability)) && return 0
    return rand(rng, NegativeBinomial(Int(successes), probability))
end

"""
    sample_categorical(rng, weights; policy=StandardSampling())

Return the one-based index sampled from non-negative categorical `weights`.
Weights need not be normalized. A single positive weight is handled without
advancing `rng`.
"""
function sample_categorical(
    rng::AbstractRNG,
    weights::AbstractVector{<:Real};
    policy::AbstractSamplingPolicy=StandardSampling(),
)
    return sample_categorical(rng, policy, weights)
end

function sample_categorical(
    rng::AbstractRNG,
    ::StandardSampling,
    weights::AbstractVector{<:Real},
)
    isempty(weights) && throw(ArgumentError("categorical weights cannot be empty"))
    all(isfinite, weights) || throw(ArgumentError("categorical weights must be finite"))
    all(weight -> weight >= 0, weights) ||
        throw(DomainError(weights, "categorical weights cannot be negative"))

    positive = findall(>(0), weights)
    isempty(positive) && throw(DomainError(weights, "at least one weight must be positive"))
    length(positive) == 1 && return only(positive)

    probabilities = Float64.(weights)
    total = sum(probabilities)
    isfinite(total) || throw(ArgumentError("the sum of categorical weights must be finite"))
    probabilities ./= total
    return rand(rng, Categorical(probabilities))
end
