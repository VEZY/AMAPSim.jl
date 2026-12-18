# Include through Kaimon, then call AMAPSimParameterEditorTests.run_tests().
if !isdefined(@__MODULE__, :AMAPSimParameterEditor)
    include(joinpath(@__DIR__, "editor.jl"))
end

module AMAPSimParameterEditorTests
using Test, AMAPSim, SHA, TOML
const Editor = getfield(parentmodule(@__MODULE__), :AMAPSimParameterEditor)
const Engine = Editor.Engine
const GB = Engine.GB

mesh_record(frame) = (collect(GB.coordinates(frame.mesh)),
    collect(GB.faces(frame.mesh)), copy(frame.face_to_node), frame.node_count)

function check_companion()
    mktempdir() do directory
        source = (path=joinpath(directory, "custom.fpa"), sha256="")
        @test isempty(Engine.preview_symbols((; source)).refs)
        write(joinpath(directory, "custom.headeropf"), """
            <meshBDD><mesh Id="1" name="test blade">
            <points>0 0 0   1 0 0   0.5 0.25 0.125</points>
            <normals>0 0 1   0 0 1   0 0 1</normals>
            <faces><face Id="0">0 1 2</face></faces></mesh></meshBDD>
            <materialBDD/>
            <shapeBDD><shape Id="6"><name>Blade</name><meshIndex>1</meshIndex>
            <materialIndex>0</materialIndex></shape></shapeBDD>
            """)
        shapes = Engine.preview_symbols((; source))
        @test shapes.complete && shapes.label == "custom.headeropf"
        mesh = shapes.refs[6].mesh
        @test GB.coordinates(mesh)[3] == GB.Point3d(0.5, 0.125, 0.25)
        @test only(GB.faces(mesh)) == GB.GLTriangleFace(1, 3, 2)
    end
end

function run_tests(; live=true, profiles=(:rauh, :merisier))
    return @testset "Small FPA editing workflow" begin
        check_companion()
        @test Editor.Edits("1.5", "0.8").length_scale == 1.5
        for value in (0, -1, NaN, Inf, true, "invalid", "1e999")
            @test_throws ArgumentError Editor.Edits(value, 1.0)
        end
        @test_throws ArgumentError Editor.RunSettings(true, 1)
        @test_throws ArgumentError Editor.RunSettings(-1, 1)
        @test_throws ArgumentError Editor.RunSettings(1, 0)
        @test_throws ArgumentError Editor.RunSettings(1, 4)
        @test Editor.RunSettings(typemax(UInt64), 1).seed == typemax(UInt64)
        for profile in profiles
            @testset "$profile" begin
                mktempdir() do directory
                    input = joinpath(directory, "base.fpa")
                    cp(joinpath(pkgdir(AMAPSim), Engine.INPUTS[profile]), input)
                    original_bytes = read(input)
                    state = Editor.EditorState(; seed=7, horizon=1.0)
                    Editor.open_fpa!(state, input)
                    baseline = state.baseline
                    @test baseline.sha256 == bytes2hex(sha256(original_bytes))
                    @test state.candidate === nothing
                    @test state.accepted === nothing
                    symbols = Engine.preview_symbols(baseline.parameters)
                    leaf_id, width = profile === :rauh ? (6, 0.30) : (2, 0.378184)
                    @test !symbols.complete
                    vertices = GB.coordinates(symbols.refs[leaf_id].mesh)
                    @test maximum(p -> p[3], vertices) - minimum(p -> p[3], vertices) ≈ width rtol=1e-6
                    @test symbols.refs[leaf_id].name == (profile === :rauh ? "feulit2" : "feumeri")
                    @test any(p -> !iszero(p[2]), vertices)
                    @test symbols.refs[5].name == (profile === :rauh ? "fleu101" : "fleumeri")
                    profile === :merisier && @test symbols.refs[9].name == "frumeri"
                    original_length = copy(baseline.parameters.axis.geometry.initial_organ_length.values)
                    original_diameter = copy(baseline.parameters.axis.geometry.initial_organ_diameter.values)
                    Editor.set_draft!(state; length_scale="1.1", diameter_scale="0.9")
                    parameters = Editor.apply_edits(baseline.parameters, state.draft)
                    @test parameters.axis.geometry.initial_organ_length.values == 1.1 .* original_length
                    @test parameters.axis.geometry.initial_organ_diameter.values == 0.9 .* original_diameter
                    @test parameters.legacy[115] === parameters.axis.geometry.initial_organ_length
                    @test parameters.legacy[116] === parameters.axis.geometry.initial_organ_diameter
                    for name in (:initial_organ_length, :initial_organ_diameter)
                        old = getproperty(baseline.parameters.axis.geometry, name)
                        edited = getproperty(parameters.axis.geometry, name)
                        @test edited.positions == old.positions
                        @test edited.positions !== old.positions
                        @test edited.source_positions == old.source_positions
                        @test edited.source_values == old.source_values
                        @test edited.interpolation === old.interpolation
                        @test edited.values !== old.values
                    end
                    clone = Editor.baseline_parameters(state)
                    clone.axis.geometry.initial_organ_length.values[1] += 99
                    @test baseline.parameters.axis.geometry.initial_organ_length.values == original_length
                    old_draft = state.draft
                    @test_throws ArgumentError Editor.set_draft!(state; length_scale=0)
                    @test state.draft === old_draft
                    @test_throws Exception Editor.open_fpa!(state, joinpath(directory, "absent.fpa"))
                    @test state.baseline === baseline

                    if live
                        fresh = Engine.session_from_parameters(parameters;
                            seed=7, max_horizon=1.0)
                        try
                            @test fresh.profile === :custom
                            @test fresh.parameters.axis.geometry.initial_organ_length.values !==
                                parameters.axis.geometry.initial_organ_length.values
                            topology, generation = fresh.topology, fresh.generation
                            @test_throws ArgumentError Engine.reset!(fresh)
                            @test fresh.topology === topology
                            @test fresh.generation == generation
                        finally
                            Engine.close!(fresh)
                        end
                        candidate = Editor.run_draft!(state)
                        reference = state.baseline_run
                        @test reference.settings == candidate.settings
                        @test reference.frame.profile === :custom
                        @test candidate.frame.profile === :custom
                        @test candidate.frame.horizon == 1.0
                        @test !isempty(candidate.frame.face_to_node)
                        @test candidate.architecture_rng == reference.architecture_rng
                        @test candidate.frame.node_count == reference.frame.node_count
                        @test candidate.frame.metrics["symbol_counts"] == reference.frame.metrics["symbol_counts"]
                        if profile === :rauh
                            @test candidate.frame.metrics["symbol_counts"] == Dict(1 => 17, 6 => 12)
                        end
                        @test mesh_record(candidate.frame) != mesh_record(reference.frame)
                        @test candidate.parameters.axis.geometry.initial_organ_length.values !==
                            reference.parameters.axis.geometry.initial_organ_length.values
                    else
                        # Persistence/transaction checks need no biological run.
                        frame = Engine.GrowthFrame(:custom, 1.0, 1,
                            Engine.empty_mesh(), Int[], 0, Dict{String,Any}())
                        state.candidate = Editor.RunResult(baseline.sha256, state.draft,
                            state.settings, parameters, frame, UInt8[])
                    end
                    accepted = Editor.accept!(state)
                    @test accepted === state.candidate
                    @test baseline.parameters.axis.geometry.initial_organ_length.values == original_length
                    @test read(input) == original_bytes
                    last_candidate, last_baseline = state.candidate, state.baseline_run
                    Editor.set_draft!(state; length_scale=1.2)
                    @test_throws ArgumentError Editor.accept!(state)
                    @test state.accepted === accepted
                    @test_throws ErrorException Editor.run_draft!(state;
                        runner=(args...) -> error("controlled failed simulation"))
                    @test state.accepted === accepted
                    @test state.candidate === last_candidate
                    @test state.baseline_run === last_baseline

                    # Saving explicitly records accepted edits, never unsimulated input.
                    patch = joinpath(directory, "accepted.toml")
                    Editor.save_patch!(state, patch)
                    document = TOML.parsefile(patch)
                    @test document["version"] == 1
                    @test document["edits"]["initial_organ_length_scale"] == 1.1
                    @test document["base"]["sha256"] == baseline.sha256
                    @test_throws ArgumentError Editor.save_patch!(state, input)
                    reopened = Editor.EditorState()
                    Editor.load_patch!(reopened, patch)
                    @test reopened.accepted === nothing
                    @test reopened.candidate === nothing
                    @test reopened.draft == accepted.edits
                    @test reopened.settings == accepted.settings
                    reproduced = Editor.apply_edits(reopened.baseline.parameters, reopened.draft)
                    @test reproduced.axis.geometry.initial_organ_length.values ==
                        accepted.parameters.axis.geometry.initial_organ_length.values
                    if live
                        replay = Editor.run_draft!(reopened)
                        @test mesh_record(replay.frame) == mesh_record(accepted.frame)
                        @test replay.architecture_rng == accepted.architecture_rng
                    end
                    before_load = (state.baseline, state.draft, state.accepted, state.candidate)
                    open(input, "a") do io
                        write(io, "\n# base changed\n")
                    end
                    @test_throws ArgumentError Editor.load_patch!(state, patch)
                    @test (state.baseline, state.draft, state.accepted, state.candidate) === before_load
                    @test_throws ArgumentError Editor.save_patch!(state, patch)
                    @test state.accepted === accepted
                end
            end
        end
    end
end
end
