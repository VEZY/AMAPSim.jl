module AMAPSimBenchmarks

using AMAPSim
using AMAPSim.Modeling
using BenchmarkTools
using MultiScaleTreeGraph: parent, symbol, traverse
import PlantGeom
import PlantSimEngine
using SHA
using TOML

const BENCHMARK_REPORT_SCHEMA_VERSION = 1
const NATIVE_BRANCHING_FIXTURE = joinpath(
    pkgdir(AMAPSim),
    "test",
    "fixtures",
    "reference",
    "synthetic_immediate_stage1",
    "input",
    "synthetic.fpa",
)

function _git_output(path::AbstractString, args...)
    command = Cmd(["git", "-C", path, String.(args)...])
    return strip(read(pipeline(command; stderr=devnull), String))
end

function _source_metadata(package::Module)
    path = pkgdir(package)
    revision = try
        _git_output(path, "rev-parse", "HEAD")
    catch
        "unavailable"
    end
    state = if revision == "unavailable"
        "unavailable"
    else
        status = try
            _git_output(path, "status", "--porcelain=v1", "--untracked-files=all")
        catch
            nothing
        end
        isnothing(status) ? "unavailable" : (isempty(status) ? "clean" : "dirty")
    end
    return Dict(
        "version" => string(pkgversion(package)),
        "path" => path,
        "revision" => revision,
        "state" => state,
    )
end

function _active_manifest()
    project = Base.active_project()
    isnothing(project) && return nothing
    directory = dirname(project)
    while true
        manifest = joinpath(directory, "Manifest.toml")
        isfile(manifest) && return manifest
        parent = dirname(directory)
        parent == directory && return nothing
        directory = parent
    end
end

function _manifest_sha256()
    manifest = _active_manifest()
    isnothing(manifest) && return "unavailable"
    return bytes2hex(open(SHA.sha256, manifest))
end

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

function _native_small_definition()
    category = AxisCategory(:benchmark_root; initial_physiological_age=1)
    template = PlantTemplate(:benchmark_small; axis_categories=(category,))
    return SceneDefinition(plants=(
        PlantInstance(:small_1, template; seed=1),
        PlantInstance(:small_2, template; position=(2.0, 0.0, 0.0), seed=2),
    ))
end

function _native_branching_definition()
    template = import_fpa(
        NATIVE_BRANCHING_FIXTURE;
        id=:benchmark_branching,
        warn_on_neutral_categories=false,
    )
    return SceneDefinition(plants=(
        PlantInstance(:branching_1, template; seed=1),
    ))
end

function _run_native_small(definition, steps::Integer)
    model = compile_scene(definition)
    PlantSimEngine.run!(model; steps, outputs=:none)
    return model
end

function _run_native_branching(definition, horizon::Real)
    model = compile_scene(definition)
    advance_to!(model, horizon; outputs=:none)
    return model
end

function _model_scene(model)
    plants = PlantSimEngine.model_objects(model; scale=:Plant)
    isempty(plants) && error("native benchmark model contains no Plant object")
    scene = first(plants).status.node
    while parent(scene) !== nothing
        scene = parent(scene)
    end
    return scene
end

function _scene_workload(scene)
    nodes = collect(traverse(scene, identity))
    plant_nodes = filter(
        node -> symbol(node) == :Plant,
        nodes,
    )
    processed_events = 0
    for plant in plant_nodes
        status = plant[:plantsimengine_status]
        hasproperty(status, :processed_events) || continue
        processed_events += status.processed_events
    end
    return Dict(
        "node_count" => length(nodes),
        "plant_count" => length(plant_nodes),
        "axis_count" => count(
            node -> symbol(node) == :Axis,
            nodes,
        ),
        "internode_count" => count(
            node -> symbol(node) == :Internode,
            nodes,
        ),
        "processed_event_count" => processed_events,
    )
end

function _native_model_workload(model)
    workload = _scene_workload(_model_scene(model))
    workload["model_instance_count"] = length(model.instances)
    workload["model_object_count"] = length(PlantSimEngine.model_objects(model))
    return workload
end

function benchmark_workloads(config=benchmark_config())
    workloads = Dict{String,Any}(
        "event_queue/schedule_and_drain" => Dict(
            "scheduled_event_count" => config.queue_events,
            "processed_event_count" => config.queue_events,
            "node_count" => 0,
        ),
    )
    minimal = build_initial_topology()
    workloads["topology/minimal_initialization"] = _scene_workload(minimal.scene)

    small_definition = _native_small_definition()
    small_compiled = compile_scene(small_definition)
    workloads["native_scene/compile_small"] = _native_model_workload(small_compiled)
    workloads["native_scene/run_small"] =
        _native_model_workload(_run_native_small(small_definition, config.steps))

    branching_definition = _native_branching_definition()
    branching_compiled = compile_scene(branching_definition)
    workloads["native_scene/compile_branching"] =
        _native_model_workload(branching_compiled)
    workloads["native_scene/run_branching"] = _native_model_workload(
        _run_native_branching(branching_definition, Float64(config.steps)),
    )

    for path in config.parameter_files
        parameters = read_parameters(path)
        case_name = parameters.source.plant_name
        initial = build_initial_topology(parameters)
        workloads["model_construction/$case_name"] = _scene_workload(initial.scene)

        single = _single_plant(parameters, config.steps)
        single_workload = _scene_workload(single.scene)
        workloads["single_plant/$case_name"] = single_workload
        workloads["outputs/$case_name/snapshot"] = merge(
            copy(single_workload),
            Dict("row_count" => length(snapshot_table(single))),
        )
        workloads["outputs/$case_name/summary"] = merge(
            copy(single_workload),
            Dict("row_count" => length(summary_table(single))),
        )

        build_geometry!(single)
        workloads["geometry/$case_name"] = copy(single_workload)

        coordinated = _coordinated_plants(parameters, config.steps, config.plants)
        workloads["coordinated_plants/$case_name"] = _scene_workload(coordinated)
    end
    return workloads
end

function benchmark_suite(config=benchmark_config())
    suite = BenchmarkGroup()
    suite["event_queue"] = BenchmarkGroup()
    suite["event_queue"]["schedule_and_drain"] =
        @benchmarkable _schedule_and_drain($(config.queue_events)) evals = 1
    suite["topology"] = BenchmarkGroup()
    suite["topology"]["minimal_initialization"] =
        @benchmarkable build_initial_topology() evals = 1

    small_definition = _native_small_definition()
    branching_definition = _native_branching_definition()
    suite["native_scene"] = BenchmarkGroup()
    suite["native_scene"]["compile_small"] =
        @benchmarkable compile_scene($small_definition) evals = 1
    suite["native_scene"]["run_small"] = @benchmarkable PlantSimEngine.run!(
        model;
        steps=$(config.steps),
        outputs=:none,
    ) setup = (model = compile_scene($small_definition)) evals = 1
    suite["native_scene"]["compile_branching"] =
        @benchmarkable compile_scene($branching_definition) evals = 1
    suite["native_scene"]["run_branching"] = @benchmarkable advance_to!(
        model,
        $(Float64(config.steps));
        outputs=:none,
    ) setup = (model = compile_scene($branching_definition)) evals = 1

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

function benchmark_report(
    results,
    config,
    parameter_metadata,
    workloads=Dict{String,Any}(),
)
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
        "manifest_sha256" => _manifest_sha256(),
    )
    return Dict(
        "schema_version" => BENCHMARK_REPORT_SCHEMA_VERSION,
        "metadata" => metadata,
        "sources" => Dict(
            "AMAPSim" => _source_metadata(AMAPSim),
            "PlantGeom" => _source_metadata(PlantGeom),
            "PlantSimEngine" => _source_metadata(PlantSimEngine),
        ),
        "parameters" => parameter_metadata,
        "workloads" => workloads,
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
    workloads = benchmark_workloads(config)
    report = benchmark_report(results, config, parameter_metadata, workloads)
    return _write_report(report, config.output)
end

end

if abspath(PROGRAM_FILE) == @__FILE__
    AMAPSimBenchmarks.main()
end
