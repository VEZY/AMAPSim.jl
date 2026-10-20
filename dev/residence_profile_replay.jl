"""Replay the independently observed negative-endpoint residence prefix, event by event."""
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

function checked_row(row)
    row isa NamedTuple && Set(keys(row)) == Set(TAPE_FIELDS) ||
        throw(ArgumentError("residence tape requires thirteen declared columns"))
    all(key -> getproperty(row, key) isa Integer && !(getproperty(row, key) isa Bool) &&
        typemin(Int) <= getproperty(row, key) <= typemax(Int), INTEGER_FIELDS) ||
        throw(ArgumentError("invalid residence tape integer"))
    row.event_index >= 0 && row.axis_id > 0 && row.gu_index_zero_based >= -1 &&
        row.cycle_index_zero_based >= -1 && row.test_cursor_zero_based >= -1 &&
        row.role_code in (4, 5) && row.law_code == 3 && row.trial_index == 1 ||
        throw(ArgumentError("unsupported residence tape context"))
    all(key -> getproperty(row, key) isa Real && !(getproperty(row, key) isa Bool) &&
        isfinite(getproperty(row, key)), (:time, :n, :p, :value)) ||
        throw(ArgumentError("nonfinite residence tape value"))
    row.time >= 0 && row.n < 0 && row.p == 1 && 0 <= row.value < 1 ||
        throw(ArgumentError("only negative-count p=1 residence draws are supported"))
    return NamedTuple{TAPE_FIELDS}(Tuple(key in INTEGER_FIELDS ? Int(getproperty(row, key)) :
        Float64(getproperty(row, key)) for key in TAPE_FIELDS))
end

"""Read at most256 explicit uniform contexts; there is no fallback random source."""
function read_tape(path::AbstractString)
    source = read(path, String)
    sizeof(source) <= 65535 && isascii(source) && !occursin('\0', source) ||
        throw(ArgumentError("residence tape must be bounded ASCII text"))
    rows = NamedTuple[]
    for line in split(source, '\n')
        line = strip(line)
        (isempty(line) || startswith(line, '#')) && continue
        columns = split(line)
        length(columns) == 13 || throw(ArgumentError("residence tape needs thirteen columns"))
        values = Tuple(key in INTEGER_FIELDS ? parse(Int, columns[index]) :
            parse(Float64, columns[index]) for (index, key) in enumerate(TAPE_FIELDS))
        push!(rows, checked_row(NamedTuple{TAPE_FIELDS}(values)))
    end
    1 <= length(rows) <= 256 || throw(ArgumentError("residence tape requires1..256 rows"))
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
end

function ResidenceTapeRNG(rows, residences; context_provider, before_copy=nothing,
    pending_residence=nothing)
    1 <= length(rows) <= 256 || throw(ArgumentError("residence replay requires1..256 uniforms"))
    length(residences) == length(rows) ||
        throw(ArgumentError("one independent residence observation is required per uniform"))
    expected = Dict{String,Any}[Dict{String,Any}(row) for row in residences]
    for (index, row) in enumerate(expected)
        all(key -> haskey(row, string(key)), TAPE_FIELDS[1:12]) &&
            all(key -> haskey(row, key), ("query_reference_age", "current_reference_age",
                "result", "uniform_count", "uniform_value")) ||
            throw(ArgumentError("incomplete independent residence observation"))
        row["uniform_count"] == 1 && row["uniform_value"] == rows[index].value ||
            throw(ArgumentError("residence observation differs from supplied uniform"))
        for key in TAPE_FIELDS[1:12]
            row[string(key)] == getproperty(rows[index], key) ||
                throw(ArgumentError("residence observation and tape context differ"))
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
    return ResidenceTapeRNG(checked_row.(rows), expected, 1, 1, NamedTuple[],
        Dict{String,Any}[], context_provider, AuditStop(nothing), 0, nothing,
        nothing, nothing, 0, 1, Dict{Int,Int}(), nothing, 0, before_copy, pending)
end

function Base.copy(rng::ResidenceTapeRNG)
    rng.before_copy === nothing || rng.before_copy(rng)
    ResidenceTapeRNG(copy(rng.rows), deepcopy(rng.residences), rng.cursor,
        rng.law_cursor, copy(rng.draws), deepcopy(rng.calls), rng.context_provider,
        rng.audit, rng.role_code, rng.current_reference_age, rng.query_reference_age,
        rng.active_call, rng.constructing_axis, rng.next_axis_id,
        copy(rng.axis_ordinals), deepcopy(rng.live_state), rng.matched_events, rng.before_copy,
        deepcopy(rng.pending_residence))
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
        "matched_residence_prefix"=>length(rng.calls),
        "matched_draw_prefix"=>length(rng.draws),
        "consumed_uniform_count"=>rng.cursor-1,
        "provided_uniform_count"=>length(rng.rows),
        "pending_residence_context_checked"=>pending_residence_checked,
        "residences"=>deepcopy(rng.calls),
        "draws"=>[Dict{String,Any}(string(key)=>value for (key,value) in pairs(row)) for row in rng.draws],
        "stream_scope"=>"candidate_attempt_at_stop")
    if path !== nothing
        report["first_mismatch"] = Dict("path"=>path, "expected"=>expected, "observed"=>observed)
    end
    rng.audit.report = report
    throw(ReplayHalt(kind))
end

diverge!(rng, kind, path, wanted, actual) =
    stop!(rng, "first_divergence", kind; path, expected=wanted, observed=actual)
unsupported!(rng, description) = stop!(rng, "unsupported_call", "unsupported_random_request";
    path="random_request", expected="negative-count p=1 residence only", observed=description)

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
    if rng.law_cursor > length(rng.residences)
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
    wanted = rng.residences[rng.law_cursor]
    for key in (string.(CONTEXT_FIELDS)..., "law_code", "n", "p", "d", "trial_index",
                "query_reference_age", "current_reference_age")
        haskey(wanted, key) && actual[key] == wanted[key] || diverge!(rng,
            "residence_context_divergence", "residences[$(rng.law_cursor)].$key", get(wanted,key,"<unavailable>"), actual[key])
    end
    before = rng.cursor
    rng.active_call = (; context..., law_code=3, n=Float64(n), p=Float64(p), d,
        trial_index=1, query_reference_age=rng.query_reference_age,
        current_reference_age=rng.current_reference_age)
    result = try
        invoke(AMAPSim._sample_legacy_shifted_count, Tuple{Any,Any,Any,Any}, rng, n, p, d; policy)
    finally
        rng.active_call = nothing
    end
    actual["result"], actual["uniform_count"] = result, rng.cursor-before
    actual["uniform_value"] = rng.rows[before].value
    for key in ("uniform_count", "result", "uniform_value")
        actual[key] == wanted[key] || diverge!(rng, "residence_result_divergence",
            "residences[$(rng.law_cursor)].$key", wanted[key], actual[key])
    end
    push!(rng.calls, actual)
    rng.law_cursor += 1
    return result
end

function Random.rand(rng::ResidenceTapeRNG)
    ensure_running(rng)
    rng.active_call === nothing && unsupported!(rng, "raw uniform outside residence")
    rng.cursor == rng.law_cursor || unsupported!(rng, "extra uniform in residence")
    rng.cursor <= length(rng.rows) || unsupported!(rng, "uniform tape exhausted")
    expected = rng.rows[rng.cursor]
    for key in TAPE_FIELDS[1:12]
        actual = getproperty(rng.active_call, key)
        actual == getproperty(expected, key) || diverge!(rng, "uniform_context_divergence",
            "uniforms[$(rng.cursor)].$key", getproperty(expected,key), actual)
    end
    push!(rng.draws, merge(rng.active_call, (; value=expected.value)))
    rng.cursor += 1
    return expected.value
end
Random.rand(rng::ResidenceTapeRNG, ::Type{T}) where {T} = unsupported!(rng, "raw $T")
Random.rand(rng::ResidenceTapeRNG, ::Random.Sampler) = unsupported!(rng, "raw sampler")
Random.rand(rng::ResidenceTapeRNG, d::Distributions.Sampleable) = unsupported!(rng, string(typeof(d)))
for law in (Distributions.Bernoulli, Distributions.Binomial, Distributions.NegativeBinomial,
            Distributions.Categorical, Distributions.Geometric)
    @eval Random.rand(rng::ResidenceTapeRNG, d::$law) = unsupported!(rng, string(typeof(d)))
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
    expected_calls = count(row -> row["event_index"] <= index, rng.residences)
    length(rng.calls) == expected_calls || diverge!(rng, "rng_consumption_divergence",
        "events[$index].residence_count", expected_calls, length(rng.calls))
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

function checked_reference(reference)
    reference isa AbstractDict && get(reference,"schema_version",nothing) == 1 ||
        throw(ArgumentError("unsupported residence reference schema"))
    all(key -> haskey(reference,key), ("residences", "events", "branches", "terminal", "provenance")) ||
        throw(ArgumentError("incomplete independent residence reference"))
    origin = get(reference["provenance"], "expected_data_origin", "")
    origin in ("independent_cpp_observation", "native_cpp_negative_endpoint_profile_source") ||
        throw(ArgumentError("reference must contain independent C++ observations"))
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
    replay_residence_profile(fpa, tape_path, expected; stage=1, seed=1, max_events=512)

Replay real production initialization and events, comparing each residence and
each completed event before the next candidate RNG is copied. Only the reviewed negative p=1
residence threshold is supplied. A different random law stops explicitly. The
callback observes topology but requests no geometry or manifest export. A match
is scoped to this retained trace; it never establishes global botanical parity.
"""
function replay_residence_profile(fpa::AbstractString, tape_path::AbstractString, expected;
    stage=1, seed=1, max_events::Integer=512)
    requested_stage = AMAPSim._generation_stage(stage)
    requested_stage == 1 || throw(ArgumentError("residence profile scope is stage1"))
    !(max_events isa Bool) && 1 <= max_events <= 512 || throw(ArgumentError("event budget must be1..512"))
    reference = checked_reference(expected isa AbstractString ? TOML.parsefile(expected) : expected)
    for (path,key) in ((fpa,"input_sha256"), (tape_path,"uniform_tape_sha256"))
        get(reference["provenance"],key,nothing) == bytes2hex(sha256(read(path))) ||
            throw(ArgumentError("input or tape SHA does not match independent capture"))
    end
    rows = read_tape(tape_path)
    model_ref = Ref{Any}(nothing)
    parameters = AMAPSim.read_parameters(fpa)
    topology = AMAPSim.build_initial_topology(parameters; stage=0)
    rng = ResidenceTapeRNG(rows, reference["residences"];
        context_provider=rng -> runtime_context(model_ref[],rng),
        before_copy=_ -> model_ref[] === nothing ? nothing :
            observe_committed!(model_ref[],topology,reference,Int(max_events)),
        pending_residence=get(reference,"pending_residence",nothing))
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
        rng.law_cursor == length(rng.residences)+1 || diverge!(rng,
            "rng_consumption_divergence", "residences.length", length(rng.residences), rng.law_cursor-1)
        get(reference["terminal"],"requested_stage_completed",false) === true ||
            stop!(rng,"reference_boundary_reached","cpp_terminal_boundary")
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
        report["comparison_scope"] = "stage1_residences_and_sequential_events_without_geometry"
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
