"""Optional two-pane display of independent light–carbon–growth simulations."""
module AMAPSimCoupledViewer

using GLMakie

const Parent = parentmodule(@__MODULE__)
if !isdefined(Parent, :AMAPSimCoupledGrowth)
    Base.include(Parent, joinpath(@__DIR__, "coupled.jl"))
end
const C = getfield(Parent, :AMAPSimCoupledGrowth)
const Engine = getfield(Parent, :Engine)

export create_viewer, request!, iteration!, publish!, select_frame!, close!

const FIELDS = (
    :seed, :steps, :horizon, :abundant_reserve, :limited_reserve,
    :density, :leaf_width_ratio, :construction_cost,
)

number(value) = string(round(Float64(value); sigdigits=6))
profile_name(profile) = profile === :rauh ? "Rauh" : "Merisier"

function control_values(viewer)
    return merge((profile=viewer.controls.profile.selection[],),
        NamedTuple{FIELDS}(Tuple(strip(getproperty(viewer.controls, name).displayed_string[])
            for name in FIELDS)))
end

function settings(values)
    return C.Settings(values.profile;
        seed=values.seed, steps=values.steps, horizon=values.horizon,
        abundant_reserve_gC=values.abundant_reserve,
        limited_reserve_gC=values.limited_reserve,
        density_gDM_per_cm3=values.density,
        leaf_width_per_native_diameter=values.leaf_width_ratio,
        construction_cost_gC_per_gDM=values.construction_cost)
end

function same_settings(left, right)
    return all(getproperty(left, name) == getproperty(right, name)
        for name in fieldnames(typeof(left)))
end

function refresh_draft!(viewer)
    comparison = viewer.state.comparison
    comparison === nothing && return nothing
    matches = try
        same_settings(settings(control_values(viewer)), comparison.settings)
    catch
        false
    end
    viewer.draft_label.text[] = matches ?
        "Inputs match the displayed comparison." :
        "Inputs differ from the displayed run. Choose Run to compare these settings."
    return nothing
end

function inputs_changed!(viewer)
    (viewer.refreshing_controls[] || viewer.close_requested[]) && return nothing
    viewer.request_generation[] += 1
    viewer.pending[] = nothing
    C.cancel!(viewer.state)
    refresh_draft!(viewer)
    viewer.status_label.text[] = viewer.busy[] ?
        "Inputs changed. Cancelling after the current complete interval…" :
        "Inputs changed; the last complete comparison remains visible."
    return nothing
end

function set_preset!(viewer, profile)
    preset = C.preset(profile)
    values = (seed=preset.seed, steps=preset.steps, horizon=preset.horizon,
        abundant_reserve=preset.abundant_reserve_gC,
        limited_reserve=preset.limited_reserve_gC,
        density=preset.density_gDM_per_cm3,
        leaf_width_ratio=preset.leaf_width_per_native_diameter,
        construction_cost=preset.construction_cost_gC_per_gDM)
    viewer.refreshing_controls[] = true
    try
        for name in FIELDS
            control = getproperty(viewer.controls, name)
            control.stored_string[] = string(getproperty(values, name))
            control.displayed_string[] = string(getproperty(values, name))
        end
    finally
        viewer.refreshing_controls[] = false
    end
    inputs_changed!(viewer)
    return nothing
end

function ledger_text(frame)
    ledger = frame.ledger
    return "Initial $(number(ledger.initial_reserve_gC)) gC  ·  " *
        "+net $(number(ledger.positive_net_gC)) gC  ·  " *
        "−net $(number(ledger.negative_net_gC)) gC\n" *
        "Construction $(number(ledger.construction_gC)) gC  ·  " *
        "Reserve $(number(ledger.reserve_gC)) gC\n" *
        "Balance residual $(number(ledger.balance_residual_gC)) gC\n" *
        "$(ledger.potential_organ_count) potential organs  ·  " *
        "$(ledger.realized_organ_count) constructed  ·  " *
        "$(ledger.underfunded_organ_count) underfunded\n" *
        "$(frame.leaf_count) visible leaves  ·  " *
        "Living mass $(number(ledger.living_dry_mass_gDM)) gDM  ·  " *
        "Removed $(number(ledger.removed_dry_mass_gDM)) gDM"
end

function fit!(viewer)
    comparison = viewer.state.comparison
    comparison === nothing && return nothing
    selected = C.select_frame(viewer.state, viewer.published_frameindex[])
    bounds = filter(!isnothing,
        [Parent.frame_bounds(selected.abundant), Parent.frame_bounds(selected.limited)])
    isempty(bounds) && return nothing
    padded = ntuple(3) do dimension
        low = minimum(bound[dimension][1] for bound in bounds)
        high = maximum(bound[dimension][2] for bound in bounds)
        center = (low + high) / 2
        radius = max(0.65 * (high - low), 1e-3)
        (center - radius, center + radius)
    end
    for axis in viewer.axes
        limits!(axis, padded[1]..., padded[2]..., padded[3]...)
    end
    return nothing
end

"""Publish only detached captures at one shared endpoint; no model runs here."""
function publish!(viewer; fit=false)
    viewer.closed[] && throw(ArgumentError("the coupled viewer is closed"))
    comparison = viewer.state.comparison
    comparison === nothing && return nothing
    selected = C.select_frame(viewer.state, viewer.published_frameindex[])
    for (mesh, label, frame) in zip(viewer.meshes, viewer.ledger_labels,
            (selected.abundant, selected.limited))
        mesh[] = frame.mesh
        label.text[] = ledger_text(frame)
    end
    accepted = comparison.settings
    frame = selected.abundant
    viewer.axes[1].title[] = "Abundant · initial $(number(accepted.abundant_reserve_gC)) gC"
    viewer.axes[2].title[] = "Limited · initial $(number(accepted.limited_reserve_gC)) gC"
    viewer.run_label.text[] =
        "Shown: $(profile_name(accepted.profile)), seed $(accepted.seed) · " *
        "interval $(frame.step)/$(accepted.steps) ($(number(frame.physical_seconds / 3600)) h) · " *
        "virtual stage $(number(frame.horizon))/$(number(accepted.horizon))\n" *
        "Density $(number(accepted.density_gDM_per_cm3)) gDM/cm³ · construction " *
        "$(number(accepted.construction_cost_gC_per_gDM)) gC/gDM · " *
        "native length unit $(number(accepted.metres_per_native_unit)) m · " *
        "lamina width / native diameter $(number(accepted.leaf_width_per_native_diameter))"
    viewer.refreshing_history[] = true
    try
        viewer.controls.history.range[] = 0:accepted.steps
        set_close_to!(viewer.controls.history, frame.step)
    finally
        viewer.refreshing_history[] = false
    end
    viewer.history_label.text[] = "Shared interval: $(frame.step)/$(accepted.steps)"
    underfunded = maximum(frame.ledger.underfunded_organ_count
        for frame in comparison.abundant.frames)
    viewer.reference_label.text[] = underfunded == 0 ?
        "Abundant run: all potential construction funded at every saved endpoint." :
        "Reference also has underfunded organs; increase its reserve for an abundant comparison."
    refresh_draft!(viewer)
    fit && fit!(viewer)
    return selected
end

function select_frame!(viewer, index::Integer)
    viewer.close_requested[] && return false
    viewer.state.comparison === nothing && return false
    C.select_frame(viewer.state, index)
    viewer.published_frameindex[] = Int(index)
    publish!(viewer)
    return true
end

"""Queue a fresh comparison, reset the draft, or cancel cooperatively."""
function request!(viewer, action::Symbol=:run)
    viewer.close_requested[] && return false
    if action === :run
        viewer.request_generation[] += 1
        C.cancel!(viewer.state)
        viewer.pending[] = (generation=viewer.request_generation[], values=control_values(viewer))
        viewer.status_label.text[] = viewer.busy[] ?
            "Latest settings queued; cancelling the earlier run after its current interval…" :
            "Comparison queued…"
    elseif action in (:defaults, :reset)
        set_preset!(viewer, viewer.controls.profile.selection[])
        viewer.status_label.text[] = "Profile defaults restored. Choose Run; the prior comparison is retained."
    elseif action === :cancel
        viewer.request_generation[] += 1
        viewer.pending[] = nothing
        C.cancel!(viewer.state)
        viewer.status_label.text[] = "Cancellation requested; the last complete comparison is retained."
    elseif action === :fit
        fit!(viewer)
    else
        throw(ArgumentError("unknown coupled viewer action"))
    end
    return true
end

"""Execute the latest snapshot; input errors and failed runs retain the display."""
Base.@noinline function iteration!(viewer)
    viewer.pending[] === nothing && return nothing
    operation = viewer.pending[]
    viewer.pending[] = nothing
    viewer.busy[] = true
    try
        accepted = settings(operation.values)
        viewer.status_label.text[] = "Running independent abundant and limited simulations; first use compiles the models…"
        timed = @timed Base.invokelatest(C.compare!, viewer.state, accepted;
            cancelled=() -> viewer.close_requested[] ||
                operation.generation != viewer.request_generation[], runner=viewer.runner)
        comparison = timed.value
        if comparison !== nothing && !viewer.close_requested[] &&
                operation.generation == viewer.request_generation[]
            viewer.published_frameindex[] = length(comparison.abundant.frames)
            publish!(viewer; fit=true)
            viewer.status_label.text[] =
                "Comparison complete in $(number(timed.time)) s " *
                "(including $(number(timed.compile_time)) s compilation). " *
                "The history selects saved endpoints only."
        elseif !viewer.close_requested[] && viewer.pending[] === nothing
            viewer.status_label.text[] = "Run cancelled; the previous complete comparison remains visible."
        end
    catch error
        viewer.status_label.text[] = "Could not complete: " * sprint(showerror, error)
    finally
        viewer.busy[] = false
        refresh_draft!(viewer)
        viewer.close_requested[] && viewer.task === nothing && release!(viewer)
    end
    return nothing
end

function release!(viewer)
    viewer.closed[] && return nothing
    viewer.closed[] = true
    viewer.pending[] = nothing
    C.close!(viewer.state)
    foreach(mesh -> mesh[] = Engine.empty_mesh(), viewer.meshes)
    Parent.disconnect_listeners!(viewer)
    Parent.destroy_owned_screen!(viewer)
    return nothing
end

function close!(viewer)
    viewer.close_requested[] = true
    viewer.request_generation[] += 1
    viewer.pending[] = nothing
    C.cancel!(viewer.state)
    viewer.task === nothing && !viewer.busy[] && release!(viewer)
    return nothing
end

function worker_loop(viewer)
    try
        while !viewer.close_requested[] && isopen(viewer.screen)
            iteration!(viewer)
            sleep(0.025)
        end
    finally
        release!(viewer)
    end
    return nothing
end

"""Create the optional coupled comparison on Kaimon's main thread (`mt=true`)."""
function create_viewer(; profile=:rauh, visible=true, start_renderloop=true,
        worker=true, runner=C.run_comparison)
    selected = C.Settings(profile)
    state = C.State(; settings=selected)
    figure = Figure(; size=(1380, 1040), backgroundcolor=:white)
    Label(figure[1, 1], "AMAPSim · native light–carbon–growth comparison";
        fontsize=24, halign=:left)
    Label(figure[2, 1],
        "Rauh / Merisier · carbon controls realized growth · demonstration traits and imposed leaf temperature · virtual stage is not calendar age";
        fontsize=12, color=:gray35, halign=:left, word_wrap=true)
    settings_bar = figure[3, 1] = GridLayout()
    Label(settings_bar[1, 1], "FPA profile")
    profile_control = Menu(settings_bar[2, 1];
        options=[("Rauh", :rauh), ("Merisier", :merisier)],
        default=profile_name(selected.profile), width=150)
    function field(layout, column, label, value; width=120)
        Label(layout[1, column], label)
        Textbox(layout[2, column]; stored_string=string(value), width, tellwidth=true)
    end
    seed = field(settings_bar, 2, "Architecture seed", selected.seed)
    steps = field(settings_bar, 3, "Hourly intervals", selected.steps)
    horizon = field(settings_bar, 4, "Final virtual stage", selected.horizon)
    carbon_bar = figure[4, 1] = GridLayout()
    abundant_reserve = field(carbon_bar, 1, "Abundant reserve (gC)", selected.abundant_reserve_gC; width=160)
    limited_reserve = field(carbon_bar, 2, "Limited reserve (gC)", selected.limited_reserve_gC; width=160)
    density = field(carbon_bar, 3, "Tissue density (gDM/cm³)", selected.density_gDM_per_cm3; width=180)
    leaf_width_ratio = field(carbon_bar, 4, "Lamina width / diameter", selected.leaf_width_per_native_diameter; width=180)
    construction_cost = field(carbon_bar, 5, "Construction (gC/gDM)", selected.construction_cost_gC_per_gDM; width=170)
    panels = figure[5, 1] = GridLayout()
    axes = (Axis3(panels[1, 1]; title="Abundant", aspect=:data,
            xticks=LinearTicks(3), yticks=LinearTicks(3),
            xlabel="x (m)", ylabel="y (m)", zlabel="z (m)"),
        Axis3(panels[1, 2]; title="Limited", aspect=:data,
            xticks=LinearTicks(3), yticks=LinearTicks(3),
            xlabel="x (m)", ylabel="y (m)", zlabel="z (m)"))
    for axis in axes
        limits!(axis, -0.02, 0.02, -0.02, 0.02, 0.0, 0.04)
    end
    meshes = (Observable(Engine.empty_mesh()), Observable(Engine.empty_mesh()))
    plots = (mesh!(axes[1], meshes[1]; color=:forestgreen),
        mesh!(axes[2], meshes[2]; color=:darkorange))
    ledgers = figure[6, 1] = GridLayout()
    ledger_labels = (Label(ledgers[1, 1], "No comparison yet."; halign=:left, fontsize=12),
        Label(ledgers[1, 2], "No comparison yet."; halign=:left, fontsize=12))
    history_bar = figure[7, 1] = GridLayout()
    history_label = Label(history_bar[1, 1], "Shared interval: none"; width=210)
    history = Slider(history_bar[1, 2]; range=0:1, startvalue=0, width=950, tellwidth=true)
    actions = figure[8, 1] = GridLayout()
    run = Button(actions[1, 1]; label="Run abundant + limited")
    defaults = Button(actions[1, 2]; label="Restore profile defaults")
    cancel = Button(actions[1, 3]; label="Cancel after interval")
    fit = Button(actions[1, 4]; label="Fit both views")
    run_label = Label(figure[9, 1], "No simulated comparison. Choose Run.";
        halign=:left, fontsize=13)
    draft_label = Label(figure[10, 1], "Profile defaults are ready."; halign=:left, fontsize=12)
    reference_label = Label(figure[11, 1], ""; halign=:left, fontsize=12)
    status_label = Label(figure[12, 1], "Ready. Each comparison starts two independent simulations. The first run compiles models; reruns reuse them.";
        halign=:left, fontsize=12)
    screen = GLMakie.Screen(; visible, start_renderloop, title="AMAPSim coupled growth comparison")
    display(screen, figure)
    handle = Ref{Any}(nothing)
    task = worker ? @async(begin
        while handle[] === nothing
            yield()
        end
        worker_loop(handle[])
    end) : nothing
    controls = (; profile=profile_control, seed, steps, horizon, abundant_reserve,
        limited_reserve, density, leaf_width_ratio, construction_cost,
        run, defaults, cancel, fit, history)
    viewer = (; fig=figure, figure, screen, state, axes, meshes, plots, controls,
        ledger_labels, history_label, run_label, draft_label, reference_label, status_label,
        runner, pending=Ref{Any}(nothing), request_generation=Ref(0), busy=Ref(false),
        closed=Ref(false), close_requested=Ref(false), screen_destroyed=Ref(false),
        refreshing_controls=Ref(false), refreshing_history=Ref(false),
        published_frameindex=Ref(0), listeners=Any[], task,
        request! = (action=:run) -> request!(handle[], action),
        iteration! = () -> iteration!(handle[]), close! = () -> close!(handle[]))
    handle[] = viewer
    for name in FIELDS
        push!(viewer.listeners, on(getproperty(controls, name).displayed_string) do _
            inputs_changed!(viewer)
        end)
    end
    push!(viewer.listeners, on(profile_control.selection) do value
        viewer.close_requested[] || set_preset!(viewer, value)
    end)
    for (button, action) in ((run, :run), (defaults, :defaults), (cancel, :cancel), (fit, :fit))
        push!(viewer.listeners, on(button.clicks) do _
            request!(viewer, action)
        end)
    end
    push!(viewer.listeners, on(history.value) do value
        viewer.refreshing_history[] && return
        viewer.state.comparison === nothing && return
        select_frame!(viewer, Int(value) + 1)
    end)
    syncing = Ref(false)
    for name in (:azimuth, :elevation, :targetlimits), (from, to) in
            ((axes[1], axes[2]), (axes[2], axes[1]))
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
        opened || close!(viewer)
    end)
    return viewer
end

end # module AMAPSimCoupledViewer
