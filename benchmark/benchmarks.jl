module AMAPSimBenchmarks

using AMAPSim
using AMAPSim.Modeling
using BenchmarkTools
import MultiScaleTreeGraph
using MultiScaleTreeGraph: parent, symbol, traverse
import PlantGeom
import PlantSimEngine
using Pkg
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

module CoffeeLeafBenchmarkFixture
using AMAPSim
end

const COFFEE_LEAF_BENCHMARK_HORIZON = 3
const COFFEE_LEAF_BENCHMARK_SEED = 2026
const COFFEE_LEAF_PRODUCTION_INDEX = 3
const COFFEE_LEAF_PRODUCTION_NAME = "Opposite leaf pairs"
const _COFFEE_LEAF_FIXTURE_LOADED = Ref(false)
const COFFEE_LEAF_BENCHMARK_KEYS = (
    "coffee_leaf/topology_growth",
    "coffee_leaf/finalization",
    "coffee_leaf/geometry_construction",
    "coffee_leaf/lifecycle_continuation",
)

function _ensure_coffee_leaf_fixture!()
    _COFFEE_LEAF_FIXTURE_LOADED[] && return CoffeeLeafBenchmarkFixture
    Base.include(
        CoffeeLeafBenchmarkFixture,
        joinpath(pkgdir(AMAPSim), "examples", "coffee", "run.jl"),
    )
    _COFFEE_LEAF_FIXTURE_LOADED[] = true
    return CoffeeLeafBenchmarkFixture
end

function _coffee_leaf_fixture_binding(name::Symbol)
    fixture = _ensure_coffee_leaf_fixture!()
    return Base.invokelatest(getproperty, fixture, name)
end

function _coffee_leaf_fixture_call(name::Symbol, args...; kwargs...)
    callable = _coffee_leaf_fixture_binding(name)
    return Base.invokelatest(callable, args...; kwargs...)
end

_coffee_leaf_parameter_path() =
    _coffee_leaf_fixture_binding(:PARAMETER_PATH)

_coffee_leaf_direct_products(axis) =
    _coffee_leaf_fixture_call(:_coffee_axis_direct_leaf_products, axis)

function _git_output(path::AbstractString, args...)
    command = Cmd(["git", "-C", path, String.(args)...])
    return strip(read(pipeline(command; stderr=devnull), String))
end

function _source_metadata(package::Module)
    path = pkgdir(package)
    dependency = get(Pkg.dependencies(), Base.PkgId(package).uuid, nothing)
    if !isnothing(dependency) && dependency.is_tracking_registry &&
       !isnothing(dependency.tree_hash)
        realpath(dependency.source) == realpath(path) || error(
            "Resolved package source differs from the loaded $(nameof(package)) source",
        )
        return merge(
            Dict("version" => string(pkgversion(package)), "path" => path),
            _registry_tree_metadata(path, dependency.tree_hash),
        )
    end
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
        "revision_kind" => "git-commit",
        "state" => state,
    )
end

function _registry_tree_metadata(path::AbstractString, expected_hash::AbstractString)
    occursin(r"^[0-9a-f]{40}$", expected_hash) || throw(ArgumentError(
        "Registered source must have a lowercase Git tree hash",
    ))
    actual_hash = bytes2hex(Pkg.GitTools.tree_hash(path))
    return Dict(
        "revision" => String(expected_hash),
        "revision_kind" => "git-tree-sha1",
        "observed_tree_hash" => actual_hash,
        "state" => actual_hash == expected_hash ? "clean" : "dirty",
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

function _boolean(name::AbstractString, default::Bool)
    value = lowercase(strip(get(ENV, name, string(default))))
    value == "true" && return true
    value == "false" && return false
    throw(ArgumentError("$name must be true or false, got $(repr(value))"))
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
        coffee_leaf=_boolean("AMAPSIM_BENCHMARK_COFFEE_LEAF", false),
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
    return (; topology, model)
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
    return (; topology=first_topology, model)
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
    scene = PlantSimEngine.source_node(model, first(plants))
    while parent(scene) !== nothing
        scene = parent(scene)
    end
    return scene
end

function _scene_workload(scene; model=nothing)
    nodes = collect(traverse(scene, identity))
    plant_nodes = filter(
        node -> symbol(node) == :Plant,
        nodes,
    )
    processed_events = 0
    if !isnothing(model)
        for plant in plant_nodes
            status = PlantSimEngine.model_status(model, plant)
            hasproperty(status, :processed_events) || continue
            processed_events += status.processed_events
        end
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
    workload = _scene_workload(_model_scene(model); model)
    workload["model_instance_count"] = length(model.instances)
    workload["model_object_count"] = length(PlantSimEngine.model_objects(model))
    return workload
end

function _coffee_leaf_parameters()
    return _coffee_leaf_fixture_call(:coffee_parameters)
end

function _coffee_leaf_parameter_metadata(parameters)
    parameter_path = _coffee_leaf_parameter_path()
    raw_parameters = _coffee_leaf_fixture_call(:read_parameters, parameter_path)
    raw_parameters.source.sha256 == parameters.source.sha256 || error(
        "coffee benchmark raw and effective parameters must share one source",
    )
    raw_symbols = String[
        string(program.organ_symbol) for
        program in raw_parameters.lateral_productions
    ]
    effective_symbols = String[
        string(program.organ_symbol) for
        program in parameters.lateral_productions
    ]
    return Dict(
        "path" => parameter_path,
        "sha256" => parameters.source.sha256,
        "raw_program_count" => length(raw_symbols),
        "effective_program_count" => length(effective_symbols),
        "raw_organ_symbols" => raw_symbols,
        "effective_organ_symbols" => effective_symbols,
        "mapped_profile_index" => COFFEE_LEAF_PRODUCTION_INDEX,
        "mapped_profile_name" => COFFEE_LEAF_PRODUCTION_NAME,
    )
end

function _coffee_leaf_topology_fixture(
    parameters;
    horizon::Integer=COFFEE_LEAF_BENCHMARK_HORIZON,
)
    return _coffee_leaf_fixture_call(
        :generate_plant,
        parameters;
        stage=horizon,
        seed=COFFEE_LEAF_BENCHMARK_SEED,
    )
end

function _finalize_coffee_leaf_fixture!(
    result;
    horizon::Real=COFFEE_LEAF_BENCHMARK_HORIZON,
)
    _coffee_leaf_fixture_call(:finalize_coffee!, result, horizon)
    return result
end

function _coffee_leaf_finalized_fixture(parameters)
    return _finalize_coffee_leaf_fixture!(
        _coffee_leaf_topology_fixture(parameters),
    )
end

function _construct_coffee_leaf_geometry!(result, parameters)
    _coffee_leaf_fixture_call(
        :reconstruct_coffee_geometry!,
        result;
        parameters,
        seed=COFFEE_LEAF_BENCHMARK_SEED,
    )
    return result
end

function _coffee_leaf_continuation_fixture(parameters)
    return _coffee_leaf_topology_fixture(parameters; horizon=1)
end

function _continue_coffee_leaf_fixture!(result)
    AMAPSim.advance_to!(
        result.simulation,
        COFFEE_LEAF_BENCHMARK_HORIZON,
    )
    return result
end

function _coffee_leaf_state(result)
    scene_workload = _scene_workload(
        result.topology.scene;
        model=result.model,
    )
    plant_status = PlantSimEngine.model_status(result.model, result.topology.plant)
    program_axes =
        _coffee_leaf_fixture_call(:_coffee_leaf_program_axes, result)
    leaves = _coffee_leaf_fixture_call(:_coffee_leaves, result)
    model_objects = PlantSimEngine.model_objects(result.model)
    leaf_objects = PlantSimEngine.model_objects(result.model; scale=:Leaf)
    leaves_by_id = Dict(
        MultiScaleTreeGraph.node_id(leaf) => leaf for leaf in leaves
    )
    registered_identity_count = count(leaf_objects) do object
        node = PlantSimEngine.source_node(result.model, object)
        leaf = get(
            leaves_by_id,
            MultiScaleTreeGraph.node_id(node),
            nothing,
        )
        leaf === node &&
            PlantSimEngine.model_status(result.model, node) === object.status
    end
    geometry_owner_count = count(
        PlantGeom.has_geometry,
        traverse(result.topology.scene, identity),
    )
    leaf_geometry_owner_count = count(PlantGeom.has_geometry, leaves)
    estimated_leaf_area_cm2 = sum(
        Float64(
            get(
                MultiScaleTreeGraph.node_attributes(leaf),
                :EstimatedLeafAreaCm2,
                0.0,
            ),
        ) for leaf in leaves;
        init=0.0,
    )
    trunk_internodes =
        _coffee_leaf_fixture_call(:_axis_internodes, result.topology.axis)
    pipe_model_applied = !isempty(trunk_internodes) && haskey(
        MultiScaleTreeGraph.node_attributes(first(trunk_internodes)),
        :PipeModelSupportedDemand,
    )
    pipe_supported_leaf_area_m2 = if pipe_model_applied
        Float64(first(trunk_internodes)[:PipeModelSupportedDemand])
    else
        0.0
    end
    return merge(
        scene_workload,
        Dict(
            "benchmark_horizon" => COFFEE_LEAF_BENCHMARK_HORIZON,
            "benchmark_seed" => COFFEE_LEAF_BENCHMARK_SEED,
            "development_time" => Float64(plant_status.development_time),
            "profile_index" =>
                COFFEE_LEAF_PRODUCTION_INDEX,
            "profile_name" =>
                COFFEE_LEAF_PRODUCTION_NAME,
            "leaf_program_axis_count" => length(program_axes),
            "realized_leaf_program_axis_count" => count(
                !isempty ∘ _coffee_leaf_direct_products,
                program_axes,
            ),
            "pending_leaf_program_axis_count" => count(
                isempty ∘ _coffee_leaf_direct_products,
                program_axes,
            ),
            "native_leaf_count" => length(leaves),
            "model_object_count" => length(model_objects),
            "model_revision" =>
                PlantSimEngine.Advanced.model_revision(result.model),
            "registered_leaf_object_count" => length(leaf_objects),
            "registered_leaf_identity_count" => registered_identity_count,
            "native_leaf_pse_identity_complete" =>
                registered_identity_count == length(leaves) == length(leaf_objects),
            "bindings_dirty" =>
                PlantSimEngine.Advanced.bindings_dirty(result.model),
            "geometry_owner_count" => geometry_owner_count,
            "native_leaf_geometry_owner_count" => leaf_geometry_owner_count,
            "estimated_leaf_area_cm2" => estimated_leaf_area_cm2,
            "estimated_leaf_area_m2" => estimated_leaf_area_cm2 / 10_000,
            "pipe_model_applied" => pipe_model_applied,
            "pipe_supported_leaf_area_m2" => pipe_supported_leaf_area_m2,
        ),
    )
end

const _COFFEE_LEAF_DELTA_FIELDS = (
    "development_time",
    "leaf_program_axis_count",
    "realized_leaf_program_axis_count",
    "pending_leaf_program_axis_count",
    "native_leaf_count",
    "model_object_count",
    "model_revision",
    "registered_leaf_object_count",
    "registered_leaf_identity_count",
    "geometry_owner_count",
    "native_leaf_geometry_owner_count",
    "estimated_leaf_area_cm2",
    "estimated_leaf_area_m2",
    "pipe_supported_leaf_area_m2",
)

function _coffee_leaf_transition_workload(before, result)
    after = _coffee_leaf_state(result)
    workload = copy(after)
    workload["bindings_dirty_before"] = before["bindings_dirty"]
    workload["bindings_dirty_after"] = after["bindings_dirty"]
    workload["native_leaf_pse_identity_complete_before"] =
        before["native_leaf_pse_identity_complete"]
    workload["native_leaf_pse_identity_complete_after"] =
        after["native_leaf_pse_identity_complete"]
    workload["pipe_model_applied_before"] = before["pipe_model_applied"]
    workload["pipe_model_applied_after"] = after["pipe_model_applied"]
    for name in _COFFEE_LEAF_DELTA_FIELDS
        workload["$(name)_before"] = before[name]
        workload["$(name)_after"] = after[name]
        workload["$(name)_delta"] = after[name] - before[name]
    end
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

    if config.coffee_leaf
        coffee_parameters = _coffee_leaf_parameters()
        coffee_topology = _coffee_leaf_topology_fixture(coffee_parameters)
        workloads[COFFEE_LEAF_BENCHMARK_KEYS[1]] =
            _coffee_leaf_state(coffee_topology)

        before_finalization = _coffee_leaf_state(coffee_topology)
        _finalize_coffee_leaf_fixture!(coffee_topology)
        workloads[COFFEE_LEAF_BENCHMARK_KEYS[2]] =
            _coffee_leaf_transition_workload(
                before_finalization,
                coffee_topology,
            )

        before_geometry = _coffee_leaf_state(coffee_topology)
        _construct_coffee_leaf_geometry!(coffee_topology, coffee_parameters)
        workloads[COFFEE_LEAF_BENCHMARK_KEYS[3]] =
            _coffee_leaf_transition_workload(
                before_geometry,
                coffee_topology,
            )

        coffee_continuation =
            _coffee_leaf_continuation_fixture(coffee_parameters)
        before_continuation = _coffee_leaf_state(coffee_continuation)
        _continue_coffee_leaf_fixture!(coffee_continuation)
        workloads[COFFEE_LEAF_BENCHMARK_KEYS[4]] =
            _coffee_leaf_transition_workload(
                before_continuation,
                coffee_continuation,
            )
    end

    for path in config.parameter_files
        parameters = read_parameters(path)
        case_name = parameters.source.plant_name
        initial = build_initial_topology(parameters)
        workloads["model_construction/$case_name"] = _scene_workload(initial.scene)

        single = _single_plant(parameters, config.steps)
        single_workload = _scene_workload(
            single.topology.scene;
            model=single.model,
        )
        workloads["single_plant/$case_name"] = single_workload
        workloads["outputs/$case_name/snapshot"] = merge(
            copy(single_workload),
            Dict("row_count" => length(snapshot_table(single.topology))),
        )
        workloads["outputs/$case_name/summary"] = merge(
            copy(single_workload),
            Dict("row_count" => length(summary_table(single.topology))),
        )

        build_geometry!(single.topology)
        workloads["geometry/$case_name"] = copy(single_workload)

        coordinated = _coordinated_plants(parameters, config.steps, config.plants)
        workloads["coordinated_plants/$case_name"] = _scene_workload(
            coordinated.topology.scene;
            model=coordinated.model,
        )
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

    parameter_metadata = Dict{String,Any}()
    if config.coffee_leaf
        coffee_parameters = _coffee_leaf_parameters()
        suite["coffee_leaf"] = BenchmarkGroup()
        suite["coffee_leaf"]["topology_growth"] =
            @benchmarkable _coffee_leaf_topology_fixture($coffee_parameters) evals = 1
        suite["coffee_leaf"]["finalization"] =
            @benchmarkable _finalize_coffee_leaf_fixture!(result) setup = (
                result = _coffee_leaf_topology_fixture($coffee_parameters)
            ) evals = 1
        suite["coffee_leaf"]["geometry_construction"] =
            @benchmarkable _construct_coffee_leaf_geometry!(
                result,
                $coffee_parameters,
            ) setup = (
                result = _coffee_leaf_finalized_fixture($coffee_parameters)
            ) evals = 1
        suite["coffee_leaf"]["lifecycle_continuation"] =
            @benchmarkable _continue_coffee_leaf_fixture!(result) setup = (
                result = _coffee_leaf_continuation_fixture($coffee_parameters)
            ) evals = 1
        parameter_metadata["task13_coffee_leaf"] =
            _coffee_leaf_parameter_metadata(coffee_parameters)
    end

    isempty(config.parameter_files) && return suite, parameter_metadata

    suite["parameters"] = BenchmarkGroup()
    suite["model_construction"] = BenchmarkGroup()
    suite["single_plant"] = BenchmarkGroup()
    suite["coordinated_plants"] = BenchmarkGroup()
    suite["geometry"] = BenchmarkGroup()
    suite["outputs"] = BenchmarkGroup()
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
            topology = _single_plant($parameters, $(config.steps)).topology
        ) evals = 1
        suite["outputs"]["$case_name/snapshot"] = @benchmarkable snapshot_table(topology) setup = (
            topology = _single_plant($parameters, $(config.steps)).topology
        ) evals = 1
        suite["outputs"]["$case_name/summary"] = @benchmarkable summary_table(topology) setup = (
            topology = _single_plant($parameters, $(config.steps)).topology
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
        "coffee_leaf_enabled" => config.coffee_leaf,
        "manifest_sha256" => _manifest_sha256(),
        "coffee_leaf_benchmark_horizon" => COFFEE_LEAF_BENCHMARK_HORIZON,
        "coffee_leaf_benchmark_seed" => COFFEE_LEAF_BENCHMARK_SEED,
        "coffee_leaf_profile_index" =>
            COFFEE_LEAF_PRODUCTION_INDEX,
        "coffee_leaf_profile_name" =>
            COFFEE_LEAF_PRODUCTION_NAME,
    )
    return Dict(
        "schema_version" => BENCHMARK_REPORT_SCHEMA_VERSION,
        "metadata" => metadata,
        "sources" => Dict(
            "AMAPSim" => _source_metadata(AMAPSim),
            "MultiScaleTreeGraph" => _source_metadata(MultiScaleTreeGraph),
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
