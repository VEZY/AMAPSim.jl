"""Observe zero-uniform kernels alongside the frozen Rauh stage-two draw tape.

This validation adapter observes original Julia return values. It never supplies
branch states, counts, probabilities, or runtime contexts from the reference.
"""
module AMAPSimRauhStage2StateReplay

using AMAPSim, SHA, TOML
include("residence_profile_replay.jl")
const Replay = AMAPSimResidenceProfileReplay

export ZeroDrawObserver, load_zero_reference, replay_rauh_stage2_state

const ZERO_SHA = "15128641e60a247ff489a2a6c36e75b75ef3b19358f247b74af78eb8f148bb34"
const INDEX_SHA = "7eb78dc696f1f9bcb3664c9111192bbecdf0216574934acaa70124d6fe0d7cfa"
const EXPECTED_SHA = "3eb593d25134335175ece4394fd8272378182d95778c79abb36ac4fe8c957b3c"
const RAW_SHA = "c4decae25e830ee572429a56fba3f2351f92f0aefdba20678511b1705fc49ad5"
const KINDS = ("binomial_deterministic","categorical_deterministic")
const CONTEXT_KEYS = string.(Replay.CONTEXT_FIELDS)

mutable struct ZeroDrawObserver
    reference::Vector{Dict{String,Any}}
    cursor::Int
    observations::Vector{Dict{String,Any}}
    uncompared_observations::Vector{Dict{String,Any}}
    finalizer::Any
    final_state::Any
    compare_lp23::Bool
end

function ZeroDrawObserver(rows;finalizer=nothing,compare_lp23=false)
    compare_lp23 isa Bool || throw(ArgumentError("LP2/LP3 comparison requires an explicit Bool"))
    rows isa AbstractVector && length(rows) <= 512 || throw(ArgumentError("invalid bounded zero-draw stream"))
    previous_record,previous_uniforms,previous_event = 0,0,0
    for (index,row) in enumerate(rows)
        row isa AbstractDict && all(key -> haskey(row,key),
            ("zero_draw_index","source_record_index","uniforms_before","law_kind","event_index","uniform_count")) ||
            throw(ArgumentError("incomplete zero-draw observation"))
        row["zero_draw_index"] === index && row["law_kind"] in KINDS && row["uniform_count"] == 0 ||
            throw(ArgumentError("invalid zero-draw ordinal or law"))
        for key in ("source_record_index","uniforms_before","event_index")
            row[key] isa Integer && !(row[key] isa Bool) || throw(ArgumentError("noninteger zero-draw context"))
        end
        previous_record < row["source_record_index"] &&
            previous_uniforms <= row["uniforms_before"] <= 512 &&
            previous_event <= row["event_index"] <= 512 || throw(ArgumentError("unordered zero-draw source stream"))
        previous_record,previous_uniforms,previous_event = row["source_record_index"],row["uniforms_before"],row["event_index"]
    end
    ZeroDrawObserver(deepcopy(Dict{String,Any}[Dict{String,Any}(row) for row in rows]),1,
        Dict{String,Any}[],Dict{String,Any}[],finalizer,nothing,compare_lp23)
end

Base.copy(observer::ZeroDrawObserver) = ZeroDrawObserver(observer.reference,observer.cursor,
    deepcopy(observer.observations),deepcopy(observer.uncompared_observations),observer.finalizer,deepcopy(observer.final_state),observer.compare_lp23)

Replay.compare_lp23_enabled(observer::ZeroDrawObserver) = observer.compare_lp23

"""Read the public ordered projection and authenticate its immutable C++ owners."""
function load_zero_reference(path=joinpath(pkgdir(AMAPSim),"test","fixtures","rauh_stage2_state_replay","zero-draws.toml"))
    bytes2hex(sha256(read(path))) == ZERO_SHA || throw(ArgumentError("zero-draw evidence SHA mismatch"))
    document = TOML.parsefile(path)
    all(get(document,key,nothing) == wanted for (key,wanted) in
        (("schema_version",1),("index_sha256",INDEX_SHA),("expected_sha256",EXPECTED_SHA),
         ("raw_sha256",RAW_SHA),("uniform_count",414),("event_count",219))) ||
        throw(ArgumentError("zero-draw evidence provenance mismatch"))
    root = joinpath(pkgdir(AMAPSim),"test","fixtures","rauh_stage2_extended_profile_replay")
    for (relative,wanted) in (("index.toml",INDEX_SHA),("rauh_stage2/raw.jsonl",RAW_SHA),
        ("rauh_stage2/expected.toml",EXPECTED_SHA))
        bytes2hex(sha256(read(joinpath(root,relative)))) == wanted || throw(ArgumentError("independent C++ owner changed"))
    end
    rows = document["zero_draws"]
    length(rows) == 180 && count(row -> row["law_kind"] == KINDS[1],rows) == 80 &&
        count(row -> row["law_kind"] == KINDS[2],rows) == 100 || throw(ArgumentError("incomplete zero-draw projection"))
    ZeroDrawObserver(rows) # Validate the ordered bounded stream before initialization.
    return rows
end

function actual_context(rng,role)
    previous = rng.role_code
    rng.role_code = role
    try
        context = rng.context_provider(rng)
        context isa NamedTuple && Set(keys(context)) == Set(Replay.CONTEXT_FIELDS) ||
            throw(ArgumentError("zero-draw observation lacks actual runtime context"))
        return Dict{String,Any}(string(key)=>value for (key,value) in pairs(context))
    finally
        rng.role_code = previous
    end
end

function compare_zero!(observer,rng,kind,actual)
    Replay.ensure_running(rng)
    index = observer.cursor
    index <= length(observer.reference) || Replay.diverge!(rng,"extra_zero_draw_state",
        "zero_draws[$index]","no further zero-draw call",actual)
    wanted = observer.reference[index]
    actual["law_kind"] = kind
    actual["uniforms_before"] = rng.cursor-1
    for key in sort!(collect(keys(actual)))
        haskey(wanted,key) && actual[key] == wanted[key] || Replay.diverge!(rng,
            "zero_draw_state_divergence","zero_draws[$index].$key",get(wanted,key,"<unavailable>"),actual[key])
    end
    actual["zero_draw_index"] = index
    push!(observer.observations,actual)
    observer.cursor += 1
    return nothing
end

function Replay.observe_zero_state!(observer::ZeroDrawObserver,rng,kind::Symbol,payload)
    payload.policy isa AMAPSim.StandardSampling || Replay.unsupported!(rng,"unreviewed zero-draw policy")
    if kind === :uncompared_categorical
        previous = rng.live_state
        rng.live_state = rng.delayed_scope.state
        context = try
            actual_context(rng,7)
        finally
            rng.live_state = previous
        end
        push!(observer.uncompared_observations,Dict{String,Any}(
            "event_index"=>context["event_index"],"axis_id"=>context["axis_id"],"time"=>context["time"],
            "lateral_production_index"=>payload.owner,
            "canonical_probabilities"=>collect(payload.result.state_probabilities),
            "semantic_result_one_based"=>Int(payload.result.state)+1,"uniform_count"=>payload.uniform_count,
            "comparison_status"=>"not_compared_to_cpp_reference"))
        return nothing
    elseif kind === :binomial
        scope = payload.scope
        actual = actual_context(rng,8)
        p,n = Float64(Float32(payload.p)),Float64(Float32(payload.n))
        native_rounded = trunc(Int,n)
        n-native_rounded >= .5 && (native_rounded += 1)
        julia_rounded = floor(Int,payload.n+.5)
        native_rounded == julia_rounded || Replay.unsupported!(rng,"zero-draw trial rounding differs")
        two_zone_p = AMAPSim.valueat(AMAPSim._cycle_parameter(scope.growth,
            scope.initialization_cycle_index,:_two_zone_probability),scope.query_reference_age)
        two_zone_p in (0,1) || Replay.unsupported!(rng,"unobserved stochastic two-zone result")
        merge!(actual,Dict("law_code"=>1,"role_code"=>8,"n"=>n,"p"=>p,"d"=>trunc(Int,payload.shift),
            "trial_index"=>1,"rounded_n"=>native_rounded,"preformation_callsite_code"=>1,
            "initialization_cycle_index_zero_based"=>scope.initialization_cycle_index_zero_based,
            "preformation_max_test_count"=>scope.preformation_max_test_count,
            "preformation_two_zone"=>Int(two_zone_p == 1),
            "growth_unit_test_count_before"=>scope.growth_unit_test_count_before,
            "query_reference_age"=>scope.query_reference_age,"current_reference_age"=>scope.current_reference_age,
            "result"=>payload.result,"result_before_shift"=>payload.result-trunc(Int,payload.shift),
            "uniform_count"=>payload.uniform_count))
        compare_zero!(observer,rng,KINDS[1],actual)
    elseif kind === :categorical
        scope = payload.scope
        cumulative = scope.cumulative_probabilities
        native_index = cumulative[1] == 1 ? 0 : cumulative[1] == 0 && cumulative[2] == 1 ? 1 :
            cumulative[1] == cumulative[2] == 0 && cumulative[3] == 1 ? 2 : nothing
        native_index === nothing && Replay.unsupported!(rng,"native categorical path requires a uniform")
        actual = actual_context(rng,7)
        semantic_index = Int(payload.result.state)+1
        merge!(actual,Dict("law_code"=>4,"n"=>3,"p"=>scope.probabilities[1],"d"=>0,"trial_index"=>1,
            "categorical_callsite_code"=>1,"categorical_previous_family"=>scope.previous_family,
            "probabilities"=>scope.probabilities,"cumulative_probabilities"=>cumulative,
            "result"=>native_index,"result_zero_based"=>native_index,
            "semantic_result_one_based"=>semantic_index,"uniform_count"=>payload.uniform_count,
            (string(key)=>getproperty(scope,key) for key in (Replay.AXILLARY_FIELDS...,
                :bearer_reference_age,:query_reference_age,:current_reference_age,:direction,
                :branching_position_zero_based,:zone_index_zero_based,:growth_unit_test_count))...))
        semantic_index == Replay.categorical_semantic_index(scope.previous_family,native_index) ||
            Replay.diverge!(rng,"zero_draw_semantic_divergence","zero_draws[$(observer.cursor)].semantic_result_one_based",
                Replay.categorical_semantic_index(scope.previous_family,native_index),semantic_index)
        compare_zero!(observer,rng,KINDS[2],actual)
    else
        throw(ArgumentError("unknown zero-draw observation kind"))
    end
end

function Replay.state_boundary!(observer::ZeroDrawObserver,rng,boundary::Symbol,event_index::Int)
    Replay.ensure_running(rng)
    observer.cursor > length(observer.reference) && return nothing
    next = observer.reference[observer.cursor]
    missing = boundary === :complete || (boundary === :uniform && next["uniforms_before"] < rng.cursor) ||
        (boundary === :event && next["event_index"] <= event_index)
    missing && Replay.diverge!(rng,"missing_zero_draw_state","zero_draws[$(observer.cursor)]",
        next,Dict("boundary"=>string(boundary),"event_index"=>event_index,"uniforms_before"=>rng.cursor-1))
    return nothing
end

function Replay.finalize_observer!(observer::ZeroDrawObserver,model,topology,rng,reference)
    Replay.state_boundary!(observer,rng,:complete,length(reference["events"]))
    observer.finalizer === nothing || (observer.final_state = observer.finalizer(model,topology,rng,reference))
    return nothing
end

function Replay.state_observer_report(observer::ZeroDrawObserver)
    report = Dict{String,Any}("matched_zero_draw_prefix"=>length(observer.observations),
        "matched_zero_draw_binomial_prefix"=>count(row -> row["law_kind"] == KINDS[1],observer.observations),
        "matched_zero_draw_categorical_prefix"=>count(row -> row["law_kind"] == KINDS[2],observer.observations),
        "zero_draw_observations"=>deepcopy(observer.observations),
        "uncompared_zero_draw_count"=>length(observer.uncompared_observations),
        "uncompared_zero_draw_observations"=>deepcopy(observer.uncompared_observations),
        "zero_draw_compared_sites"=>observer.compare_lp23 ?
            vcat(["CycleAMAP135"],["RamifEngine1262_LP$(lp)" for lp in sort!(unique(
                [row["lateral_production_index"] for row in observer.reference if row["law_kind"] == KINDS[2]]))]) :
            ["CycleAMAP135","RamifEngine1262_LP1"],
        "zero_draw_contract"=>"source_order;actual_kernel_results;native_aliases_compared_as_semantic_families;zero_uniforms",
        "final_state_status"=>observer.final_state !== nothing ? "compared" :
            observer.cursor > length(observer.reference) && observer.finalizer === nothing ? "not_requested" : "not_reached")
    for kind in KINDS
        shared = union(Set{String}(),(Set(keys(row)) for row in observer.observations if row["law_kind"] == kind)...)
        native = union(Set{String}(),(Set(keys(row)) for row in observer.reference if row["law_kind"] == kind)...)
        report[kind*"_compared_fields"] = sort!(collect(shared))
        report[kind*"_uncompared_cpp_fields"] = sort!(collect(setdiff(native,shared)))
    end
    observer.final_state === nothing || (report["final_state"] = deepcopy(observer.final_state))
    observer.compare_lp23 && (report["compare_lp23"] = true)
    return report
end

"""Replay the existing414U reference with actual zero-draw observations enabled."""
function replay_rauh_stage2_state(fpa,tape_path,expected;zero_reference=load_zero_reference(),
    finalizer=nothing,max_events=512,compare_lp23=false)
    observer = ZeroDrawObserver(zero_reference;finalizer,compare_lp23)
    report = Replay.replay_residence_profile(fpa,tape_path,expected;stage=2,seed=1,
        allow_axillary=true,allow_rauh=true,max_uniforms=512,max_events,state_observer=observer)
    report["zero_draw_helper_sha256"] = bytes2hex(sha256(read(@__FILE__)))
    report["global_parity_claim"] = false
    return report
end

end # module
