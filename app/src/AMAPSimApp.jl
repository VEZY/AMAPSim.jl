module AMAPSimApp

import AMAPSim
import ArgParse

export main

const EXIT_SUCCESS = 0
const EXIT_WORKFLOW_ERROR = 1
const EXIT_USAGE_ERROR = 2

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
        help = "version-2 AMAPSim parameter file"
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
    end
    return settings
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
    println(stdout, "plant: $written_output")

    if !isnothing(manifest)
        written_manifest = AMAPSim.write_run_manifest(
            manifest,
            result;
            outputs = (written_output,),
            include_geometry = format == :opf,
            overwrite,
        )
        println(stdout, "manifest: $written_manifest")
    end
    return nothing
end

function _print_error(io::IO, prefix::AbstractString, error)
    print(io, prefix)
    showerror(io, error)
    println(io)
    return nothing
end

"""
    main(args=ARGS; stdout=stdout, stderr=stderr) -> Int

Run the optional AMAPSim command-line application and return a conventional
exit code without terminating Julia: `0` for success, `2` for argument parsing
errors, and `1` for parameter, generation, geometry, or output failures.
"""
function main(args = ARGS; stdout::IO = Base.stdout, stderr::IO = Base.stderr)
    settings = cli_settings()
    if any(argument -> argument in ("--help", "-h"), args)
        ArgParse.show_help(stdout, settings; exit_when_done = false)
        return EXIT_SUCCESS
    end

    parsed = try
        ArgParse.parse_args(collect(args), settings)
    catch error
        error isa InterruptException && rethrow()
        if error isa ArgParse.ArgParseError
            println(stderr, "amapsim: ", error.text)
            println(stderr, ArgParse.usage_string(settings))
            return EXIT_USAGE_ERROR
        end
        rethrow()
    end

    try
        _run(parsed; stdout)
    catch error
        error isa InterruptException && rethrow()
        _print_error(stderr, "amapsim: ", error)
        return EXIT_WORKFLOW_ERROR
    end
    return EXIT_SUCCESS
end

end
