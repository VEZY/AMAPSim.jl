"""Bounded, context-checked Binomial/Bernoulli replay of actual development."""
module AMAPSimMixedReplay

using AMAPSim
import Distributions
import MultiScaleTreeGraph as MTG
import PlantSimEngine as PSE
import Random

export MixedTapeRNG, read_tape, assert_consumed, replay_mixed_microplant

const CONTEXT_FIELDS = (:event_index, :axis_id, :time, :gu_index_zero_based,
    :cycle_index_zero_based, :test_cursor_zero_based, :role_code)
const TAPE_FIELDS = (CONTEXT_FIELDS..., :law_code, :n, :p, :d, :trial_index, :value)
const INTEGER_FIELDS = (:event_index, :axis_id, :gu_index_zero_based,
    :cycle_index_zero_based, :test_cursor_zero_based, :role_code,
    :law_code, :n, :d, :trial_index)

function checked_row(row)
    row isa NamedTuple && Set(keys(row)) == Set(TAPE_FIELDS) ||
        throw(ArgumentError("mixed tape rows require the thirteen declared fields"))
    all(key -> getproperty(row, key) isa Integer &&
        !(getproperty(row, key) isa Bool) &&
        typemin(Int) <= getproperty(row, key) <= typemax(Int), INTEGER_FIELDS) ||
        throw(ArgumentError("mixed tape indices and codes must be Int values"))
    row.event_index > 0 && row.axis_id > 0 && row.gu_index_zero_based >= 0 &&
        row.cycle_index_zero_based >= 0 && row.test_cursor_zero_based >= -1 ||
        throw(ArgumentError("invalid mixed tape context indices"))
    row.role_code in (1, 2, 3) && row.law_code in (1, 2) ||
        throw(ArgumentError("unsupported mixed tape role or law"))
    row.p == 0.5 && !(row.p isa Bool) && row.d == 0 ||
        throw(ArgumentError("mixed replay accepts only p=.5 and shift zero"))
    if row.law_code == 1
        row.role_code == 1 && row.n == 2 && row.trial_index in (1, 2) ||
            throw(ArgumentError("invalid binomial trial declaration"))
    else
        row.role_code in (2, 3) && row.n == 1 && row.trial_index == 1 ||
            throw(ArgumentError("invalid survival declaration"))
    end
    for key in (:time, :value)
        value = getproperty(row, key)
        value isa Real && !(value isa Bool) && isfinite(value) &&
            Float64(value) == value || throw(ArgumentError("invalid mixed tape $key"))
    end
    row.time > 0 && 0 <= row.value < 1 ||
        throw(ArgumentError("invalid mixed tape time or uniform"))
    return NamedTuple{TAPE_FIELDS}(Tuple(key in INTEGER_FIELDS ? Int(getproperty(row, key)) :
        Float64(getproperty(row, key)) for key in TAPE_FIELDS))
end

"""Read the same thirteen-column, numeric ASCII tape consumed by C++."""
function read_tape(path::AbstractString)
    text = read(path, String)
    sizeof(text) <= 8191 && isascii(text) && !occursin('\0', text) ||
        throw(ArgumentError("mixed tape must be short ASCII text"))
    rows = NamedTuple[]
    for (line_index, raw_line) in enumerate(split(text, '\n'))
        line = strip(raw_line)
        (isempty(line) || startswith(line, '#')) && continue
        tokens = split(line)
        length(tokens) == 13 || throw(ArgumentError("mixed tape line $line_index needs thirteen columns"))
        values = map(enumerate(TAPE_FIELDS)) do (index, key)
            key in INTEGER_FIELDS ? parse(Int, tokens[index]) : parse(Float64, tokens[index])
        end
        push!(rows, checked_row(NamedTuple{TAPE_FIELDS}(Tuple(values))))
    end
    1 <= length(rows) <= 64 || throw(ArgumentError("mixed tape requires one to sixty-four rows"))
    return rows
end

"""
    MixedTapeRNG(rows; context_provider)

Validation-only RNG. `context_provider(rng)` must observe the actual runtime
context, independently of the tape. Every field is checked before consuming a
uniform. Binomial trials use the original positive-law loop with Float32
comparisons; standalone Bernoulli uses the same transform. No fallback RNG.
"""
mutable struct MixedTapeRNG <: Random.AbstractRNG
    rows::Vector{NamedTuple}
    cursor::Int
    draws::Vector{NamedTuple}
    binomial_draws::Vector{NamedTuple}
    context_provider::Any
    live_state::Any
    role_code::Int
    site_cursor::Int
    in_tail::Bool
end

function MixedTapeRNG(rows; context_provider)
    rows isa AbstractVector || rows isa Tuple || throw(ArgumentError("mixed tape must be rows"))
    return MixedTapeRNG(NamedTuple[checked_row(row) for row in rows], 1,
        NamedTuple[], NamedTuple[], context_provider, nothing, 0, -1, false)
end

Base.copy(rng::MixedTapeRNG) = MixedTapeRNG(copy(rng.rows), rng.cursor,
    copy(rng.draws), copy(rng.binomial_draws), rng.context_provider,
    deepcopy(rng.live_state), rng.role_code, rng.site_cursor, rng.in_tail)

function checked_draws(rng, law_code, n, p)
    p == .5 && n == (law_code == 1 ? 2 : 1) ||
        throw(ArgumentError("unexpected mixed replay law arguments: n=$n, p=$p"))
    rng.cursor + n - 1 <= length(rng.rows) ||
        throw(ArgumentError("mixed uniform tape exhausted at row $(rng.cursor)"))
    context = rng.context_provider(rng)
    context isa NamedTuple && Set(keys(context)) == Set(CONTEXT_FIELDS) ||
        throw(ArgumentError("mixed replay requires independently observed context"))
    actual = NamedTuple[]
    # Check a whole binomial before advancing either the cursor or the logs.
    for trial_index in 1:n
        row_index = rng.cursor + trial_index - 1
        expected = rng.rows[row_index]
        row = checked_row(merge(context, (; law_code, n, p, d=0, trial_index,
                                          value=expected.value)))
        for key in TAPE_FIELDS
            getproperty(row, key) == getproperty(expected, key) || throw(ArgumentError(
                "mixed replay divergence at row $row_index, $key: expected $(getproperty(expected,key)), observed $(getproperty(row,key))",
            ))
        end
        push!(actual, merge(row, (; result=Float32(row.value) < Float32(p))))
    end
    return actual
end

function Random.rand(rng::MixedTapeRNG, distribution::Distributions.Binomial)
    n, p = Distributions.params(distribution)
    rows = checked_draws(rng, 1, n, p)
    first_index = rng.cursor
    result = sum(row.result for row in rows)
    append!(rng.draws, rows)
    rng.cursor += n
    push!(rng.binomial_draws, (; first_index, last_index=rng.cursor-1,
                               n=Int(n), p=Float64(p), d=0, result))
    return result
end

function Random.rand(rng::MixedTapeRNG, distribution::Distributions.Bernoulli)
    p = only(Distributions.params(distribution))
    row = only(checked_draws(rng, 2, 1, p))
    push!(rng.draws, row)
    rng.cursor += 1
    return Int(row.result)
end

Random.rand(::MixedTapeRNG) = throw(ArgumentError("raw draws are outside mixed replay"))
Random.rand(::MixedTapeRNG, ::Type{T}) where {T} =
    throw(ArgumentError("raw $T draws are outside mixed replay"))
Random.rand(::MixedTapeRNG, ::Random.Sampler) =
    throw(ArgumentError("raw samplers are outside mixed replay"))
Random.rand(::MixedTapeRNG, d::Distributions.Sampleable) =
    throw(ArgumentError("unexpected distribution in mixed replay: $(typeof(d))"))
for law in (Distributions.NegativeBinomial, Distributions.Categorical, Distributions.Geometric)
    @eval Random.rand(::MixedTapeRNG, d::$law) =
        throw(ArgumentError("unexpected distribution in mixed replay: $(typeof(d))"))
end

function assert_consumed(rng::MixedTapeRNG)
    rng.cursor == length(rng.rows)+1 || throw(ArgumentError(
        "mixed uniform tape has $(length(rng.rows)-rng.cursor+1) unused entries",
    ))
    return rng
end

# The following overloads only observe calls made with this module's own RNG.
# invoke executes the existing engine implementations; no botanical rule,
# candidate state update or random transformation is duplicated here.
function AMAPSim._plan_apical_test!(state, rng::MixedTapeRNG, parameters,
    event_time, parent_order, parent_reiteration_order, axis_initial_reference_age,
    lateral_branching_enabled, status, parent_axis, environment, first_dispatch)
    rng.live_state = state
    try
        return invoke(AMAPSim._plan_apical_test!, Tuple{Vararg{Any,12}}, state,
            rng, parameters, event_time, parent_order, parent_reiteration_order,
            axis_initial_reference_age, lateral_branching_enabled, status,
            parent_axis, environment, first_dispatch)
    finally
        rng.live_state = nothing
    end
end

function AMAPSim._prepare_cycle!(state, rng::MixedTapeRNG, parameters)
    rng.role_code = 1
    try
        return invoke(AMAPSim._prepare_cycle!, Tuple{Any,Any,Any}, state, rng, parameters)
    finally
        rng.role_code = 0
    end
end

function AMAPSim.sample_shifted_count(rng::MixedTapeRNG, n::Real, p::Real, shift::Real;
    policy::AMAPSim.AbstractSamplingPolicy=AMAPSim.StandardSampling())
    if 0 < p < 1
        rng.role_code == 1 && n == 2 && p == .5 && shift == 0 ||
            throw(ArgumentError("unexpected shifted count outside mixed preformation"))
    end
    return invoke(AMAPSim.sample_shifted_count,
        Tuple{Random.AbstractRNG,Real,Real,Real}, rng, n, p, shift; policy)
end

function AMAPSim.sample_bud_survival(rng::MixedTapeRNG, topology::AMAPSim.ParameterGroup,
    age::Real, position::Integer; policy::AMAPSim.AbstractSamplingPolicy=AMAPSim.StandardSampling())
    rng.role_code = rng.in_tail ? 3 : 2
    rng.site_cursor = Int(position)
    try
        return invoke(AMAPSim.sample_bud_survival,
            Tuple{Random.AbstractRNG,AMAPSim.ParameterGroup,Real,Integer},
            rng, topology, age, position; policy)
    finally
        rng.role_code = 0
    end
end

function AMAPSim.sample_cycle_tail_mortality(rng::MixedTapeRNG,
    topology::AMAPSim.ParameterGroup, age::Real, position::Integer, remaining::Integer;
    policy::AMAPSim.AbstractSamplingPolicy=AMAPSim.StandardSampling())
    rng.in_tail = true
    try
        return invoke(AMAPSim.sample_cycle_tail_mortality,
            Tuple{Random.AbstractRNG,AMAPSim.ParameterGroup,Real,Integer,Integer},
            rng, topology, age, position, remaining; policy)
    finally
        rng.in_tail = false
    end
end

function ancestor_axis(node)
    while node !== nothing && MTG.symbol(node) != :Axis
        node = MTG.parent(node)
    end
    node === nothing && throw(ArgumentError("mixed replay actor has no axis"))
    return node
end

function runtime_context(model, rng)
    model === nothing && throw(ArgumentError("mixed replay forbids stochastic initialization"))
    status = only(PSE.model_objects(model; scale=:Plant)).status
    event = AMAPSim.peek_event(status.event_queue)
    event === nothing && throw(ArgumentError("mixed draw outside a pending event"))
    event.process in (:initial_dormancy, :apical_growth) ||
        throw(ArgumentError("unexpected mixed event process"))
    state = rng.live_state
    state === nothing && throw(ArgumentError("mixed draw outside apical planning"))
    state.bud_id == event.bud_id || throw(ArgumentError("mixed draw actor is not the selected bud"))
    topology = status.amapsim_parameters.axis.topology
    age = state.vigor.reference_age
    AMAPSim.valueat(topology.topology_counting_base, age) == 0 &&
        AMAPSim.valueat(topology.topology_counting_unit, age) == 0 ||
        throw(ArgumentError("mixed replay site context requires test counting within a GU"))
    bud = PSE.source_node(model, Int(event.bud_id))
    axis = ancestor_axis(bud)
    scene = MTG.get_root(axis)
    axes = sort(filter(node -> MTG.symbol(node) == :Axis,
        MTG.traverse(scene, identity)); by=MTG.node_id)
    actor = findfirst(node -> node === axis, axes)
    actor === nothing && throw(ArgumentError("mixed replay actor is absent"))
    return (; event_index=length(status.event_trace)+1, axis_id=actor,
        time=Float64(event.time), gu_index_zero_based=state.growth_unit_index-1,
        cycle_index_zero_based=state.cycle_index-1,
        test_cursor_zero_based=rng.role_code == 1 ? state.test_index_within_growth_unit-1 : rng.site_cursor,
        role_code=rng.role_code)
end

"""Run the bounded profile with actual queue/state observations at every draw."""
function replay_mixed_microplant(fpa, tape; stage=2, seed=1)
    parameters = fpa isa AbstractString ? AMAPSim.read_parameters(fpa) : fpa
    rows = tape isa AbstractString ? read_tape(tape) : tape
    requested_stage = AMAPSim._generation_stage(stage)
    normalized_seed = AMAPSim._validate_seed(seed, "random seed")
    topology = AMAPSim.build_initial_topology(parameters; stage=0)
    model_ref = Ref{Any}(nothing)
    model = AMAPSim.build_model(topology; development_increment=0.0, parameters,
        seed=normalized_seed, rng_factory=_ -> MixedTapeRNG(rows;
            context_provider=rng -> runtime_context(model_ref[], rng)))
    model_ref[] = model
    simulation = AMAPSim.advance_to!(model, requested_stage; outputs=:none)
    topology.plant[:Stage] = requested_stage
    result = AMAPSim.GeneratedPlant(parameters, topology, model, simulation,
        requested_stage, normalized_seed)
    rng = only(PSE.model_objects(model; scale=:Plant)).status.rng
    assert_consumed(rng)
    return (; result, rng, events=AMAPSim.event_table(model))
end

end # module
