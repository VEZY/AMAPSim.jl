"""Audit the independently captured first Rauh/Merisier initialization checkpoint."""
module AMAPSimShortProfileReplay

using AMAPSim
import Distributions
import MultiScaleTreeGraph as MTG
import Random
using SHA
using TOML

export InitializationAuditRNG, read_tape, audit_initialization

const TAPE_FIELDS = (:event_index, :axis_id, :time, :gu_index_zero_based,
    :cycle_index_zero_based, :test_cursor_zero_based, :role_code, :law_code,
    :n, :p, :d, :trial_index, :value)

"""Read the single shared uniform and its explicit pre-event context."""
function read_tape(path::AbstractString)
    text = read(path, String)
    sizeof(text) <= 8191 && isascii(text) && !occursin('\0', text) ||
        throw(ArgumentError("short profile tape must be bounded ASCII text"))
    lines = filter(line -> !isempty(strip(line)) && !startswith(strip(line), '#'), split(text, '\n'))
    length(lines) == 1 || throw(ArgumentError("initialization checkpoint requires exactly one tape row"))
    tokens = split(only(lines))
    length(tokens) == 13 || throw(ArgumentError("initialization tape requires thirteen columns"))
    values = map(enumerate(TAPE_FIELDS)) do (index, field)
        field in (:time, :p, :value) ? parse(Float64, tokens[index]) : parse(Int, tokens[index])
    end
    row = NamedTuple{TAPE_FIELDS}(Tuple(values))
    required = (event_index=0, axis_id=1, time=0.0, gu_index_zero_based=-1,
        cycle_index_zero_based=-1, test_cursor_zero_based=-1, role_code=4,
        law_code=3, n=-1, p=1.0, d=0, trial_index=1)
    all(field -> getproperty(row,field) == getproperty(required,field), keys(required)) ||
        throw(ArgumentError("unexpected initialization tape context or law"))
    isfinite(row.value) && 0 <= row.value < 1 || throw(ArgumentError("invalid uniform"))
    return row
end

function checked_checkpoint(expected)
    expected isa AbstractDict && haskey(expected, "checkpoint") ||
        throw(ArgumentError("missing independently captured checkpoint"))
    checkpoint = expected["checkpoint"]
    required = Dict("phase"=>"initial_nondifferentiation", "event_index"=>0,
        "axis_id"=>1, "time"=>0, "gu_index_zero_based"=>-1,
        "cycle_index_zero_based"=>-1, "test_cursor_zero_based"=>-1,
        "role_code"=>4, "law_code"=>3, "n"=>-1, "p"=>1, "d"=>0,
        "trial_index"=>1, "result"=>0, "uniform_count"=>1,
        "reference_age"=>0, "profile_completed"=>false, "uniform_value"=>0.25)
    all(pair -> haskey(checkpoint,first(pair)) && checkpoint[first(pair)] == last(pair), required) ||
        throw(ArgumentError("unreviewed initialization checkpoint"))
    return Dict{String,Any}(checkpoint)
end

struct ReplayHalt <: Exception
    kind::String
end
Base.showerror(io::IO, halt::ReplayHalt) = print(io, "short profile replay stopped: ", halt.kind)

mutable struct InitializationAuditRNG <: Random.AbstractRNG
    checkpoint::Dict{String,Any}
    tape::NamedTuple
    initial_axis_id::Int
    draws::Vector{NamedTuple}
    law_calls::Vector{NamedTuple}
    reference_age::Union{Nothing,Float64}
    active_call::Union{Nothing,NamedTuple}
    stop::Union{Nothing,Dict{String,Any}}
end

function InitializationAuditRNG(expected, tape::NamedTuple; initial_axis_id=1)
    checkpoint = checked_checkpoint(expected)
    initial_axis_id == 1 || throw(ArgumentError("checkpoint requires one initial axis"))
    all(field -> hasproperty(tape,field), TAPE_FIELDS) || throw(ArgumentError("invalid tape row"))
    # This constructor also accepts read_tape's already validated row. Do not
    # permit a different supplied uniform context in unit/driver entry points.
    all(field -> getproperty(tape,field) == checkpoint[string(field)], TAPE_FIELDS[1:12]) ||
        throw(ArgumentError("tape differs from checkpoint context"))
    tape.value isa Real && !(tape.value isa Bool) && isfinite(tape.value) && 0 <= tape.value < 1 ||
        throw(ArgumentError("invalid uniform"))
    tape.value == checkpoint["uniform_value"] ||
        throw(ArgumentError("supplied uniform differs from the C++ checkpoint"))
    return InitializationAuditRNG(checkpoint, tape, Int(initial_axis_id), NamedTuple[],
        NamedTuple[], nothing, nothing, nothing)
end

function halt!(rng, kind, path, expected, observed; actual=Dict{String,Any}())
    rng.stop === nothing || throw(ReplayHalt(rng.stop["stop_kind"]))
    rng.stop = Dict{String,Any}(
        "status"=>"first_divergence", "stop_kind"=>kind, "completed"=>false,
        "stage_reached"=>0, "event_count"=>0,
        "matched_event_prefix"=>0, "matched_draw_prefix"=>length(rng.draws),
        "first_mismatch"=>Dict("path"=>path, "expected"=>expected,
            "observed"=>observed, "event_index"=>0, "draw_index"=>1),
        "checkpoint_actual"=>actual,
        "shared_uniform"=>rng.tape.value,
        "provided_uniform_count"=>1, "consumed_uniform_count"=>length(rng.draws),
    )
    throw(ReplayHalt(kind))
end

function checkpoint_matched!(rng, actual)
    rng.stop === nothing || throw(ReplayHalt(rng.stop["stop_kind"]))
    rng.stop = Dict{String,Any}(
        "status"=>"checkpoint_matched", "stop_kind"=>"checkpoint_reached",
        "completed"=>false, "stage_reached"=>0, "event_count"=>0,
        "matched_event_prefix"=>0, "matched_draw_prefix"=>length(rng.draws),
        "checkpoint_actual"=>actual, "shared_uniform"=>rng.tape.value,
        "provided_uniform_count"=>1, "consumed_uniform_count"=>length(rng.draws),
    )
    throw(ReplayHalt("checkpoint_reached"))
end

# Observe the actual residence call, including its actual reference age. No
# replacement of the production compatibility rule or negative-binomial transform.
function AMAPSim._vigor_residence(rng::InitializationAuditRNG, differentiation, age; policy)
    rng.stop === nothing || throw(ReplayHalt(rng.stop["stop_kind"]))
    rng.reference_age = Float64(age)
    return invoke(AMAPSim._vigor_residence, Tuple{Any,Any,Any},
        rng, differentiation, age; policy)
end

function AMAPSim._sample_legacy_shifted_count(rng::InitializationAuditRNG, n::Real,
    p::Real, d::Real; policy::AMAPSim.AbstractSamplingPolicy=AMAPSim.StandardSampling())
    rng.stop === nothing || throw(ReplayHalt(rng.stop["stop_kind"]))
    rng.reference_age === nothing && halt!(rng, "unsupported_callsite",
        "initialization.phase", "initial_nondifferentiation", "outside_vigor_residence")
    policy isa AMAPSim.StandardSampling || halt!(rng, "unsupported_callsite",
        "initialization.policy", "StandardSampling", string(typeof(policy)))
    rng.active_call === nothing || halt!(rng, "unsupported_callsite",
        "initialization.phase", "one residence call", "nested residence call")
    for (field, observed) in (("reference_age", rng.reference_age), ("n", n),
                             ("p", Float64(Float32(p))), ("d", d))
        observed == rng.checkpoint[field] || halt!(rng, "law_argument_divergence",
            "initialization.nondifferentiation.$field", rng.checkpoint[field], observed)
    end
    before = length(rng.draws)
    rng.active_call = (; n, p, d, reference_age=rng.reference_age)
    result = try
        invoke(AMAPSim._sample_legacy_shifted_count,
            Tuple{Any,Any,Any,Any}, rng, n, p, d; policy)
    finally
        rng.active_call = nothing
    end
    consumed = length(rng.draws)-before
    actual = Dict{String,Any}("phase"=>"initial_nondifferentiation",
        "event_index"=>0, "axis_id"=>rng.initial_axis_id, "time"=>0,
        "reference_age"=>rng.reference_age, "n"=>n, "p"=>p,
        "effective_p_float32"=>Float64(Float32(p)), "d"=>d,
        "result"=>result, "uniform_count"=>consumed)
    push!(rng.law_calls, (; n, p, d, result, uniform_count=consumed))
    consumed == rng.checkpoint["uniform_count"] || halt!(rng,
        "rng_consumption_divergence", "initialization.nondifferentiation.uniform_count",
        rng.checkpoint["uniform_count"], consumed; actual)
    result == rng.checkpoint["result"] || halt!(rng, "law_result_divergence",
        "initialization.nondifferentiation.result", rng.checkpoint["result"], result; actual)
    # Matching this one call is not completion of initialization or a plant.
    checkpoint_matched!(rng, actual)
end

function unsupported_draw(rng, description)
    halt!(rng, "unsupported_draw", "initialization.random_request", "no raw fallback", description)
end
function Random.rand(rng::InitializationAuditRNG)
    rng.stop === nothing || throw(ReplayHalt(rng.stop["stop_kind"]))
    context = rng.active_call
    context === nothing && return unsupported_draw(rng, "raw uniform outside residence call")
    isempty(rng.draws) || return unsupported_draw(rng, "extra raw uniform in residence call")
    push!(rng.draws, (; index=1, context..., value=rng.tape.value))
    return rng.tape.value
end
Random.rand(rng::InitializationAuditRNG, ::Type{T}) where {T} = unsupported_draw(rng, "raw $T")
Random.rand(rng::InitializationAuditRNG, ::Random.Sampler) = unsupported_draw(rng, "raw sampler")
Random.rand(rng::InitializationAuditRNG, d::Distributions.Sampleable) = unsupported_draw(rng, string(typeof(d)))
for law in (Distributions.Bernoulli, Distributions.Binomial, Distributions.NegativeBinomial,
            Distributions.Categorical, Distributions.Geometric)
    @eval Random.rand(rng::InitializationAuditRNG, d::$law) = unsupported_draw(rng, string(typeof(d)))
end

"""Build the real parameterized model and stop during its first residence call."""
function audit_initialization(fpa, tape_path, expected; stage=1, seed=1)
    reference = expected isa AbstractString ? TOML.parsefile(expected) : expected
    fpa isa AbstractString && tape_path isa AbstractString ||
        throw(ArgumentError("auditing an authentic profile requires physical FPA and tape paths"))
    provenance = get(reference, "provenance", Dict())
    for (path, field) in ((fpa, "input_sha256"), (tape_path, "uniform_tape_sha256"))
        haskey(provenance, field) &&
            bytes2hex(sha256(read(path))) == provenance[field] ||
            throw(ArgumentError("profile or tape does not match the captured $field"))
    end
    tape = read_tape(tape_path)
    rng = InitializationAuditRNG(reference, tape)
    requested_stage = AMAPSim._generation_stage(stage)
    parameters = AMAPSim.read_parameters(fpa)
    topology = AMAPSim.build_initial_topology(parameters; stage=0)
    axes = filter(node -> MTG.symbol(node) == :Axis, MTG.traverse(topology.scene, identity))
    length(axes) == 1 && only(axes) === topology.axis || throw(ArgumentError("unexpected initial axes"))
    try
        AMAPSim.build_model(topology; development_increment=0.0, parameters,
            seed=AMAPSim._validate_seed(seed,"random seed"), rng_factory=_ -> rng)
    catch error
        error isa ReplayHalt && rng.stop !== nothing &&
            error.kind == rng.stop["stop_kind"] || rethrow()
        report = deepcopy(rng.stop)
        report["requested_stage"] = requested_stage
        report["law_call_count"] = length(rng.law_calls)
        report["comparison_scope"] = "initialization_before_first_event"
        report["no_plant_simulation_started"] = true
        return report
    end
    throw(ArgumentError("initialization checkpoint was not observed; no stage was simulated"))
end

end # module
