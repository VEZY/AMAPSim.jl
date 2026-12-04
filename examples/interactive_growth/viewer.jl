"""Optional GLMakie front end over the bounded scientific growth controller."""
module AMAPSimGrowthViewer

include("engine.jl")
import .AMAPSimInteractiveGrowth
include("editor.jl")
import .AMAPSimParameterEditor
using GLMakie

const Engine = AMAPSimInteractiveGrowth
const GB = Engine.GB

export create_viewer, create_editor_viewer, create_coupled_viewer, publish!, close!, request_editor!, editor_iteration!

"""Open the native light–carbon comparison, loading its models on first use."""
function create_coupled_viewer(; kwargs...)
    if !isdefined(@__MODULE__, :AMAPSimCoupledViewer)
        Base.include(@__MODULE__, joinpath(@__DIR__, "coupled_viewer.jl"))
    end
    # Resolve the new module binding inside the latest world too.
    return Base.invokelatest(() -> AMAPSimCoupledViewer.create_viewer(; kwargs...))
end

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

const Editor = AMAPSimParameterEditor

function editor_control_values(viewer)
    controls = viewer.controls
    return (fpa=strip(controls.fpa.displayed_string[]),
        patch=strip(controls.patch.displayed_string[]),
        length_scale=strip(controls.length_scale.displayed_string[]),
        diameter_scale=strip(controls.diameter_scale.displayed_string[]),
        seed=strip(controls.seed.displayed_string[]),
        horizon=strip(controls.horizon.displayed_string[]))
end

"""Queue one editor operation for its sole worker, snapshotting the visible inputs."""
function request_editor!(viewer, action::Symbol)
    viewer.close_requested[] && return false
    if viewer.busy[] || viewer.pending[] !== nothing
        viewer.status_label.text[] = "An operation is running. Wait before requesting another."
        return false
    end
    action in (:open, :run, :reset_draft, :accept, :save, :load, :fit) ||
        throw(ArgumentError("unknown editor action"))
    viewer.pending[] = (action=action, values=editor_control_values(viewer))
    viewer.status_label.text[] = action === :run ? "Running baseline and draft…" : "Working…"
    return true
end

function set_editor_controls!(viewer)
    state, controls = viewer.state, viewer.controls
    controls.fpa.stored_string[] = state.baseline.path
    controls.fpa.displayed_string[] = state.baseline.path
    for (control, value) in ((controls.length_scale, state.draft.length_scale),
        (controls.diameter_scale, state.draft.diameter_scale),
        (controls.seed, state.settings.seed), (controls.horizon, state.settings.horizon))
        control.stored_string[] = string(value)
        control.displayed_string[] = string(value)
    end
    return nothing
end

function set_visible_draft!(state, values)
    seed = tryparse(UInt64, values.seed)
    seed === nothing && throw(ArgumentError("seed must be a nonnegative integer"))
    horizon = tryparse(Float64, values.horizon)
    horizon === nothing && throw(ArgumentError("development horizon must be a number"))
    Editor.set_draft!(state; length_scale=values.length_scale,
        diameter_scale=values.diameter_scale, seed, horizon)
    return nothing
end

function fit_editor!(viewer)
    frames = [run.frame for run in (viewer.state.baseline_run, viewer.state.candidate)
        if run !== nothing]
    bounds = filter(!isnothing, frame_bounds.(frames))
    isempty(bounds) && return nothing
    padded = ntuple(3) do dimension
        low = minimum(bound[dimension][1] for bound in bounds)
        high = maximum(bound[dimension][2] for bound in bounds)
        center = (low + high) / 2
        radius = max(0.65 * (high - low), 0.5)
        (center - radius, center + radius)
    end
    for axis in viewer.axes
        limits!(axis, padded[1]..., padded[2]..., padded[3]...)
    end
    return nothing
end

function refresh_editor!(viewer; fit=false)
    state = viewer.state
    for (observable, run) in zip(viewer.meshes, (state.baseline_run, state.candidate))
        observable[] = run === nothing ? Engine.empty_mesh() : run.frame.mesh
    end
    candidate = state.candidate
    viewer.run_label.text[] = candidate === nothing ?
        "No simulated draft. Choose Run to compare at the same horizon." :
        "Shown: horizon $(coordinate(candidate.settings.horizon)), seed $(candidate.settings.seed) · " *
        "draft length ×$(candidate.edits.length_scale), diameter ×$(candidate.edits.diameter_scale) · " *
        candidate.frame.metrics["display_symbols"]
    accepted = state.accepted
    viewer.accepted_label.text[] = accepted === nothing ? "Accepted: none" :
        "Accepted: horizon $(coordinate(accepted.settings.horizon)), seed $(accepted.settings.seed) · " *
        "length ×$(accepted.edits.length_scale), diameter ×$(accepted.edits.diameter_scale)"
    fit && fit_editor!(viewer)
    return nothing
end

"""Execute one queued editor action; failed input/run preserves the accepted result."""
Base.@noinline function editor_iteration!(viewer)
    viewer.pending[] === nothing && return nothing
    operation = viewer.pending[]
    viewer.pending[] = nothing
    viewer.busy[] = true
    try
        state, action, values = viewer.state, operation.action, operation.values
        if action === :open
            Editor.open_fpa!(state, values.fpa)
            set_editor_controls!(viewer)
            refresh_editor!(viewer)
            viewer.status_label.text[] = "FPA opened. Set multipliers, then Run."
        elseif action === :run
            set_visible_draft!(state, values)
            Editor.run_draft!(state)
            viewer.close_requested[] || refresh_editor!(viewer; fit=true)
            viewer.status_label.text[] = "Run complete. Compare, then Accept to save it."
        elseif action === :reset_draft
            Editor.reset_draft!(state)
            set_editor_controls!(viewer)
            viewer.status_label.text[] = "Draft reset. Run again to update the comparison."
        elseif action === :accept
            set_visible_draft!(state, values)
            Editor.accept!(state)
            refresh_editor!(viewer)
            viewer.status_label.text[] = "Candidate accepted. Save accepted patch to keep it."
        elseif action === :save
            Editor.save_patch!(state, values.patch)
            viewer.status_label.text[] = "Accepted patch saved. The source FPA is unchanged."
        elseif action === :load
            Editor.load_patch!(state, values.patch)
            set_editor_controls!(viewer)
            refresh_editor!(viewer)
            viewer.status_label.text[] = "Patch loaded into the draft. Run to reproduce it."
        elseif action === :fit
            fit_editor!(viewer)
            viewer.status_label.text[] = "Both views use the same spatial limits."
        end
    catch error
        viewer.status_label.text[] = "Could not complete: " * sprint(showerror, error)
    finally
        viewer.busy[] = false
        viewer.close_requested[] && viewer.task === nothing && release_editor!(viewer)
    end
    return nothing
end

function release_editor!(viewer)
    viewer.closed[] && return nothing
    viewer.closed[] = true
    viewer.pending[] = nothing
    viewer.state.baseline_run = viewer.state.candidate = viewer.state.accepted = nothing
    viewer.state.baseline = nothing
    foreach(mesh -> mesh[] = Engine.empty_mesh(), viewer.meshes)
    disconnect_listeners!(viewer)
    destroy_owned_screen!(viewer)
    return nothing
end

function close_editor!(viewer; close_screen=true)
    viewer.close_requested[] = true
    viewer.pending[] = nothing
    viewer.task === nothing && !viewer.busy[] && release_editor!(viewer)
    # The worker releases observables before destroying their GL resources.
    # An executing run completes cooperatively before that cleanup.
    return nothing
end

function editor_worker_loop(viewer)
    try
        while !viewer.close_requested[] && isopen(viewer.screen)
            editor_iteration!(viewer)
            sleep(0.025)
        end
    finally
        release_editor!(viewer)
    end
    return nothing
end

"""
    create_editor_viewer(; path=..., seed=1, horizon=1.0, visible=true,
                          start_renderloop=true, worker=true)

Open the small FPA editor on Kaimon's main thread. Two positive dimensionless
multipliers scale the initial-organ length/diameter curves; historical length
units are centimetres. Baseline and candidate are fresh runs at the same seed
and development horizon. Patches preserve base-file SHA256 and accepted edits.
The existing `create_viewer` remains the progressive-growth example.
"""
function create_editor_viewer(; path=joinpath(pkgdir(Engine.AMAPSim), Engine.INPUTS[:rauh]),
    seed=1, horizon=1.0, visible=true, start_renderloop=true, worker=true)
    state = Editor.EditorState(; seed, horizon)
    Editor.open_fpa!(state, path)
    figure = Figure(; size=(1280, 940), backgroundcolor=:white)
    Label(figure[1, 1], "AMAPSim · compare a parameter draft";
        fontsize=23, halign=:left)
    source_bar = figure[2, 1] = GridLayout()
    Label(source_bar[1, 1:2], "FPA file"; halign=:left)
    # Fixed-width fields must tell the layout their width. Otherwise their
    # viewport can extend into the labels/buttons of adjacent grid cells.
    fpa = Textbox(source_bar[2, 1]; stored_string=state.baseline.path,
        width=1060, tellwidth=true, halign=:left)
    open_button = Button(source_bar[2, 2]; label="Open FPA")
    edit_bar = figure[3, 1] = GridLayout()
    Label(edit_bar[1, 1], "Initial organ length ×")
    length_scale = Textbox(edit_bar[1, 2]; stored_string="1.0", width=90)
    Label(edit_bar[1, 3], "Initial organ diameter ×")
    diameter_scale = Textbox(edit_bar[1, 4]; stored_string="1.0", width=90)
    Label(edit_bar[1, 5], "Seed")
    seed_control = Textbox(edit_bar[1, 6]; stored_string=string(seed), width=90)
    Label(edit_bar[1, 7], "Horizon (0, 3]")
    horizon_control = Textbox(edit_bar[1, 8]; stored_string=string(horizon), width=90)
    panels = figure[4, 1] = GridLayout()
    baseline_axis = Axis3(panels[1, 1]; title="Baseline FPA", aspect=:data,
        xlabel="x (cm)", ylabel="y (cm)", zlabel="z (cm)")
    candidate_axis = Axis3(panels[1, 2]; title="Last simulated draft", aspect=:data,
        xlabel="x (cm)", ylabel="y (cm)", zlabel="z (cm)")
    for axis in (baseline_axis, candidate_axis)
        limits!(axis, -1.0, 1.0, -1.0, 1.0, 0.0, 2.0)
    end
    meshes = (Observable(Engine.empty_mesh()), Observable(Engine.empty_mesh()))
    plots = (mesh!(baseline_axis, meshes[1]; color=:forestgreen),
        mesh!(candidate_axis, meshes[2]; color=:darkorange))
    actions = figure[5, 1] = GridLayout()
    run = Button(actions[1, 1]; label="Run baseline + draft")
    reset_draft = Button(actions[1, 2]; label="Reset draft")
    accept = Button(actions[1, 3]; label="Accept candidate")
    fit = Button(actions[1, 4]; label="Fit both views")
    patch_bar = figure[6, 1] = GridLayout()
    Label(patch_bar[1, 1:3], "Patch (.toml)"; halign=:left)
    patch = Textbox(patch_bar[2, 1]; stored_string=joinpath(pwd(), "amapsim-edits.toml"),
        width=850, tellwidth=true, halign=:left)
    save = Button(patch_bar[2, 2]; label="Save accepted patch")
    load = Button(patch_bar[2, 3]; label="Load patch")
    run_label = Label(figure[7, 1], ""; halign=:left)
    accepted_label = Label(figure[8, 1], "Accepted: none"; halign=:left)
    status_label = Label(figure[9, 1], "FPA opened. Set multipliers, then Run."; halign=:left)
    Label(figure[10, 1],
        "Multipliers preserve curve shapes and scale all physiological ages. " *
        "Horizon is model development time. Loading a patch stages a draft; Run reproduces it.";
        fontsize=12, color=:gray35, halign=:left, word_wrap=true)
    screen = GLMakie.Screen(; visible, start_renderloop, title="AMAPSim parameter comparison")
    display(screen, figure)
    handle = Ref{Any}(nothing)
    task = worker ? @async(begin
        while handle[] === nothing
            yield()
        end
        editor_worker_loop(handle[])
    end) : nothing
    controls = (; fpa, open=open_button, length_scale, diameter_scale,
        seed=seed_control, horizon=horizon_control, run, reset_draft, accept, fit, patch, save, load)
    viewer = (; fig=figure, figure, screen, state, axes=(baseline_axis, candidate_axis),
        meshes, plots, controls, run_label, accepted_label, status_label,
        pending=Ref{Any}(nothing), busy=Ref(false), closed=Ref(false),
        close_requested=Ref(false), screen_destroyed=Ref(false), listeners=Any[], task,
        request! = action -> request_editor!(handle[], action),
        close! = () -> close_editor!(handle[]))
    handle[] = viewer
    for (button, action) in ((open_button, :open), (run, :run), (reset_draft, :reset_draft),
        (accept, :accept), (fit, :fit), (save, :save), (load, :load))
        push!(viewer.listeners, on(button.clicks) do _
            request_editor!(viewer, action)
        end)
    end
    # Keep zoom/pan synchronized too: independent target limits would display
    # the two plants at different scales after an ordinary camera interaction.
    syncing = Ref(false)
    for name in (:azimuth, :elevation, :targetlimits), (from, to) in
        ((baseline_axis, candidate_axis), (candidate_axis, baseline_axis))
        push!(viewer.listeners, on(getproperty(from, name)) do value
            syncing[] && return
            syncing[] = true
            try
                getproperty(to, name)[] = value
            finally
                syncing[] = false
            end
        end)
    end
    push!(viewer.listeners, on(events(figure).window_open) do opened
        opened || close_editor!(viewer; close_screen=false)
    end)
    refresh_editor!(viewer)
    return viewer
end

end
