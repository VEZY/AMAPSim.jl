"""Bounded complete-pipeline validation. Launch through Kaimon on thread 1.

The controlling Kaimon parent owns the deadline, including package loading.
Scientific oracles and full-GC memory observations are outside frame timers.
"""
module AMAPSimPipelineValidation

const INCLUDED_NS = time_ns()
const LOADING = @timed include("measure.jl")
const M = AMAPSimGrowthMeasurements
const Viewer, Engine, GL = M.Viewer, M.Engine, M.GLMakie
using TOML, SHA, LinearAlgebra
BLAS.set_num_threads(1)
include("pipeline-oracle.jl")
include("pipeline-controls.jl")
const Oracle = PipelineOracle

function memory_snapshot(controller=nothing)
    collected = @timed begin
        GC.gc(true)
        yield()
        GC.gc(true)
    end
    # macOS ps reports current resident KiB. Sys.maxrss is a separate high-water mark.
    rss = parse(Int, strip(read(`/bin/ps -o rss= -p $(getpid())`, String))) * 1024
    result = Dict{String,Any}(
        "current_rss_bytes"=>rss, "current_rss_source"=>"macOS ps RSS KiB * 1024",
        "cumulative_peak_rss_bytes"=>Sys.maxrss(), "julia_gc_live_bytes"=>Base.gc_live_bytes(),
        "full_gc_observation"=>M.metric(collected),
    )
    if controller !== nothing
        result["controller_summarysize_bytes"] = Base.summarysize(controller)
        result["retained_frames"] = length(controller.frames)
        result["retained_metric_records"] = length(controller.metrics)
    end
    return result
end

function require(condition, label)
    condition || error("pipeline validation: " * label)
    return nothing
end

function check_deadline(hard_seconds, phase)
    (time_ns()-INCLUDED_NS)/1e9 < hard_seconds - 8 ||
        error("pipeline soft budget exhausted before " * phase)
end

function run_cycle!(viewer, oracle, profile, cycle, report, output, hard_seconds)
    controller = viewer.controller
    old_scene = pipeline_scene_weakref(controller)
    resetting = @timed Base.invokelatest(Engine.reset!, controller; profile)
    require(isempty(controller.frames) && isempty(controller.metrics), "reset clears bounded histories")
    before = Oracle.verify_live!(oracle, controller)
    buffer_refs = Any[]
    for frame_index in 0:length(controller.targets)
        check_deadline(hard_seconds, "frame")
        started = time_ns()
        initial = frame_index == 0
        call = @timed (initial ? Base.invokelatest(Engine.capture!, controller) :
            Base.invokelatest(Engine.step!, controller))
        frame = call.value
        require(frame !== nothing, "trajectory ended early")
        row = Base.invokelatest(M.present_frame, viewer, frame, call, started;
            profile, trajectory=cycle, frame_index,
            call_scope=initial ? "capture_initial_frame" : "advance_and_capture_frame")
        # Diagnostics begin only after the complete timed presentation returns.
        diagnostics = @timed begin
            live = Oracle.verify_live!(oracle, controller)
            geometry = Oracle.verify_frame!(oracle, controller, frame)
            (live=live, geometry=geometry)
        end
        row["exact_live_state"] = diagnostics.value.live
        row["exact_display_buffers"] = diagnostics.value.geometry
        row["validation_outside_frame_timers"] = M.metric(diagnostics)
        row["retained_frames"] = length(controller.frames)
        row["retained_metric_records"] = length(controller.metrics)
        require(row["retained_frames"] <= controller.frame_capacity, "frame history exceeded capacity")
        require(row["retained_metric_records"] <= controller.metric_capacity, "metrics exceeded capacity")
        require(viewer.published_frame[] === frame, "publisher did not retain current frame")
        push!(buffer_refs, pipeline_frame_weakrefs(Engine.GB, frame))
        push!(report["frames"], row)
        M.checkpoint(report, output)
        println("PIPELINE_FRAME profile=",profile," cycle=",cycle," horizon=",frame.horizon,
            " exact=true elapsed=",(time_ns()-INCLUDED_NS)/1e9)
        flush(stdout)
    end
    return (record=Dict{String,Any}("cycle"=>cycle,
        "sample_kind"=>cycle==0 ? "first_profile_priming" : "warm_fresh_trajectory",
        "reset"=>M.metric(resetting), "initial_live_guard"=>before),
        buffers=buffer_refs, previous_scene=old_scene)
end

function run_profile!(profile, oracle, report, output, hard_seconds)
    baseline_screens = Set(GL.ALL_SCREENS)
    baseline_pool = Set(GL.SCREEN_REUSE_POOL)
    creation = @timed Base.invokelatest(Viewer.create_viewer; profile,
        visible=false, start_renderloop=false, worker=false,
        seed=1, max_horizon=3.0, step=0.25, frame_capacity=2, metric_capacity=16)
    viewer = creation.value
    controller = viewer.controller
    refs = pipeline_viewer_weakrefs(viewer)
    result = Dict{String,Any}("profile"=>string(profile),"create_viewer"=>M.metric(creation),
        "opengl_context"=>M.context_info(),"frame_capacity"=>2,"metric_capacity"=>16,
        "cycles"=>Dict{String,Any}[],"screens_before"=>length(baseline_screens),
        "worker"=>false,"renderloop"=>false)
    report["profiles"][string(profile)] = result
    all_buffer_refs = Any[]
    try
        for cycle in 0:2
            check_deadline(hard_seconds, "reset")
            sample = Base.invokelatest(run_cycle!, viewer, oracle, profile, cycle,
                report, output, hard_seconds)
            memory = memory_snapshot(controller)
            # Observe through a function barrier, without rooting the targets in
            # this multi-cycle caller. Persist every horizon before a strict gate
            # can fail, so ownership and rendering retention remain distinguishable.
            lifetimes = pipeline_buffer_lifetimes(sample.buffers, controller.frame_capacity, viewer)
            retired = filter(row -> row["retired"], lifetimes)
            retained_vertices = count(row -> row["vertices_retained"], retired)
            retained_owners = count(row -> row["owners_retained"], retired)
            previous_scene_collected = pipeline_weakref_collected(sample.previous_scene)
            previous_buffers_collected = pipeline_all_buffers_collected(all_buffer_refs)
            cache_rows = filter(row -> row["vertices_retained"], retired)
            qualified_cache = retained_vertices <= 1 && all(row ->
                row["vertices_is_current_plot_positions"] &&
                row["vertices_is_current_shader_positions"] &&
                row["vertices_equal_current_published_positions"], cache_rows)
            sample.record["memory_after_cycle"] = memory
            sample.record["buffer_lifetimes_after_gc"] = lifetimes
            sample.record["retained_retired_vertex_vectors"] = retained_vertices
            sample.record["retained_retired_owner_vectors"] = retained_owners
            sample.record["retained_vertices_are_bounded_current_render_cache"] = qualified_cache
            sample.record["previous_cycle_buffer_pairs_observed"] = length(all_buffer_refs)
            sample.record["all_previous_cycle_buffers_collected"] = previous_buffers_collected
            sample.record["evicted_buffer_pairs_collected"] = count(row ->
                !row["vertices_retained"] && !row["owners_retained"], retired)
            sample.record["previous_live_scene_collected"] = previous_scene_collected
            sample.record["plot_count"] = length(viewer.axis.scene.plots)
            push!(result["cycles"], sample.record)
            M.checkpoint(report, output)
            require(qualified_cache && retained_owners == 0,
                "evicted display buffers exceed the active equal-coordinate render cache: " *
                string(retained_vertices) * " vertex vectors, " * string(retained_owners) * " owner vectors")
            require(previous_buffers_collected, "reset retains buffers from preceding cycles")
            require(previous_scene_collected, "reset retains preceding live scene")
            append!(all_buffer_refs, sample.buffers)
        end
        png = joinpath(dirname(output),string(profile)*"-stage3.png")
        # Save pixels from the owned screen, avoiding a separate save-only GL screen.
        pixels=Base.invokelatest(GL.colorbuffer,viewer.screen)
        Base.invokelatest(GL.save,png,pixels)
        refs=merge(pipeline_viewer_weakrefs(viewer),
            (frame_buffers=all_buffer_refs,plot_positions=pipeline_plot_positions_weakref(viewer)))
        result["diagnostic_png_outside_timers"] = png
    finally
        Base.invokelatest(Viewer.close!, viewer)
        require(controller.closed && isempty(controller.frames) && isempty(controller.metrics),
            "close failed to clear the controller histories")
        require(isempty(viewer.listeners) && !isopen(viewer.screen) && viewer.screen_destroyed[],
            "close failed to release callbacks/window")
        require(Set(GL.ALL_SCREENS) == baseline_screens && Set(GL.SCREEN_REUSE_POOL) == baseline_pool &&
            !(viewer.screen in GL.SCREEN_REUSE_POOL),
            "close retains the owned GL screen")
        require(viewer.screen.scene === nothing && isempty(viewer.screen.renderlist) &&
            isempty(viewer.screen.cache) && isempty(viewer.screen.cache2plot) &&
            viewer.screen.rendertask === nothing, "close retains render resources or task")
        result["cleanup"] = Dict("controller_closed"=>true,"listeners_disconnected"=>true,
            "screen_destroyed"=>true,"screens_after"=>length(GL.ALL_SCREENS),
            "render_resources_released"=>true,"unrelated_screen_registries_preserved"=>true)
    end
    return refs
end

function timing_summary(rows)
    result = M.timing_summary(rows)
    result["seconds"]["p95_nearest_rank"] = sort([row["seconds"] for row in rows])[ceil(Int,0.95length(rows))]
    return result
end

function summaries(rows)
    result = Dict{String,Any}()
    for profile in ("rauh","merisier")
        selected = [r for r in rows if r["profile"] == profile && r["trajectory"] > 0 && r["horizon"] > 0]
        isempty(selected) && continue
        phases = Dict{String,Any}()
        for phase in M.CORE_PHASES
            phases[phase] = timing_summary([r["core_phases"][phase] for r in selected])
        end
        for phase in ("engine_call_including_nested_core_phases","publication_call","synchronized_render_and_readback")
            phases[phase] = timing_summary([r[phase] for r in selected])
        end
        seconds = [r["frame_pipeline_elapsed_seconds"] for r in selected]
        phases["frame_pipeline_elapsed_seconds"] = Dict("samples"=>length(seconds),
            "median"=>M.median_value(seconds), "min"=>minimum(seconds), "max"=>maximum(seconds),
            "p95_nearest_rank"=>sort(seconds)[ceil(Int,0.95length(seconds))])
        result[profile] = phases
    end
    return result
end

function run_validation(; frozen_inputs, geometry_receipt, output, hard_seconds=557)
    require(Threads.threadid()==1, "GL requires main thread")
    require(Base.JLOptions().opt_level==2 && Base.JLOptions().can_inline==1, "ordinary O2 required")
    require(0 < hard_seconds <= 1200, "hard budget exceeds authorization")
    require(!ispath(output), "output must be new")
    report = Dict{String,Any}("schema_version"=>1,"status"=>"running",
        "julia_version"=>string(VERSION), "amapsim_source"=>pathof(Engine.AMAPSim),
        "glmakie_source"=>pathof(GL),"glmakie_version"=>string(Base.pkgversion(GL)),
        "plantgeom_source"=>pathof(Engine.PlantGeom),
        "active_project"=>Base.active_project(),"thread_id"=>Threads.threadid(),
        "execution_scope"=>"serial manual driver on main thread; available Julia threads recorded separately",
        "load_path"=>copy(LOAD_PATH), "threads"=>Threads.nthreads(),"opt_level"=>Int(Base.JLOptions().opt_level),
        "inline_enabled"=>Int(Base.JLOptions().can_inline),
        "profile_order"=>["rauh","merisier"],"targets"=>collect(0.0:0.25:3.0),
        "seed"=>1,"geometry_seed"=>0,"warm_cycles_per_profile"=>2,
        "hard_validation_budget_seconds"=>hard_seconds,"module_loading"=>M.metric(LOADING),
        "frames"=>Dict{String,Any}[],"profiles"=>Dict{String,Any}(),
        "limits"=>[
            "One bounded serial GL pilot, two warm repetitions per horizon, descriptive p95; not a frame-rate guarantee.",
            "Frame timers exclude oracles, full-GC memory observations, report I/O and screenshots.",
            "Nested engine/core timers overlap. colorbuffer renders, synchronizes and reads pixels back; it is not pure GPU time or input-to-screen latency.",
            "Current RSS and GC live bytes include compiler, GL caches and validation fixtures. Cumulative peak RSS never measures current retention; VRAM is not measured.",
            "Workers and actual Observable controls are checked separately from manual serial frame measurements.",
            "Actual capture geometry RNG is internal; unchanged geometry source retains preceding104pair qualification, plus new reference RNG checks.",
            "An equal-coordinate render cache may own at most one retired vertex vector, identical to both current plot and shader positions and equal to published coordinates. Every retired owner vector, all preceding-cycle buffers after reset, and all frame/plot buffers after Figure replacement must collect.",
            "Makie's latest CURRENT_FIGURE may retain its destroyed Screen via backend callbacks. Resources release immediately; old Figure scene and Screen must collect after guarded replacement of the owned current Figure."])
    paths = [joinpath(@__DIR__,n) for n in ("validate_pipeline.jl","pipeline-oracle.jl",
        "pipeline-controls.jl","measure.jl","viewer.jl","engine.jl","Project.toml","Manifest.toml")]
    push!(paths, frozen_inputs, frozen_inputs*".toml", geometry_receipt)
    hashes = Dict(path=>bytes2hex(sha256(read(path))) for path in paths)
    report["source_sha256_before"] = hashes
    M.checkpoint(report, output)
    oracle=nothing
    try
        loading = @timed Oracle.create_oracle(frozen_inputs,geometry_receipt)
        oracle=loading.value
        report["oracle_preparation_outside_frame_timers"] = M.metric(loading)
        report["memory_after_oracle_load"] = memory_snapshot()
        for profile in (:rauh,:merisier)
            check_deadline(hard_seconds,"create viewer")
            refs=Base.invokelatest(run_profile!,profile,oracle,report,output,hard_seconds)
            memory=memory_snapshot()
            closed=pipeline_viewer_lifetimes(GL,refs)
            result=report["profiles"][string(profile)]
            result["memory_after_close_before_figure_replacement"] = memory
            result["lifetimes_after_close"] = closed
            M.checkpoint(report,output)
            require(closed["controller_collected"] && closed["source_scene_collected"],
                "closed profile retains its live controller/scene")
            require(closed["screen_collected"] || closed["current_figure_is_owned"],
                "destroyed screen retained independently of owned current Figure")
            result["figure_replacement"] = pipeline_replace_owned_figure!(GL,refs)
            result["memory_after_close_and_release"] = memory_snapshot()
            released=pipeline_viewer_lifetimes(GL,refs)
            released["all_frame_buffers_collected"] = pipeline_all_buffers_collected(refs.frame_buffers)
            released["plot_and_shader_positions_collected"] = pipeline_plot_positions_collected(refs.plot_positions)
            result["lifetimes_after_figure_replacement"] = released
            M.checkpoint(report,output)
            require(all(released[name] for name in ("controller_collected","source_scene_collected",
                "figure_scene_collected","screen_collected","all_frame_buffers_collected",
                "plot_and_shader_positions_collected")),
                "closed profile retains Figure/Screen/controller/scene after current Figure replacement")
            result["closed_controller_scene_screen_collected"] = true
            result["closed_figure_scene_screen_collected_after_replacement"] = true
            M.checkpoint(report,output)
        end
        check_deadline(hard_seconds,"controls")
        controls=Base.invokelatest(validate_pipeline_controls,Viewer,
            joinpath(dirname(output),"controls.toml"))
        report["controls"] = controls
        report["memory_after_controls"] = memory_snapshot()
        warm=[r for r in report["frames"] if r["trajectory"]>0]
        for r in warm
            for phase in values(r["core_phases"])
                require(phase["compile_seconds"]==phase["recompile_seconds"]==0,"warm core compilation remains")
            end
            for name in ("engine_call_including_nested_core_phases","publication_call","synchronized_render_and_readback")
                phase=r[name]
                require(phase["compile_seconds"]==phase["recompile_seconds"]==0,"warm display compilation remains")
            end
        end
        report["status"] = "passed_complete_pipeline"
    catch exception
        report["status"]="failed"
        report["error"]=sprint(showerror,exception)
        rethrow()
    finally
        if oracle !== nothing
            Oracle.close_oracle!(oracle)
            report["oracle"] = Oracle.oracle_summary(oracle)
        end
        report["warm_positive_horizon_summaries"] = summaries(report["frames"])
        report["source_sha256_after"] = Dict(path=>bytes2hex(sha256(read(path))) for path in paths)
        report["source_files_unchanged"] = hashes == report["source_sha256_after"]
        report["elapsed_seconds_including_module_load"] = (time_ns()-INCLUDED_NS)/1e9
        M.checkpoint(report,output)
        require(report["source_files_unchanged"],"source changed during measurement")
    end
    return report
end

end # module
