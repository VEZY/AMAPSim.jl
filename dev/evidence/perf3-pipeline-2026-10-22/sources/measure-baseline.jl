"""Bounded, serial measurements of the interactive growth example.

Include and call `run_measurements` through Kaimon on thread 1 (`mt=true`).
The Kaimon parent must enforce the 600-second process deadline, including
imports and this file's inclusion. This file never launches a Julia process.
"""
module AMAPSimGrowthMeasurements

const DRIVER_STARTED_NS = time_ns()
const PACKAGE_LOAD_TIMING = @timed @eval begin
    import TOML
    import GLMakie
end
const VIEWER_INCLUDE_TIMING = @timed include(joinpath(@__DIR__, "viewer.jl"))
const Viewer = AMAPSimGrowthViewer
const Engine = Viewer.AMAPSimInteractiveGrowth

export run_measurements

const METRIC_KEYS = (
    "seconds", "compile_seconds", "recompile_seconds", "allocated_bytes",
    "allocation_count", "gc_seconds",
)
const CORE_PHASES = ("simulation", "snapshot_copy", "geometry", "mesh", "cpu_buffers")

struct MeasurementBudgetExceeded <: Exception
    phase::String
end

metric(t) = Dict{String,Any}(
    "seconds" => t.time,
    "compile_seconds" => t.compile_time,
    "recompile_seconds" => t.recompile_time,
    "allocated_bytes" => t.bytes,
    "allocation_count" => Base.gc_alloc_count(t.gcstats),
    "gc_seconds" => t.gctime,
)

function lookup(value, key::Symbol, default=nothing)
    if value isa AbstractDict
        return get(value, key, get(value, String(key), default))
    end
    return hasproperty(value, key) ? getproperty(value, key) : default
end

function first_present(value, keys::Tuple, default="unavailable")
    for key in keys
        found = lookup(value, key)
        found === nothing || return found
    end
    return default
end

function measured_phase(value, label)
    result = Dict{String,Any}()
    for key in METRIC_KEYS
        number = lookup(value, Symbol(key))
        number isa Real && isfinite(number) && number >= 0 ||
            error("$label is missing a finite nonnegative $key")
        result[key] = number
    end
    return result
end

function checkpoint(report, path)
    temporary = path * ".partial"
    open(temporary, "w") do io
        TOML.print(io, report; sorted=true)
    end
    mv(temporary, path; force=true)
    return nothing
end

function check_budget(started, soft_seconds, hard_seconds, phase)
    (time_ns() - started) / 1e9 < soft_seconds &&
        (time_ns() - DRIVER_STARTED_NS) / 1e9 < hard_seconds ||
        throw(MeasurementBudgetExceeded(phase))
    return nothing
end

function frame_observations(frame)
    values = lookup(frame, :metrics)
    values === nothing && error("a frame must expose its metrics")
    phase_values = lookup(values, :phases, values)
    phases = Dict{String,Any}()
    for name in CORE_PHASES
        phases[name] = measured_phase(lookup(phase_values, Symbol(name)), name)
    end
    return Dict{String,Any}(
        "core_phases" => phases,
        "horizon" => first_present(frame, (:horizon,), first_present(values, (:horizon, :target))),
        "node_count" => first_present(values, (:node_count, :nodecount)),
        "mesh_vertices" => first_present(values, (:mesh_vertices, :vertex_count, :vertices)),
        "mesh_faces" => first_present(values, (:mesh_faces, :face_count, :faces, :triangle_count)),
        "engine_pipeline_elapsed_seconds" => lookup(values, :pipeline_seconds, "unavailable"),
    )
end

function present_frame(viewer, frame, call_timing, frame_started;
    profile, trajectory, frame_index, call_scope)
    observed = frame_observations(frame)
    # The publisher owns one persistent mesh plot. This timer includes its
    # synchronous callbacks/host-side transfer, not completed GPU rendering.
    publication = @timed Base.invokelatest(Viewer.publish!, viewer, frame)
    # colorbuffer polls updates, renders another frame, synchronizes with GL,
    # and copies pixels to the CPU. It is deliberately NOT called readback-only
    # or GPU-only, and is not added to a separate render_frame measurement.
    rendered = @timed Base.invokelatest(GLMakie.colorbuffer, viewer.screen)
    elapsed = (time_ns() - frame_started) / 1e9
    observed["profile"] = String(profile)
    observed["trajectory"] = trajectory
    observed["sample_kind"] = trajectory == 0 ? "first_profile_trajectory" : "warm_fresh_trajectory"
    observed["frame_index"] = frame_index
    observed["engine_call_scope"] = call_scope
    observed["engine_call_including_nested_core_phases"] = metric(call_timing)
    observed["publication_call"] = metric(publication)
    observed["publisher_reported_phase"] = measured_phase(publication.value, "publication")
    observed["synchronized_render_and_readback"] = metric(rendered)
    observed["image_size"] = collect(size(rendered.value))
    observed["frame_pipeline_elapsed_seconds"] = elapsed
    return observed
end

function collection_count(controller, key)
    value = lookup(controller, key)
    return value === nothing ? "unavailable" : length(value)
end

function retained_observations(controller)
    # These traversals are intentionally outside all per-frame timers. The
    # full controller may own the architecture runtime as well as cached frames.
    return Dict{String,Any}(
        "controller_summarysize_bytes_including_owned_runtime" => Base.summarysize(controller),
        "retained_frames" => collection_count(controller, :frames),
        "retained_metric_records" => collection_count(controller, :metrics),
        "process_cumulative_peak_rss_bytes" => Sys.maxrss(),
    )
end

function context_info()
    gl = GLMakie.GLAbstraction
    result = Dict{String,Any}()
    for (label, constant) in (("vendor", :GL_VENDOR), ("renderer", :GL_RENDERER), ("version", :GL_VERSION))
        result[label] = try
            pointer = gl.glGetString(getfield(gl, constant))
            pointer == C_NULL ? "unavailable" : unsafe_string(pointer)
        catch
            "unavailable"
        end
    end
    return result
end

function close_viewer(viewer)
    outcome = Dict{String,Any}()
    # The viewer owns callback disposal as well as its controller and screen.
    owns_close = isdefined(Viewer, :close!) && applicable(Viewer.close!, viewer)
    if owns_close
        try
            Base.invokelatest(Viewer.close!, viewer)
            outcome["viewer_close"] = "completed"
        catch exception
            outcome["viewer_close"] = sprint(showerror, exception)
        end
    else
        for (label, operation) in (
            ("cancel", () -> Base.invokelatest(Engine.cancel!, viewer.controller)),
            ("controller_close", () -> Base.invokelatest(Engine.close!, viewer.controller)),
            ("screen_close", () -> Base.invokelatest(close, viewer.screen; reuse=false)),
        )
            try
                operation()
                outcome[label] = "completed"
            catch exception
                outcome[label] = sprint(showerror, exception)
            end
        end
    end
    task = lookup(viewer, :task)
    if task isa Task
        # A bounded cleanup observation, not a long-running lifecycle test.
        timedwait(() -> istaskdone(task), 2.0; pollint=0.01)
        outcome["worker_task_done"] = istaskdone(task)
        outcome["worker_task_failed"] = istaskfailed(task)
    else
        outcome["worker_task_done"] = "unavailable"
    end
    return outcome
end

function median_value(values)
    ordered = sort!(collect(values))
    middle = div(length(ordered), 2)
    return isodd(length(ordered)) ? ordered[middle + 1] :
        (ordered[middle] + ordered[middle + 1]) / 2
end

function timing_summary(rows)
    isempty(rows) && return Dict{String,Any}("samples" => 0)
    result = Dict{String,Any}("samples" => length(rows))
    for key in METRIC_KEYS
        values = [row[key] for row in rows]
        result[key] = Dict("median" => median_value(values), "min" => minimum(values), "max" => maximum(values))
    end
    return result
end

function default_output()
    directory = get(ENV, "AMAPSIM_PERF3_OUTPUT_DIR",
        joinpath(tempdir(), "amapsim-perf3-interactive-growth"))
    return get(ENV, "AMAPSIM_PERF3_OUTPUT", joinpath(directory, "measurements.toml"))
end

function summaries(rows)
    result = Dict{String,Any}()
    for profile in unique([row["profile"] for row in rows])
        selected = filter(row -> row["profile"] == profile && row["trajectory"] > 0, rows)
        by_horizon = Dict{String,Any}()
        for horizon in unique([row["horizon"] for row in selected])
            current = filter(row -> row["horizon"] == horizon, selected)
            phases = Dict{String,Any}()
            for phase in CORE_PHASES
                phases[phase] = timing_summary([row["core_phases"][phase] for row in current])
            end
            for phase in ("publication_call", "synchronized_render_and_readback")
                phases[phase] = timing_summary([row[phase] for row in current])
            end
            by_horizon[string(horizon)] = phases
        end
        result[profile] = by_horizon
    end
    return result
end

"""
    run_measurements(; output, warm_trajectories=3, profiles=(:rauh, :merisier))

Measure one declared first trajectory and three warm, freshly reset trajectories
for each profile, serially. A first trajectory for the second profile is already
primed by the preceding profile; neither is an independent cold-start ensemble.
Use Kaimon `mt=true`. The caller must enforce the hard 600-second process cap.
"""
function run_measurements(;
    output=default_output(),
    warm_trajectories::Integer=3,
    profiles=(:rauh, :merisier),
    expected_targets=collect(0.25:0.25:3.0),
    soft_seconds::Real=500.0,
    hard_seconds::Real=600.0,
)
    warm_trajectories in 1:3 || throw(ArgumentError("warm_trajectories must be in 1:3"))
    Tuple(profiles) == (:rauh, :merisier) || throw(ArgumentError("bounded profile order is Rauh then Merisier"))
    0 < soft_seconds <= 500 && soft_seconds < hard_seconds <= 600 ||
        throw(ArgumentError("measurement budgets exceed the bounded protocol"))
    output = abspath(output)
    ispath(output) && throw(ArgumentError("measurement output already exists: $output"))
    ispath(output * ".partial") && throw(ArgumentError("partial measurement output already exists"))
    mkpath(dirname(output))
    started = time_ns()
    report = Dict{String,Any}(
        "schema_version" => 1,
        "status" => "running",
        "julia_version" => string(VERSION),
        "machine" => Sys.MACHINE,
        "cpu_model" => first(Sys.cpu_info()).model,
        "active_project" => something(Base.active_project(), "unavailable"),
        "amapsim_source" => pathof(Engine.AMAPSim),
        "amapsim_version" => string(Base.pkgversion(Engine.AMAPSim)),
        "plantgeom_version" => string(Base.pkgversion(Engine.PlantGeom)),
        "glmakie_source" => pathof(GLMakie),
        "glmakie_version" => string(Base.pkgversion(GLMakie)),
        "makie_version" => string(Base.pkgversion(GLMakie.Makie)),
        "thread_id" => Threads.threadid(),
        "threads" => Threads.nthreads(),
        "opt_level" => Int(Base.JLOptions().opt_level),
        "compile_enabled" => Int(Base.JLOptions().compile_enabled),
        "inline_enabled" => Int(Base.JLOptions().can_inline),
        "warm_trajectories_per_profile" => warm_trajectories,
        "profile_order" => collect(String.(profiles)),
        "targets_excluding_initial_zero" => Float64.(expected_targets),
        "figure_size_in_logical_points" => [1100, 820],
        "physical_pixel_size_source" => "each frame image_size from actual GL colorbuffer",
        "hard_process_budget_seconds_including_driver_load" => hard_seconds,
        "soft_budget_seconds_after_run_begins" => soft_seconds,
        "package_loading" => metric(PACKAGE_LOAD_TIMING),
        "viewer_inclusion" => metric(VIEWER_INCLUDE_TIMING),
        "process_cumulative_peak_rss_bytes_at_start" => Sys.maxrss(),
        "profiles" => Dict{String,Any}(),
        "frames" => Dict{String,Any}[],
        "limits" => [
            "Descriptive serial pilot, not independent process replications or a portable frame-rate guarantee.",
            "The parent Kaimon controller must enforce the hard process deadline; this driver checks budgets between synchronous phases.",
            "First profile trajectories are retained separately; later profiles are primed by earlier work. Warm trajectories all start from freshly reset architecture state.",
            "Engine call timings contain the nested core phase timings. They must not be added together as disjoint costs.",
            "Publication includes synchronous callbacks and host transfer. colorbuffer includes polling, a full GL render, synchronization and CPU readback; it is neither pure GPU time nor readback-only.",
            "Manual screen rendering uses a paused renderloop; measurements are pipeline costs with no intentional display pacing or callback-driven growth.",
            "Controller summarysize includes its owned architecture runtime. Allocated bytes measure churn; cumulative process peak RSS does not measure current live memory, GPU memory or prove absence of leaks.",
            "Geometry may persist geometry-specific attributes. Exact architecture/RNG and incremental-versus-direct final-state validation belong to a separate correctness gate.",
        ],
    )
    checkpoint(report, output)
    active_viewer = nothing
    try
        Threads.threadid() == 1 || error("GL measurements must run on Julia thread 1 through Kaimon mt=true")
        Base.JLOptions().opt_level == 2 && Base.JLOptions().can_inline == 1 &&
            Base.JLOptions().compile_enabled == 1 ||
            error("production measurements require --compile=yes -O2 with ordinary inlining")
        for profile in profiles
            check_budget(started, soft_seconds, hard_seconds, "create_viewer")
            creation = @timed Base.invokelatest(Viewer.create_viewer;
                profile, visible=false, start_renderloop=false, worker=false)
            active_viewer = creation.value
            controller = active_viewer.controller
            targets = lookup(controller, :targets)
            targets == expected_targets || error("viewer targets differ from the declared measurement protocol")
            profile_report = Dict{String,Any}(
                "create_viewer" => metric(creation),
                "opengl_context" => context_info(),
                "first_trajectory_context" => profile == first(profiles) ?
                    "first_profile_after_package_and_viewer_loading" : "primed_after_prior_profile",
                "camera_policy" => "UI auto fit on a new generation or out-of-bounds frame; included in publication; orbit angles preserved",
                "frame_capacity" => controller.frame_capacity,
                "metric_capacity" => controller.metric_capacity,
                "maximum_retained_frames_observed" => 0,
                "maximum_retained_metric_records_observed" => 0,
                "trajectories" => Dict{String,Any}[],
            )
            report["profiles"][String(profile)] = profile_report
            for trajectory in 0:warm_trajectories
                check_budget(started, soft_seconds, hard_seconds, "reset")
                GC.gc()
                resetting = @timed Base.invokelatest(Engine.reset!, controller; profile)
                trajectory_report = Dict{String,Any}(
                    "trajectory" => trajectory,
                    "sample_kind" => trajectory == 0 ? "first_profile_trajectory" : "warm_fresh_trajectory",
                    "reset" => metric(resetting),
                    "frames_completed" => 0,
                )
                push!(profile_report["trajectories"], trajectory_report)
                for frame_index in 0:length(expected_targets)
                    check_budget(started, soft_seconds, hard_seconds, "frame")
                    frame_started = time_ns()
                    initial = iszero(frame_index)
                    engine_call = @timed (initial ?
                        Base.invokelatest(Engine.capture!, controller) :
                        Base.invokelatest(Engine.step!, controller))
                    frame = engine_call.value
                    frame === nothing && error("growth session ended before all requested horizons")
                    row = Base.invokelatest(present_frame, active_viewer, frame, engine_call, frame_started;
                        profile, trajectory, frame_index,
                        call_scope=initial ? "capture_initial_frame" : "advance_and_capture_frame")
                    expected_horizon = initial ? 0.0 : expected_targets[frame_index]
                    row["horizon"] == expected_horizon || error("captured horizon differs from requested target")
                    retained_frames = length(controller.frames)
                    retained_metrics = length(controller.metrics)
                    retained_frames <= controller.frame_capacity || error("frame cache capacity exceeded")
                    retained_metrics <= controller.metric_capacity || error("metric history capacity exceeded")
                    row["retained_frames"] = retained_frames
                    row["retained_metric_records"] = retained_metrics
                    profile_report["maximum_retained_frames_observed"] = max(
                        profile_report["maximum_retained_frames_observed"], retained_frames)
                    profile_report["maximum_retained_metric_records_observed"] = max(
                        profile_report["maximum_retained_metric_records_observed"], retained_metrics)
                    push!(report["frames"], row)
                    trajectory_report["frames_completed"] += 1
                    checkpoint(report, output)
                    println("MEASURE_FRAME profile=", profile, " trajectory=", trajectory,
                        " horizon=", row["horizon"])
                    flush(stdout)
                end
                trajectory_report["retained_after_trajectory"] = Base.invokelatest(retained_observations, controller)
                checkpoint(report, output)
            end
            check_budget(started, soft_seconds, hard_seconds, "diagnostic_stage3_png")
            image_path = joinpath(dirname(output), string(profile) * "-stage3.png")
            ispath(image_path) && error("diagnostic image already exists: $image_path")
            # save may render again. It runs only after every measured warm
            # frame for this profile, outside all per-frame timers and summaries.
            Base.invokelatest(GLMakie.save, image_path, active_viewer.figure)
            isfile(image_path) || error("diagnostic image was not written")
            profile_report["diagnostic_stage3_png"] = Dict{String,Any}(
                "path" => image_path,
                "horizon" => controller.live_horizon,
                "outside_all_frame_timers" => true,
                "scope" => "diagnostic figure export after the last warm trajectory; may render again",
            )
            profile_report["cleanup"] = Base.invokelatest(close_viewer, active_viewer)
            active_viewer = nothing
            checkpoint(report, output)
        end
        report["status"] = "complete"
    catch exception
        report["status"] = exception isa MeasurementBudgetExceeded ? "budget_exhausted" : "failed"
        report["error"] = sprint(showerror, exception)
        exception isa MeasurementBudgetExceeded || rethrow()
    finally
        if active_viewer !== nothing
            report["interrupted_viewer_cleanup"] = Base.invokelatest(close_viewer, active_viewer)
        end
        report["warm_summaries_by_profile_and_horizon"] = summaries(report["frames"])
        report["process_cumulative_peak_rss_bytes_at_end"] = Sys.maxrss()
        report["elapsed_seconds_after_run_begins"] = (time_ns() - started) / 1e9
        report["elapsed_seconds_including_driver_load"] = (time_ns() - DRIVER_STARTED_NS) / 1e9
        checkpoint(report, output)
    end
    return report
end

end # module

if abspath(PROGRAM_FILE) == @__FILE__
    Base.invokelatest(AMAPSimGrowthMeasurements.run_measurements)
end
