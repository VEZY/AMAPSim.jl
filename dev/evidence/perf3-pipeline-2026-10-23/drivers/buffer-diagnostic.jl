# Synthetic display-buffer lifetime probe. Function-only: caller owns includes,
# Kaimon/main-thread execution, exception handling and external process deadline.
import TOML

function bufferdiag_gc()
    GC.gc(true)
    yield()
    GC.gc(true)
    return nothing
end

function bufferdiag_remember!(refs, frame, index, GB)
    vertices, owners = GB.coordinates(frame.mesh), frame.face_to_node
    push!(refs, (index=index, horizon=frame.horizon,
        vertices=WeakRef(vertices), owners=WeakRef(owners),
        vertex_type=string(typeof(vertices)), owner_type=string(typeof(owners)),
        vertices_mutable=ismutable(vertices), owners_mutable=ismutable(owners),
        vertex_count=length(vertices), owner_count=length(owners)))
    return nothing
end

function bufferdiag_observe(refs, label)
    bufferdiag_gc()
    rows = Dict{String,Any}[]
    for entry in refs
        push!(rows, Dict{String,Any}("index"=>entry.index, "horizon"=>entry.horizon,
            "vertex_type"=>entry.vertex_type, "owner_type"=>entry.owner_type,
            "vertices_mutable"=>entry.vertices_mutable, "owners_mutable"=>entry.owners_mutable,
            "vertex_count"=>entry.vertex_count, "owner_count"=>entry.owner_count,
            "vertices_retained"=>entry.vertices.value !== nothing,
            "owners_retained"=>entry.owners.value !== nothing))
    end
    return Dict{String,Any}("phase"=>label, "buffers"=>rows,
        "retained_vertex_vectors"=>count(row->row["vertices_retained"], rows),
        "retained_owner_vectors"=>count(row->row["owners_retained"], rows),
        "gc_live_bytes"=>Base.gc_live_bytes(), "cumulative_peak_rss_bytes"=>Sys.maxrss())
end

function bufferdiag_publish!(Viewer, viewer, refs)
    Engine, GB = Viewer.Engine, Viewer.GB
    for index in 1:6
        x = Float32(index)
        vertices = GB.Point3f[GB.Point3f(x,0,0),GB.Point3f(x+1,0,0),GB.Point3f(x,1,0)]
        faces = GB.GLTriangleFace[GB.GLTriangleFace(1,2,3)]
        mesh = GB.Mesh(vertices, faces)
        owners = Int[1000+index]
        metrics = deepcopy(viewer.published_frame[].metrics)
        frame = Engine.GrowthFrame(viewer.controller.profile, index/4,
            viewer.controller.generation, mesh, owners, 1, metrics)
        Engine.bounded_push!(viewer.controller.frames, frame, viewer.controller.frame_capacity)
        Engine.bounded_push!(viewer.controller.metrics, metrics, viewer.controller.metric_capacity)
        bufferdiag_remember!(refs, frame, index, GB)
        Base.invokelatest(Viewer.publish!,viewer,frame)
        Base.invokelatest(Viewer.GLMakie.colorbuffer,viewer.screen)
    end
    return nothing
end

function bufferdiag_reset!(Viewer, viewer)
    Base.invokelatest(Viewer.Engine.reset!,viewer.controller)
    frame=Base.invokelatest(Viewer.Engine.capture!,viewer.controller)
    Base.invokelatest(Viewer.publish!,viewer,frame)
    Base.invokelatest(Viewer.GLMakie.colorbuffer,viewer.screen)
    return nothing
end

function bufferdiag_scope(Viewer, report)
    GL = Viewer.GLMakie
    baseline=Set(GL.ALL_SCREENS)
    viewer=Base.invokelatest(Viewer.create_viewer; profile=:rauh,visible=false,
        start_renderloop=false,worker=false,max_horizon=0.5,step=0.25,
        frame_capacity=2,metric_capacity=3)
    refs=Any[]
    scope_refs=(screen=WeakRef(viewer.screen), controller=WeakRef(viewer.controller))
    try
        bufferdiag_remember!(refs,viewer.published_frame[],0,Viewer.GB)
        Base.invokelatest(bufferdiag_publish!,Viewer,viewer,refs)
        report["retained_history_frames"]=length(viewer.controller.frames)
        report["retained_metric_records"]=length(viewer.controller.metrics)
        push!(report["observations"],bufferdiag_observe(refs,"six_published_before_close"))
        Base.invokelatest(bufferdiag_reset!,Viewer,viewer)
        push!(report["observations"],bufferdiag_observe(refs,"after_reset_with_viewer_retained"))
    finally
        Base.invokelatest(Viewer.close!,viewer)
        report["close"] = Dict{String,Any}("controller_closed"=>viewer.controller.closed,
            "listeners_cleared"=>isempty(viewer.listeners),"screen_closed"=>!isopen(viewer.screen),
            "screen_destroyed"=>viewer.screen_destroyed[],
            "screen_registry_restored"=>Set(GL.ALL_SCREENS)==baseline,
            "retained_history_frames"=>length(viewer.controller.frames),
            "retained_metric_records"=>length(viewer.controller.metrics))
    end
    push!(report["observations"],bufferdiag_observe(refs,"after_close_with_viewer_retained"))
    report["current_figure_is_closed_viewer_figure"] = GL.Makie.current_figure() === viewer.figure
    return refs,scope_refs
end

function buffer_diagnostic(Viewer, output)
    Threads.threadid()==1 || error("buffer diagnostic requires thread1")
    !ispath(output) || error("buffer diagnostic output already exists")
    started=time_ns()
    report=Dict{String,Any}("status"=>"running", "scope"=>
        "Six synthetic nonempty meshes plus the initial real empty display mesh; no biological trajectory or performance qualification.",
        "opt_level"=>Int(Base.JLOptions().opt_level), "inline_enabled"=>Int(Base.JLOptions().can_inline),
        "observations"=>Dict{String,Any}[])
    try
        refs,scope_refs=Base.invokelatest(bufferdiag_scope,Viewer,report)
        push!(report["observations"],bufferdiag_observe(refs,"after_scope_release"))
        report["screen_collected_after_scope"] = scope_refs.screen.value === nothing
        report["controller_collected_after_scope"] = scope_refs.controller.value === nothing
        report["status"]="completed_observation"
    catch exception
        report["status"]="failed"
        report["error"]=sprint(showerror,exception)
        rethrow()
    finally
        report["elapsed_seconds"]=(time_ns()-started)/1e9
        open(output,"w") do io
            TOML.print(io,report;sorted=true)
        end
        println("BUFFER_DIAGNOSTIC status=",report["status"]," elapsed=",report["elapsed_seconds"])
        flush(stdout)
    end
    return report
end
