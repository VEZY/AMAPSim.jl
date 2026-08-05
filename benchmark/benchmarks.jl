module AMAPSimBenchmarks

using AMAPSim
using BenchmarkTools
import PlantSimEngine
using TOML

function _positive_integer(name::AbstractString, default::Integer)
    value = parse(Int, get(ENV, name, string(default)))
    value > 0 || throw(ArgumentError("$name must be positive, got $value"))
    return value
end

function _positive_float(name::AbstractString, default::Real)
    value = parse(Float64, get(ENV, name, string(default)))
    isfinite(value) && value > 0 ||
        throw(ArgumentError("$name must be finite and positive, got $value"))
    return value
end

function benchmark_config(parameter_files=String[])
    paths = abspath.(String.(parameter_files))
    for path in paths
        isfile(path) || throw(ArgumentError("parameter file does not exist: $path"))
    end
    return (
        parameter_files=paths,
        steps=_positive_integer("AMAPSIM_BENCHMARK_STEPS", 1),
        plants=_positive_integer("AMAPSIM_BENCHMARK_PLANTS", 2),
        queue_events=_positive_integer("AMAPSIM_BENCHMARK_QUEUE_EVENTS", 1_000),
        seconds=_positive_float("AMAPSIM_BENCHMARK_SECONDS", 1.0),
        samples=_positive_integer("AMAPSIM_BENCHMARK_SAMPLES", 3),
        output=get(ENV, "AMAPSIM_BENCHMARK_OUTPUT", ""),
    )
end

function _schedule_and_drain(event_count::Integer)
    queue = BudEventQueue{Float64}()
    for event in 1:event_count
        schedule_event!(queue, event, Float64(event), :benchmark)
    end
    while !isempty(queue)
        pop_event!(queue)
    end
    return queue
end

function _single_plant(parameters, steps::Integer)
    topology = build_initial_topology(parameters)
    model = build_model(
        topology;
        development_increment=1.0,
        parameters,
        seed=1,
    )
    PlantSimEngine.run!(model; steps, outputs=:none)
    return topology
end

function _coordinated_plants(parameters, steps::Integer, plant_count::Integer)
    first_topology = build_initial_topology(parameters; plant_index=1)
    topologies = [first_topology]
    for plant_index in 2:plant_count
        push!(
            topologies,
            add_initial_plant!(
                first_topology.scene,
                parameters;
                plant_index,
                position=(2.0 * (plant_index - 1), 0.0, 0.0),
            ),
        )
    end
    parameter_map = Dict(index => parameters for index in 1:plant_count)
    model = build_model(
        topologies;
        development_increment=1.0,
        parameters=parameter_map,
        seed=1,
        coordinate_plants=true,
    )
    PlantSimEngine.run!(model; steps, outputs=:none)
    return first_topology.scene
end

function benchmark_suite(config=benchmark_config())
    suite = BenchmarkGroup()
    suite["event_queue"] = BenchmarkGroup()
    suite["event_queue"]["schedule_and_drain"] =
        @benchmarkable _schedule_and_drain($(config.queue_events)) evals = 1
    suite["topology"] = BenchmarkGroup()
    suite["topology"]["minimal_initialization"] =
        @benchmarkable build_initial_topology() evals = 1

    isempty(config.parameter_files) && return suite, Dict{String,Any}()

    suite["parameters"] = BenchmarkGroup()
    suite["model_construction"] = BenchmarkGroup()
    suite["single_plant"] = BenchmarkGroup()
    suite["coordinated_plants"] = BenchmarkGroup()
    suite["geometry"] = BenchmarkGroup()
    suite["outputs"] = BenchmarkGroup()
    parameter_metadata = Dict{String,Any}()

    for path in config.parameter_files
        parameters = read_parameters(path)
        case_name = parameters.source.plant_name
        haskey(parameter_metadata, case_name) &&
            throw(ArgumentError("parameter case names must be unique, got '$case_name' twice"))
        parameter_metadata[case_name] = Dict(
            "path" => path,
            "sha256" => parameters.source.sha256,
        )

        suite["parameters"][case_name] = @benchmarkable read_parameters($path) evals = 1
        suite["model_construction"][case_name] = @benchmarkable begin
            topology = build_initial_topology($parameters)
            build_model(
                topology;
                development_increment=1.0,
                parameters=$parameters,
                seed=1,
            )
        end evals = 1
        suite["single_plant"][case_name] =
            @benchmarkable _single_plant($parameters, $(config.steps)) evals = 1
        suite["coordinated_plants"][case_name] = @benchmarkable _coordinated_plants(
            $parameters,
            $(config.steps),
            $(config.plants),
        ) evals = 1
        suite["geometry"][case_name] = @benchmarkable build_geometry!(topology) setup = (
            topology = _single_plant($parameters, $(config.steps))
        ) evals = 1
        suite["outputs"]["$case_name/snapshot"] = @benchmarkable snapshot_table(topology) setup = (
            topology = _single_plant($parameters, $(config.steps))
        ) evals = 1
        suite["outputs"]["$case_name/summary"] = @benchmarkable summary_table(topology) setup = (
            topology = _single_plant($parameters, $(config.steps))
        ) evals = 1
    end

    return suite, parameter_metadata
end

function _benchmark_rows!(rows, group::BenchmarkGroup, prefix=String[])
    for key in sort!(collect(keys(group)); by=string)
        value = group[key]
        path = [prefix; string(key)]
        if value isa BenchmarkGroup
            _benchmark_rows!(rows, value, path)
        else
            estimate = median(value)
            rows[join(path, '/')] = Dict(
                "time_ns" => estimate.time,
                "memory_bytes" => estimate.memory,
                "allocations" => estimate.allocs,
            )
        end
    end
    return rows
end

function benchmark_report(results, config, parameter_metadata)
    metadata = Dict{String,Any}(
        "julia_version" => string(VERSION),
        "kernel" => string(Sys.KERNEL),
        "architecture" => string(Sys.ARCH),
        "cpu" => Sys.CPU_NAME,
        "threads" => Threads.nthreads(),
        "amapsim_version" => string(pkgversion(AMAPSim)),
        "amapsim_path" => pkgdir(AMAPSim),
        "plantsimengine_version" => string(pkgversion(PlantSimEngine)),
        "plantsimengine_path" => pkgdir(PlantSimEngine),
        "development_increment" => 1.0,
        "random_seed" => 1,
        "retained_outputs" => "none",
        "steps" => config.steps,
        "plants" => config.plants,
        "queue_events" => config.queue_events,
        "seconds" => config.seconds,
        "samples" => config.samples,
    )
    return Dict(
        "metadata" => metadata,
        "parameters" => parameter_metadata,
        "benchmarks" => _benchmark_rows!(Dict{String,Any}(), results),
    )
end

function _write_report(report, output::AbstractString)
    if isempty(output)
        TOML.print(stdout, report; sorted=true)
        println()
        return nothing
    end
    destination = abspath(output)
    mkpath(dirname(destination))
    open(destination, "w") do io
        TOML.print(io, report; sorted=true)
    end
    return destination
end

function main(parameter_files=ARGS)
    config = benchmark_config(parameter_files)
    suite, parameter_metadata = benchmark_suite(config)
    results = BenchmarkTools.run(
        suite;
        seconds=config.seconds,
        samples=config.samples,
        verbose=true,
    )
    report = benchmark_report(results, config, parameter_metadata)
    return _write_report(report, config.output)
end

end

if abspath(PROGRAM_FILE) == @__FILE__
    AMAPSimBenchmarks.main()
end
