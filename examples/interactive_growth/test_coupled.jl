# Include through Kaimon, then call AMAPSimCoupledGrowthTests.run_tests().
# Graphics checks additionally require mt=true and the optional GLMakie project.
if !isdefined(@__MODULE__, :AMAPSimCoupledGrowth)
    include(joinpath(@__DIR__, "coupled.jl"))
end

module AMAPSimCoupledGrowthTests

using Test, AMAPSim, PlantSimEngine, Serialization
import PlantGeom
const C = getfield(parentmodule(@__MODULE__), :AMAPSimCoupledGrowth)
const GB = PlantGeom.GeometryBasics

mesh_record(frame) = (copy(GB.coordinates(frame.mesh)), copy(GB.faces(frame.mesh)),
    copy(frame.face_to_node), frame.node_count, frame.leaf_count)

function rng_bytes(rng)
    buffer = IOBuffer()
    serialize(buffer, copy(rng))
    return take!(buffer)
end

function plain_rng(controller, settings)
    raw = controller.FPA.profile_parameters(settings.profile).raw_parameters
    topology = AMAPSim.build_initial_topology(raw)
    model = AMAPSim.build_model(topology; parameters=raw, seed=settings.seed,
        development_increment=settings.horizon / settings.steps)
    PlantSimEngine.run!(model; steps=settings.steps, outputs=:none)
    return rng_bytes(only(model_objects(model; scale=:Plant)).status.rng)
end

function fixture_comparison(controller, settings; generation=1)
    function history(reserve)
        ledger = (initial_reserve_gC=reserve, positive_net_gC=0.0,
            negative_net_gC=0.0, construction_gC=0.0, reserve_gC=reserve,
            balance_residual_gC=0.0, allocations=0, deferred_attempts=0)
        frames = [controller.DisplayFrame(step, settings.horizon * step / settings.steps,
            3600.0 * step, controller.Engine.empty_mesh(), Int[], 1, 0, ledger)
            for step in 0:settings.steps]
        return controller.RunResult(frames, UInt8[1, 2, 3], "transaction-fixture")
    end
    return controller.Comparison(settings, history(settings.abundant_reserve_gC),
        history(settings.limited_reserve_gC), generation)
end

function check_settings(controller)
    @test !ismutabletype(controller.Settings)
    @test controller.Settings("Rauh").profile === :rauh
    @test controller.Settings("MERISIER").profile === :merisier
    @test_throws ArgumentError controller.Settings(:unknown)
    @test_throws ArgumentError controller.preset(:unknown)
    for profile in (:rauh, :merisier)
        preset = controller.preset(profile)
        parsed = NamedTuple{keys(preset)}(map(string, values(preset)))
        @test controller.Settings(profile; parsed...) == controller.Settings(profile)
        @test controller.Settings(profile).seed == 1
        for field in (:horizon, :abundant_reserve_gC, :limited_reserve_gC,
                :internode_mass_g, :leaf_mass_g, :construction_cost_gC_per_gDM)
            for invalid in (-1.0, NaN, Inf, true, "invalid", "1e999")
                options = merge(preset, NamedTuple{(field,)}((invalid,)))
                @test_throws ArgumentError controller.Settings(profile; options...)
            end
        end
        for field in (:internode_mass_g, :leaf_mass_g, :construction_cost_gC_per_gDM)
            options = merge(preset, NamedTuple{(field,)}((0.0,)))
            @test_throws ArgumentError controller.Settings(profile; options...)
        end
        for invalid in (0, 9, -1, true, 1.5, "3.5", "invalid")
            @test_throws ArgumentError controller.Settings(profile; steps=invalid)
        end
        for invalid in (-1, true, 1.5, "-1", "1.5", "invalid")
            @test_throws ArgumentError controller.Settings(profile; seed=invalid)
        end
        @test_throws ArgumentError controller.Settings(profile; horizon=0)
        @test_throws ArgumentError controller.Settings(profile; horizon=2.1)
        @test_throws ArgumentError controller.Settings(profile;
            limited_reserve_gC=preset.abundant_reserve_gC + 1)
        @test_throws ArgumentError controller.Settings(profile;
            internode_mass_g=1e-300, construction_cost_gC_per_gDM=1e-300)
    end
    @test controller.Settings(:merisier; limited_reserve_gC=0).limited_reserve_gC == 0
    @test controller.Settings(:rauh; seed=string(typemax(UInt64))).seed == typemax(UInt64)
    @test controller.Settings(:rauh).steps == 3
    @test controller.Settings(:merisier).steps == 4
end

function check_frames(comparison)
    settings = comparison.settings
    @test length(comparison.abundant.frames) == length(comparison.limited.frames) ==
        settings.steps + 1
    @test comparison.abundant.source_sha256 == comparison.limited.source_sha256
    @test comparison.abundant.frames !== comparison.limited.frames
    @test comparison.abundant.architecture_rng !== comparison.limited.architecture_rng
    @test !hasproperty(comparison.abundant, :model)
    @test !hasproperty(comparison.abundant, :topology)
    @test !hasproperty(comparison.limited, :simulation)
    for (frames, initial) in ((comparison.abundant.frames, settings.abundant_reserve_gC),
            (comparison.limited.frames, settings.limited_reserve_gC))
        @test getproperty.(frames, :step) == collect(0:settings.steps)
        @test getproperty.(frames, :horizon) ≈
            [settings.horizon * i / settings.steps for i in 0:settings.steps]
        @test getproperty.(frames, :physical_seconds) == 3600.0 .* collect(0:settings.steps)
        @test first(frames).leaf_count == 0
        @test any(frame.leaf_count > 0 for frame in frames)
        for frame in frames
            ledger = frame.ledger
            @test ledger.initial_reserve_gC == initial
            @test ledger.initial_reserve_gC + ledger.positive_net_gC ≈
                ledger.reserve_gC + ledger.construction_gC + ledger.negative_net_gC
            @test abs(ledger.balance_residual_gC) <= 1e-10
            @test ledger.reserve_gC >= 0 && ledger.construction_gC >= 0
            @test ledger.positive_net_gC >= 0 && ledger.negative_net_gC >= 0
            @test length(frame.face_to_node) == length(GB.faces(frame.mesh))
            @test all(>(0), frame.face_to_node)
        end
    end
    for (abundant, limited) in zip(comparison.abundant.frames, comparison.limited.frames)
        @test abundant.step == limited.step
        @test abundant.horizon == limited.horizon
        @test abundant.physical_seconds == limited.physical_seconds
        @test GB.coordinates(abundant.mesh) !== GB.coordinates(limited.mesh)
        @test abundant.face_to_node !== limited.face_to_node
    end
    @test last(comparison.abundant.frames).ledger.deferred_attempts == 0
    @test last(comparison.limited.frames).ledger.deferred_attempts > 0
    if settings.profile === :rauh
        @test getproperty.(comparison.abundant.frames, :leaf_count) == [0, 7, 12, 50]
        @test getproperty.(comparison.limited.frames, :leaf_count) == [0, 1, 1, 0]
        @test last(comparison.limited.frames).ledger.negative_net_gC > 0
    else
        @test getproperty.(comparison.abundant.frames, :leaf_count) == [0, 9, 9, 10, 10]
        @test getproperty.(comparison.limited.frames, :leaf_count) == [0, 1, 9, 10, 10]
        @test last(comparison.limited.frames).ledger.construction_gC >
            settings.limited_reserve_gC
    end
end

function check_transaction(controller, settings, complete)
    state = controller.State(; settings)
    runner = (settings; generation, cancelled) -> controller.Comparison(settings,
        complete.abundant, complete.limited, generation)
    @test controller.compare!(state; runner) === state.comparison
    @test state.selected_index == settings.steps + 1
    original = state.comparison
    selected = state.selected_index
    generation = state.generation
    @test_throws ErrorException controller.compare!(state;
        runner=(args...; kwargs...) -> error("controlled comparison failure"))
    @test state.comparison === original
    @test state.settings == settings && state.selected_index == selected
    @test state.generation == generation && !state.busy

    @test controller.compare!(state; runner=(args...; kwargs...) -> nothing) === nothing
    @test state.comparison === original && state.generation == generation
    @test controller.compare!(state; cancelled=() -> true, runner) === nothing
    @test state.comparison === original && !state.busy
    @test controller.compare!(state; runner=(settings; generation, cancelled) -> begin
        controller.cancel!(state)
        runner(settings; generation, cancelled)
    end) === nothing
    @test state.comparison === original && state.selected_index == selected

    @test controller.compare!(state; runner=(settings; generation, cancelled) -> begin
        state.generation += 1
        runner(settings; generation, cancelled)
    end) === nothing
    @test state.comparison === original && state.settings == settings
    @test !state.busy
    @test_throws ArgumentError controller.compare!(state;
        runner=(args...; kwargs...) -> :incomplete)
    @test state.comparison === original

    rng = (copy(original.abundant.architecture_rng), copy(original.limited.architecture_rng))
    meshes = mesh_record.(original.abundant.frames), mesh_record.(original.limited.frames)
    for index in (1, settings.steps + 1, 2, 1)
        frame = controller.select_frame(state, index)
        @test state.selected_index == index
        @test frame.abundant === original.abundant.frames[index]
        @test frame.limited === original.limited.frames[index]
    end
    @test rng == (original.abundant.architecture_rng, original.limited.architecture_rng)
    @test meshes == (mesh_record.(original.abundant.frames), mesh_record.(original.limited.frames))
    for invalid in (0, -1, settings.steps + 2, true)
        @test_throws ArgumentError controller.select_frame(state, invalid)
    end
    @test state.comparison === original

    # Buffers may be edited by a display backend, but they do not alias another
    # snapshot, the other carbon case or a live scientific model.
    drawable = filter(frame -> !isempty(GB.coordinates(frame.mesh)), original.abundant.frames)
    if !isempty(drawable)
        frame = first(drawable)
        old = first(GB.coordinates(frame.mesh))
        other = mesh_record.(original.limited.frames)
        siblings = filter(candidate -> candidate !== frame, original.abundant.frames)
        siblings_before = mesh_record.(siblings)
        try
            GB.coordinates(frame.mesh)[1] = GB.Point3f(old[1] + 1, old[2], old[3])
            @test mesh_record.(original.limited.frames) == other
            @test mesh_record.(siblings) == siblings_before
            @test original.abundant.architecture_rng == rng[1]
            @test original.limited.architecture_rng == rng[2]
        finally
            GB.coordinates(frame.mesh)[1] = old
        end
    end
    controller.close!(state)
    @test state.closed && state.comparison === nothing && state.selected_index == 0
    @test_throws ArgumentError controller.compare!(state; runner)
    @test_throws ArgumentError controller.select_frame(state, 1)
end

"""Run real bounded cases once; optionally reuse their detached results in GL tests."""
function run_tests(; live=true, profiles=(:rauh, :merisier), controller=C,
    comparisons=Dict{Symbol,Any}())
    return @testset "Coupled FPA comparison controller" begin
        check_settings(controller)
        for profile in profiles
            @testset "$profile" begin
                settings = controller.Settings(profile)
                state = controller.State(; settings)
                @test state.comparison === nothing && state.generation == 0
                @test_throws ArgumentError controller.select_frame(state, 1)
                @test_throws ArgumentError controller.Settings(profile; horizon=NaN)
                @test state.settings == settings && state.comparison === nothing
                if live
                    complete = controller.compare!(state)
                    @test complete === state.comparison
                    check_frames(complete)
                    @test complete.abundant.architecture_rng == plain_rng(controller, settings)
                    comparisons[profile] = complete
                else
                    complete = fixture_comparison(controller, settings)
                    state.comparison = complete
                end
                controller.close!(state)
                check_transaction(controller, settings, complete)
            end
        end
    end
end

function set_text!(control, text)
    control.stored_string[] = text
    control.displayed_string[] = text
    return nothing
end

"""Check real controls with already validated detached comparisons.

The injected runner avoids repeating biological simulations during UI tests.
`comparisons` must be produced with the viewer's own controller module.
Call through Kaimon on thread 1, and optionally save one rendered comparison per
profile in `screenshot_dir`.
"""
function run_graphical_tests(Viewer; profiles=(:rauh, :merisier),
    comparisons=Dict{Symbol,Any}(), screenshot_dir=nothing)
    Threads.threadid() == 1 || error("graphical checks require Kaimon mt=true / thread 1")
    V = getfield(Viewer, :AMAPSimCoupledViewer)
    controller, GL = V.C, V.GLMakie
    all(profile -> haskey(comparisons, profile) &&
        comparisons[profile] isa controller.Comparison, profiles) ||
        throw(ArgumentError("supply validated comparisons from the viewer's controller"))
    screenshots = screenshot_dir === nothing ? nothing : abspath(screenshot_dir)
    screenshots === nothing || mkpath(screenshots)
    return @testset "Coupled comparison graphical controls" begin
        baseline_screens = Set(GL.ALL_SCREENS)
        baseline_pool = Set(GL.SCREEN_REUSE_POOL)
        calls = Ref(0)
        mode = Ref(:complete)
        handle = Ref{Any}(nothing)
        function runner(settings; generation, cancelled)
            calls[] += 1
            mode[] === :failure && error("controlled graphical comparison failure")
            source = comparisons[settings.profile]
            if mode[] === :stale
                set_text!(handle[].controls.seed, "2")
            elseif mode[] === :cancelled
                controller.cancel!(handle[].state)
            end
            return controller.Comparison(settings, source.abundant, source.limited, generation)
        end
        viewer = Viewer.create_coupled_viewer(; profile=first(profiles), visible=false,
            start_renderloop=false, worker=false, runner)
        handle[] = viewer
        listener_handles = copy(viewer.listeners)
        plot_counts = map(axis -> length(axis.scene.plots), viewer.axes)
        try
            @test viewer.task === nothing
            @test viewer.state.comparison === nothing
            @test isempty(GB.coordinates(viewer.meshes[1][]))
            @test isempty(GB.coordinates(viewer.meshes[2][]))
            for profile in profiles
                @testset "$profile controls" begin
                    if viewer.controls.profile.selection[] !== profile
                        old = viewer.state.comparison
                        viewer.controls.profile.i_selected[] = profile === :rauh ? 1 : 2
                        @test viewer.state.comparison === old
                    end
                    expected = controller.Settings(profile)
                    @test V.settings(V.control_values(viewer)) == expected
                    before_calls = calls[]
                    viewer.controls.run.clicks[] += 1
                    @test viewer.pending[] !== nothing
                    viewer.iteration!()
                    @test calls[] == before_calls + 1
                    @test !viewer.busy[] && viewer.pending[] === nothing
                    @test viewer.state.comparison.settings == expected
                    @test viewer.published_frameindex[] == expected.steps + 1
                    @test viewer.controls.history.value[] == expected.steps
                    @test occursin(r"^Comparison complete in [0-9.eE+-]+ s \(including [0-9.eE+-]+ s compilation\)\.",
                        viewer.status_label.text[])
                    @test occursin("The history selects saved endpoints only.", viewer.status_label.text[])
                    @test occursin(profile === :rauh ? "Rauh" : "Merisier", viewer.run_label.text[])
                    @test occursin("seed 1", viewer.run_label.text[])
                    @test occursin("Inputs match", viewer.draft_label.text[])
                    @test occursin("no growth deferral", viewer.reference_label.text[])
                    comparison = viewer.state.comparison
                    selected = controller.select_frame(viewer.state, expected.steps + 1)
                    for (index, frame) in enumerate((selected.abundant, selected.limited))
                        @test viewer.meshes[index][] === frame.mesh
                        label = viewer.ledger_labels[index].text[]
                        @test occursin("Initial $(round(frame.ledger.initial_reserve_gC; sigdigits=6)) gC", label)
                        @test occursin("Construction", label) && occursin("Reserve", label)
                        @test occursin("Balance residual", label) && occursin("gC", label)
                        @test occursin("$(frame.ledger.deferred_attempts) deferred attempts", label)
                    end
                    @test viewer.axes[1].targetlimits[] == viewer.axes[2].targetlimits[]
                    first_angle = viewer.axes[1].azimuth[] + 0.13
                    viewer.axes[1].azimuth[] = first_angle
                    @test viewer.axes[2].azimuth[] == first_angle
                    second_angle = viewer.axes[2].elevation[] - 0.07
                    viewer.axes[2].elevation[] = second_angle
                    @test viewer.axes[1].elevation[] == second_angle
                    viewer.controls.fit.clicks[] += 1
                    @test viewer.axes[1].targetlimits[] == viewer.axes[2].targetlimits[]
                    @test viewer.axes[1].azimuth[] == first_angle
                    @test viewer.axes[2].elevation[] == second_angle
                    @test map(axis -> length(axis.scene.plots), viewer.axes) == plot_counts
                    if screenshots !== nothing
                        GL.save(joinpath(screenshots, "coupled-$(profile).png"), viewer.figure)
                        @test isfile(joinpath(screenshots, "coupled-$(profile).png"))
                    end

                    rng = copy(comparison.abundant.architecture_rng),
                        copy(comparison.limited.architecture_rng)
                    frames = mesh_record.(comparison.abundant.frames),
                        mesh_record.(comparison.limited.frames)
                    for step in (0, expected.steps, 1, expected.steps)
                        GL.set_close_to!(viewer.controls.history, step)
                        @test viewer.published_frameindex[] == step + 1
                        @test viewer.state.selected_index == step + 1
                        @test viewer.meshes[1][] === comparison.abundant.frames[step + 1].mesh
                        @test viewer.meshes[2][] === comparison.limited.frames[step + 1].mesh
                    end
                    @test calls[] == before_calls + 1
                    @test rng == (comparison.abundant.architecture_rng, comparison.limited.architecture_rng)
                    @test frames == (mesh_record.(comparison.abundant.frames), mesh_record.(comparison.limited.frames))

                    old_meshes = getindex.(viewer.meshes)
                    old_run_label = viewer.run_label.text[]
                    set_text!(viewer.controls.limited_reserve, "NaN")
                    @test occursin("Inputs differ", viewer.draft_label.text[])
                    viewer.controls.run.clicks[] += 1
                    viewer.iteration!()
                    @test calls[] == before_calls + 1
                    @test viewer.state.comparison === comparison
                    @test getindex.(viewer.meshes) === old_meshes
                    @test viewer.run_label.text[] == old_run_label
                    @test occursin("Could not complete", viewer.status_label.text[])
                    viewer.controls.defaults.clicks[] += 1
                    @test V.settings(V.control_values(viewer)) == expected
                    @test viewer.state.comparison === comparison
                    for operation in (:failure, :cancelled, :stale)
                        mode[] = operation
                        viewer.controls.run.clicks[] += 1
                        viewer.iteration!()
                        @test viewer.state.comparison === comparison
                        @test getindex.(viewer.meshes) === old_meshes
                        @test viewer.run_label.text[] == old_run_label
                        @test !viewer.busy[]
                        viewer.controls.defaults.clicks[] += 1
                    end
                    mode[] = :complete
                    before_latest = calls[]
                    viewer.controls.run.clicks[] += 1
                    viewer.controls.run.clicks[] += 1
                    viewer.iteration!()
                    @test calls[] == before_latest + 1
                    @test viewer.state.comparison.settings == expected
                    accepted = viewer.state.comparison
                    viewer.controls.run.clicks[] += 1
                    viewer.controls.cancel.clicks[] += 1
                    @test viewer.pending[] === nothing
                    viewer.iteration!()
                    @test viewer.state.comparison === accepted
                end
            end
        finally
            viewer.close!()
        end
        @test viewer.closed[] && viewer.state.closed
        @test viewer.state.comparison === nothing
        @test isempty(viewer.listeners)
        @test all(handle -> all(entry -> last(entry) !== handle.f,
            GL.Observables.listeners(handle.observable)), listener_handles)
        @test !isopen(viewer.screen)
        @test !(viewer.screen in GL.ALL_SCREENS)
        @test !(viewer.screen in GL.SCREEN_REUSE_POOL)
        @test Set(GL.ALL_SCREENS) == baseline_screens
        @test Set(GL.SCREEN_REUSE_POOL) == baseline_pool
        @test all(mesh -> isempty(GB.coordinates(mesh[])), viewer.meshes)

        # The real worker path is checked with an already validated comparison;
        # model execution itself was qualified by run_tests above.
        profile = first(profiles)
        source = comparisons[profile]
        worker_runner = (settings; generation, cancelled) ->
            controller.Comparison(settings, source.abundant, source.limited, generation)
        worker = Viewer.create_coupled_viewer(; profile, visible=false,
            start_renderloop=false, worker=true, runner=worker_runner)
        try
            @test worker.task isa Task && !istaskdone(worker.task)
            worker.controls.run.clicks[] += 1
            @test timedwait(() -> worker.state.comparison !== nothing && !worker.busy[],
                10.0; pollint=0.01) == :ok
        finally
            worker.close!()
            @test timedwait(() -> istaskdone(worker.task), 10.0; pollint=0.01) == :ok
        end
        @test !istaskfailed(worker.task)
        @test worker.closed[] && worker.state.closed && isempty(worker.listeners)
        @test Set(GL.ALL_SCREENS) == baseline_screens
        @test Set(GL.SCREEN_REUSE_POOL) == baseline_pool
    end
end

end # module AMAPSimCoupledGrowthTests
