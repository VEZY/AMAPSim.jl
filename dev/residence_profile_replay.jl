"""Replay residence prefixes, with an explicit opt-in for observed delayed axillary draws."""
module AMAPSimResidenceProfileReplay

using AMAPSim
import Distributions
import MultiScaleTreeGraph as MTG
import PlantSimEngine as PSE
import Random
using SHA
using TOML

include("compare_legacy_mechanisms.jl")
const Observations = AMAPSimMechanismObservations

export ResidenceTapeRNG, ReplayHalt, read_tape, replay_residence_profile

const CONTEXT_FIELDS = (:event_index, :axis_id, :time, :gu_index_zero_based,
    :cycle_index_zero_based, :test_cursor_zero_based, :role_code)
const TAPE_FIELDS = (CONTEXT_FIELDS..., :law_code, :n, :p, :d, :trial_index, :value)
const AXILLARY_FIELDS = (:lateral_production_index, :whorl_slot, :whorl_size)
const EXTENDED_TAPE_FIELDS = (TAPE_FIELDS..., AXILLARY_FIELDS...)
const CATEGORICAL_FIELDS = (:probability_0,:probability_1,:probability_2,:categorical_old_state)
const CATEGORICAL_TAPE_FIELDS = (EXTENDED_TAPE_FIELDS...,CATEGORICAL_FIELDS...)
function check_categorical_opt_in(allow_axillary,allow_interpolated,allow_categorical,allow_rauh=false)
    check_interpolated_opt_in(allow_axillary,allow_interpolated)
    allow_categorical isa Bool && (!allow_categorical || allow_interpolated === true) ||
        throw(ArgumentError("categorical replay requires explicit interpolated axillary opt-in"))
    allow_rauh isa Bool && (!allow_rauh || (allow_axillary === true &&
        allow_interpolated === false && allow_categorical === false)) ||
        throw(ArgumentError("Rauh replay requires its separate axillary-stream opt-in without other lanes"))
end
function checked_uniform_capacity(max_uniforms;allow_rauh=false)
    max_uniforms isa Integer && !(max_uniforms isa Bool) && max_uniforms in (256,512) &&
        (max_uniforms == 256 || allow_rauh === true) ||
        throw(ArgumentError("uniform capacity is256 by default; only the separate Rauh lane admits512"))
    return Int(max_uniforms)
end
function categorical_family(state)
    state == 255 && return 255
    state in (0,8,9,10) && return 0
    state in (1,2,4,6) && return 2
    state == 3 && return 3
    throw(ArgumentError("unsupported native delayed previous state"))
end
categorical_cdf(probabilities) = begin
    first = Float32(probabilities[1])
    second = first + Float32(probabilities[2])
    Float64.((first,second,second+Float32(probabilities[3])))
end
supported_axillary_probability(p, allow_interpolated) =
    allow_interpolated ? isfinite(p) && 0 < p < 1 && Float64(Float32(p)) == p :
    p == Float64(Float32(.4))
function check_interpolated_opt_in(allow_axillary, allow_interpolated)
    allow_interpolated isa Bool && (!allow_interpolated || allow_axillary === true) ||
        throw(ArgumentError("interpolated replay requires explicit axillary opt-in"))
end
const INTEGER_FIELDS = (:event_index, :axis_id, :gu_index_zero_based,
    :cycle_index_zero_based, :test_cursor_zero_based, :role_code, :law_code,
    :d, :trial_index)
const RESIDENCE_CONTEXT_KEYS = (string.(CONTEXT_FIELDS)..., "law_code", "n", "p", "d",
    "query_reference_age", "current_reference_age")
const SHARED_EVENT_FIELDS = Set(string.((Observations.EVENT_FIELDS...,
    :record_kind, :event_index, :axis_id, :parent_axis_id)))
const SHARED_BRANCH_FIELDS = Set(("record_kind", "event_index", "time", "axis_id",
    "parent_axis_id", "mechanism", "mechanism_group", "birth_time",
    "lateral_production_index", "whorl_slot", "whorl_size", "bearer_test_index"))
project_record(row, fields) = Dict{String,Any}(key=>value for (key,value) in row if key in fields)

function checked_row(row;allow_axillary=false,allow_interpolated=false,allow_categorical=false,allow_rauh=false)
    check_categorical_opt_in(allow_axillary,allow_interpolated,allow_categorical,allow_rauh)
    fields = allow_categorical || allow_rauh ? CATEGORICAL_TAPE_FIELDS : allow_axillary ? EXTENDED_TAPE_FIELDS : TAPE_FIELDS
    integers = allow_categorical || allow_rauh ? (INTEGER_FIELDS...,AXILLARY_FIELDS...,:categorical_old_state) :
        allow_axillary ? (INTEGER_FIELDS..., AXILLARY_FIELDS...) : INTEGER_FIELDS
    row isa NamedTuple && Set(keys(row)) == Set(fields) ||
        throw(ArgumentError("residence tape requires thirteen declared columns"))
    all(key -> getproperty(row, key) isa Integer && !(getproperty(row, key) isa Bool) &&
        typemin(Int) <= getproperty(row, key) <= typemax(Int), integers) ||
        throw(ArgumentError("invalid residence tape integer"))
    row.event_index >= 0 && row.axis_id > 0 && row.gu_index_zero_based >= -1 &&
        row.cycle_index_zero_based >= -1 && row.test_cursor_zero_based >= -1 &&
        row.role_code in (allow_rauh ? (4,5,8) : allow_categorical ? (4,5,6,7) : allow_axillary ? (4,5,6) : (4,5)) && row.trial_index == 1 ||
        throw(ArgumentError("unsupported residence tape context"))
    all(key -> getproperty(row, key) isa Real && !(getproperty(row, key) isa Bool) &&
        isfinite(getproperty(row, key)), (:time, :n, :p, :value)) ||
        throw(ArgumentError("nonfinite residence tape value"))
    row.time >= 0 && 0 <= row.value < 1 ||
        throw(ArgumentError("only negative-count p=1 residence draws are supported"))
    if row.role_code == 8
        row.law_code == 1 && row.event_index > 0 && row.n >= 0 &&
            Float64(Float32(row.n)) == row.n && floor(row.n+.5) == 1 &&
            0 < row.p < 1 && Float64(Float32(row.p)) == row.p &&
            all(key -> getproperty(row,key) == 0,AXILLARY_FIELDS) ||
            throw(ArgumentError("only reviewed one-trial Cycle135 preformation is supported"))
    elseif row.role_code == 7
        probabilities = Tuple(getproperty(row,key) for key in CATEGORICAL_FIELDS[1:3])
        all(value -> value isa Real && !(value isa Bool) && isfinite(value) &&
            Float64(Float32(value)) == value,probabilities) &&
            0 <= probabilities[1] <= 1 && 0 <= probabilities[2] <= 1 &&
            probabilities[3] == Float64(Float32(1)-Float32(probabilities[1])-Float32(probabilities[2])) &&
            row.law_code == 4 && row.n == 3 && row.p == probabilities[1] && row.d == 0 &&
            row.event_index > 0 && row.lateral_production_index == 1 &&
            row.whorl_slot == row.whorl_size == 0 ||
            throw(ArgumentError("invalid native delayed categorical row"))
        categorical_family(row.categorical_old_state)
    elseif row.role_code == 6
        row.law_code == 2 && row.n == 1 && row.d == 0 &&
            supported_axillary_probability(row.p,allow_interpolated) && row.event_index > 0 &&
            row.lateral_production_index > 0 && 1 <= row.whorl_slot <= row.whorl_size ||
            throw(ArgumentError("only delayed-type-one axillary p=Float32(.4) draws are supported"))
    else
        row.law_code == 3 && row.n < 0 && row.p == 1 &&
            (!allow_axillary || all(key -> getproperty(row,key) == 0, AXILLARY_FIELDS)) ||
            throw(ArgumentError("invalid residence law or axillary metadata"))
    end
    (allow_categorical || allow_rauh) && row.role_code != 7 &&
        !(all(key -> getproperty(row,key) == 0,CATEGORICAL_FIELDS[1:3]) && row.categorical_old_state == -1) &&
        throw(ArgumentError("noncategorical rows require empty categorical metadata"))
    return NamedTuple{fields}(Tuple(key in integers ? Int(getproperty(row, key)) :
        Float64(getproperty(row, key)) for key in fields))
end

"""Read the bounded explicit uniform contexts; only the separate Rauh lane admits512."""
function read_tape(path::AbstractString;allow_axillary=false,allow_interpolated=false,allow_categorical=false,
    allow_rauh=false,max_uniforms=256)
    check_categorical_opt_in(allow_axillary,allow_interpolated,allow_categorical,allow_rauh)
    capacity = checked_uniform_capacity(max_uniforms;allow_rauh)
    byte_capacity = capacity == 512 ? 131071 : 65535
    source = read(path, String)
    sizeof(source) <= byte_capacity && isascii(source) && !occursin('\0', source) ||
        throw(ArgumentError("residence tape must be bounded ASCII text"))
    rows = NamedTuple[]
    for line in split(source, '\n')
        line = strip(line)
        (isempty(line) || startswith(line, '#')) && continue
        columns = split(line)
        fields = allow_categorical || allow_rauh ? CATEGORICAL_TAPE_FIELDS : allow_axillary ? EXTENDED_TAPE_FIELDS : TAPE_FIELDS
        integers = allow_categorical || allow_rauh ? (INTEGER_FIELDS...,AXILLARY_FIELDS...,:categorical_old_state) :
            allow_axillary ? (INTEGER_FIELDS..., AXILLARY_FIELDS...) : INTEGER_FIELDS
        length(columns) == length(fields) || throw(ArgumentError("unexpected residence tape column count"))
        values = Tuple(key in integers ? parse(Int, columns[index]) :
            parse(Float64, columns[index]) for (index, key) in enumerate(fields))
        push!(rows,checked_row(NamedTuple{fields}(values);allow_axillary,allow_interpolated,allow_categorical,allow_rauh))
    end
    1 <= length(rows) <= capacity || throw(ArgumentError("residence tape exceeds its declared uniform capacity"))
    return rows
end

struct ReplayHalt <: Exception
    kind::String
end
Base.showerror(io::IO, error::ReplayHalt) = print(io, "residence replay stopped: ", error.kind)

# Only the first diagnostic is shared by candidate RNGs. All stream position,
# construction identity, and successful observations belong to each copy.
mutable struct AuditStop
    report::Union{Nothing,Dict{String,Any}}
end

# Validation-only extension points. Ordinary replay modes retain no observer.
observe_zero_state!(::Nothing, rng, kind::Symbol, actual) = nothing
state_boundary!(::Nothing, rng, boundary::Symbol, event_index::Int) = nothing
finalize_observer!(::Nothing, model, topology, rng, reference) = nothing
state_observer_report(::Nothing) = Dict{String,Any}()
compare_lp23_enabled(observer) = false
cycle_state_observation_enabled(rng) = rng.allow_rauh ||
    (rng.state_observer !== nothing && rng.allow_categorical)

mutable struct ResidenceTapeRNG <: Random.AbstractRNG
    rows::Vector{NamedTuple}
    residences::Vector{Dict{String,Any}}
    cursor::Int
    law_cursor::Int
    draws::Vector{NamedTuple}
    calls::Vector{Dict{String,Any}}
    context_provider::Any
    audit::AuditStop
    role_code::Int
    current_reference_age::Union{Nothing,Float64}
    query_reference_age::Union{Nothing,Float64}
    active_call::Union{Nothing,NamedTuple}
    constructing_axis::Int
    next_axis_id::Int
    axis_ordinals::Dict{Int,Int}
    live_state::Any
    matched_events::Int
    before_copy::Any
    pending_residence::Union{Nothing,Dict{String,Any}}
    allow_axillary::Bool
    allow_interpolated::Bool
    allow_categorical::Bool
    allow_rauh::Bool
    max_uniforms::Int
    reference_calls::Vector{Dict{String,Any}}
    delayed_scope::Union{Nothing,NamedTuple}
    axillary_scope::Union{Nothing,NamedTuple}
    categorical_scope::Union{Nothing,NamedTuple}
    preformation_scope::Union{Nothing,NamedTuple}
    state_observer::Any
end

function ResidenceTapeRNG(rows, residences; context_provider, before_copy=nothing,
    pending_residence=nothing, allow_axillary=false, allow_interpolated=false,
    calls=nothing,axillary_calls=nothing,allow_categorical=false,categorical_calls=nothing,
    allow_rauh=false,binomial_calls=nothing,max_uniforms=256,state_observer=nothing)
    check_categorical_opt_in(allow_axillary,allow_interpolated,allow_categorical,allow_rauh)
    capacity = checked_uniform_capacity(max_uniforms;allow_rauh)
    1 <= length(rows) <= capacity || throw(ArgumentError("residence replay exceeds its declared uniform capacity"))
    stream = allow_axillary ? checked_call_stream(calls,residences,axillary_calls;
        allow_categorical,categorical=categorical_calls,allow_rauh,binomial=binomial_calls) : residences
    !allow_axillary && (calls !== nothing || axillary_calls !== nothing) &&
        throw(ArgumentError("axillary reference requires explicit opt-in"))
    length(stream) == length(rows) ||
        throw(ArgumentError("one independent residence observation is required per uniform"))
    expected = Dict{String,Any}[Dict{String,Any}(row) for row in residences]
    reference_calls = Dict{String,Any}[Dict{String,Any}(row) for row in stream]
    for (index, row) in enumerate(reference_calls)
        all(key -> haskey(row, string(key)), TAPE_FIELDS[1:12]) &&
            all(key -> haskey(row, key), ("result", "uniform_count", "uniform_value")) &&
            (row["role_code"] == 6 || all(key -> haskey(row,key),
                ("query_reference_age", "current_reference_age"))) ||
            throw(ArgumentError("incomplete independent residence observation"))
        row["uniform_count"] == 1 && row["uniform_value"] == rows[index].value ||
            throw(ArgumentError("residence observation differs from supplied uniform"))
        for key in TAPE_FIELDS[1:12]
            row[string(key)] == getproperty(rows[index], key) ||
                throw(ArgumentError("residence observation and tape context differ"))
        end
        if allow_axillary
            for key in AXILLARY_FIELDS
                get(row,string(key),nothing) == getproperty(rows[index],key) ||
                    throw(ArgumentError("axillary observation and tape metadata differ"))
            end
        end
        if allow_categorical || allow_rauh
            for key in CATEGORICAL_FIELDS
                get(row,string(key),nothing) == getproperty(rows[index],key) ||
                    throw(ArgumentError("categorical observation and tape metadata differ"))
            end
        end
    end
    pending = if pending_residence === nothing
        nothing
    else
        pending_residence isa AbstractDict &&
            all(key -> haskey(pending_residence,key), RESIDENCE_CONTEXT_KEYS) ||
            throw(ArgumentError("incomplete pending residence observation"))
        Dict{String,Any}(pending_residence)
    end
    return ResidenceTapeRNG([checked_row(row;allow_axillary,allow_interpolated,allow_categorical,allow_rauh) for row in rows],expected,1,1,NamedTuple[],
        Dict{String,Any}[], context_provider, AuditStop(nothing), 0, nothing,
        nothing, nothing, 0, 1, Dict{Int,Int}(), nothing, 0, before_copy, pending,
        allow_axillary,allow_interpolated,allow_categorical,allow_rauh,capacity,reference_calls,nothing,nothing,nothing,nothing,state_observer)
end

function Base.copy(rng::ResidenceTapeRNG)
    rng.before_copy === nothing || rng.before_copy(rng)
    ResidenceTapeRNG(copy(rng.rows), deepcopy(rng.residences), rng.cursor,
        rng.law_cursor, copy(rng.draws), deepcopy(rng.calls), rng.context_provider,
        rng.audit, rng.role_code, rng.current_reference_age, rng.query_reference_age,
        rng.active_call, rng.constructing_axis, rng.next_axis_id,
        copy(rng.axis_ordinals), deepcopy(rng.live_state), rng.matched_events, rng.before_copy,
        deepcopy(rng.pending_residence),rng.allow_axillary,rng.allow_interpolated,rng.allow_categorical,rng.allow_rauh,rng.max_uniforms,deepcopy(rng.reference_calls),
        deepcopy(rng.delayed_scope),deepcopy(rng.axillary_scope),deepcopy(rng.categorical_scope),deepcopy(rng.preformation_scope),
        rng.state_observer === nothing ? nothing : copy(rng.state_observer))
end

expected_calls(rng) = rng.allow_axillary ? rng.reference_calls : rng.residences
residence_calls(rng) = rng.allow_axillary ? filter(row -> row["role_code"] in (4,5),rng.calls) : rng.calls
axillary_calls(rng) = filter(row -> row["role_code"] == 6,rng.calls)
categorical_calls(rng) = filter(row -> row["role_code"] == 7,rng.calls)
binomial_calls(rng) = filter(row -> row["role_code"] == 8,rng.calls)

function checked_call_stream(calls,residences,axillary;allow_categorical=false,categorical=nothing,
    allow_rauh=false,binomial=nothing)
    calls isa AbstractVector && axillary isa AbstractVector ||
        throw(ArgumentError("opt-in replay requires unified calls and axillary_calls"))
    for (index,row) in enumerate(calls)
        row isa AbstractDict && get(row,"call_index",nothing) == index ||
            throw(ArgumentError("unordered independent call stream"))
        kind = get(row,"call_kind",nothing)
        role = get(row,"role_code",nothing)
        (kind == "residence" && role in (4,5)) ||
            (!allow_rauh && kind == "axillary_bernoulli" && role == 6 &&
             get(row,"phase",nothing) == "axillary_slot" &&
             get(row,"mechanism_source_code",nothing) == 2 &&
             all(key -> haskey(row,key),("bearer_reference_age","query_reference_age","current_reference_age"))) ||
            (allow_categorical && kind == "delayed_categorical" && role == 7 &&
             get(row,"phase",nothing) == "delayed_markov" &&
             get(row,"categorical_callsite_code",nothing) == 1 &&
             get(row,"mechanism_source_code",nothing) == 0 &&
             all(key -> haskey(row,key),("probabilities","cumulative_probabilities",
                "categorical_old_state","bearer_reference_age","query_reference_age","current_reference_age",
                "branching_position_zero_based","direction","result_zero_based","semantic_result_one_based"))) ||
            (allow_rauh && kind == "preformation_binomial" && role == 8 &&
             get(row,"phase",nothing) == "cycle_preformation" &&
             get(row,"preformation_callsite_code",nothing) == 1 &&
             get(row,"rounded_n",nothing) == 1 &&
             all(key -> haskey(row,key),("query_reference_age","current_reference_age",
                "result_before_shift","trial_result","initialization_cycle_index_zero_based",
                "preformation_max_test_count"))) ||
            throw(ArgumentError("unsupported independent call kind or mechanism"))
    end
    filter(row -> row["role_code"] in (4,5),calls) == residences &&
        filter(row -> row["role_code"] == 6,calls) == axillary ||
        throw(ArgumentError("unified call stream differs from its independent partitions"))
    allow_categorical && !(categorical isa AbstractVector &&
        filter(row -> row["role_code"] == 7,calls) == categorical) &&
        throw(ArgumentError("unified call stream differs from its categorical partition"))
    !allow_categorical && categorical !== nothing &&
        throw(ArgumentError("categorical reference requires explicit opt-in"))
    allow_rauh && !(binomial isa AbstractVector && filter(row -> row["role_code"] == 8,calls) == binomial) &&
        throw(ArgumentError("unified call stream differs from its preformation partition"))
    !allow_rauh && binomial !== nothing && throw(ArgumentError("preformation reference requires explicit Rauh opt-in"))
    return calls
end

function ensure_running(rng)
    rng.audit.report === nothing || throw(ReplayHalt(rng.audit.report["stop_kind"]))
end

function stop!(rng, status, kind; path=nothing, expected=nothing, observed=nothing,
    pending_residence_checked=false)
    ensure_running(rng)
    report = Dict{String,Any}("status"=>status, "stop_kind"=>kind,
        "completed"=>false, "requested_stage_completed"=>false,
        "matched_event_prefix"=>rng.matched_events,
        "matched_residence_prefix"=>length(residence_calls(rng)),
        "matched_draw_prefix"=>length(rng.draws),
        "consumed_uniform_count"=>rng.cursor-1,
        "provided_uniform_count"=>length(rng.rows),
        "pending_residence_context_checked"=>pending_residence_checked,
        "residences"=>deepcopy(residence_calls(rng)),
        "draws"=>[Dict{String,Any}(string(key)=>value for (key,value) in pairs(row)) for row in rng.draws],
        "stream_scope"=>"candidate_attempt_at_stop")
    if rng.allow_axillary
        report["matched_axillary_prefix"] = length(axillary_calls(rng))
        report["matched_call_prefix"] = length(rng.calls)
        report["axillary_calls"] = deepcopy(axillary_calls(rng))
        report["calls"] = deepcopy(rng.calls)
    end
    if rng.allow_categorical
        report["matched_categorical_prefix"] = length(categorical_calls(rng))
        report["categorical_calls"] = deepcopy(categorical_calls(rng))
        report["uncompared_cpp_categorical_fields"] = ["categorical_old_state","semantic_source_state"]
        report["categorical_state_contract"] = "actual_previous_semantic_family_and_result_one_based;native_aliases_retained_only_in_cpp_reference"
    end
    if rng.allow_rauh
        report["matched_binomial_prefix"] = length(binomial_calls(rng))
        report["binomial_calls"] = deepcopy(binomial_calls(rng))
        report["preformation_context_contract"] = "GU_index_at_initialize_cycle;test_cursor_before_prepare_cycle;cycle_index_is_the_actual_initialization_target_argument"
    end
    if rng.max_uniforms == 512
        report["uniform_capacity"] = 512
        report["event_capacity"] = 512
    end
    if path !== nothing
        report["first_mismatch"] = Dict("path"=>path, "expected"=>expected, "observed"=>observed)
    end
    merge!(report,state_observer_report(rng.state_observer))
    rng.audit.report = report
    throw(ReplayHalt(kind))
end

diverge!(rng, kind, path, wanted, actual) =
    stop!(rng, "first_divergence", kind; path, expected=wanted, observed=actual)
unsupported!(rng, description) = stop!(rng, "unsupported_call", "unsupported_random_request";
    path="random_request",expected=rng.allow_rauh ?
        "negative-count p=1 residence or reviewed Cycle135 one-trial preformation only" : rng.allow_categorical ?
        "reviewed residences, delayed LP1 axillary draws, or source-order delayed Markov categorical only" : rng.allow_interpolated ?
        "negative-count p=1 residence or delayed-type-one axillary finite active Float32 probability only" : rng.allow_axillary ?
        "negative-count p=1 residence or delayed-type-one axillary Float32(.4) only" :
        "negative-count p=1 residence only", observed=description)

function first_difference(actual, expected, path)
    if expected isa AbstractDict
        actual isa AbstractDict || return (path, expected, actual)
        for key in sort!(collect(keys(expected)))
            key in ("unavailable_fields", "not_applicable_fields") && continue
            haskey(actual, key) || return ("$path.$key", expected[key], "<unavailable>")
            difference = first_difference(actual[key], expected[key], "$path.$key")
            difference === nothing || return difference
        end
    elseif expected isa AbstractVector
        actual isa AbstractVector && length(actual) == length(expected) ||
            return ("$path.length", length(expected), actual isa AbstractVector ? length(actual) : "<unavailable>")
        for index in eachindex(expected)
            difference = first_difference(actual[index], expected[index], "$path[$index]")
            difference === nothing || return difference
        end
    elseif expected isa Bool || actual isa Bool
        (expected isa Bool && actual isa Bool && expected == actual) || return (path, expected, actual)
    elseif !isequal(actual, expected)
        return (path, expected, actual)
    end
    return nothing
end

function AMAPSim._vigor_residence(rng::ResidenceTapeRNG, differentiation, age; policy)
    ensure_running(rng)
    previous = rng.query_reference_age
    rng.query_reference_age = Float64(age)
    try
        return invoke(AMAPSim._vigor_residence, Tuple{Any,Any,Any}, rng, differentiation, age; policy)
    finally
        rng.query_reference_age = previous
    end
end

function AMAPSim.initial_vigor_state(rng::ResidenceTapeRNG,
    differentiation::AMAPSim.ParameterGroup, age::Real;
    policy::AMAPSim.AbstractSamplingPolicy=AMAPSim.StandardSampling())
    previous = (rng.role_code, rng.current_reference_age)
    rng.role_code, rng.current_reference_age = 4, Float64(age-1)
    try
        return invoke(AMAPSim.initial_vigor_state,
            Tuple{Random.AbstractRNG,AMAPSim.ParameterGroup,Real}, rng, differentiation, age; policy)
    finally
        rng.role_code, rng.current_reference_age = previous
    end
end

function AMAPSim.advance_vigor(rng::ResidenceTapeRNG,
    differentiation::AMAPSim.ParameterGroup, state::AMAPSim.VigorState;
    policy::AMAPSim.AbstractSamplingPolicy=AMAPSim.StandardSampling())
    previous = (rng.role_code, rng.current_reference_age)
    rng.role_code, rng.current_reference_age = 5, Float64(state.next_reference_age)
    try
        return invoke(AMAPSim.advance_vigor,
            Tuple{Random.AbstractRNG,AMAPSim.ParameterGroup,AMAPSim.VigorState},
            rng, differentiation, state; policy)
    finally
        rng.role_code, rng.current_reference_age = previous
    end
end

function AMAPSim._prepare_cycle!(state,rng::ResidenceTapeRNG,parameters)
    cycle_state_observation_enabled(rng) || return invoke(AMAPSim._prepare_cycle!,Tuple{Any,Any,Any},state,rng,parameters)
    previous = rng.preformation_scope
    # Preserve the pre-prepare test cursor. The GU index must instead be
    # observed at initialize_cycle: native createGu() has already attached
    # the new GU when CycleAMAP::init calls the preformation sampler.
    rng.preformation_scope = (;parameters,state,inside_initialize=false,
        gu_index_zero_based=max(0,state.growth_unit_index-1),
        cycle_index_zero_based=max(0,state.cycle_index-1),
        test_cursor_zero_based=state.test_index_within_growth_unit-1,
        growth_unit_test_count_before=iszero(state.growth_unit_node_id) ? 0 : state.test_index_within_growth_unit)
    try
        return invoke(AMAPSim._prepare_cycle!,Tuple{Any,Any,Any},state,rng,parameters)
    finally
        rng.preformation_scope = previous
    end
end

function AMAPSim.initialize_cycle(rng::ResidenceTapeRNG,growth::AMAPSim.ParameterGroup,
    reference_age::Real,cycle_index::Integer,maximum_test_count::Integer;
    completed_test_count::Integer=0,policy::AMAPSim.AbstractSamplingPolicy=AMAPSim.StandardSampling())
    original = Tuple{Random.AbstractRNG,AMAPSim.ParameterGroup,Real,Integer,Integer}
    cycle_state_observation_enabled(rng) || return invoke(AMAPSim.initialize_cycle,original,rng,growth,
        reference_age,cycle_index,maximum_test_count;completed_test_count,policy)
    scope = rng.preformation_scope
    scope !== nothing && growth === scope.parameters.axis.growth &&
        reference_age == scope.state.vigor.reference_age && cycle_index == scope.state.cycle_index &&
        maximum_test_count == scope.state.growth_unit_test_count ||
        unsupported!(rng,"cycle preformation outside the actual reviewed preparation kernel")
    available = cycle_index > 1 ? maximum_test_count-completed_test_count : maximum_test_count
    previous = scope
    rng.preformation_scope = merge(scope,(;inside_initialize=true,
        gu_index_zero_based=scope.state.growth_unit_index-1,
        growth,initialization_cycle_index=Int(cycle_index),
        query_reference_age=Float64(reference_age),current_reference_age=Float64(scope.state.vigor.reference_age),
        initialization_cycle_index_zero_based=Int(cycle_index)-1,preformation_max_test_count=Int(available)))
    try
        return invoke(AMAPSim.initialize_cycle,original,rng,growth,
            reference_age,cycle_index,maximum_test_count;completed_test_count,policy)
    finally
        rng.preformation_scope = previous
    end
end

function AMAPSim.sample_shifted_count(rng::ResidenceTapeRNG,n::Real,p::Real,shift::Real;
    policy::AMAPSim.AbstractSamplingPolicy=AMAPSim.StandardSampling())
    original = Tuple{Random.AbstractRNG,Real,Real,Real}
    scope = rng.preformation_scope
    if !cycle_state_observation_enabled(rng) || scope === nothing || !scope.inside_initialize
        return invoke(AMAPSim.sample_shifted_count,original,rng,n,p,shift;policy)
    end
    ensure_running(rng)
    isfinite(n) && isfinite(shift) || throw(ArgumentError("nonfinite preformation count or shift"))
    probability = AMAPSim._validate_probability(p)
    typemin(Int) <= shift <= typemax(Int) || throw(ArgumentError("preformation shift does not fit in Int"))
    n >= 0 || unsupported!(rng,"negative preformation is outside the reviewed Cycle135 lane")
    n <= typemax(Int)-.5 || throw(ArgumentError("preformation trial count is too large"))
    rounded_n = floor(Int,n+.5)
    native_n,native_p = Float64(Float32(n)),Float64(Float32(p))
    if 0 < probability < 1 && isfinite(native_n) && floor(native_n+.5) != rounded_n
        unsupported!(rng,"actual and native preformation trial rounding disagree")
    end
    if rounded_n == 0 || probability == 0 || probability == 1
        before = rng.cursor
        result = invoke(AMAPSim.sample_shifted_count,original,rng,n,p,shift;policy)
        observe_zero_state!(rng.state_observer,rng,:binomial,
            (;scope,n,p,shift,result,uniform_count=rng.cursor-before,policy))
        return result
    end
    rng.allow_rauh || unsupported!(rng,"stochastic Cycle135 preformation is outside zero-draw categorical observation")
    policy isa AMAPSim.StandardSampling && isfinite(native_n) && rounded_n == 1 &&
        floor(native_n+.5) == 1 && 0 < native_p < 1 ||
        unsupported!(rng,"unreviewed Cycle135 trial count, probability endpoint, or policy")
    rng.active_call === nothing || unsupported!(rng,"nested preformation call")
    integer_shift = trunc(Int,shift)
    previous_role = rng.role_code
    rng.role_code = 8
    context = try
        rng.context_provider(rng)
    finally
        rng.role_code = previous_role
    end
    context isa NamedTuple && Set(keys(context)) == Set(CONTEXT_FIELDS) ||
        throw(ArgumentError("preformation observer requires actual runtime context"))
    actual = Dict{String,Any}(string(key)=>value for (key,value) in pairs(context))
    merge!(actual,Dict("call_index"=>rng.law_cursor,"call_kind"=>"preformation_binomial",
        "phase"=>"cycle_preformation","preformation_callsite_code"=>1,"law_code"=>1,
        "n"=>native_n,"p"=>native_p,"d"=>integer_shift,"trial_index"=>1,"rounded_n"=>1,
        "query_reference_age"=>scope.query_reference_age,"current_reference_age"=>scope.current_reference_age,
        "initialization_cycle_index_zero_based"=>scope.initialization_cycle_index_zero_based,
        "preformation_max_test_count"=>scope.preformation_max_test_count,
        (string(key)=>0 for key in AXILLARY_FIELDS)...))
    stream = expected_calls(rng)
    rng.law_cursor <= length(stream) || stop!(rng,"reference_boundary_reached","cpp_preformation_reference_exhausted")
    wanted = stream[rng.law_cursor]
    for key in (string.(CONTEXT_FIELDS)...,"call_index","call_kind","phase","preformation_callsite_code",
        "law_code","n","p","d","trial_index","rounded_n",string.(AXILLARY_FIELDS)...,
        "query_reference_age","current_reference_age","initialization_cycle_index_zero_based","preformation_max_test_count")
        haskey(wanted,key) && actual[key] == wanted[key] || diverge!(rng,
            "preformation_context_divergence","calls[$(rng.law_cursor)].$key",get(wanted,key,"<unavailable>"),actual[key])
    end
    before = rng.cursor
    rng.active_call = merge(context,(;law_code=1,n=native_n,p=native_p,d=integer_shift,
        trial_index=1,lateral_production_index=0,whorl_slot=0,whorl_size=0))
    rng.preformation_scope = merge(scope,(;actual_probability=Float64(p)))
    result = try
        invoke(AMAPSim.sample_shifted_count,original,rng,n,p,shift;policy)
    finally
        rng.active_call = nothing
        rng.preformation_scope = scope
    end
    trial_result = result-integer_shift
    merge!(actual,Dict("result"=>result,"result_before_shift"=>trial_result,"trial_result"=>trial_result,
        "uniform_count"=>rng.cursor-before,"uniform_value"=>rng.rows[before].value))
    for key in ("result","result_before_shift","trial_result","uniform_count","uniform_value")
        actual[key] == wanted[key] || diverge!(rng,"preformation_result_divergence",
            "calls[$(rng.law_cursor)].$key",wanted[key],actual[key])
    end
    push!(rng.calls,actual)
    rng.law_cursor += 1
    return result
end

function AMAPSim._sample_legacy_shifted_count(rng::ResidenceTapeRNG, n, p, d; policy)
    ensure_running(rng)
    rng.query_reference_age !== nothing && rng.current_reference_age !== nothing &&
        rng.role_code in (4, 5) && policy isa AMAPSim.StandardSampling && n < 0 && p == 1 ||
        unsupported!(rng, "unreviewed residence context or law: n=$n,p=$p,d=$d")
    rng.active_call === nothing || unsupported!(rng, "nested residence call")
    context = rng.context_provider(rng)
    context isa NamedTuple && Set(keys(context)) == Set(CONTEXT_FIELDS) ||
        throw(ArgumentError("residence observer requires actual runtime context"))
    actual = Dict{String,Any}(string(key)=>getproperty(context, key) for key in CONTEXT_FIELDS)
    merge!(actual, Dict("law_code"=>3, "n"=>n, "p"=>Float64(Float32(p)), "d"=>d,
        "trial_index"=>1, "query_reference_age"=>rng.query_reference_age,
        "current_reference_age"=>rng.current_reference_age))
    if rng.allow_axillary
        merge!(actual, Dict("call_kind"=>"residence", "call_index"=>rng.law_cursor,
            (string(key)=>0 for key in AXILLARY_FIELDS)...))
    end
    stream = expected_calls(rng)
    if rng.law_cursor > length(stream)
        pending = rng.pending_residence
        pending === nothing && stop!(rng,
            "reference_boundary_reached", "cpp_residence_reference_exhausted")
        for key in RESIDENCE_CONTEXT_KEYS
            actual[key] == pending[key] || diverge!(rng,
                "residence_context_divergence", "pending_residence.$key", pending[key], actual[key])
        end
        # This call's source context was captured, but its uniform/result was
        # not. Stop before invoking the sampler, without inventing that draw.
        stop!(rng, "reference_prefix_matched", "cpp_residence_reference_exhausted";
            pending_residence_checked=true)
    end
    wanted = stream[rng.law_cursor]
    call_path = rng.allow_axillary ? "calls[$(rng.law_cursor)]" : "residences[$(rng.law_cursor)]"
    for key in (string.(CONTEXT_FIELDS)..., "law_code", "n", "p", "d", "trial_index",
                "query_reference_age", "current_reference_age")
        haskey(wanted, key) && actual[key] == wanted[key] || diverge!(rng,
            "residence_context_divergence", "$call_path.$key", get(wanted,key,"<unavailable>"), actual[key])
    end
    before = rng.cursor
    active = (; context..., law_code=3, n=Float64(n), p=Float64(p), d,
        trial_index=1, query_reference_age=rng.query_reference_age,
        current_reference_age=rng.current_reference_age)
    rng.active_call = rng.allow_axillary ? merge(active,
        (; lateral_production_index=0,whorl_slot=0,whorl_size=0)) : active
    result = try
        invoke(AMAPSim._sample_legacy_shifted_count, Tuple{Any,Any,Any,Any}, rng, n, p, d; policy)
    finally
        rng.active_call = nothing
    end
    actual["result"], actual["uniform_count"] = result, rng.cursor-before
    actual["uniform_value"] = rng.rows[before].value
    for key in ("uniform_count", "result", "uniform_value")
        actual[key] == wanted[key] || diverge!(rng, "residence_result_divergence",
            "$call_path.$key", wanted[key], actual[key])
    end
    push!(rng.calls, actual)
    rng.law_cursor += 1
    return result
end

function Random.rand(rng::ResidenceTapeRNG)
    ensure_running(rng)
    rng.active_call === nothing && unsupported!(rng, "raw uniform outside residence")
    state_boundary!(rng.state_observer,rng,:uniform,Int(rng.active_call.event_index))
    rng.cursor == rng.law_cursor || unsupported!(rng, "extra uniform in residence")
    rng.cursor <= length(rng.rows) || unsupported!(rng, "uniform tape exhausted")
    expected = rng.rows[rng.cursor]
    fields = rng.allow_axillary ? (TAPE_FIELDS[1:12]...,AXILLARY_FIELDS...) : TAPE_FIELDS[1:12]
    for key in fields
        actual = getproperty(rng.active_call, key)
        actual == getproperty(expected, key) || diverge!(rng, "uniform_context_divergence",
            "uniforms[$(rng.cursor)].$key", getproperty(expected,key), actual)
    end
    if rng.allow_categorical && rng.active_call.role_code == 7
        for key in CATEGORICAL_FIELDS[1:3]
            actual = getproperty(rng.active_call,key)
            actual == getproperty(expected,key) || diverge!(rng,"uniform_context_divergence",
                "uniforms[$(rng.cursor)].$key",getproperty(expected,key),actual)
        end
        actual = rng.active_call.categorical_previous_family
        wanted = categorical_family(expected.categorical_old_state)
        actual == wanted || diverge!(rng,"uniform_context_divergence",
            "uniforms[$(rng.cursor)].categorical_previous_family",wanted,actual)
    end
    draw = merge(rng.active_call, (; value=expected.value))
    if rng.allow_axillary && rng.active_call.role_code in (6,8)
        draw = merge(draw,(; result=Float32(expected.value) < Float32(rng.active_call.p)))
    end
    push!(rng.draws, draw)
    rng.cursor += 1
    return expected.value
end
Random.rand(rng::ResidenceTapeRNG, ::Type{T}) where {T} = unsupported!(rng, "raw $T")
Random.rand(rng::ResidenceTapeRNG, ::Random.Sampler) = unsupported!(rng, "raw sampler")
Random.rand(rng::ResidenceTapeRNG, d::Distributions.Sampleable) = unsupported!(rng, string(typeof(d)))
for law in (Distributions.NegativeBinomial,Distributions.Geometric)
    @eval Random.rand(rng::ResidenceTapeRNG, d::$law) = unsupported!(rng, string(typeof(d)))
end

function Random.rand(rng::ResidenceTapeRNG,distribution::Distributions.Binomial)
    ensure_running(rng)
    scope = rng.preformation_scope
    rng.allow_rauh && scope !== nothing && scope.inside_initialize &&
        rng.active_call !== nothing && rng.active_call.role_code == 8 ||
        unsupported!(rng,string(typeof(distribution)))
    n,p = Distributions.params(distribution)
    n == 1 && Float64(p) == scope.actual_probability &&
        Float64(Float32(p)) == rng.active_call.p ||
        unsupported!(rng,"preformation distribution differs from the actual reviewed kernel arguments")
    value = Random.rand(rng)
    return Int(Float32(value) < Float32(p))
end

function native_categorical_index(rng,cumulative,value)
    limit = Float32(value)
    index = findfirst(threshold -> threshold > limit,cumulative)
    index === nothing && unsupported!(rng,"native categorical CDF does not cover the Float32 uniform")
    return index-1
end
function categorical_semantic_index(family,native_index)
    mapping = family == 2 ? (2,1,3) : family == 3 ? (3,1,2) : (1,2,3)
    return mapping[native_index+1]
end
function Random.rand(rng::ResidenceTapeRNG,distribution::Distributions.Categorical)
    ensure_running(rng)
    scope = rng.categorical_scope
    rng.allow_categorical && scope !== nothing && rng.active_call !== nothing &&
        rng.active_call.role_code == 7 || unsupported!(rng,string(typeof(distribution)))
    normalized = scope.canonical_probabilities ./ sum(scope.canonical_probabilities)
    collect(only(Distributions.params(distribution))) == normalized ||
        unsupported!(rng,"categorical normalization changed outside the reviewed source site")
    rng.cursor <= length(rng.rows) || unsupported!(rng,"uniform tape exhausted")
    # A missing crossing is undefined in the C++ array scan. Reject that
    # domain before consuming the prescribed U, without choosing a fallback.
    native_index = native_categorical_index(rng,scope.cumulative_probabilities,rng.rows[rng.cursor].value)
    value = Random.rand(rng)
    return categorical_semantic_index(scope.previous_family,native_index)
end

function Random.rand(rng::ResidenceTapeRNG, distribution::Distributions.Bernoulli)
    ensure_running(rng)
    rng.allow_axillary && rng.axillary_scope !== nothing && rng.active_call !== nothing &&
        rng.active_call.role_code == 6 || unsupported!(rng,string(typeof(distribution)))
    p = only(Distributions.params(distribution))
    Float64(Float32(p)) == rng.active_call.p || unsupported!(rng,"axillary probability changed")
    value = Random.rand(rng)
    return Int(Float32(value) < Float32(p))
end

# The original loop still chooses every slot and invokes the original public
# sampler. This observer counts those actual calls, including deterministic
# endpoints; callbacks temporarily leave the axillary scope during child setup.
function captured_field(rng, callback, name)
    hasfield(typeof(callback),name) || unsupported!(rng,"reviewed delayed callback lacks $name")
    value = getfield(callback,name)
    if typeof(value) === Core.Box
        isdefined(value,:contents) || unsupported!(rng,"uninitialized delayed callback $name")
        value = getfield(value,:contents)
    end
    return value
end

function AMAPSim._foreach_emitted_axillary_slot!(emit, rng::ResidenceTapeRNG, lateral, age)
    rng.allow_axillary || return invoke(AMAPSim._foreach_emitted_axillary_slot!,
        Tuple{Any,Any,Any,Any},emit,rng,lateral,age)
    probability = AMAPSim._validate_probability(AMAPSim.valueat(
        lateral.global_parameters.axillary_probability,age))
    # Deterministic slots need neither a random context nor a new permission.
    # In particular, earlier immediate p=1 organs retain their original path.
    (probability == 0 || probability == 1) && return invoke(
        AMAPSim._foreach_emitted_axillary_slot!,Tuple{Any,Any,Any,Any},emit,rng,lateral,age)
    scope = rng.delayed_scope
    scope === nothing && unsupported!(rng,"axillary loop outside reviewed delayed planning")
    scope.lateral_index == 1 && length(scope.parameters.lateral_productions) >= 1 &&
        scope.parameters.lateral_productions[1] === lateral &&
        lateral.branching_models[1] == AMAPSim.MarkovModel ||
        unsupported!(rng,"unreviewed actual lateral production or delayed kernel")
    bearer = captured_field(rng,emit,:phytomer)
    bearer isa MTG.Node && MTG.symbol(bearer) == :Phytomer ||
        unsupported!(rng,"delayed callback does not carry an actual phytomer")
    captured_field(rng,emit,:previous_state) === AMAPSim.DelayedType1 ||
        unsupported!(rng,"delayed callback is not RETARDE1")
    ancestor_axis(bearer) === scope.axis || unsupported!(rng,"delayed bearer belongs to another axis")
    growth_unit = AMAPSim._ancestor_with_symbol(bearer,:GrowthUnit)
    cycle = AMAPSim._ancestor_with_symbol(bearer,:GrowthCycle)
    growth_unit !== nothing && cycle !== nothing && growth_unit === scope.growth_unit ||
        unsupported!(rng,"delayed bearer differs from its scanned growth unit")
    raw_age = growth_unit[:PhysiologicalAge]
    raw_age isa Real && !(raw_age isa Bool) && isfinite(raw_age) && isinteger(raw_age) &&
        raw_age-1 == age || unsupported!(rng,"delayed bearer requires its actual integral physiological age")
    indices = (growth_unit[:GrowthUnitIndex],cycle[:CycleIndex],bearer[:LegacyGrowthUnitTestIndex])
    all(index -> index isa Integer && !(index isa Bool) && index > 0,indices) ||
        unsupported!(rng,"delayed bearer lacks positive native legacy indices")
    size = AMAPSim._truncate_parameter_integer(AMAPSim.valueat(
        lateral.global_parameters.axillary_count,age),"axillary slot count")
    previous = rng.axillary_scope
    rng.axillary_scope = (; lateral_production_index=1,whorl_slot=0,whorl_size=size,
        bearer_reference_age=Float64(raw_age)-1,query_reference_age=Float64(raw_age)-1,
        current_reference_age=Float64(scope.state.vigor.reference_age),
        gu_index_zero_based=Int(indices[1])-1,cycle_index_zero_based=Int(indices[2])-1,
        test_cursor_zero_based=Int(indices[3])-1)
    wrapped_emit = (slot,count) -> begin
        saved = rng.axillary_scope
        rng.axillary_scope = nothing
        try
            emit(slot,count)
        finally
            rng.axillary_scope = saved
        end
    end
    try
        return invoke(AMAPSim._foreach_emitted_axillary_slot!,
            Tuple{Any,Any,Any,Any},wrapped_emit,rng,lateral,age)
    finally
        rng.axillary_scope = previous
    end
end

function delayed_source_row(branching,age,position,previous_state)
    family,first_name,second_name = if previous_state === nothing
        (255,:delayed_initial_state_0_probability,:delayed_initial_state_1_probability)
    elseif previous_state === AMAPSim.DelayedUnbranched
        (0,:delayed_state_0_stay_probability,:delayed_state_0_to_1_probability)
    elseif previous_state === AMAPSim.DelayedType1
        (2,:delayed_state_1_stay_probability,:delayed_state_1_to_0_probability)
    elseif previous_state === AMAPSim.DelayedType2
        (3,:delayed_state_2_stay_probability,:delayed_state_2_to_0_probability)
    else
        throw(ArgumentError("unknown actual delayed Markov state"))
    end
    first = AMAPSim._validate_probability(AMAPSim.valueat(getproperty(branching,first_name),age,position))
    second = AMAPSim._validate_probability(AMAPSim.valueat(getproperty(branching,second_name),age,position))
    native_first,native_second = Float32(first),Float32(second)
    probabilities = Float64.((native_first,native_second,Float32(1)-native_first-native_second))
    source_canonical = AMAPSim._delayed_probability_triplet(first,second)
    order = family == 2 ? (2,1,3) : family == 3 ? (2,3,1) : (1,2,3)
    canonical = [source_canonical[index] for index in order]
    return (;previous_family=family,probabilities=collect(probabilities),
        cumulative_probabilities=collect(categorical_cdf(probabilities)),canonical_probabilities=collect(canonical))
end

# The original planner supplies the actual zone/age/position/state. Its own
# position helpers identify one real bearer; ambiguity is an unsupported scope.
function state_observer_lateral_owner(rng,branching)
    rng.state_observer !== nothing && (rng.allow_rauh || rng.allow_categorical) && rng.allow_axillary ||
        unsupported!(rng,"lateral ownership observation requires explicit state replay")
    scope = rng.delayed_scope
    scope !== nothing || unsupported!(rng,"categorical call outside actual delayed planning")
    owners = findall(lateral -> any(zone -> zone.branching === branching,lateral.zones),
        scope.parameters.lateral_productions)
    length(owners) == 1 || unsupported!(rng,"categorical group has no unique actual lateral production")
    owner = only(owners)
    scope.lateral_index === nothing || scope.lateral_index == owner ||
        unsupported!(rng,"categorical group differs from its actual lateral scan")
    return owner
end

function delayed_categorical_bearer(rng,branching,age,position)
    scope = rng.delayed_scope
    scope !== nothing || unsupported!(rng,"categorical call outside reviewed delayed LP1 planning")
    lateral_index = scope.lateral_index
    if lateral_index === nothing && rng.state_observer !== nothing &&
        (rng.allow_rauh || rng.allow_categorical) && rng.allow_axillary
        # The ordinary Rauh planner scans all LPs in one call. Recover this
        # actual group's unique owner by identity, never from the reference.
        lateral_index = state_observer_lateral_owner(rng,branching)
    end
    (lateral_index == 1 || (compare_lp23_enabled(rng.state_observer) && (rng.allow_rauh || rng.allow_categorical) &&
        rng.allow_axillary && lateral_index in (2,3))) &&
        !isempty(scope.parameters.lateral_productions) ||
        unsupported!(rng,"categorical call outside reviewed delayed LP1 planning")
    lateral = scope.parameters.lateral_productions[lateral_index]
    lateral.branching_models[1] == AMAPSim.MarkovModel ||
        unsupported!(rng,"categorical call outside delayed Markov planning")
    zones = filter(zone -> zone.branching === branching,lateral.zones)
    length(zones) == 1 || unsupported!(rng,"categorical branching group has no unique actual zone")
    zone = only(zones)
    direction = AMAPSim._truncate_parameter_integer(AMAPSim.valueat(
        lateral.global_parameters.delayed_branch_counting_direction,age),"delayed categorical scan direction")
    candidates = MTG.Node[]
    for node in MTG.traverse(scope.growth_unit,identity)
        MTG.symbol(node) == :Phytomer && ancestor_axis(node) === scope.axis || continue
        zone_node = AMAPSim._ancestor_with_symbol(node,:Zone)
        zone_node === nothing && continue
        zone_index = zone_node[:ZoneIndex]
        zone_index isa Integer && 1 <= zone_index <= length(lateral.zones) &&
            lateral.zones[zone_index] === zone || continue
        counting_unit = AMAPSim._delayed_markov_scan_counting_unit(node,scope.state,
            scope.parameters,lateral,zone,age)
        actual_position = AMAPSim._branching_position_for_phytomer(node,scope.state,
            scope.parameters,age,direction;counting_unit_override=counting_unit)
        actual_position == position && push!(candidates,node)
    end
    length(candidates) == 1 || unsupported!(rng,"categorical position has no unique actual bearer")
    bearer = only(candidates)
    growth_unit = AMAPSim._ancestor_with_symbol(bearer,:GrowthUnit)
    cycle = AMAPSim._ancestor_with_symbol(bearer,:GrowthCycle)
    growth_unit === scope.growth_unit && cycle !== nothing ||
        unsupported!(rng,"categorical bearer lacks its actual growth unit and cycle")
    raw_age = growth_unit[:PhysiologicalAge]
    raw_age isa Real && !(raw_age isa Bool) && isfinite(raw_age) && isinteger(raw_age) &&
        raw_age-1 == age || unsupported!(rng,"categorical query differs from integral actual bearer age")
    indices = (growth_unit[:GrowthUnitIndex],cycle[:CycleIndex],bearer[:LegacyGrowthUnitTestIndex])
    all(index -> index isa Integer && !(index isa Bool) && index > 0,indices) ||
        unsupported!(rng,"categorical bearer lacks native positive indices")
    zone_node = AMAPSim._ancestor_with_symbol(bearer,:Zone)
    return (;gu_index_zero_based=Int(indices[1])-1,cycle_index_zero_based=Int(indices[2])-1,
        test_cursor_zero_based=Int(indices[3])-1,bearer_reference_age=Float64(raw_age)-1,
        query_reference_age=Float64(age),current_reference_age=Float64(scope.state.vigor.reference_age),
        lateral_production_index=Int(lateral_index),whorl_slot=0,whorl_size=0,direction,
        branching_position_zero_based=Float64(position),
        zone_index_zero_based=Int(zone_node[:ZoneIndex])-1,
        growth_unit_test_count=growth_unit[:DevelopmentSiteCount])
end

function AMAPSim.sample_delayed_markov_state(rng::ResidenceTapeRNG,
    branching::AMAPSim.ParameterGroup,age::Real,position::Real,
    previous_state::Union{Nothing,AMAPSim.DelayedBranchState}=nothing;
    policy::AMAPSim.AbstractSamplingPolicy=AMAPSim.StandardSampling())
    original = Tuple{Random.AbstractRNG,AMAPSim.ParameterGroup,Real,Real,Union{Nothing,AMAPSim.DelayedBranchState}}
    if rng.state_observer !== nothing
        row = delayed_source_row(branching,age,position,previous_state)
        if count(>(0),row.canonical_probabilities) == 1
            owner = state_observer_lateral_owner(rng,branching)
            if owner != 1 && !compare_lp23_enabled(rng.state_observer)
                policy isa AMAPSim.StandardSampling || unsupported!(rng,"unreviewed deterministic lateral policy")
                before = rng.cursor
                result = invoke(AMAPSim.sample_delayed_markov_state,
                    original,rng,branching,age,position,previous_state;policy)
                rng.cursor == before || diverge!(rng,"rng_consumption_divergence",
                    "uncompared_zero_draws.uniform_count",0,rng.cursor-before)
                observe_zero_state!(rng.state_observer,rng,:uncompared_categorical,
                    (;owner,result,uniform_count=rng.cursor-before,policy))
                return result
            end
            bearer = delayed_categorical_bearer(rng,branching,age,position)
            previous = rng.categorical_scope
            rng.categorical_scope = merge(row,bearer)
            before = rng.cursor
            try
                result = invoke(AMAPSim.sample_delayed_markov_state,
                    original,rng,branching,age,position,previous_state;policy)
                observe_zero_state!(rng.state_observer,rng,:categorical,
                    (;scope=rng.categorical_scope,branching,result,uniform_count=rng.cursor-before,policy))
                return result
            finally
                rng.categorical_scope = previous
            end
        end
    end
    rng.allow_categorical || return invoke(AMAPSim.sample_delayed_markov_state,
        original,rng,branching,age,position,previous_state;policy)
    row = delayed_source_row(branching,age,position,previous_state)
    # Preserve original deterministic shortcuts without inventing stream rows.
    count(>(0),row.canonical_probabilities) == 1 && return invoke(
        AMAPSim.sample_delayed_markov_state,original,rng,branching,age,position,previous_state;policy)
    policy isa AMAPSim.StandardSampling || unsupported!(rng,"unreviewed categorical sampling policy")
    bearer = delayed_categorical_bearer(rng,branching,age,position)
    previous = rng.categorical_scope
    rng.categorical_scope = merge(row,bearer)
    try
        return invoke(AMAPSim.sample_delayed_markov_state,
            original,rng,branching,age,position,previous_state;policy)
    finally
        rng.categorical_scope = previous
    end
end

function AMAPSim.sample_categorical(rng::ResidenceTapeRNG,weights::AbstractVector{<:Real};
    policy::AMAPSim.AbstractSamplingPolicy=AMAPSim.StandardSampling())
    rng.allow_categorical || return AMAPSim.sample_categorical(rng,policy,weights)
    ensure_running(rng)
    count(>(0),weights) == 1 && return AMAPSim.sample_categorical(rng,policy,weights)
    scope = rng.categorical_scope
    scope !== nothing && policy isa AMAPSim.StandardSampling && rng.active_call === nothing ||
        unsupported!(rng,"categorical call outside the reviewed delayed Markov source site")
    collect(weights) == scope.canonical_probabilities ||
        unsupported!(rng,"actual canonical categorical probabilities differ from the original production kernel")
    cumulative = scope.cumulative_probabilities
    (cumulative[1] == 1 || (cumulative[1] == 0 && cumulative[2] == 1) ||
        (cumulative[1] == cumulative[2] == 0 && cumulative[3] == 1)) &&
        unsupported!(rng,"native categorical shortcut differs from the production draw path")
    context = rng.context_provider(rng)
    context isa NamedTuple && Set(keys(context)) == Set(CONTEXT_FIELDS) ||
        throw(ArgumentError("categorical observer requires actual runtime context"))
    actual = Dict{String,Any}(string(key)=>value for (key,value) in pairs(context))
    merge!(actual,Dict("call_index"=>rng.law_cursor,"call_kind"=>"delayed_categorical",
        "phase"=>"delayed_markov","categorical_callsite_code"=>1,"mechanism_source_code"=>0,
        "law_code"=>4,"n"=>3,"p"=>scope.probabilities[1],"d"=>0,"trial_index"=>1,
        "probabilities"=>scope.probabilities,"cumulative_probabilities"=>cumulative,
        "categorical_previous_family"=>scope.previous_family,
        (string(key)=>getproperty(scope,key) for key in (AXILLARY_FIELDS...,
            :bearer_reference_age,:query_reference_age,:current_reference_age,
            :branching_position_zero_based,:direction))...,
        (string(CATEGORICAL_FIELDS[index])=>scope.probabilities[index] for index in 1:3)...))
    stream = expected_calls(rng)
    rng.law_cursor <= length(stream) || stop!(rng,"reference_boundary_reached","cpp_categorical_reference_exhausted")
    wanted = stream[rng.law_cursor]
    for key in (string.(CONTEXT_FIELDS)...,"call_kind","call_index","phase",
        "categorical_callsite_code","mechanism_source_code","law_code","n","p","d","trial_index",
        string.(AXILLARY_FIELDS)...,"bearer_reference_age","query_reference_age","current_reference_age",
        "branching_position_zero_based","direction","probabilities","cumulative_probabilities")
        haskey(wanted,key) && actual[key] == wanted[key] || diverge!(rng,
            "categorical_context_divergence","calls[$(rng.law_cursor)].$key",get(wanted,key,"<unavailable>"),actual[key])
    end
    family = categorical_family(get(wanted,"categorical_old_state",-1))
    family == scope.previous_family || diverge!(rng,"categorical_context_divergence",
        "calls[$(rng.law_cursor)].categorical_previous_family",family,scope.previous_family)
    before = rng.cursor
    rng.active_call = merge(context,(;law_code=4,n=3.0,p=scope.probabilities[1],d=0,trial_index=1,
        (key=>getproperty(scope,key) for key in AXILLARY_FIELDS)...,
        (CATEGORICAL_FIELDS[index]=>scope.probabilities[index] for index in 1:3)...,
        categorical_previous_family=scope.previous_family))
    semantic_index = try
        AMAPSim.sample_categorical(rng,policy,weights)
    finally
        rng.active_call = nothing
    end
    native_index = native_categorical_index(rng,cumulative,rng.rows[before].value)
    merge!(actual,Dict("result"=>native_index,"result_zero_based"=>native_index,
        "semantic_result_one_based"=>semantic_index,"uniform_count"=>rng.cursor-before,
        "uniform_value"=>rng.rows[before].value))
    for key in ("result","result_zero_based","semantic_result_one_based","uniform_count","uniform_value")
        actual[key] == wanted[key] || diverge!(rng,"categorical_result_divergence",
            "calls[$(rng.law_cursor)].$key",wanted[key],actual[key])
    end
    push!(rng.calls,actual)
    rng.law_cursor += 1
    return semantic_index
end

function AMAPSim.sample_bernoulli(rng::ResidenceTapeRNG, p::Real;
    policy::AMAPSim.AbstractSamplingPolicy=AMAPSim.StandardSampling())
    if rng.allow_rauh
        probability = AMAPSim._validate_probability(p)
        0 < probability < 1 && unsupported!(rng,"unreviewed Bernoulli outside Cycle135 preformation")
    end
    scope = rng.axillary_scope
    if !rng.allow_axillary || scope === nothing
        return invoke(AMAPSim.sample_bernoulli,Tuple{Random.AbstractRNG,Real},rng,p;policy)
    end
    ensure_running(rng)
    rng.axillary_scope = scope = merge(scope,(; whorl_slot=scope.whorl_slot+1))
    probability = AMAPSim._validate_probability(p)
    if probability == 0 || probability == 1
        return invoke(AMAPSim.sample_bernoulli,Tuple{Random.AbstractRNG,Real},rng,p;policy)
    end
    policy isa AMAPSim.StandardSampling && supported_axillary_probability(
        Float64(Float32(p)),rng.allow_interpolated) ||
        unsupported!(rng,"unreviewed axillary probability or policy: p=$p")
    scope.whorl_slot <= scope.whorl_size || throw(ArgumentError("axillary slot exceeds actual loop size"))
    rng.active_call === nothing || unsupported!(rng,"nested axillary call")
    context = rng.context_provider(rng)
    context isa NamedTuple && Set(keys(context)) == Set(CONTEXT_FIELDS) ||
        throw(ArgumentError("axillary observer requires actual runtime context"))
    actual = Dict{String,Any}(string(key)=>getproperty(context,key) for key in CONTEXT_FIELDS)
    actual["role_code"] = 6
    merge!(actual,Dict("call_kind"=>"axillary_bernoulli", "call_index"=>rng.law_cursor,
        "phase"=>"axillary_slot", "mechanism_source_code"=>2,
        "law_code"=>2,"n"=>1,"p"=>Float64(Float32(p)),"d"=>0,"trial_index"=>1,
        (string(key)=>getproperty(scope,key) for key in (AXILLARY_FIELDS...,:bearer_reference_age,:query_reference_age,:current_reference_age))...))
    stream = expected_calls(rng)
    rng.law_cursor <= length(stream) || stop!(rng,
        "reference_boundary_reached","cpp_axillary_reference_exhausted")
    wanted = stream[rng.law_cursor]
    for key in (string.(CONTEXT_FIELDS)...,"call_kind","call_index","phase",
        "mechanism_source_code","law_code","n","p","d","trial_index",
        string.(AXILLARY_FIELDS)...,"bearer_reference_age","query_reference_age","current_reference_age")
        haskey(wanted,key) && actual[key] == wanted[key] || diverge!(rng,
            "axillary_context_divergence","calls[$(rng.law_cursor)].$key",
            get(wanted,key,"<unavailable>"),actual[key])
    end
    before = rng.cursor
    rng.active_call = merge(context,(;role_code=6,law_code=2,n=1.0,p=Float64(Float32(p)),
        d=0,trial_index=1,(key=>getproperty(scope,key) for key in AXILLARY_FIELDS)...))
    result = try
        invoke(AMAPSim.sample_bernoulli,Tuple{Random.AbstractRNG,Real},rng,p;policy)
    finally
        rng.active_call = nothing
    end
    actual["result"] = Int(result)
    actual["uniform_count"],actual["uniform_value"] = rng.cursor-before,rng.rows[before].value
    for key in ("result","uniform_count","uniform_value")
        actual[key] == wanted[key] || diverge!(rng,"axillary_result_divergence",
            "calls[$(rng.law_cursor)].$key",wanted[key],actual[key])
    end
    push!(rng.calls,actual)
    rng.law_cursor += 1
    return result
end

function ancestor_axis(node)
    while node !== nothing && MTG.symbol(node) != :Axis
        node = MTG.parent(node)
    end
    node === nothing && throw(ArgumentError("residence actor has no axis"))
    return node
end

function AMAPSim._initialize_apical_bud_state(rng::ResidenceTapeRNG,
    parameters::AMAPSim.AMAPSimParameters, bud, ::Type{T}) where {T<:Real}
    axis = ancestor_axis(bud)
    isempty(rng.axis_ordinals) || throw(ArgumentError("unexpected second primary initialization"))
    rng.axis_ordinals[Int(MTG.node_id(axis))] = 1
    rng.constructing_axis = 1
    try
        return invoke(AMAPSim._initialize_apical_bud_state,
            Tuple{Any,AMAPSim.AMAPSimParameters,Any,Type{T}}, rng, parameters, bud, T)
    finally
        rng.constructing_axis = 0
    end
end

const LATERAL_INITIALIZATIONS = Union{AMAPSim.CycleDelayedBranchInitialization,
    AMAPSim.ImmediateBranchInitialization, AMAPSim.DelayedBranchInitialization,
    AMAPSim.TraumaticBranchInitialization}
function AMAPSim._initialize_lateral_bud_state(rng::ResidenceTapeRNG,
    parameters::AMAPSim.AMAPSimParameters, ::Type{T}, initialization::LATERAL_INITIALIZATIONS,
    organ_symbol=:Internode, immediate_order::Integer=0) where {T<:Real}
    previous = rng.constructing_axis
    rng.next_axis_id += 1
    rng.constructing_axis = rng.next_axis_id
    try
        return invoke(AMAPSim._initialize_lateral_bud_state,
            Tuple{Any,AMAPSim.AMAPSimParameters,Type{T},LATERAL_INITIALIZATIONS,Any,Integer},
            rng, parameters, T, initialization, organ_symbol, immediate_order)
    finally
        rng.constructing_axis = previous
    end
end

function AMAPSim._plan_apical_test!(state, rng::ResidenceTapeRNG, parameters,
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

function AMAPSim._plan_delayed_branches!(state::AMAPSim.ApicalBudState{T},
    rng::ResidenceTapeRNG,parameters,growth_unit,axis,plan,parent_order,status,
    environment,ledger; lateral_index=nothing) where {T<:Real}
    previous = rng.delayed_scope
    rng.allow_axillary && (rng.delayed_scope =
        (;parameters,growth_unit,axis,state,lateral_index))
    try
        return invoke(AMAPSim._plan_delayed_branches!,
            Tuple{AMAPSim.ApicalBudState{T},Vararg{Any,9}},state,rng,parameters,
            growth_unit,axis,plan,parent_order,status,environment,ledger;lateral_index)
    finally
        rng.delayed_scope = previous
    end
end

plant_status(model) = only(PSE.model_objects(model; scale=:Plant)).status
function actor_id(model, rng, event)
    bud = PSE.source_node(model, Int(event.bud_id))
    axis = Int(MTG.node_id(ancestor_axis(bud)))
    haskey(rng.axis_ordinals, axis) || throw(ArgumentError("event actor was not observed at construction"))
    return rng.axis_ordinals[axis]
end

function runtime_context(model, rng)
    event = model === nothing ? nothing : AMAPSim.peek_event(plant_status(model).event_queue)
    index = model === nothing ? 0 : length(plant_status(model).event_trace)+1
    time = model === nothing ? 0.0 : event === nothing ?
        throw(ArgumentError("residence call without pending event")) : Float64(event.time)
    if rng.constructing_axis > 0
        return (; event_index=index, axis_id=rng.constructing_axis, time,
            gu_index_zero_based=-1, cycle_index_zero_based=-1,
            test_cursor_zero_based=-1, role_code=rng.role_code)
    end
    if cycle_state_observation_enabled(rng) && rng.role_code == 8
        scope = rng.preformation_scope
        scope !== nothing && scope.inside_initialize && scope.state.bud_id == event.bud_id ||
            throw(ArgumentError("preformation state differs from the selected actor"))
        return (;event_index=index,axis_id=actor_id(model,rng,event),time,
            gu_index_zero_based=scope.gu_index_zero_based,
            cycle_index_zero_based=scope.initialization_cycle_index_zero_based,
            test_cursor_zero_based=scope.test_cursor_zero_based,role_code=8)
    end
    if (rng.allow_categorical || rng.state_observer !== nothing) && rng.categorical_scope !== nothing
        scope = rng.categorical_scope
        rng.delayed_scope !== nothing && rng.delayed_scope.state.bud_id == event.bud_id ||
            throw(ArgumentError("categorical observer state differs from the selected actor"))
        return (;event_index=index,axis_id=actor_id(model,rng,event),time,
            gu_index_zero_based=scope.gu_index_zero_based,cycle_index_zero_based=scope.cycle_index_zero_based,
            test_cursor_zero_based=scope.test_cursor_zero_based,role_code=7)
    end
    if rng.allow_axillary && rng.axillary_scope !== nothing
        scope = rng.axillary_scope
        rng.delayed_scope !== nothing && rng.delayed_scope.state.bud_id == event.bud_id ||
            throw(ArgumentError("delayed observer state differs from the selected actor"))
        return (; event_index=index,axis_id=actor_id(model,rng,event),time,
            gu_index_zero_based=scope.gu_index_zero_based,
            cycle_index_zero_based=scope.cycle_index_zero_based,
            test_cursor_zero_based=scope.test_cursor_zero_based,role_code=6)
    end
    state = rng.live_state
    state === nothing && unsupported!(rng, "residence outside initialization or apical planning")
    state.bud_id == event.bud_id || throw(ArgumentError("residence state differs from selected actor"))
    return (; event_index=index, axis_id=actor_id(model,rng,event), time,
        gu_index_zero_based=state.growth_unit_index-1,
        cycle_index_zero_based=state.cycle_index-1,
        test_cursor_zero_based=state.test_index_within_growth_unit-1,
        role_code=rng.role_code)
end

function check_pending!(model, rng, reference)
    next_index = rng.matched_events+1
    event = AMAPSim.peek_event(plant_status(model).event_queue)
    expected, path = if next_index <= length(reference["events"])
        reference["events"][next_index], "events[$next_index]"
    elseif haskey(reference,"pending_event")
        reference["pending_event"], "pending_event"
    elseif get(reference["terminal"],"requested_stage_completed",false) === true
        if event !== nothing && event.time <= reference["requested_stage"]
            diverge!(rng, "extra_event_divergence", "events[$next_index]",
                "no additional dispatch within the completed C++ horizon",
                Dict("axis_id"=>actor_id(model,rng,event), "time"=>Float64(event.time)))
        end
        return nothing
    else
        return nothing
    end
    expected["event_index"] == next_index || throw(ArgumentError("invalid pending event index"))
    event === nothing && diverge!(rng, "next_event_divergence", path, "pending event", "empty queue")
    for (key, actual) in (("time", Float64(event.time)), ("axis_id", actor_id(model,rng,event)))
        actual == expected[key] || diverge!(rng, "next_event_divergence",
            "$path.$key", expected[key], actual)
    end
end

function observe_committed!(model, topology, reference, max_events)
    rng = plant_status(model).rng
    ensure_running(rng)
    events, branches = Observations._semantic_events((; topology, model))
    index = length(events)
    state_boundary!(rng.state_observer,rng,:event,index)
    if index == rng.matched_events
        check_pending!(model, rng, reference)
        return nothing
    end
    index == rng.matched_events+1 || throw(ArgumentError("observer skipped an event"))
    index <= length(reference["events"]) || stop!(rng,
        "reference_boundary_reached", "cpp_event_reference_exhausted")
    expected_event = project_record(reference["events"][index], SHARED_EVENT_FIELDS)
    difference = first_difference(events[index], expected_event, "events[$index]")
    difference === nothing || diverge!(rng, "event_divergence", difference...)
    actual_branches = filter(row -> row["event_index"] == index, branches)
    expected_branches = [project_record(row,SHARED_BRANCH_FIELDS)
        for row in reference["branches"] if row["event_index"] == index]
    difference = first_difference(actual_branches, expected_branches, "branches_at_event[$index]")
    difference === nothing || diverge!(rng, "branch_divergence", difference...)
    call_count = count(row -> row["event_index"] <= index, expected_calls(rng))
    length(rng.calls) == call_count || diverge!(rng, "rng_consumption_divergence",
        "events[$index].$(rng.allow_axillary ? "call_count" : "residence_count")", call_count, length(rng.calls))
    # The semantic observer's allocation order also links constructor ordinals
    # to real MTG nodes, including IDs retained in the event after removal.
    ordinal = 1
    for row in AMAPSim.event_table(model)
        ids = Int[]
        for kind in Observations.BRANCH_KINDS
            key = Symbol(kind, "_branch_axis_ids")
            hasproperty(row,key) && !ismissing(getproperty(row,key)) && append!(ids,getproperty(row,key))
        end
        for raw_axis in sort!(ids)
            ordinal += 1
            rng.axis_ordinals[raw_axis] = ordinal
        end
    end
    ordinal == rng.next_axis_id || diverge!(rng, "construction_count_divergence",
        "events[$index].constructed_axes", ordinal, rng.next_axis_id)
    rng.matched_events = index
    index >= max_events && stop!(rng, "bounded_prefix_matched", "event_budget_reached")
    check_pending!(model, rng, reference)
    return nothing
end

function checked_reference(reference; allow_axillary=false, allow_interpolated=false,
    allow_categorical=false,allow_rauh=false,requested_stage=1,max_uniforms=256)
    check_categorical_opt_in(allow_axillary,allow_interpolated,allow_categorical,allow_rauh)
    capacity = checked_uniform_capacity(max_uniforms;allow_rauh)
    requested_stage isa Integer && !(requested_stage isa Bool) && requested_stage in (1,2) ||
        throw(ArgumentError("residence replay supports only explicit stages one and two"))
    reference isa AbstractDict && get(reference,"schema_version",nothing) == 1 ||
        throw(ArgumentError("unsupported residence reference schema"))
    all(key -> haskey(reference,key), ("residences", "events", "branches", "terminal", "provenance")) ||
        throw(ArgumentError("incomplete independent residence reference"))
    origin = get(reference["provenance"], "expected_data_origin", "")
    allow_interpolated && requested_stage != 2 &&
        throw(ArgumentError("interpolated replay is scoped to explicit stage two"))
    allow_rauh && requested_stage != 2 && throw(ArgumentError("Rauh preformation replay requires explicit stage two"))
    accepted_origins = allow_rauh ? ((capacity == 512 ?
        "native_cpp_rauh_stage2_extended_profile_source" : "native_cpp_rauh_stage2_profile_source"),) :
        allow_categorical ? ("native_cpp_categorical_profile_source",) :
        allow_interpolated ? ("native_cpp_interpolated_axillary_profile_source",) :
        requested_stage == 2 ? ("native_cpp_stage2_profile_source",) :
        allow_axillary ? ("native_cpp_axillary_profile_source",) :
        ("independent_cpp_observation", "native_cpp_negative_endpoint_profile_source")
    origin in accepted_origins && (requested_stage == 1 || allow_axillary) ||
        throw(ArgumentError("reference must contain independent C++ observations"))
    reference_stage = get(reference,"requested_stage",nothing)
    reference_stage isa Integer && !(reference_stage isa Bool) && reference_stage == requested_stage ||
        throw(ArgumentError("requested stage differs from the independent C++ horizon"))
    terminal_stage = get(reference["terminal"],"requested_stage",nothing)
    if terminal_stage !== nothing || requested_stage == 2
        terminal_stage isa Integer && !(terminal_stage isa Bool) && terminal_stage == requested_stage ||
            throw(ArgumentError("terminal stage differs from the independent C++ horizon"))
    end
    for (key,wanted) in (("uniform_capacity",capacity),("event_capacity",512))
        declared = get(reference["provenance"],key,nothing)
        if capacity == 512 || declared !== nothing
            declared isa Integer && !(declared isa Bool) && declared == wanted ||
                throw(ArgumentError("independent source capacity differs from the replay lane"))
        end
    end
    declared_terminal_capacity = get(reference["terminal"],"capacity",nothing)
    if declared_terminal_capacity !== nothing
        declared_terminal_capacity isa Integer && !(declared_terminal_capacity isa Bool) &&
            declared_terminal_capacity == capacity ||
            throw(ArgumentError("terminal uniform capacity differs from the replay lane"))
    end
    terminal_count = get(reference["terminal"],"uniform_count",nothing)
    if terminal_count !== nothing
        terminal_count isa Integer && !(terminal_count isa Bool) && 0 <= terminal_count <= capacity ||
            throw(ArgumentError("terminal uniform count exceeds the replay capacity"))
    end
    reference["residences"] isa AbstractVector && length(reference["residences"]) <= capacity ||
        throw(ArgumentError("reference exceeds uniform capacity"))
    allow_axillary && checked_call_stream(get(reference,"calls",nothing),
        reference["residences"],get(reference,"axillary_calls",nothing);
        allow_categorical,categorical=get(reference,"categorical_calls",nothing),
        allow_rauh,binomial=get(reference,"binomial_calls",nothing))
    allow_axillary && length(reference["calls"]) > capacity &&
        throw(ArgumentError("reference call stream exceeds uniform capacity"))
    for (index,event) in enumerate(reference["events"])
        all(key -> haskey(event,key), ("event_index", "time", "axis_id")) && event["event_index"] == index ||
            throw(ArgumentError("unordered or incomplete C++ events"))
    end
    if haskey(reference,"pending_event")
        pending = reference["pending_event"]
        pending isa AbstractDict &&
            all(key -> haskey(pending,key), ("event_index","axis_id","time")) &&
            pending["event_index"] == length(reference["events"])+1 ||
            throw(ArgumentError("invalid pending C++ event observation"))
    end
    return Dict{String,Any}(reference)
end

"""
    replay_residence_profile(fpa, tape_path, expected; stage=1, seed=1, max_events=512,
        allow_axillary=false, allow_interpolated=false, allow_categorical=false,
        allow_rauh=false, max_uniforms=256)

Replay real production initialization and events, comparing each residence and
each completed event before the next candidate RNG is copied. Only the reviewed negative p=1
residence threshold is supplied by default. Opt-in `allow_axillary=true` also
requires a sixteen-column independent tape and a unified call stream, and admits
only delayed Markov RETARDE1, LP1, with probability `Float32(.4)`. The actual
original callback supplies the bearer; an unrecognized closure shape stops
before consuming a uniform. Explicit `stage=2` additionally requires a new
stage-two source reference whose declared and terminal horizons both equal two;
it retains the same supported laws and the256-uniform/512-event bounds.
The separate `allow_interpolated=true` opt-in requires its own stage-two native
reference and observes any finite active `0 < p32 < 1` at this same reviewed
site. The actual calculated probability is compared exactly to the independent
source before drawing; earlier origins and their probability guards stay strict.
The separate `allow_categorical=true` opt-in requires its own twenty-column
stage-two reference. At the actual delayed Markov LP1 site it compares the raw
Float32 source-order row and sequential CDF before drawing. This legacy
cumulative transition can contain a negative residual and is not treated as a
valid PMF: no normalization, clamping, or monotonic-CDF search is applied to its
native transform. The actual previous semantic family maps its native zero-based
result back to the original kernel's one-based semantic index. Raw C++ state
aliases are retained in the reference but are not asserted observable in Julia.
An undefined native array crossing stops before consuming the prescribed U.
The distinct `allow_rauh=true, allow_axillary=true` lane requires a separate
stage-two reference and twenty columns, and admits only residences plus the
actual CycleAMAP135 preformation site with one rounded trial. The original
cycle kernel and its cap supply n/p/d; actual Float32 values are compared before
the native Bernoulli trial, with no probability whitelist or expected outcome
injection. GU/test indices are observed before cycle preparation; the cycle
index is the actual initialization target argument. More trials and other new
random sites stop before drawing. Earlier lanes retain their original guards.
Only this Rauh stage-two lane accepts `max_uniforms=512`, with a distinct
extended-source origin and explicit512-uniform/512-event source provenance.
The default256 limit remains unchanged for every earlier mode. Tape text is
bounded to65535 bytes by default or131071 bytes in that extended lane.
A different random law stops explicitly. The
callback observes topology but requests no geometry or manifest export. A match
is scoped to this retained trace; it never establishes global botanical parity.
"""
function replay_residence_profile(fpa::AbstractString, tape_path::AbstractString, expected;
    stage=1,seed=1,max_events::Integer=512,allow_axillary=false,allow_interpolated=false,
    allow_categorical=false,allow_rauh=false,max_uniforms=256,state_observer=nothing)
    requested_stage = AMAPSim._generation_stage(stage)
    requested_stage in (1,2) || throw(ArgumentError("residence profile scope is stages one and two"))
    !(max_events isa Bool) && 1 <= max_events <= 512 || throw(ArgumentError("event budget must be1..512"))
    reference = checked_reference(expected isa AbstractString ? TOML.parsefile(expected) : expected;
        allow_axillary,allow_interpolated,allow_categorical,allow_rauh,requested_stage,max_uniforms)
    for (path,key) in ((fpa,"input_sha256"), (tape_path,"uniform_tape_sha256"))
        get(reference["provenance"],key,nothing) == bytes2hex(sha256(read(path))) ||
            throw(ArgumentError("input or tape SHA does not match independent capture"))
    end
    rows = read_tape(tape_path;allow_axillary,allow_interpolated,allow_categorical,allow_rauh,max_uniforms)
    model_ref = Ref{Any}(nothing)
    parameters = AMAPSim.read_parameters(fpa)
    topology = AMAPSim.build_initial_topology(parameters; stage=0)
    rng = ResidenceTapeRNG(rows, reference["residences"];
        context_provider=rng -> runtime_context(model_ref[],rng),
        before_copy=_ -> model_ref[] === nothing ? nothing :
            observe_committed!(model_ref[],topology,reference,Int(max_events)),
        pending_residence=get(reference,"pending_residence",nothing),allow_axillary,allow_interpolated,allow_categorical,allow_rauh,
        calls=allow_axillary ? reference["calls"] : nothing,
        axillary_calls=allow_axillary ? reference["axillary_calls"] : nothing,
        categorical_calls=allow_categorical ? reference["categorical_calls"] : nothing,
        binomial_calls=allow_rauh ? reference["binomial_calls"] : nothing,max_uniforms,state_observer)
    model = nothing
    try
        model = AMAPSim.build_model(topology; development_increment=0.0, parameters,
            seed=AMAPSim._validate_seed(seed,"random seed"), rng_factory=_ -> rng)
        model_ref[] = model
        rng = plant_status(model).rng
        check_pending!(model, rng, reference)
        AMAPSim.advance_to!(model, requested_stage; outputs=:none)
        observe_committed!(model,topology,reference,Int(max_events))
        rng = plant_status(model).rng
        rng.matched_events == length(reference["events"]) || diverge!(rng,
            "event_count_divergence", "events.length", length(reference["events"]), rng.matched_events)
        rng.law_cursor == length(expected_calls(rng))+1 || diverge!(rng,
            "rng_consumption_divergence", rng.allow_axillary ? "calls.length" : "residences.length",
            length(expected_calls(rng)), rng.law_cursor-1)
        get(reference["terminal"],"requested_stage_completed",false) === true ||
            stop!(rng,"reference_boundary_reached","cpp_terminal_boundary")
        state_boundary!(rng.state_observer,rng,:complete,length(reference["events"]))
        finalize_observer!(rng.state_observer,model,topology,rng,reference)
        stop!(rng,"bounded_stage_matched","requested_stage_reached")
    catch error
        error isa ReplayHalt && rng.audit.report !== nothing &&
            error.kind == rng.audit.report["stop_kind"] || rethrow()
        report = deepcopy(rng.audit.report)
        report["requested_stage"] = requested_stage
        report["requested_stage_completed"] = report["stop_kind"] == "requested_stage_reached"
        processed = model === nothing ? NamedTuple[] : AMAPSim.event_table(model)
        report["processed_event_count"] = length(processed)
        if isempty(processed)
            report["unavailable_fields"] = ["last_processed_event_time"]
        else
            report["last_processed_event_time"] = Float64(last(processed).time)
            report["unavailable_fields"] = String[]
        end
        report["comparison_scope"] = rng.allow_rauh ?
            "stage2_residences_cycle135_one_trial_preformation_and_sequential_events_without_geometry" : rng.allow_categorical ?
            "stage$(requested_stage)_residences_interpolated_delayed_axillary_native_cumulative_transitions_and_sequential_events_without_geometry" : rng.allow_interpolated ?
            "stage$(requested_stage)_residences_interpolated_delayed_axillary_and_sequential_events_without_geometry" : rng.allow_axillary ?
            "stage$(requested_stage)_residences_delayed_axillary_and_sequential_events_without_geometry" :
            "stage$(requested_stage)_residences_and_sequential_events_without_geometry"
        report["event_observer_contract"] = "ordinary_engine_before_candidate_rng_copy_and_final_flush"
        report["global_parity_claim"] = false
        report["compared_event_fields"] = sort!(collect(union(Set{String}(),
            (intersect(Set(keys(row)),SHARED_EVENT_FIELDS) for row in reference["events"])...)))
        report["uncompared_cpp_event_fields"] = sort!(collect(setdiff(
            union(Set{String}(), (Set(keys(row)) for row in reference["events"])...), SHARED_EVENT_FIELDS)))
        report["compared_branch_fields"] = sort!(collect(union(Set{String}(),
            (intersect(Set(keys(row)),SHARED_BRANCH_FIELDS) for row in reference["branches"])...)))
        report["uncompared_cpp_branch_fields"] = sort!(collect(setdiff(
            union(Set{String}(), (Set(keys(row)) for row in reference["branches"])...), SHARED_BRANCH_FIELDS)))
        report["observation_helper_sha256"] = bytes2hex(sha256(read(@__FILE__)))
        return report
    end
end

end # module
