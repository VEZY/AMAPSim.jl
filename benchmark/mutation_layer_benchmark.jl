"""Differential mutation benchmark. Include/run only in a disposable Kaimon child.
The recorder temporarily intercepts methods; the controller needs a deadline.
"""
module AMAPSimMutationLayers
using AMAPSim, SHA, Serialization, TOML, Random
import PlantSimEngine as PSE
import MultiScaleTreeGraph as MTG
include("mutation_replay_backends.jl")
include("mutation_replay_recorder.jl")
include("perf1_baseline.jl")
const B=AMAPSimMutationReplayBackends
const R=AMAPSimMutationReplayRecorder
const REPORT=Dict{String,Any}("cases"=>Any[])
const TAPES=Dict{Tuple{Symbol,Float64},Vector{B.Mutation}}()
_toml(x::NamedTuple)=Dict(string(k)=>_toml(v) for (k,v) in pairs(x))
_toml(x::Tuple)=map(_toml,collect(x))
_toml(x::AbstractVector)=map(_toml,x)
_toml(x::AbstractDict)=Dict(string(k)=>_toml(v) for(k,v)in x)
_toml(x)=x
const INPUTS=(rauh="test/fixtures/rauh_stage2_extended_profile_replay/rauh_stage2/input.fpa",merisier="test/fixtures/categorical_profile_replay/merisier_stage2/input.fpa")
metric(t)=Dict{String,Any}("seconds"=>t.time,"compile_seconds"=>t.compile_time,"recompile_seconds"=>t.recompile_time,"allocated_bytes"=>t.bytes,"allocation_count"=>Base.gc_alloc_count(t.gcstats),"gc_seconds"=>t.gctime)
function save(output)
    open(output*".partial","w") do io;TOML.print(io,_toml(REPORT);sorted=true);end
    mv(output*".partial",output;force=true)
end
function runtime_fingerprint(state)
    nodes=MTG.traverse(state.topology.scene,identity;type=typeof(state.topology.scene))
    ids=Dict(UInt64(MTG.node_id(n))=>i for (i,n) in enumerate(nodes))
    io=IOBuffer();serializer=Serialization.Serializer(io)
    for n in nodes
        parent=MTG.parent(n);attrs=MTG.node_attributes(n)
        values=map(k->get(attrs,k,nothing),AMAPSimPerf1.ATTRIBUTES)
        serialize(serializer,(parent===nothing ? 0 : ids[UInt64(MTG.node_id(parent))],MTG.link(n),MTG.symbol(n),MTG.index(n),MTG.scale(n),values))
    end
    status=PSE.model_status(state.model,state.topology.plant)
    for key in sort!(collect(keys(status.bud_states)));serialize(serializer,(AMAPSimPerf1.canonical(key,ids,"bud_id"),AMAPSimPerf1.canonical(status.bud_states[key],ids)));end
    for row in status.event_trace;serialize(serializer,AMAPSimPerf1.canonical(row,ids));end
    for row in status.development_sites;serialize(serializer,AMAPSimPerf1.canonical(row,ids));end
    for key in sort!(collect(keys(status.branching_site_states)))
        serialize(serializer,(AMAPSimPerf1.canonical(key,ids,"node_id"),AMAPSimPerf1.canonical(status.branching_site_states[key],ids)))
    end
    for event in sort!(collect(values(status.event_queue.events));by=AMAPSim.event_priority);serialize(serializer,AMAPSimPerf1.canonical(event,ids));end
    serialize(serializer,(status.development_time,status.processed_events))
    rngio=IOBuffer();serialize(rngio,copy(status.rng))
    return (state_sha256=bytes2hex(sha256(take!(io))),rng_sha256=bytes2hex(sha256(take!(rngio))))
end
function registry_fingerprint(state)
    rows=sort!([(id=o.id.value,parent=o.parent===nothing ? nothing : o.parent.value,children=map(id->id.value,o.children),scale=o.scale,kind=o.kind,species=o.species) for o in PSE.model_objects(state.model)];by=row->row.id)
    io=IOBuffer();serialize(io,rows);return bytes2hex(sha256(take!(io)))
end
function grow!(state,stage)
    status=PSE.model_status(state.model,state.topology.plant)
    status.development_increment=Float64(stage)-status.development_time
    PSE.continue!(state.simulation;steps=1)
    return nothing
end
function full_sample(parameters,stage)
    state=B.prepare(parameters;backend=:pse);initial=B.scientific_fingerprint(state)
    GC.gc();timed=@timed Base.invokelatest(grow!,state,stage)
    return (;initial,metrics=metric(timed),scientific=B.scientific_fingerprint(state),runtime=runtime_fingerprint(state),registry=registry_fingerprint(state))
end
function replay_sample(parameters,operations,backend,expected,initial_expected,registry_expected)
    state=B.prepare(parameters;backend)
    @assert B.scientific_fingerprint(state)==initial_expected
    GC.gc();copied=@timed B.owned_tape(operations);own=copied.value
    rng_before=backend===:pse ? copy(PSE.model_status(state.model,state.topology.plant).rng) : nothing
    GC.gc();opstime=@timed Base.invokelatest(B.replay!,state,own)
    refresh=@timed Base.invokelatest(B.finish!,state)
    if backend===:pse
        a=IOBuffer();b=IOBuffer();serialize(a,rng_before);serialize(b,PSE.model_status(state.model,state.topology.plant).rng);@assert take!(a)==take!(b)
    end
    actual=B.scientific_fingerprint(state)
    actual==expected || error("$backend replay scientific state differs")
    backend===:pse && registry_fingerprint(state)!=registry_expected && error("PSE replay registry differs")
    row=Dict{String,Any}("backend"=>string(backend),"copy_tape"=>metric(copied),"operations"=>metric(opstime),"refresh"=>metric(refresh),"scientific_equal"=>true,"registry_checked"=>backend===:pse,"node_count"=>actual.node_count,"metadata"=>B.backend_metadata(state))
    row["total_seconds"]=opstime.time+refresh.time;row["total_allocated_bytes"]=opstime.bytes+refresh.bytes
    row["total_including_copy_seconds"]=copied.time+opstime.time+refresh.time
    row["total_including_copy_bytes"]=copied.bytes+opstime.bytes+refresh.bytes
    backend===:pse && (row["registry_equal"]=true;row["rng_unchanged"]=true)
    return row
end
function run_case(profile::Symbol,stage;output,repetitions=2,max_mutations=2_000_000)
    parameters=read_parameters(joinpath(pkgdir(AMAPSim),getproperty(INPUTS,profile)))
    row=Dict{String,Any}("profile"=>string(profile),"stage"=>Float64(stage),"full"=>Any[],"replays"=>Any[]);push!(REPORT["cases"],row)
    REPORT["environment"]=Dict("julia"=>string(VERSION),"opt_level"=>Int(Base.JLOptions().opt_level),"threads"=>Threads.nthreads(),"amapsim"=>pkgdir(AMAPSim),"pse"=>pkgdir(PSE),"pse_version"=>string(Base.pkgversion(PSE)),"mtg"=>pkgdir(MTG),"project"=>Base.active_project())
    REPORT["phase"]="full-$profile-$stage";save(output)
    reference=full_sample(parameters,stage);push!(row["full"],reference.metrics);save(output)
    for _ in 1:repetitions
        current=full_sample(parameters,stage)
        @assert current.scientific==reference.scientific && current.runtime==reference.runtime && current.registry==reference.registry
        push!(row["full"],current.metrics);save(output)
    end
    REPORT["phase"]="record-$profile-$stage";save(output)
    state=B.prepare(parameters;backend=:pse);@assert B.scientific_fingerprint(state)==reference.initial
    capture=@timed R.record!(() -> grow!(state,stage),state.topology;max_mutations)
    operations=capture.value
    @assert !R.INSTALLED[] && B.scientific_fingerprint(state)==reference.scientific
    @assert runtime_fingerprint(state)==reference.runtime && registry_fingerprint(state)==reference.registry
    TAPES[(profile,Float64(stage))]=operations
    state=nothing
    row["capture"]=metric(capture);row["capture_preserves_state_rng"]=true
    row["operation_counts"]=Dict(string(kind)=>count(op->op.kind===kind,operations) for kind in unique(op.kind for op in operations))
    row["mutation_count"]=length(operations)
    row["scientific"]=Dict("sha256"=>reference.scientific.sha256,"node_count"=>reference.scientific.node_count,"counts"=>reference.scientific.counts)
    row["runtime"]=Dict(string(k)=>v for (k,v) in pairs(reference.runtime))
    row["tape_scan"]=metric(@timed B.noop_tape_scan(operations));save(output)
    for backend in (:mtg,:mtg_dict,:pse), iteration in 0:repetitions
        REPORT["phase"]="replay-$profile-$stage-$backend-$iteration";save(output)
        result=replay_sample(parameters,operations,backend,reference.scientific,reference.initial,reference.registry)
        result["iteration"]=iteration;push!(row["replays"],result);save(output)
    end
    REPORT["phase"]="case-complete";save(output)
    return (profile,stage,mutations=length(operations),nodes=reference.scientific.node_count,state_rng_equal=true,replay_count=length(row["replays"]))
end
end
