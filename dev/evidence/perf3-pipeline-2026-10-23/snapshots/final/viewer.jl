"""Optional GLMakie front end over the bounded scientific growth controller."""
module AMAPSimGrowthViewer

include("engine.jl")
import .AMAPSimInteractiveGrowth
using GLMakie

const Engine = AMAPSimInteractiveGrowth
const GB = Engine.GB

export create_viewer, publish!, close!

coordinate(value) = string(round(value; digits=3))
milliseconds(frame, phase) = round(1000 * frame.metrics[phase]["seconds"]; digits=1)

function frame_bounds(frame)
    points = GB.coordinates(frame.mesh)
    isempty(points) && return nothing
    return ntuple(3) do dimension
        extrema(Float64(point[dimension]) for point in points)
    end
end

function fit_frame!(viewer, frame)
    bounds = frame_bounds(frame)
    bounds === nothing && return nothing
    # Padding avoids refitting for every small increment; orbit angles survive.
    padded = map(bounds) do (low, high)
        center = (low + high) / 2
        radius = max(0.75 * (high - low), 0.5)
        (center - radius, center + radius)
    end
    limits!(viewer.axis, padded[1]..., padded[2]..., padded[3]...)
    viewer.fitted_bounds[] = padded
    viewer.fitted_generation[] = frame.generation
    return nothing
end

function needs_fit(viewer, frame)
    viewer.fitted_generation[] != frame.generation && return true
    bounds = frame_bounds(frame)
    bounds === nothing && return false
    fitted = viewer.fitted_bounds[]
    return any(1:3) do dimension
        bounds[dimension][1] < fitted[dimension][1] ||
            bounds[dimension][2] > fitted[dimension][2]
    end
end

"""
    publish!(viewer, frame) -> Dict

Publish an already detached frame into the existing mesh plot. The returned
metrics cover CPU publication, history/label callbacks and any necessary camera fit.
They exclude backend rendering, synchronization and framebuffer readback.
Call on the main thread, as with all GLMakie interaction in this example.
"""
function publish!(viewer, frame::Engine.GrowthFrame)
    viewer.controller.closed && throw(ArgumentError("the viewer is closed"))
    frame.generation == viewer.controller.generation &&
        frame.profile == viewer.controller.profile || throw(ArgumentError(
            "the frame belongs to a different growth run",
        ))
    measured = @timed begin
        viewer.mesh_observable[] = frame.mesh
        viewer.published_frame[] = frame
        viewer.horizon_label.text[] =
            "Shown coordinate: $(coordinate(frame.horizon))    " *
            "Live coordinate: $(coordinate(viewer.controller.live_horizon))"
        viewer.count_label.text[] =
            "$(frame.node_count) nodes · $(length(frame.face_to_node)) triangles"
        viewer.timing_label.text[] =
            "Growth $(milliseconds(frame, "simulation")) ms   ·   " *
            "Geometry $(milliseconds(frame, "geometry")) ms   ·   " *
            "Mesh $(milliseconds(frame, "mesh")) ms"
        needs_fit(viewer, frame) && fit_frame!(viewer, frame)
        refresh_history!(viewer)
    end
    result = Engine.metric(measured)
    merge!(result, Dict{String,Any}(
        "phase"=>"display_publication", "profile"=>string(frame.profile),
        "horizon"=>frame.horizon, "generation"=>frame.generation,
    ))
    return result
end

function refresh_history!(viewer)
    viewer.refreshing_history[] = true
    try
        frames = viewer.controller.frames
        viewer.controls.history.options[] = [
            ("Coordinate $(coordinate(frame.horizon))", index)
            for (index, frame) in enumerate(frames)
        ]
        selected = findfirst(frame -> frame === viewer.published_frame[], frames)
        viewer.controls.history.i_selected[] = selected === nothing ? 0 : selected
    finally
        viewer.refreshing_history[] = false
    end
    return nothing
end

function disconnect_listeners!(viewer)
    for listener in viewer.listeners
        off(listener)
    end
    empty!(viewer.listeners)
    return nothing
end

# close(screen; reuse=false) still retains the screen in GLMakie's registry.
# This viewer owns its window, so release its context/resources exactly once.
function destroy_owned_screen!(viewer)
    viewer.screen_destroyed[] && return nothing
    viewer.screen_destroyed[] = true
    GLMakie.destroy!(viewer.screen)
    return nothing
end

"""Request cooperative shutdown; an executing scientific step may finish first."""
function close!(viewer; close_screen=true)
    viewer.close_requested[] = true
    Engine.cancel!(viewer.controller)
    if viewer.task === nothing && !viewer.controller.closed
        Engine.close!(viewer.controller)
        disconnect_listeners!(viewer)
    end
    (close_screen || viewer.task === nothing) && destroy_owned_screen!(viewer)
    return nothing
end

function request_reset!(viewer, profile)
    viewer.close_requested[] && return nothing
    Engine.cancel!(viewer.controller)
    viewer.pending_steps[] = 0
    viewer.pending_frame[] = nothing
    viewer.pending_reset[] = profile
    viewer.controls.play.label[] = "Play"
    viewer.status_label.text[] = "Preparing $(profile == :rauh ? "Rauh" : "Merisier")…"
    return nothing
end

# Complete one operation in a separate scope before the worker suspends.
# History/step temporaries can otherwise remain task-stack GC roots across
# sleep/yield, retaining an evicted frame even after its observable is replaced.
Base.@noinline function worker_iteration!(viewer)
    controller = viewer.controller
    if viewer.pending_reset[] !== nothing
        profile = viewer.pending_reset[]
        viewer.pending_reset[] = nothing
        # The worker is the only caller of reset/step/capture.
        Engine.reset!(controller; profile)
        (viewer.pending_reset[] !== nothing || viewer.close_requested[]) && return nothing
        frame = Engine.capture!(controller)
        if viewer.pending_reset[] === nothing && !viewer.close_requested[]
            publish!(viewer, frame)
            viewer.status_label.text[] = "Ready."
        end
    elseif viewer.pending_frame[] !== nothing
        frame = viewer.pending_frame[]
        viewer.pending_frame[] = nothing
        if frame.generation == controller.generation
            publish!(viewer, frame)
            viewer.status_label.text[] = "Showing a saved frame."
        end
    elseif viewer.pending_steps[] > 0 || controller.playing
        viewer.pending_steps[] = max(0, viewer.pending_steps[] - 1)
        viewer.status_label.text[] = "Growing…"
        frame = Engine.step!(controller)
        if viewer.pending_reset[] === nothing && !viewer.close_requested[]
            if frame === nothing
                viewer.status_label.text[] = "Growth limit reached. Reset to start again."
            else
                publish!(viewer, frame)
                viewer.status_label.text[] =
                    controller.next_index > length(controller.targets) ?
                    "Growth limit reached. Reset to start again." :
                    controller.playing ? "Playing." : "Paused."
            end
            viewer.controls.play.label[] = controller.playing ? "Pause" : "Play"
        end
        return controller.playing ? 0.12 : 0.025
    else
        return 0.025
    end
    return nothing
end

function worker_loop(viewer)
    controller = viewer.controller
    try
        while !viewer.close_requested[] && !controller.closed && isopen(viewer.screen)
            try
                delay = worker_iteration!(viewer)
                # No prior frame remains in the suspended outer task's scope.
                delay === nothing || sleep(delay)
            catch error
                Engine.cancel!(controller)
                viewer.pending_steps[] = 0
                viewer.controls.play.label[] = "Play"
                viewer.status_label.text[] = "Could not continue: " * sprint(showerror, error)
            end
            yield()
        end
    finally
        controller.closed || Engine.close!(controller)
        disconnect_listeners!(viewer)
        destroy_owned_screen!(viewer)
    end
    return nothing
end

"""
    create_viewer(; profile=:rauh, visible=true, start_renderloop=true, worker=true,
                    seed=1, max_horizon=3.0, step=0.25,
                    frame_capacity=4, metric_capacity=64)

Open an interactive growth example. Start Julia through Kaimon and execute
this function on its main thread. Play/Pause, Step, Reset and profile changes
are handled by one cooperative main-thread task. The history menu selects
retained detached frames and never rewinds the simulation.

Use `worker=false, start_renderloop=false` for externally driven rendering
measurements. `publish!` measures publication only; a benchmark must measure
backend rendering separately. Close with `viewer.close!()` and, when present,
wait for `viewer.task` to finish.
"""
function create_viewer(; profile::Symbol=:rauh, visible=true, start_renderloop=true,
    worker=true, seed=1, max_horizon=3.0, step=0.25,
    frame_capacity=4, metric_capacity=64)
    controller = Engine.GrowthSession(profile; seed, max_horizon, step,
        frame_capacity, metric_capacity)
    initial = Engine.capture!(controller)
    figure = Figure(; size=(1100, 820), backgroundcolor=:white)
    Label(figure[1, 1], "AMAPSim growth"; fontsize=25, halign=:left)
    axis = Axis3(figure[2, 1]; xlabel="x", ylabel="y", zlabel="z", aspect=:data)
    limits!(axis, -1.0, 1.0, -1.0, 1.0, 0.0, 2.0)
    mesh_observable = Observable(initial.mesh)
    plot = mesh!(axis, mesh_observable; color=:forestgreen)

    bar = figure[3, 1] = GridLayout()
    Label(bar[1, 1], "Profile")
    profiles = Menu(bar[1, 2]; options=[("Rauh", :rauh), ("Merisier", :merisier)],
        default=profile == :rauh ? 1 : 2, width=150)
    play = Button(bar[1, 3]; label="Play")
    step_button = Button(bar[1, 4]; label="Step")
    reset = Button(bar[1, 5]; label="Reset")
    fit = Button(bar[1, 6]; label="Fit view")
    Label(bar[2, 1], "Saved frame")
    history = Menu(bar[2, 2:6];
        options=[("Coordinate $(coordinate(initial.horizon))", 1)])
    horizon_label = Label(figure[4, 1], ""; halign=:left)
    count_label = Label(figure[5, 1], ""; halign=:left)
    timing_label = Label(figure[6, 1], ""; halign=:left)
    status_label = Label(figure[7, 1], "Ready."; halign=:left)
    Label(figure[8, 1],
        "Development coordinate is the model's virtual growth horizon. " *
        "Saved frames do not change the live plant.";
        fontsize=12, color=:gray35, halign=:left)
    screen = GLMakie.Screen(; visible, start_renderloop, title="AMAPSim growth")
    display(screen, figure)

    handle = Ref{Any}(nothing)
    task = worker ? @async(begin
        while handle[] === nothing
            yield()
        end
        worker_loop(handle[])
    end) : nothing
    controls = (; profile=profiles, play, step=step_button, reset, history, fit)
    viewer = (; fig=figure, figure, axis, screen, controller, mesh_observable, plot,
        task, controls, horizon_label, count_label, timing_label, status_label,
        published_frame=Ref{Any}(nothing), fitted_bounds=Ref{Any}(nothing),
        fitted_generation=Ref(0), refreshing_history=Ref(false),
        pending_reset=Ref{Union{Nothing,Symbol}}(nothing),
        pending_steps=Ref(0), pending_frame=Ref{Any}(nothing),
        close_requested=Ref(false), screen_destroyed=Ref(false), listeners=Any[],
        publish! = frame -> publish!(handle[], frame),
        close! = () -> close!(handle[]))
    handle[] = viewer

    push!(viewer.listeners, on(profiles.selection) do selected
        selected === nothing || request_reset!(viewer, selected)
    end)
    push!(viewer.listeners, on(play.clicks) do _
        viewer.close_requested[] && return
        if controller.playing
            Engine.cancel!(controller)
        else
            viewer.pending_steps[] = 0
            controller.playing = true
        end
        play.label[] = controller.playing ? "Pause" : "Play"
        viewer.status_label.text[] = controller.playing ? "Playing." : "Paused."
    end)
    push!(viewer.listeners, on(step_button.clicks) do _
        viewer.close_requested[] && return
        Engine.cancel!(controller)
        viewer.pending_steps[] = 1
        play.label[] = "Play"
    end)
    push!(viewer.listeners, on(reset.clicks) do _
        request_reset!(viewer, profiles.selection[])
    end)
    push!(viewer.listeners, on(history.selection) do selected
        viewer.refreshing_history[] && return
        selected === nothing && return
        viewer.close_requested[] && return
        Engine.cancel!(controller)
        viewer.pending_steps[] = 0
        viewer.pending_frame[] = Engine.select_frame(controller, selected)
        play.label[] = "Play"
    end)
    push!(viewer.listeners, on(fit.clicks) do _
        viewer.published_frame[] === nothing || fit_frame!(viewer, viewer.published_frame[])
    end)
    push!(viewer.listeners, on(events(figure).window_open) do opened
        opened || close!(viewer; close_screen=false)
    end)
    publish!(viewer, initial)
    return viewer
end

end
