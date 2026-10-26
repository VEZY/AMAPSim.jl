"""Include via Kaimon, then call SmallAllocationProfile.before().

Architecture only; no process is launched. The Kaimon controller must enforce
an external process deadline. Import, setup, fingerprints and report writes
are outside growth clocks. Set AMAPSIM_ALLOCATION_OUTPUT to a fresh directory.
"""
module SmallAllocationProfile
using AMAPSim, Random, Serialization, SHA, TOML, Profile
import PlantSimEngine as PSE
import MultiScaleTreeGraph as MTG
include(joinpath(pkgdir(AMAPSim),"benchmark/perf1_baseline.jl"))
const OUT = get(ENV, "AMAPSIM_ALLOCATION_OUTPUT") do
    mktempdir()
end
mkpath(OUT)
const REPORT = Dict{String,Any}("samples"=>Any[],"profiles"=>Any[])
const STATES = Dict{Int,Any}()
const PARAMS = AMAPSim.read_parameters(joinpath(pkgdir(AMAPSim),"test/fixtures/rauh_stage2_extended_profile_replay/rauh_stage2/input.fpa"))
function save()
    open(joinpath(OUT,"report.toml.partial"),"w") do io
        TOML.print(io,REPORT;sorted=true)
    end
    mv(joinpath(OUT,"report.toml.partial"),joinpath(OUT,"report.toml");force=true)
end
function prepared(stage)
    topology=Base.invokelatest(AMAPSim.build_initial_topology,PARAMS;stage=0)
    model=Base.invokelatest(AMAPSim.build_model,topology;parameters=PARAMS,seed=1,development_increment=0.0)
    return (;topology,model)
end
function signature(state)
    nodes=MTG.traverse(state.topology.scene,identity)
    ids=Dict(UInt64(MTG.node_id(n))=>i for (i,n) in enumerate(nodes))
    io=IOBuffer(); serializer=Serialization.Serializer(io)
    serialize(serializer,AMAPSimPerf1.ATTRIBUTES)
    counts=Dict{String,Int}()
    for n in nodes
        p=MTG.parent(n);a=MTG.node_attributes(n)
        attributes=map(k->get(a,k,nothing),AMAPSimPerf1.ATTRIBUTES)
        serialize(serializer,(parent=p===nothing ? 0 : ids[UInt64(MTG.node_id(p))],
            link=MTG.link(n),symbol=MTG.symbol(n),index=MTG.index(n),scale=MTG.scale(n),attributes))
        key=string(MTG.symbol(n));counts[key]=get(counts,key,0)+1
    end
    status=PSE.model_status(state.model,state.topology.plant)
    for event in status.event_trace
        serialize(serializer,AMAPSimPerf1.canonical(event,ids))
    end
    for site in status.development_sites
        serialize(serializer,AMAPSimPerf1.canonical(site,ids))
    end
    for key in sort!(collect(keys(status.branching_site_states)))
        serialize(serializer,(AMAPSimPerf1.canonical(key,ids,"node_id"),AMAPSimPerf1.canonical(status.branching_site_states[key],ids)))
    end
    for event in sort!(collect(values(status.event_queue.events));by=AMAPSim.event_priority)
        serialize(serializer,AMAPSimPerf1.canonical(event,ids))
    end
    serialize(serializer,(status.development_time,status.processed_events))
    rngio=IOBuffer();serialize(rngio,copy(status.rng))
    return Dict("state_sha256"=>bytes2hex(sha256(take!(io))),"rng_sha256"=>bytes2hex(sha256(take!(rngio))),
        "node_count"=>length(nodes),"event_count"=>length(status.event_trace),"counts"=>counts)
end
metric(t)=Dict("seconds"=>t.time,"compile_seconds"=>t.compile_time,"recompile_seconds"=>t.recompile_time,
    "allocated_bytes"=>t.bytes,"allocation_count"=>Base.gc_alloc_count(t.gcstats),"gc_seconds"=>t.gctime)
function measure(stage,label;check=true)
    REPORT["phase"]="$label-$stage";save();state=prepared(stage);GC.gc()
    t=@timed Base.invokelatest(AMAPSim.advance_to!,state.model,Float64(stage);outputs=:none)
    row=merge(Dict{String,Any}("stage"=>stage,"label"=>label),metric(t));push!(REPORT["samples"],row);save()
    if check
        sig=signature(state)
        if haskey(STATES,stage);@assert sig==STATES[stage];else;STATES[stage]=sig;end
        row["signature"]=sig;row["state_rng_equal"]=true;save()
    end
    @info "Measured" stage label seconds=t.time bytes=t.bytes allocations=Base.gc_alloc_count(t.gcstats)
    return row
end
function profile_allocations(stage)
    REPORT["phase"]="profile-$stage";save();state=prepared(stage);GC.gc();Profile.Allocs.clear()
    t=@timed Profile.Allocs.@profile sample_rate=0.0001 Base.invokelatest(AMAPSim.advance_to!,state.model,Float64(stage);outputs=:none)
    allocations=Profile.Allocs.fetch().allocs
    roots=(pkgdir(AMAPSim),pkgdir(PSE),pkgdir(MTG))
    types=Dict{Any,Tuple{Int,Int}}();frames=Dict{String,Tuple{Int,Int}}();stacks=Dict{String,Tuple{Int,Int}}()
    for a in allocations
        n,b=get(types,a.type,(0,0));types[a.type]=(n+1,b+a.size)
        fs=filter(f->any(r->startswith(string(f.file),r),roots),a.stacktrace)
        names=map(f->string(f.func," @ ",f.file,":",f.line),first(fs,min(6,length(fs))))
        frame=isempty(names) ? "outside selected packages" : first(names)
        n,b=get(frames,frame,(0,0));frames[frame]=(n+1,b+a.size)
        stack=join(names," ← ");n,b=get(stacks,stack,(0,0));stacks[stack]=(n+1,b+a.size)
    end
    function rows(table,by;limit=40)
        [Dict("label"=>first(string(k),min(350,length(string(k)))),"samples"=>n,"bytes"=>b)
            for (k,(n,b)) in first(sort!(collect(table);by=x->last(x)[by],rev=true),min(limit,length(table)))]
    end
    result=merge(Dict{String,Any}("stage"=>stage,"sample_rate"=>0.0001,"sample_count"=>length(allocations),
        "sampled_bytes"=>sum(a.size for a in allocations),"types_by_count"=>rows(types,1),"types_by_bytes"=>rows(types,2),
        "frames_by_count"=>rows(frames,1),"frames_by_bytes"=>rows(frames,2),"stacks_by_count"=>rows(stacks,1;limit=20)),metric(t))
    @assert signature(state)==STATES[stage]
    result["state_rng_equal"]=true;push!(REPORT["profiles"],result);save();Profile.Allocs.clear()
    return result
end
function before()
    REPORT["environment"]=Dict("julia"=>string(VERSION),"opt_level"=>Int(Base.JLOptions().opt_level),"threads"=>Threads.nthreads(),
        "amapsim"=>pkgdir(AMAPSim),"pse"=>pkgdir(PSE),"pse_version"=>string(Base.pkgversion(PSE)),"mtg"=>pkgdir(MTG),
        "project"=>Base.active_project(),"source_sha256"=>bytes2hex(sha256(read(joinpath(pkgdir(AMAPSim),"src/models/architecture_development.jl")))))
    measure(3,"prime";check=false);measure(8,"prime";check=false);measure(8,"before")
    profile_allocations(8);REPORT["phase"]="before-complete";save()
    return (samples=REPORT["samples"],profile_complete=true)
end
end
