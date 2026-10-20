"""Bounded deterministic replay for the one-Bernoulli PAR-3 microplant."""
module AMAPSimDeterministicReplay

using AMAPSim
import Distributions
import PlantSimEngine
import Random

export UniformTapeRNG, assert_consumed, replay_microplant

"""
    UniformTapeRNG(values; probability=0.5)

A validation-only RNG accepting exactly the declared Bernoulli law. Each
nondegenerate call consumes one supplied uniform. All other distributions and
raw random requests are rejected; there is no fallback generator. Copies have
independent cursors and logs, as required by AMAPSim's transactional events.
This is not a general legacy-compatible sampling implementation.
"""
mutable struct UniformTapeRNG <: Random.AbstractRNG
    values::Vector{Float64}
    probability::Float64
    cursor::Int
    draws::Vector{NamedTuple}
end

function UniformTapeRNG(values; probability=0.5)
    values isa AbstractVector || values isa Tuple ||
        throw(ArgumentError("the uniform tape must be a vector or tuple"))
    probability isa Real && !(probability isa Bool) &&
        isfinite(probability) && 0 < probability < 1 ||
        throw(ArgumentError("the expected probability must lie strictly in (0,1)"))
    tape = Float64[]
    for value in values
        value isa Real && !(value isa Bool) && isfinite(value) && 0 <= value < 1 ||
            throw(ArgumentError("uniform tape entries must be finite numbers in [0,1)"))
        converted = Float64(value)
        converted == value ||
            throw(ArgumentError("uniform tape entries must be exactly representable as Float64"))
        push!(tape, converted)
    end
    return UniformTapeRNG(tape, Float64(probability), 1, NamedTuple[])
end

Base.copy(rng::UniformTapeRNG) =
    UniformTapeRNG(copy(rng.values), rng.probability, rng.cursor, copy(rng.draws))

function Random.rand(rng::UniformTapeRNG, distribution::Distributions.Bernoulli)
    probability = only(Distributions.params(distribution))
    probability == rng.probability ||
        throw(ArgumentError("unexpected Bernoulli probability: $probability"))
    rng.cursor <= length(rng.values) ||
        throw(ArgumentError("uniform tape exhausted before Bernoulli draw $(rng.cursor)"))
    index = rng.cursor
    uniform = rng.values[index]
    # Match Julia's standard Bernoulli transform. The prototype's exact binary
    # uniforms .25/.75 are away from p=.5; they also match C++'s float(u)<p.
    result = uniform <= probability
    push!(rng.draws, (; index, probability=Float64(probability), uniform, result))
    rng.cursor += 1
    return Int(result)
end

Random.rand(::UniformTapeRNG) =
    throw(ArgumentError("raw uniform requests are outside this Bernoulli replay"))
Random.rand(::UniformTapeRNG, ::Type{T}) where {T} =
    throw(ArgumentError("raw $T requests are outside this Bernoulli replay"))
Random.rand(::UniformTapeRNG, ::Random.Sampler) =
    throw(ArgumentError("raw samplers are outside this Bernoulli replay"))
Random.rand(::UniformTapeRNG, distribution::Distributions.Sampleable) =
    throw(ArgumentError("unexpected distribution in Bernoulli replay: $(typeof(distribution))"))
# Close dispatch intersections with Distributions' specialized rand methods.
for law in (Distributions.Binomial, Distributions.NegativeBinomial,
            Distributions.Categorical, Distributions.Geometric)
    @eval Random.rand(::UniformTapeRNG, distribution::$law) =
        throw(ArgumentError("unexpected distribution in Bernoulli replay: $(typeof(distribution))"))
end

"""Reject an unconsumed suffix instead of silently accepting a shorter run."""
function assert_consumed(rng::UniformTapeRNG)
    rng.cursor == length(rng.values) + 1 ||
        throw(ArgumentError("uniform tape has $(length(rng.values) - rng.cursor + 1) unused entries"))
    return rng
end

"""
    replay_microplant(fpa, tape; stage=1, seed=1)

Run one actual AMAPSim plant without geometry or retained output tables, using
a tape installed before bud initialization. Return the generated plant, its
final transactional RNG and its event table. Exhausted and leftover tapes fail.
"""
function replay_microplant(fpa, tape; stage=1, seed=1)
    result = AMAPSim.generate_plant(
        fpa; stage, seed, rng_factory=_ -> UniformTapeRNG(tape), outputs=:none,
    )
    plant = only(PlantSimEngine.model_objects(result.model; scale=:Plant))
    rng = plant.status.rng
    rng isa UniformTapeRNG || error("the microplant did not retain its replay RNG")
    assert_consumed(rng)
    return (; result, rng, events=AMAPSim.event_table(result.model))
end

end # module
