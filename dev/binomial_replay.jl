"""Bounded shared-uniform replay of positive legacy binomial branching."""
module AMAPSimBinomialReplay

using AMAPSim
import Distributions
import PlantSimEngine
import Random

export BinomialTapeRNG, assert_consumed, replay_branching_microplant

"""
    BinomialTapeRNG(values; trials=2, probability=0.5)

A validation-only RNG for one declared binomial law. Each call consumes exactly
`trials` supplied uniforms and sums `Float32(u) < Float32(p)`, matching the
positive historical `binodec` loop. It deliberately bypasses Distributions'
binomial sampling algorithm, whose uniform consumption need not match C++.
Other laws and raw random requests fail. There is no fallback generator.
"""
mutable struct BinomialTapeRNG <: Random.AbstractRNG
    values::Vector{Float64}
    trials::Int
    probability::Float64
    cursor::Int
    draws::Vector{NamedTuple}
    binomial_draws::Vector{NamedTuple}
end

function BinomialTapeRNG(values; trials=2, probability=0.5)
    values isa AbstractVector || values isa Tuple ||
        throw(ArgumentError("the uniform tape must be a vector or tuple"))
    trials isa Integer && !(trials isa Bool) && 0 < trials <= typemax(Int) ||
        throw(ArgumentError("the expected trial count must be a positive Int"))
    probability isa Real && !(probability isa Bool) &&
        isfinite(probability) && 0 < probability < 1 ||
        throw(ArgumentError("the expected probability must lie strictly in (0,1)"))
    0 < Float32(probability) < 1 || throw(ArgumentError(
        "the expected probability must remain nondegenerate as a C++ float",
    ))
    tape = Float64[]
    for value in values
        value isa Real && !(value isa Bool) && isfinite(value) && 0 <= value < 1 ||
            throw(ArgumentError("uniform tape entries must be finite numbers in [0,1)"))
        converted = Float64(value)
        converted == value ||
            throw(ArgumentError("uniform tape entries must be exactly representable as Float64"))
        push!(tape, converted)
    end
    return BinomialTapeRNG(tape, Int(trials), Float64(probability), 1,
                           NamedTuple[], NamedTuple[])
end

Base.copy(rng::BinomialTapeRNG) = BinomialTapeRNG(
    copy(rng.values), rng.trials, rng.probability, rng.cursor,
    copy(rng.draws), copy(rng.binomial_draws),
)

function Random.rand(rng::BinomialTapeRNG, distribution::Distributions.Binomial)
    trials, probability = Distributions.params(distribution)
    trials == rng.trials ||
        throw(ArgumentError("unexpected binomial trial count: $trials"))
    probability == rng.probability ||
        throw(ArgumentError("unexpected binomial probability: $probability"))
    length(rng.values) - rng.cursor + 1 >= trials ||
        throw(ArgumentError("uniform tape exhausted before binomial draw at $(rng.cursor)"))
    first_index = rng.cursor
    successes = 0
    for _ in 1:trials
        index = rng.cursor
        uniform = rng.values[index]
        result = Float32(uniform) < Float32(probability)
        push!(rng.draws, (; index, probability=Float64(probability), uniform, result))
        successes += result
        rng.cursor += 1
    end
    push!(rng.binomial_draws, (; trials=Int(trials), probability=Float64(probability),
                             first_index, last_index=rng.cursor-1, result=successes))
    return successes
end

Random.rand(::BinomialTapeRNG) =
    throw(ArgumentError("raw uniform requests are outside this binomial replay"))
Random.rand(::BinomialTapeRNG, ::Type{T}) where {T} =
    throw(ArgumentError("raw $T requests are outside this binomial replay"))
Random.rand(::BinomialTapeRNG, ::Random.Sampler) =
    throw(ArgumentError("raw samplers are outside this binomial replay"))
Random.rand(::BinomialTapeRNG, distribution::Distributions.Sampleable) =
    throw(ArgumentError("unexpected distribution in binomial replay: $(typeof(distribution))"))
# Close dispatch intersections with Distributions' specialized rand methods.
for law in (Distributions.Bernoulli, Distributions.NegativeBinomial,
            Distributions.Categorical, Distributions.Geometric)
    @eval Random.rand(::BinomialTapeRNG, distribution::$law) =
        throw(ArgumentError("unexpected distribution in binomial replay: $(typeof(distribution))"))
end

"""Reject a tape suffix left unused by the architectural simulation."""
function assert_consumed(rng::BinomialTapeRNG)
    rng.cursor == length(rng.values) + 1 ||
        throw(ArgumentError("uniform tape has $(length(rng.values)-rng.cursor+1) unused entries"))
    return rng
end

"""
    replay_branching_microplant(fpa, tape; stage=1, seed=1)

Run actual AMAPSim development with a Binomial(2, .5) tape installed before
initialization, without geometry or retained output tables. Return the plant,
the committed transactional RNG and its events; reject missing or unused draws.
"""
function replay_branching_microplant(fpa, tape; stage=1, seed=1)
    result = AMAPSim.generate_plant(
        fpa; stage, seed, rng_factory=_ -> BinomialTapeRNG(tape), outputs=:none,
    )
    plant = only(PlantSimEngine.model_objects(result.model; scale=:Plant))
    rng = plant.status.rng
    rng isa BinomialTapeRNG || error("the microplant did not retain its replay RNG")
    assert_consumed(rng)
    return (; result, rng, events=AMAPSim.event_table(result.model))
end

end # module
