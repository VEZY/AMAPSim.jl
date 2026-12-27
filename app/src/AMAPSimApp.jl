module AMAPSimApp

import AMAPSim
import ArgParse
import JSON
import Logging

export main

const EXIT_SUCCESS = 0
const EXIT_WORKFLOW_ERROR = 1
const EXIT_USAGE_ERROR = 2

const QUERIES = (
    "inspect" => ("PROFILE.toml", "Inspect a species profile and its models."),
    "validate" => ("PROFILE.toml", "Check a species profile before generating a plant."),
    "models" => ("ORGAN", "List models, optionally filtered by organ (e.g. Leaf)."),
    "describe" => ("MODEL", "Describe a model reference returned by models."),
)

function query_settings(command)
    name, description = only(spec for (key, spec) in QUERIES if key == command)
    settings = ArgParse.ArgParseSettings(
        prog = "amapsim $command",
        description = description,
        epilog = "Returns JSON on stdout on success, or a JSON diagnostic on stderr.",
        exc_handler = ArgParse.debug_handler,
        exit_after_help = false,
    )
    ArgParse.@add_arg_table! settings begin
        "target"
        metavar = name
        required = command != "models"
        "--json"
        help = "emit JSON (default for this command)"
        action = :store_true
    end
    return settings
end

function cli_settings()
    settings = ArgParse.ArgParseSettings(
        prog = "amapsim",
        description = "Generate an AMAPSim plant at a legacy developmental horizon.",
        epilog = "STAGE is not calendar time, thermal time, physiological age, " *
                 "or calibrated phenology. Only native MTG and standalone embedded " *
                 "OPF 2.0 are written; linked OPS, legacy output modules, and " *
                 "compiled plugins are not supported.",
        exc_handler = ArgParse.debug_handler,
        exit_after_help = false,
    )
    ArgParse.@add_arg_table! settings begin
        "parameter_file"
        help = "version-2 AMAPSim parameter file (.fpa) or species profile (.toml)"
        metavar = "PARAMETER_FILE"
        required = true
        "stage"
        help = "nonnegative integer legacy developmental horizon"
        metavar = "STAGE"
        arg_type = Int
        required = true
        "--seed"
        help = "nonnegative deterministic random seed"
        arg_type = Int
        default = 1
        "--format"
        help = "architectural output format: mtg or standalone embedded opf"
        arg_type = String
        default = "mtg"
        range_tester = value -> value in ("mtg", "opf")
        "--output", "-o"
        help = "output path; defaults to <parameter>_<stage>_<seed>.<format>"
        metavar = "PATH"
        "--manifest"
        help = "optional TOML run-manifest path"
        metavar = "PATH"
        "--position"
        help = "plant X Y Z position in centimetres"
        metavar = "CM"
        arg_type = Float64
        nargs = 3
        default = [0.0, 0.0, 0.0]
        "--light-direction"
        help = "explicit X Y Z light direction required by insertion mode 8"
        metavar = "VALUE"
        arg_type = Float64
        nargs = 3
        "--internode-sides"
        help = "number of sides used for OPF internode meshes"
        arg_type = Int
        default = 8
        "--cap-ends"
        help = "cap OPF internode mesh ends"
        action = :store_true
        "--overwrite"
        help = "replace existing output and manifest paths"
        action = :store_true
        "--json"
        help = "emit paths as JSON on stdout, or a JSON diagnostic on stderr"
        action = :store_true
    end
    return settings
end

function _query(command, target)
    command == "inspect" && return AMAPSim.inspect_profile(target)
    command == "validate" && return AMAPSim.validate_profile(target)
    command == "describe" && return AMAPSim.describe_model(target)
    return isnothing(target) ? AMAPSim.available_models() :
           AMAPSim.available_models(Symbol(target))
end

function _default_output_path(parameter_file, stage, seed, format)
    parameter_name = splitext(basename(parameter_file))[1]
    filename = "$(parameter_name)_$(stage)_$(seed).$(format)"
    return abspath(filename)
end

function _destination(path, label::AbstractString, overwrite::Bool)
    destination = abspath(path)
    isdir(dirname(destination)) ||
        throw(ArgumentError("$label directory does not exist: $(dirname(destination))"))
    ispath(destination) &&
        !overwrite &&
        throw(ArgumentError("$label already exists: $destination"))
    return destination
end

function _run(parsed; stdout::IO = Base.stdout)
    stage = parsed["stage"]
    seed = parsed["seed"]
    format = Symbol(parsed["format"])
    overwrite = parsed["overwrite"]
    parameter_file = parsed["parameter_file"]
    output =
        isnothing(parsed["output"]) ?
        _default_output_path(parameter_file, stage, seed, format) : parsed["output"]
    output = _destination(output, "plant output", overwrite)
    manifest = if isnothing(parsed["manifest"])
        nothing
    else
        _destination(parsed["manifest"], "run manifest", overwrite)
    end
    !isnothing(manifest) &&
        manifest == output &&
        throw(ArgumentError("plant output and run manifest must use different paths"))

    result = AMAPSim.generate_plant(
        parameter_file;
        stage,
        seed,
        position = Tuple(parsed["position"]),
    )
    if format == :opf
        geometry_keywords =
            (internode_sides = parsed["internode-sides"], cap_ends = parsed["cap-ends"])
        light_direction = parsed["light-direction"]
        if isempty(light_direction)
            AMAPSim.build_geometry!(result; geometry_keywords...)
        else
            AMAPSim.build_geometry!(
                result;
                geometry_keywords...,
                light_direction = Tuple(light_direction),
            )
        end
    end
    written_output = AMAPSim.write_plant(output, result; format, overwrite)
    parsed["json"] || println(stdout, "plant: $written_output")

    written_manifest = nothing
    if !isnothing(manifest)
        written_manifest = AMAPSim.write_run_manifest(
            manifest,
            result;
            outputs = (written_output,),
            include_geometry = format == :opf,
            overwrite,
        )
        parsed["json"] || println(stdout, "manifest: $written_manifest")
    end
    return (plant = written_output, manifest = written_manifest)
end

function _hint(command, parsed)
    command == "describe" && return "Use an exact reference from 'amapsim models'."
    command == "models" && return "Try 'amapsim models' without an organ filter."
    if command == "generate"
        parsed["format"] == "opf" &&
            return "Check geometry options or use --format mtg for architecture only."
        return "Check input, output paths and options with 'amapsim --help'."
    end
    return "Check the profile, architecture path and references in 'amapsim models'."
end

function _print_json(io, response, log = nothing)
    if !isnothing(log) && position(log) > 0
        response = merge(response, (warnings = String(take!(log)),))
    end
    println(io, JSON.json(response))
end

"""
    main(args=ARGS; stdout=stdout, stderr=stderr) -> Int

Run a query or generate one plant without terminating Julia. Return `0` for
success, `2` for argument parsing errors and `1` for workflow failures.
Queries and generation with `--json` return one JSON object on stdout on
success or stderr on failure.
"""
function main(args = ARGS; stdout::IO = Base.stdout, stderr::IO = Base.stderr)
    arguments = String[args...]
    query = !isempty(arguments) && any(pair -> first(pair) == first(arguments), QUERIES)
    command = query ? popfirst!(arguments) : "generate"
    settings = query ? query_settings(command) : cli_settings()
    if any(argument -> argument in ("--help", "-h"), arguments)
        ArgParse.show_help(stdout, settings; exit_when_done = false)
        if !query
            println(stdout, "JSON commands")
            for (key, (name, description)) in QUERIES
                target = key == "models" ? "[$name]" : name
                println(stdout, "  ", rpad("$key $target", 26), description)
            end
        end
        return EXIT_SUCCESS
    end

    parsed = try
        ArgParse.parse_args(arguments, settings)
    catch error
        error isa InterruptException && rethrow()
        if error isa ArgParse.ArgParseError
            usage = ArgParse.usage_string(settings)
            if query || "--json" in arguments
                diagnostic = (code = "usage_error", message = error.text, hint = usage)
                _print_json(stderr, (; ok = false, command, error = diagnostic))
            else
                println(stderr, "amapsim: ", error.text)
                println(stderr, usage)
            end
            return EXIT_USAGE_ERROR
        end
        rethrow()
    end

    # Keep writer progress off the JSON streams, preserving geometry warnings.
    json = query || parsed["json"]
    log = json ? IOBuffer() : nothing
    try
        if json
            result = Logging.with_logger(Logging.SimpleLogger(log, Logging.Warn)) do
                query ? _query(command, parsed["target"]) : _run(parsed; stdout)
            end
            _print_json(stdout, (; ok = true, command, result), log)
        else
            _run(parsed; stdout)
        end
    catch error
        error isa InterruptException && rethrow()
        message = sprint(showerror, error)
        if json
            diagnostic = (; code = "workflow_error", message, hint = _hint(command, parsed))
            _print_json(stderr, (; ok = false, command, error = diagnostic), log)
        else
            println(stderr, "amapsim: ", message)
        end
        return EXIT_WORKFLOW_ERROR
    end
    return EXIT_SUCCESS
end

end
