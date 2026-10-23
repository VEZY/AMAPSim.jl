const PROBE_BOOT=time_ns()
using TOML
include("/Users/rvezy/Documents/dev/AMAPSim/AMAPSim.jl/examples/interactive_growth/viewer.jl")
include("/Users/rvezy/Documents/dev/AMAPSim/AMAPSim.jl/examples/interactive_growth/pipeline-controls.jl")
const Viewer=AMAPSimGrowthViewer
const GL=Viewer.GLMakie
Base.@noinline function probe_closed_viewer(profile)
    baseline=Set(GL.ALL_SCREENS)
    v=Base.invokelatest(Viewer.create_viewer;profile,visible=false,start_renderloop=false,worker=false,
        max_horizon=0.5,step=0.25,frame_capacity=2,metric_capacity=3)
    refs=(figure=WeakRef(v.figure),screen=WeakRef(v.screen),controller=WeakRef(v.controller),scene=WeakRef(v.controller.topology.scene))
    Base.invokelatest(Viewer.close!,v)
    cleanup=Dict("screen_destroyed"=>v.screen_destroyed[],"screen_closed"=>!isopen(v.screen),
        "registry_preserved"=>Set(GL.ALL_SCREENS)==baseline,"pool_removed"=>!(v.screen in GL.SCREEN_REUSE_POOL),
        "render_caches_empty"=>v.screen.scene===nothing && isempty(v.screen.renderlist) && isempty(v.screen.cache) && isempty(v.screen.cache2plot),
        "callbacks_empty"=>isempty(v.listeners),"controller_closed"=>v.controller.closed)
    @assert all(values(cleanup))
    return refs,cleanup
end
Base.@noinline function probe_observe(refs)
    pipeline_control_gc()
    return Dict("figure_collected"=>refs.figure.value===nothing,"screen_collected"=>refs.screen.value===nothing,
        "controller_collected"=>refs.controller.value===nothing,"source_scene_collected"=>refs.scene.value===nothing,
        "current_figure_is_closed_figure"=>GL.Makie.current_figure()===refs.figure.value,
        "screen_registry_count"=>length(GL.ALL_SCREENS))
end
Base.@noinline function probe_replace_figure()
    f=GL.Figure()
    return WeakRef(f)
end
report=Dict{String,Any}("status"=>"running","julia_version"=>string(VERSION),"opt_level"=>Int(Base.JLOptions().opt_level),
    "threads"=>Threads.nthreads(),"active_project"=>Base.active_project(),"rows"=>Dict{String,Any}[])
first_refs,first_cleanup=Base.invokelatest(probe_closed_viewer,:rauh)
first_current=Base.invokelatest(probe_observe,first_refs)
push!(report["rows"],Dict("profile"=>"rauh","cleanup"=>first_cleanup,"after_close_current"=>first_current))
@assert first_current["controller_collected"] && first_current["source_scene_collected"]
second_refs,second_cleanup=Base.invokelatest(probe_closed_viewer,:merisier)
first_replaced=Base.invokelatest(probe_observe,first_refs)
second_current=Base.invokelatest(probe_observe,second_refs)
report["rows"][1]["after_next_viewer"]=first_replaced
push!(report["rows"],Dict("profile"=>"merisier","cleanup"=>second_cleanup,"after_close_current"=>second_current))
replacement=Base.invokelatest(probe_replace_figure)
second_replaced=Base.invokelatest(probe_observe,second_refs)
report["rows"][2]["after_next_figure"]=second_replaced
report["replacement_current_figure_preserved"]=!pipeline_weakref_collected(replacement)
report["elapsed_seconds_including_imports"]=(time_ns()-PROBE_BOOT)/1e9
report["status"]=all(first_replaced[k] && second_replaced[k] for k in ("figure_collected","screen_collected","controller_collected","source_scene_collected")) ? "passed_replacement_collection" : "failed_replacement_collection"
open(joinpath(ENV["AMAPSIM_PERF3_OUTPUT_DIR"],"figure-probe.toml"),"w") do io
    TOML.print(io,report;sorted=true)
end
println("FIGURE_PROBE ",report["status"]," seconds=",report["elapsed_seconds_including_imports"])
@assert report["status"]=="passed_replacement_collection"
