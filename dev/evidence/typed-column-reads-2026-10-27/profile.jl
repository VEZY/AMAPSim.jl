module NextHotspotProfile
using AMAPSim,PlantSimEngine,MultiScaleTreeGraph,Profile,TOML,Serialization
include(joinpath(pkgdir(AMAPSim),"benchmark/architecture_allocation_profile.jl"))
const A=ArchitectureAllocationProfile
const OUT="/private/tmp/amapsim-next-hotspot-20261027"
const ROOTS=[(name,replace(pkgdir(package),'\\'=>'/')) for (name,package) in (("AMAPSim",AMAPSim),("PSE",PlantSimEngine),("MTG",MultiScaleTreeGraph))]
const CONTROLS=TOML.parsefile(joinpath(pkgdir(AMAPSim),"dev/evidence/status-assembly-2026-10-27/control-fingerprints.toml"))
function check(profile,state;continuation=false)
    expected=CONTROLS[continuation ? "continuation" : "main"][string(profile)]
    @assert A.L._toml(A.fingerprints(state))==expected
    true
end
save(label,report)=open(joinpath(OUT,"cpu-"*label*".toml"),"w")do io;TOML.print(io,A.L._toml(report);sorted=true);end
function frameinfo(f)
    file=replace(string(f.file),'\\'=>'/')
    for (owner,root) in ROOTS
        startswith(file,root*"/src/") || continue
        return (owner=owner,file=owner*chopprefix(file,root),
            func=string(f.func),line=Int(f.line))
    end
    nothing
end
function phase(frames)
    lifecycle=("add_organ!","register_object!","remove_object!","reparent_object!",
        "_organ_status","_status_data!","_refresh_simulation_runtime!","refresh_bindings!")
    any(f->f.owner=="PSE" && any(n->occursin(n,f.func),lifecycle),frames) && return "creation_and_lifecycle"
    any(f->occursin("_update_axis_dimensions!",f.func) || occursin("_update_lateral_insertion_angles!",f.func) || occursin("_refresh_ended_axis_geometry!",f.func),frames) && return "dimensions_and_angles"
    any(f->occursin("_copy_apical_bud_state",f.func) || occursin("_append_development_site_records!",f.func) || occursin("_commit_branching_site_states!",f.func) ||
        (endswith(f.file,"architecture_development.jl") && (f.line in (5251,5252,5378) || 5499<=f.line<=5567)),frames) && return "copies_and_ledgers"
    any(f->endswith(f.file,"development/event_queue.jl"),frames) && return "AMAP_event_queue"
    any(f->any(n->occursin(n,f.func),("_adjacent_axis_phytomer","_branch_phyllotaxy","_physical_branching_site","_ancestor_with_symbol")),frames) && return "botanical_queries"
    any(f->f.owner=="MTG",frames) && return "other_MTG_access_and_traversal"
    isempty(frames) && return "unattributed"
    first(frames).owner=="PSE" && return "other_PSE_frames_including_Status_access"
    "other_botanical_calculations"
end
function summarize(data,lidict;stack_file)
    phases=Dict{String,Int}();sites=Dict{String,Int}();owners=Dict{String,Int}()
    functions=Dict{String,Int}();catalog=Any[];frame_ids=Dict{Any,Int}();packed=Dict{Tuple,Int}();total=0;active=0;stack=UInt[]
    function consume!()
        isempty(stack) && return
        total+=1
        frames=Any[]; is_growth=false
        for ip in stack
            for f in get(lidict,ip,Base.StackTraces.StackFrame[])
                rawfile=replace(string(f.file),'\\'=>'/'); is_growth |= endswith(rawfile,"/benchmark/parameter_layout_benchmark.jl") && string(f.func)=="grow!"
                info=frameinfo(f)
                info===nothing || push!(frames,info)
            end
        end
        empty!(stack)
        is_growth || return
        active+=1
        ids=Int[]
        for frame in frames
            id=get!(frame_ids,frame) do;push!(catalog,frame);length(catalog);end
            push!(ids,id)
        end
        signature=Tuple(ids);packed[signature]=get(packed,signature,0)+1
        key=phase(frames);phases[key]=get(phases,key,0)+1
        isempty(frames) && return
        leaf=first(frames)
        key=leaf.file*":"*string(leaf.line)*" "*first(leaf.func,100)
        sites[key]=get(sites,key,0)+1
        owners[leaf.owner]=get(owners,leaf.owner,0)+1
        for key in unique([f.file*" "*first(f.func,100) for f in frames])
            functions[key]=get(functions,key,0)+1
        end
    end
    for ip in data
        if iszero(ip); consume!(); else; push!(stack,ip); end
    end
    consume!()
    top(d,n)=[Dict("site"=>k,"samples"=>v,"percent_active"=>100*v/active)
        for (k,v) in first(sort!(collect(d);by=x->(-last(x),first(x))),min(n,length(d)))]
    open(stack_file,"w") do io;serialize(io,(frames=catalog,stack_counts=collect(packed)));end
    @assert active>0 && sum(values(phases))==active
    Dict("total_stacks"=>total,"active_growth_stacks"=>active,
        "exclusive_phase_partition"=>top(phases,20),
        "exclusive_first_project_owner"=>top(owners,20),
        "exclusive_first_project_sites"=>top(sites,50),
        "inclusive_functions_overlap"=>top(functions,50))
end
function profile_growth(state,stage)
    Profile.@profile A.B.grow!(state,stage)
    nothing
end
function run_profiles(label;cases=((:merisier,6.0,10),(:rauh,8.0,1)))
    report=Dict{String,Any}("julia"=>string(VERSION),"opt_level"=>Int(Base.JLOptions().opt_level),"source_roots"=>Dict(ROOTS),"cases"=>Any[],"complete"=>false,"partition_scope"=>"Selected grow! stacks; caller-phase partitions, not exclusive package CPU accounting")
    Profile.init(n=5_000_000,delay=0.001)
    for (profile,stage,repetitions) in cases
        row=Dict{String,Any}("profile"=>string(profile),"stage"=>stage,"timings"=>Any[],"batches"=>Any[])
        push!(report["cases"],row)
        for iteration in 0:3
            state=A.fresh(profile);GC.gc()
            start_cpu=ccall(:clock,Culong,())
            t=@timed Base.invokelatest(A.B.grow!,state,stage)
            cpu=Float64(ccall(:clock,Culong,())-start_cpu)/1_000_000.0
            check(profile,state)
            push!(row["timings"],merge(Dict("iteration"=>iteration,"cpu_seconds"=>cpu),A.L.metric(t)))
            if iteration==0
                Base.invokelatest(A.B.grow!,state,0.25)
                check(profile,state;continuation=true)
                row["continuation_equal"]=true
            end
            save(label,report)
        end
        for batch in 1:2
            Profile.clear();metrics=Any[]
            for iteration in 1:repetitions
                state=A.fresh(profile);GC.gc()
                t=@timed Base.invokelatest(profile_growth,state,stage)
                check(profile,state)
                push!(metrics,A.L.metric(t))
            end
            data,lidict=Profile.retrieve(include_meta=false)
            summary=summarize(data,lidict;stack_file=joinpath(OUT,"stacks-"*label*"-"*string(profile)*"-"*string(batch)*".jls"))
            summary["batch"]=batch;summary["repetitions"]=repetitions;summary["timings"]=metrics;summary["state_queue_rng_equal"]=true
            push!(row["batches"],summary);save(label,report)
        end
    end
    Profile.clear();report["complete"]=true;save(label,report)
    [(profile=r["profile"],samples=r["batches"][end]["active_growth_stacks"],phases=r["batches"][end]["exclusive_phase_partition"]) for r in report["cases"]]
end
end
