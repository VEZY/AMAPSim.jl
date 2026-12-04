"""Small, headless FPA editing workflow shared by the optional GL editor."""
module AMAPSimParameterEditor

if !isdefined(parentmodule(@__MODULE__), :AMAPSimInteractiveGrowth)
    Base.include(parentmodule(@__MODULE__), joinpath(@__DIR__, "engine.jl"))
end
const Engine = getfield(parentmodule(@__MODULE__), :AMAPSimInteractiveGrowth)
using AMAPSim, SHA, TOML, Serialization
import PlantSimEngine as PSE

export Edits, RunSettings, EditorState, open_fpa!, set_draft!, reset_draft!,
    run_draft!, accept!, save_patch!, load_patch!, apply_edits, baseline_parameters

struct Edits
    length_scale::Float64
    diameter_scale::Float64
    function Edits(length_scale=1.0, diameter_scale=1.0)
        values = map((length_scale, diameter_scale)) do value
            parsed = value isa AbstractString ? tryparse(Float64, strip(value)) : value
            parsed isa Real && !(parsed isa Bool) && isfinite(parsed) && parsed > 0 ||
                throw(ArgumentError("length and diameter multipliers must be finite and positive"))
            converted = Float64(parsed)
            isfinite(converted) && converted > 0 ||
                throw(ArgumentError("multipliers must fit a positive Float64"))
            converted
        end
        new(values...)
    end
end

struct RunSettings
    seed::UInt64
    horizon::Float64
    function RunSettings(seed=1, horizon=1.0)
        seed isa Integer && !(seed isa Bool) && 0 <= seed <= typemax(UInt64) ||
            throw(ArgumentError("seed must be an integer that fits UInt64"))
        horizon isa Real && !(horizon isa Bool) && isfinite(horizon) && 0 < horizon <= 3 ||
            throw(ArgumentError("development horizon must satisfy 0 < horizon <= 3"))
        new(UInt64(seed), Float64(horizon))
    end
end

struct Baseline{S}
    path::String
    sha256::String
    parameters::AMAPSim.AMAPSimParameters
    symbols::S
end

struct RunResult
    base_sha256::String
    edits::Edits
    settings::RunSettings
    parameters::AMAPSim.AMAPSimParameters
    frame::Engine.GrowthFrame
    architecture_rng::Vector{UInt8}
end

mutable struct EditorState
    baseline::Union{Nothing,Baseline}
    draft::Edits
    settings::RunSettings
    baseline_run::Union{Nothing,RunResult}
    candidate::Union{Nothing,RunResult}
    accepted::Union{Nothing,RunResult}
end
EditorState(; seed=1, horizon=1.0) = EditorState(nothing, Edits(),
    RunSettings(seed, horizon), nothing, nothing, nothing)

function baseline_parameters(state::EditorState)
    state.baseline === nothing && throw(ArgumentError("open an FPA file first"))
    return deepcopy(state.baseline.parameters)
end

function read_baseline(path; expected_sha256=nothing)
    absolute = abspath(expanduser(String(path)))
    isfile(absolute) || throw(ArgumentError("FPA file does not exist: $absolute"))
    bytes = read(absolute)
    digest = bytes2hex(sha256(bytes))
    expected_sha256 === nothing || digest == expected_sha256 ||
        throw(ArgumentError("patch base FPA has changed"))
    parameters = Base.invokelatest(read_parameters, IOBuffer(bytes); source=absolute)
    return Baseline(absolute, digest, parameters, Engine.preview_symbols(parameters))
end

"""Open a new immutable baseline; parsing failure preserves the previous state."""
function open_fpa!(state::EditorState, path)
    baseline = read_baseline(path)
    state.baseline = baseline
    state.draft = Edits()
    state.baseline_run = state.candidate = state.accepted = nothing
    return state
end

function scaled_curve(curve, factor)
    values = curve.values .* factor
    all(value -> isfinite(value) && value >= 0, values) ||
        throw(ArgumentError("edited organ dimensions must remain finite and nonnegative"))
    return AMAPSim.ParameterCurve(curve.positions, values;
        interpolation=curve.interpolation, source_positions=curve.source_positions,
        source_values=curve.source_values, provenance=curve.provenance,
        _allow_duplicate_positions=any(iszero, diff(curve.positions)))
end

"""Scale two actual organ-dimension curves without changing grids or raw FPA records."""
function apply_edits(parameters::AMAPSim.AMAPSimParameters, edits::Edits)
    copied = deepcopy(parameters)
    length_curve = scaled_curve(copied.axis.geometry.initial_organ_length, edits.length_scale)
    diameter_curve = scaled_curve(copied.axis.geometry.initial_organ_diameter, edits.diameter_scale)
    geometry = AMAPSim.ParameterGroup(merge(copied.axis.geometry.values,
        (; initial_organ_length=length_curve, initial_organ_diameter=diameter_curve)))
    axis = AMAPSim.AxisParameters(copied.axis.topology, copied.axis.differentiation,
        copied.axis.growth, geometry)
    copied.legacy.entries[115] = length_curve
    copied.legacy.entries[116] = diameter_curve
    return AMAPSim.AMAPSimParameters(copied.source, copied.initialization, axis,
        copied.lateral_productions, copied.legacy)
end

function set_draft!(state::EditorState; length_scale=state.draft.length_scale,
    diameter_scale=state.draft.diameter_scale, seed=state.settings.seed,
    horizon=state.settings.horizon)
    edits = Edits(length_scale, diameter_scale)
    settings = RunSettings(seed, horizon)
    state.baseline === nothing || apply_edits(state.baseline.parameters, edits)
    state.draft, state.settings = edits, settings
    return state
end

reset_draft!(state::EditorState) = set_draft!(state; length_scale=1.0, diameter_scale=1.0)

function execute(parameters, edits, settings, base_sha, symbols)
    session = Engine.session_from_parameters(parameters; seed=settings.seed,
        max_horizon=settings.horizon, step=settings.horizon)
    try
        frame = Engine.step!(session; symbols)
        status = PSE.model_status(session.model, session.topology.plant)
        buffer = IOBuffer()
        serialize(buffer, copy(status.rng))
        return RunResult(base_sha, edits, settings, deepcopy(session.parameters),
            frame, take!(buffer))
    finally
        Engine.close!(session)
    end
end

function validate_base(baseline::Baseline)
    isfile(baseline.path) && bytes2hex(sha256(read(baseline.path))) == baseline.sha256 ||
        throw(ArgumentError("the base FPA changed; reopen it before editing or saving"))
    return nothing
end

"""Run a new draft from development horizon zero, committing results only on success.

`runner` is a testing seam for failures. Production uses the ordinary engine.
The baseline and draft always use the same seed and horizon.
"""
function run_draft!(state::EditorState; runner=(args...) -> execute(args..., state.baseline.symbols))
    baseline = state.baseline
    baseline === nothing && throw(ArgumentError("open an FPA file first"))
    validate_base(baseline)
    settings, edits = state.settings, state.draft
    reference = state.baseline_run
    if reference === nothing || reference.settings != settings
        reference = runner(deepcopy(baseline.parameters), Edits(), settings, baseline.sha256)
    end
    candidate = runner(apply_edits(baseline.parameters, edits), edits, settings, baseline.sha256)
    validate_base(baseline)
    state.baseline_run, state.candidate = reference, candidate
    return candidate
end

"""Accept the last complete run only if it still represents the current draft."""
function accept!(state::EditorState)
    candidate = state.candidate
    candidate === nothing && throw(ArgumentError("simulate the draft before accepting it"))
    candidate.edits == state.draft && candidate.settings == state.settings ||
        throw(ArgumentError("the draft changed; simulate it before accepting"))
    validate_base(state.baseline)
    state.accepted = candidate
    return candidate
end

function save_patch!(state::EditorState, path)
    result = state.accepted
    result === nothing && throw(ArgumentError("accept a simulated candidate before saving"))
    baseline = state.baseline
    validate_base(baseline)
    output = abspath(expanduser(String(path)))
    endswith(lowercase(output), ".toml") || throw(ArgumentError("patch path must end in .toml"))
    isfile(output) && realpath(output) == realpath(baseline.path) &&
        throw(ArgumentError("a patch must not replace the source FPA"))
    document = Dict(
        "format"=>"AMAPSim parameter patch", "version"=>1,
        "base"=>Dict("path"=>baseline.path, "sha256"=>baseline.sha256),
        "run"=>Dict("seed"=>string(result.settings.seed), "horizon"=>result.settings.horizon),
        "edits"=>Dict("initial_organ_length_scale"=>result.edits.length_scale,
            "initial_organ_diameter_scale"=>result.edits.diameter_scale,
            "unit"=>"dimensionless"),
    )
    temporary, io = mktemp(dirname(output))
    try
        TOML.print(io, document; sorted=true)
        close(io)
        mv(temporary, output; force=true)
    finally
        isopen(io) && close(io)
        isfile(temporary) && rm(temporary)
    end
    return output
end

"""Stage a versioned patch after checking its base bytes; simulation stays explicit."""
function load_patch!(state::EditorState, path)
    document = TOML.parsefile(abspath(expanduser(String(path))))
    for (record, expected, label) in (
        (document, ("format", "version", "base", "run", "edits"), "patch"),
        (get(document, "base", Dict()), ("path", "sha256"), "base"),
        (get(document, "run", Dict()), ("seed", "horizon"), "run"),
        (get(document, "edits", Dict()),
            ("initial_organ_length_scale", "initial_organ_diameter_scale", "unit"), "edits"),
    )
        record isa AbstractDict && Set(keys(record)) == Set(expected) ||
            throw(ArgumentError("invalid or unsupported $label fields"))
    end
    get(document, "format", nothing) == "AMAPSim parameter patch" &&
        get(document, "version", nothing) === 1 || throw(ArgumentError("unsupported patch format/version"))
    baseline = read_baseline(document["base"]["path"];
        expected_sha256=document["base"]["sha256"])
    get(document["edits"], "unit", nothing) == "dimensionless" ||
        throw(ArgumentError("patch multipliers must be dimensionless"))
    edits = Edits(document["edits"]["initial_organ_length_scale"],
        document["edits"]["initial_organ_diameter_scale"])
    settings = RunSettings(parse(UInt64, document["run"]["seed"]), document["run"]["horizon"])
    apply_edits(baseline.parameters, edits)
    # All parsing and validation precedes mutation of the current editor.
    same_base = state.baseline !== nothing &&
        state.baseline.path == baseline.path && state.baseline.sha256 == baseline.sha256
    if !same_base
        state.baseline_run = state.candidate = state.accepted = nothing
    end
    state.baseline, state.draft, state.settings = baseline, edits, settings
    return state
end

end
