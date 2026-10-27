using AMAPSim, PlantSimEngine, MultiScaleTreeGraph, Profile, TOML
include(joinpath(pkgdir(AMAPSim), "benchmark/architecture_allocation_profile.jl"))
const A = ArchitectureAllocationProfile
const OUT = "/private/tmp/amapsim-full-cpu-20261027"
const ROOTS = [(name, replace(pkgdir(package), '\\'=>'/')) for (name,package) in
    (("AMAPSim",AMAPSim),("PSE",PlantSimEngine),("MTG",MultiScaleTreeGraph))]
const CONTROL = TOML.parsefile(joinpath(pkgdir(AMAPSim),
    "dev/evidence/status-assembly-2026-10-27/control-fingerprints.toml"))["main"]["rauh"]
const REPORT = Dict{String,Any}("timings"=>Any[], "profiles"=>Any[],
    "julia"=>string(VERSION),"opt_level"=>Int(Base.JLOptions().opt_level),
    "source_roots"=>Dict(ROOTS),"profile"=>"rauh","stage"=>8,
    "scope"=>"Complete architecture including native dimensions, excluding mesh/light/physiology; sampling partitions are not package-exclusive CPU accounts")
save() = open(joinpath(OUT,"cpu.toml"),"w") do io
    TOML.print(io,A.L._toml(REPORT); sorted=true)
end
function check(state)
    @assert A.L._toml(A.fingerprints(state)) == CONTROL
    true
end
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
        (endswith(f.file,"architecture_development.jl") && (f.line in (5235,5236,5362) || 5483<=f.line<=5559)),frames) && return "copies_and_ledgers"
    any(f->endswith(f.file,"development/event_queue.jl"),frames) && return "AMAP_event_queue"
    any(f->any(n->occursin(n,f.func),("_adjacent_axis_phytomer","_branch_phyllotaxy","_physical_branching_site","_ancestor_with_symbol")),frames) && return "botanical_queries"
    any(f->f.owner=="MTG",frames) && return "other_MTG_access_and_traversal"
    isempty(frames) && return "unattributed"
    first(frames).owner=="PSE" && return "other_PSE_frames_including_Status_access"
    "other_botanical_calculations"
end
function summarize(data,lidict)
    phases=Dict{String,Int}();sites=Dict{String,Int}();owners=Dict{String,Int}()
    functions=Dict{String,Int}();total=0;active=0;stack=UInt[]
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
    Dict("total_stacks"=>total,"active_growth_stacks"=>active,
        "exclusive_phase_partition"=>top(phases,20),
        "exclusive_first_project_owner"=>top(owners,20),
        "exclusive_first_project_sites"=>top(sites,50),
        "inclusive_functions_overlap"=>top(functions,50))
end
function profile_growth(state)
    Profile.clear()
    Profile.@profile A.B.grow!(state,8.0)
    nothing
end
function run_diagnostic()
    for iteration in 0:1
        state=A.fresh(:rauh);GC.gc()
        t=@timed A.B.grow!(state,8.0)
        check(state)
        push!(REPORT["timings"],merge(Dict("iteration"=>iteration),A.L.metric(t)))
        save()
    end
    Profile.init(n=3_000_000,delay=0.001)
    for iteration in 1:2
        state=A.fresh(:rauh);GC.gc()
        t=@timed profile_growth(state)
        data,lidict=Profile.retrieve(include_meta=false)
        check(state)
        summary=summarize(data,lidict)
        summary["iteration"]=iteration
        summary["timing"]=A.L.metric(t)
        summary["state_queue_rng_equal"]=true
        push!(REPORT["profiles"],summary)
        save()
    end
    Profile.clear()
    REPORT["complete"]=true;save()
    (state_queue_rng_equal=true,output=joinpath(OUT,"cpu.toml"),
        timings=REPORT["timings"],phases=REPORT["profiles"][end]["exclusive_phase_partition"])
end
run_diagnostic()
