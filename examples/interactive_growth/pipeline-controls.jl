# Include only in a fresh, Kaimon-controlled main-thread graphics child.
# No model parameters or RNG are authored here: controls invoke the real viewer.
import TOML

function pipeline_control_rss()
    current = try
        parse(Int, strip(read(`ps -o rss= -p $(getpid())`, String))) * 1024
    catch
        -1
    end
    live = isdefined(Base, :gc_live_bytes) ? Base.gc_live_bytes() : -1
    return Dict{String,Any}("current_process_rss_bytes" => current,
        "julia_gc_live_bytes" => live,
        "process_cumulative_peak_rss_bytes" => Sys.maxrss())
end

function pipeline_control_gc()
    GC.gc(true)
    yield()
    GC.gc(true)
    return nothing
end

# Construct and inspect WeakRefs in non-inlined scopes. In a diagnostics caller,
# temporary property/indexing results can remain GC roots beyond their apparent
# last use, especially under O0. The observer must not pin its own targets.
Base.@noinline function pipeline_frame_weakrefs(GB, frame)
    vertices, owners = GB.coordinates(frame.mesh), frame.face_to_node
    return (horizon=frame.horizon, vertices=WeakRef(vertices), owners=WeakRef(owners),
        vertex_type=string(typeof(vertices)), owner_type=string(typeof(owners)),
        vertices_mutable=ismutable(vertices), owners_mutable=ismutable(owners),
        vertex_count=length(vertices), owner_count=length(owners))
end

Base.@noinline function pipeline_published_weakrefs(GB, viewer)
    return pipeline_frame_weakrefs(GB, viewer.published_frame[])
end

Base.@noinline function pipeline_viewer_weakrefs(viewer)
    return (screen=WeakRef(viewer.screen), controller=WeakRef(viewer.controller),
        source_scene=WeakRef(viewer.controller.topology.scene),
        figure_scene=WeakRef(viewer.figure.scene))
end

Base.@noinline function pipeline_viewer_lifetimes(GL, refs)
    current = GL.Makie.current_figure()
    return Dict{String,Any}(
        "controller_collected"=>refs.controller.value === nothing,
        "source_scene_collected"=>refs.source_scene.value === nothing,
        "figure_scene_collected"=>refs.figure_scene.value === nothing,
        "screen_collected"=>refs.screen.value === nothing,
        "current_figure_is_owned"=>current !== nothing && current.scene === refs.figure_scene.value,
    )
end

# The latest Figure strongly owns backend callbacks referencing a destroyed
# Screen. Replace only our own closed Figure, using ordinary Makie construction;
# never clear or replace an unrelated current Figure. No GL screen is created.
Base.@noinline function pipeline_replace_owned_figure!(GL, refs)
    return lock(GL.Makie.CURRENT_FIGURE_LOCK) do
        current = GL.Makie.current_figure()
        owned = current !== nothing && current.scene === refs.figure_scene.value
        owned && GL.Figure(; size=(16,16))
        return Dict("replaced_owned_current_figure"=>owned,
            "unrelated_current_figure_preserved"=>!owned)
    end
end

Base.@noinline function pipeline_scene_weakref(controller)
    return WeakRef(controller.topology.scene)
end

Base.@noinline pipeline_weakref_collected(ref) = ref.value === nothing

# Observe backend arrays only in a short scope: equal-valued published meshes
# may reuse the first positions array in Makie's ComputePipeline nodes.
Base.@noinline function pipeline_plot_positions_weakref(viewer)
    return (positions=WeakRef(viewer.plot[:positions][]),
        shader_positions=WeakRef(viewer.plot[:positions_transformed_f32c][]))
end

Base.@noinline function pipeline_all_buffers_collected(refs)
    return all(ref -> ref.vertices.value === nothing && ref.owners.value === nothing, refs)
end

Base.@noinline function pipeline_plot_positions_collected(refs)
    return refs.positions.value === nothing && refs.shader_positions.value === nothing
end

Base.@noinline function pipeline_buffer_lifetimes(refs, retained_capacity, viewer)
    positions = viewer.plot[:positions][]
    shader_positions = viewer.plot[:positions_transformed_f32c][]
    # GeometryBasics exposes mesh position as the coordinates vertex attribute.
    current = viewer.published_frame[].mesh.position
    retired_count=max(0,length(refs)-retained_capacity)
    rows=Dict{String,Any}[]
    for (index,ref) in enumerate(refs)
        push!(rows,Dict{String,Any}("frame_index"=>index-1,"horizon"=>ref.horizon,
            "retired"=>index<=retired_count,
            "vertices_retained"=>ref.vertices.value !== nothing,
            "owners_retained"=>ref.owners.value !== nothing,
            "vertices_is_current_plot_positions"=>ref.vertices.value !== nothing && ref.vertices.value === positions,
            "vertices_is_current_shader_positions"=>ref.vertices.value !== nothing && ref.vertices.value === shader_positions,
            "vertices_equal_current_published_positions"=>ref.vertices.value !== nothing && isequal(ref.vertices.value,current),
            "vertex_type"=>ref.vertex_type,"owner_type"=>ref.owner_type,
            "vertices_mutable"=>ref.vertices_mutable,"owners_mutable"=>ref.owners_mutable,
            "vertex_count"=>ref.vertex_count,"owner_count"=>ref.owner_count))
    end
    return rows
end

function pipeline_control_run(Viewer, profile)
    GL = Viewer.GLMakie
    Engine = Viewer.Engine
    Observables = GL.Observables
    checks = String[]
    resets = Dict{String,Any}[]
    require(condition, label) = condition ? push!(checks, label) :
        error("pipeline control check failed: " * string(profile) * ": " * label)
    function waitfor(predicate, label)
        timedwait(predicate, 15.0; pollint=0.01) == :ok ||
            error("pipeline control timed out: " * string(profile) * ": " * label)
    end
    function ready(v, generation, selected)
        frame = v.published_frame[]
        return v.controller.generation == generation && frame !== nothing &&
            frame.generation == generation && frame.profile == selected &&
            frame.horizon == 0.0 && v.pending_reset[] === nothing &&
            !v.controller.busy
    end
    function record_reset(v, label)
        pipeline_control_gc()
        row = pipeline_control_rss()
        merge!(row, Dict{String,Any}("label" => label,
            "profile" => string(v.controller.profile),
            "generation" => v.controller.generation,
            "controller_summarysize_bytes" => Base.summarysize(v.controller),
            "retained_frame_summarysize_bytes" => Base.summarysize(v.controller.frames),
            "retained_metric_summarysize_bytes" => Base.summarysize(v.controller.metrics),
            "frames" => length(v.controller.frames),
            "metrics" => length(v.controller.metrics)))
        push!(resets, row)
        require(length(v.controller.frames) <= v.controller.frame_capacity,
            label * " preserves frame bound")
        require(length(v.controller.metrics) <= v.controller.metric_capacity,
            label * " preserves metric bound")
        return nothing
    end
    baseline_screens = Set(GL.ALL_SCREENS)
    baseline_pool = Set(GL.SCREEN_REUSE_POOL)
    v = Base.invokelatest(Viewer.create_viewer; profile, visible=false,
        start_renderloop=false, worker=true, max_horizon=0.5, step=0.25,
        frame_capacity=2, metric_capacity=3)
    viewer_refs = pipeline_viewer_weakrefs(v)
    initial_buffer_refs = pipeline_published_weakrefs(Engine.GB, v)
    screen_ref, controller_ref = viewer_refs.screen, viewer_refs.controller
    evicted_owners_ref = initial_buffer_refs.owners
    old_scene_ref = viewer_refs.source_scene
    handles = copy(v.listeners)
    previous_generation = v.controller.generation
    plot_count = length(v.axis.scene.plots)
    closed = false
    report = Dict{String,Any}("profile" => string(profile),
        "initial_screens" => length(baseline_screens),
        "initial_reuse_pool" => length(baseline_pool),
        "reset_memory" => resets)
    try
        require(v.task isa Task && !istaskdone(v.task), "real worker task is active")
        require(length(handles) == 7, "seven viewer-owned callbacks registered")
        require(length(v.controller.frames) == 1 && length(v.controller.metrics) == 1,
            "initial capture retained once")

        v.controls.step.clicks[] += 1
        waitfor(() -> v.published_frame[].horizon == 0.25 &&
            !v.controller.busy, "step")
        require(v.controller.live_horizon == 0.25, "Step advances one complete target")
        require(v.controls.history.selection[] == 2, "history selects latest frame")
        rng_before = copy(Engine.AMAPSim.PlantSimEngine.model_status(
            v.controller.model, v.controller.topology.plant).rng)
        v.controls.history.i_selected[] = 1
        waitfor(() -> v.published_frame[].horizon == 0.0, "history")
        require(v.controller.live_horizon == 0.25, "history does not rewind live model")
        rng_after = copy(Engine.AMAPSim.PlantSimEngine.model_status(
            v.controller.model, v.controller.topology.plant).rng)
        require(isequal(rng_before, rng_after), "history preserves complete architecture RNG")
        v.controls.play.clicks[] += 1
        waitfor(() -> v.controller.live_horizon == 0.5 &&
            !v.controller.playing && !v.controller.busy &&
            v.published_frame[].horizon == 0.5, "play to end")
        require(length(v.axis.scene.plots) == plot_count, "playback reuses one plot")
        require(length(v.controller.frames) == 2, "history evicts beyond two frames")
        pipeline_control_gc()
        report["evicted_initial_owner_vector_released"] = pipeline_weakref_collected(evicted_owners_ref)
        require(report["evicted_initial_owner_vector_released"], "evicted payload is collectible")

        # Invoke the actual Reset button, preserving the accepted profile/seed.
        generation = v.controller.generation
        v.controls.reset.clicks[] += 1
        waitfor(() -> ready(v, generation + 1, profile), "Reset button")
        require(v.controller.next_index == 1 && !v.controller.playing,
            "Reset starts a fresh stopped run")
        require(length(v.controller.frames) == 1 && length(v.controller.metrics) == 1,
            "Reset drops prior frame and metric history")
        record_reset(v, "reset_button")
        report["original_scene_released_after_reset"] = pipeline_weakref_collected(old_scene_ref)

        # Manual pause after a complete asynchronous scientific step.
        v.controls.play.clicks[] += 1
        waitfor(() -> v.controller.live_horizon >= 0.25 &&
            !v.controller.busy, "play before pause")
        require(v.controller.playing, "Play remains active before terminal target")
        v.controls.play.clicks[] += 1
        require(!v.controller.playing && v.controls.play.label[] == "Play",
            "Pause callback acknowledges stopped playback")
        accepted = v.controller.live_horizon
        sleep(0.18)
        require(v.controller.live_horizon == accepted && !v.controller.busy,
            "Pause retains the accepted complete-step boundary")

        # Exercise menu index -> selection -> registered profile callback.
        alternate = profile === :rauh ? :merisier : :rauh
        generation = v.controller.generation
        v.controls.profile.i_selected[] = alternate === :rauh ? 1 : 2
        waitfor(() -> ready(v, generation + 1, alternate), "profile menu")
        require(v.controller.profile === alternate, "profile menu rebuilds selected model")
        require(length(v.axis.scene.plots) == plot_count, "profile change keeps one plot")
        record_reset(v, "profile_menu")
        generation = v.controller.generation
        v.controls.profile.i_selected[] = profile === :rauh ? 1 : 2
        waitfor(() -> ready(v, generation + 1, profile), "profile menu return")
        record_reset(v, "profile_menu_return")

        generation = v.controller.generation
        for i in 1:10
            Base.invokelatest(Viewer.request_reset!, v, isodd(i) ? alternate : profile)
        end
        waitfor(() -> ready(v, generation + 1, profile), "coalesced resets")
        require(v.controller.generation == generation + 1,
            "ten queued reset requests coalesce to latest")
        record_reset(v, "coalesced_reset_requests")
        require(v.controller.generation > previous_generation,
            "all reset generations advance monotonically")
    finally
        Base.invokelatest(Viewer.close!, v)
        waitfor(() -> istaskdone(v.task), "worker closure")
        closed = true
    end
    require(closed && istaskdone(v.task) && !istaskfailed(v.task),
        "worker terminates without failure")
    require(v.controller.closed && !v.controller.playing && !v.controller.busy,
        "controller closed and idle")
    require(isempty(v.controller.frames) && isempty(v.controller.metrics),
        "closed controller clears bounded histories")
    require(isempty(v.listeners), "owned listener handles cleared")
    require(all(handles) do handle
        all(entry -> last(entry) !== handle.f, Observables.listeners(handle.observable))
    end, "every owned callback is disconnected")
    require(!isopen(v.screen), "screen is closed")
    require(!(v.screen in GL.ALL_SCREENS) && !(v.screen in GL.SCREEN_REUSE_POOL),
        "owned screen removed from global screen registries")
    require(Set(GL.ALL_SCREENS) == baseline_screens &&
        Set(GL.SCREEN_REUSE_POOL) == baseline_pool,
        "unrelated screen registries preserved exactly")
    require(v.screen.scene === nothing && isempty(v.screen.renderlist) &&
        isempty(v.screen.cache) && isempty(v.screen.cache2plot),
        "screen scene and render caches cleared")
    require(v.screen.rendertask === nothing, "screen has no render task")
    report["makie_current_figure_retains_owned_closed_figure"] =
        GL.Makie.current_figure() === v.figure
    report["checks"] = checks
    report["check_count"] = length(checks)
    report["status"] = "passed"
    empty!(handles) # Callback closures must not pin the viewer during weak checks.
    return report, (; screen=screen_ref, controller=controller_ref)
end

function validate_pipeline_controls(Viewer, output)
    Threads.threadid() == 1 || error("pipeline controls require Kaimon mt=true/thread 1")
    started = time_ns()
    profiles = Dict{String,Any}[]
    for profile in (:rauh, :merisier)
        # Function boundary releases timed values, controller/viewer locals and
        # callbacks before full-GC collectability observations are taken.
        row, refs = Base.invokelatest(pipeline_control_run, Viewer, profile)
        pipeline_control_gc()
        row["screen_collectible_after_scope"] = pipeline_weakref_collected(refs.screen)
        row["controller_collectible_after_scope"] = pipeline_weakref_collected(refs.controller)
        row["post_scope_memory"] = pipeline_control_rss()
        push!(profiles, row)
        println("PIPELINE_CONTROLS profile=", profile, " checks=", row["check_count"])
        flush(stdout)
    end
    report = Dict{String,Any}("status" => "passed", "profiles" => profiles,
        "check_count" => sum(row["check_count"] for row in profiles),
        "elapsed_seconds" => (time_ns() - started) / 1e9,
        "limits" => [
            "Two short worker lifecycles, not long-term leak or GPU-memory qualification.",
            "Buttons and menu indices invoke real Observable callbacks; no manual usability claim.",
            "Pause is cooperative between complete scientific steps.",
            "RSS is current ps RSS in KiB converted to bytes; maxrss is a separate cumulative peak.",
            "Makie retains its latest current Figure; this bounded global retention is reported and not cleared by the helper.",
            "Post-scope WeakRefs are observations; registry, task, callback and bounded-history assertions are the required lifecycle gates.",
        ])
    open(output, "w") do io
        TOML.print(io, report; sorted=true)
    end
    println("PIPELINE_CONTROLS_COMPLETE checks=", report["check_count"])
    flush(stdout)
    return report
end
