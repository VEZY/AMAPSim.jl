"""Bounded, exact A/B reconstruction measurements; run through Kaimon only.

The caller must enforce a hard child-process deadline (at most 600 seconds).
This driver loads four renamed reference functions from a byte-pinned copy of
the pre-optimization source. It never replaces a production method or launches
a Julia process. All geometry calls receive fresh copies of one live snapshot.
"""
module AMAPSimPerf3Geometry

const INCLUDED_AT_NS = time_ns()
const IMPORT_TIMING = @timed @eval begin
    using AMAPSim, Random, SHA, Serialization, TOML
    import MultiScaleTreeGraph as MTG
    import PlantSimEngine as PSE
    import PlantGeom
end
const ENGINE_INCLUDE_TIMING = @timed include(joinpath(
    @__DIR__, "..", "examples", "interactive_growth", "engine.jl",
))
const Growth = AMAPSimInteractiveGrowth
const GB = PlantGeom.GeometryBasics

export prepare_inputs, run_comparison

const BASELINE_REVISION = "9c53fb1"
const BASELINE_SOURCE_SHA256 =
    "707c1d6f5b63c8325bfcd0e3c844317b79e945b45036a6c5a6324a39aa8720e5"
const INPUTS = (
    (:rauh, "test/fixtures/rauh_stage2_extended_profile_replay/rauh_stage2/input.fpa",
     "d6579b1543f80fe5be360996e776699c2397776dca85a3a574a3e0d7e903ff56"),
    (:merisier, "test/fixtures/categorical_profile_replay/merisier_stage2/input.fpa",
     "cf316a3ecd559c69a8b8091b867386ad125c17818c4b3648d8314612d936742a"),
)
const REFERENCE_NAMES = Dict(
    :_geometry_attribute_copy => :_perf3_reference_geometry_attribute_copy,
    :_axis_geometry_products => :_perf3_reference_axis_geometry_products,
    :_build_geometry_view => :_perf3_reference_build_geometry_view,
    :build_geometry! => :_perf3_reference_build_geometry!,
)

struct GeometryBudgetExceeded <: Exception
    phase::String
end

sha(path) = bytes2hex(sha256(read(path)))
digest(value) = bytes2hex(sha256(repr(value)))

metric(t) = Dict{String,Any}(
    "seconds" => t.time,
    "compile_seconds" => t.compile_time,
    "recompile_seconds" => t.recompile_time,
    "allocated_bytes" => t.bytes,
    "allocation_count" => Base.gc_alloc_count(t.gcstats),
    "gc_seconds" => t.gctime,
)

function checkpoint(report, output)
    temporary = output * ".partial"
    open(temporary, "w") do io
        TOML.print(io, report; sorted=true)
    end
    mv(temporary, output; force=true)
    return nothing
end

function check_budget(started, soft_seconds, hard_seconds, phase)
    (time_ns() - started) / 1e9 < soft_seconds &&
        (time_ns() - INCLUDED_AT_NS) / 1e9 < hard_seconds ||
        throw(GeometryBudgetExceeded(phase))
    return nothing
end

function function_name(signature)
    signature isa Expr || return nothing
    signature.head in (:where, :(::)) && return function_name(first(signature.args))
    signature.head === :call || return nothing
    return first(signature.args) isa Symbol ? first(signature.args) : nothing
end

"""Find a top-level function, including one wrapped by Julia's doc macro."""
function documented_function(expression)
    expression isa Expr || return nothing
    expression.head === :function && return expression
    if expression.head === :macrocall
        for argument in expression.args
            found = documented_function(argument)
            found === nothing || return found
        end
    end
    return nothing
end

function renamed_reference(value)
    value isa Symbol && return get(REFERENCE_NAMES, value, value)
    value isa Expr && return Expr(value.head, map(renamed_reference, value.args)...)
    value isa QuoteNode && return QuoteNode(renamed_reference(value.value))
    return value
end

# Macro calls require a line-node argument, and remove_linenums! deliberately
# preserves some such nodes. Normalize every line node instead of dropping it:
# the saved reference and active source necessarily have different filenames.
function normalized_syntax(value)
    value isa LineNumberNode && return LineNumberNode(0, :none)
    value isa Expr && return Expr(value.head, map(normalized_syntax, value.args)...)
    value isa QuoteNode && return QuoteNode(normalized_syntax(value.value))
    return value
end

normalized_expression(expression) = repr(normalized_syntax(expression))

function declaration_label(entry, name)
    name === nothing || return "function $name"
    if entry isa Expr
        entry.head === :macrocall && return "macro $(first(entry.args))"
        if entry.head === :const && !isempty(entry.args)
            assignment = first(entry.args)
            assignment isa Expr && assignment.head === :(=) &&
                return "constant $(first(assignment.args))"
        end
        return "$(entry.head) declaration"
    end
    return string(typeof(entry))
end

function parsed_entries(path)
    parsed = Meta.parseall(read(path, String); filename=path)
    return [entry for entry in parsed.args if !(entry isa LineNumberNode)]
end

"""Install aliases only, while checking that shared baseline helpers are intact."""
function load_reference(baseline_source; baseline_revision=BASELINE_REVISION,
    baseline_source_sha256=BASELINE_SOURCE_SHA256)
    sha(baseline_source) == baseline_source_sha256 ||
        error("reference source is not the pinned $baseline_revision reconstruction")
    current = joinpath(pkgdir(AMAPSim), "src", "geometry", "reconstruction.jl")
    baseline_entries = parsed_entries(baseline_source)
    current_expressions = Set(normalized_expression(entry) for entry in parsed_entries(current))
    definitions = Dict{Symbol,Expr}()
    shared = 0
    for entry in baseline_entries
        definition = documented_function(entry)
        name = definition === nothing ? nothing : function_name(first(definition.args))
        if haskey(REFERENCE_NAMES, name)
            haskey(definitions, name) && error("duplicate reference definition: $name")
            definitions[name] = definition
        else
            normalized_expression(entry) in current_expressions ||
                error("shared reconstruction $(declaration_label(entry, name)) changed outside the four reference functions")
            shared += 1
        end
    end
    Set(keys(definitions)) == Set(keys(REFERENCE_NAMES)) ||
        error("reference must contain exactly the four requested functions")
    for name in (:_geometry_attribute_copy, :_axis_geometry_products, :_build_geometry_view, :build_geometry!)
        alias = REFERENCE_NAMES[name]
        isdefined(AMAPSim, alias) && error("reference alias already exists; use a fresh Kaimon child")
        Core.eval(AMAPSim, renamed_reference(definitions[name]))
    end
    return getfield(AMAPSim, REFERENCE_NAMES[:build_geometry!]), shared
end

function source_paths(baseline_source)
    root = pkgdir(AMAPSim)
    paths = String[abspath(baseline_source), abspath(@__FILE__)]
    for (directory, _, files) in walkdir(joinpath(root, "src"))
        append!(paths, [joinpath(directory, name) for name in files if endswith(name, ".jl")])
    end
    append!(paths, [joinpath(root, input[2]) for input in INPUTS])
    push!(paths, joinpath(root, "examples", "interactive_growth", "engine.jl"))
    for directory in (root, joinpath(root, "benchmark"),
        joinpath(root, "examples", "interactive_growth"))
        for name in ("Project.toml", "Manifest.toml")
            path = joinpath(directory, name)
            isfile(path) && push!(paths, path)
        end
    end
    project = Base.active_project()
    if project !== nothing
        push!(paths, project)
        manifest = joinpath(dirname(project), "Manifest.toml")
        isfile(manifest) && push!(paths, manifest)
    end
    for package in (PlantGeom, MTG, PSE)
        for (directory, _, files) in walkdir(joinpath(pkgdir(package), "src"))
            append!(paths, [joinpath(directory, name) for name in files if endswith(name, ".jl")])
        end
    end
    return sort!(unique(abspath.(paths)))
end

function rng_record(rng)
    buffer = IOBuffer()
    Serialization.serialize(buffer, copy(rng))
    bytes = take!(buffer)
    return (serialized_hex=bytes2hex(bytes), sha256=bytes2hex(sha256(bytes)))
end

"""Freeze all source attributes, including caches and source version counters."""
function source_record(scene)
    nodes = MTG.traverse(scene, identity)
    attributes = [
        (node_id=MTG.node_id(node),
         parent_id=MTG.parent(node) === nothing ? nothing : MTG.node_id(MTG.parent(node)),
         link=MTG.link(node), symbol=MTG.symbol(node), index=MTG.index(node), scale=MTG.scale(node),
         attributes=sort!([(string(name), repr(value))
                          for (name, value) in pairs(MTG.node_attributes(node))]; by=first))
        for node in nodes
    ]
    return repr(attributes)
end

"""Full same-object observation guard, including caches and scheduler status."""
function live_record(session)
    status = PSE.model_status(session.model, session.topology.plant)
    status_values = sort!([
        (string(name), repr(getproperty(status, name)))
        for name in propertynames(status) if name !== :rng
    ]; by=first)
    return (
        attributes=source_record(session.topology.scene), status=repr(status_values),
        parameters=repr(session.parameters),
        architecture_rng=rng_record(status.rng),
        simulation_step=PSE.current_step(session.simulation),
    )
end

prepared_record(entry) = (
    attributes=source_record(entry.scene), parameters=repr(entry.parameters),
)

"""
    prepare_inputs(; output, max_horizon=3.0, soft_seconds=150, hard_seconds=180)

Prepare at most 26 frozen incremental scenes through Kaimon, for example in an
`-O0 --inline=no` child. Save Julia Serialization plus adjacent `output.toml`
provenance. No geometry is reconstructed. A later ordinary `-O2` child can
deserialize these scenes without compiling the biological simulation again.
The controlling Kaimon process must enforce the declared hard deadline.
"""
function prepare_inputs(;
    output::AbstractString, max_horizon::Real=3.0,
    soft_seconds::Real=150.0, hard_seconds::Real=180.0,
)
    max_horizon isa Bool && throw(ArgumentError("invalid preparation horizon"))
    isfinite(max_horizon) && 0 < max_horizon <= 3 && isinteger(4 * max_horizon) ||
        throw(ArgumentError("max_horizon must be a multiple of 0.25 in (0,3]"))
    0 < soft_seconds < hard_seconds <= 180 || throw(ArgumentError("invalid preparation budget"))
    output = abspath(output)
    metadata_path = output * ".toml"
    all(!ispath(path) for path in (output, output * ".partial", metadata_path, metadata_path * ".partial")) ||
        throw(ArgumentError("preparation outputs must be new"))
    mkpath(dirname(output))
    for (_, relative, expected) in INPUTS
        sha(joinpath(pkgdir(AMAPSim), relative)) == expected || error("pinned FPA input changed: $relative")
    end
    hashes = Dict(path => sha(path) for path in source_paths(@__FILE__))
    started = time_ns()
    snapshots = NamedTuple[]
    metadata = Dict{String,Any}(
        "kind" => "perf3_frozen_geometry_inputs", "status" => "running",
        "julia_version" => string(VERSION), "active_project" => something(Base.active_project(), "unavailable"),
        "amapsim_source" => pathof(AMAPSim), "seed" => 1,
        "max_horizon" => Float64(max_horizon), "step" => 0.25,
        "opt_level" => Int(Base.JLOptions().opt_level), "inline_enabled" => Int(Base.JLOptions().can_inline),
        "source_sha256_before" => hashes, "snapshots" => Dict{String,Any}[],
        "imports" => metric(IMPORT_TIMING), "controller_include" => metric(ENGINE_INCLUDE_TIMING),
    )
    try
        for (profile, _, _) in INPUTS
            check_budget(started, soft_seconds, hard_seconds, "$profile preparation setup")
            initialization = @timed Growth.GrowthSession(profile; seed=1,
                max_horizon=Float64(max_horizon), step=0.25)
            session = initialization.value
            try
                for horizon in 0.0:0.25:Float64(max_horizon)
                    check_budget(started, soft_seconds, hard_seconds, "$profile $horizon preparation")
                    advance = if horizon == 0.0
                        nothing
                    else
                        timing = @timed Base.invokelatest(AMAPSim.advance_to!, session.simulation, horizon)
                        session.live_horizon = horizon
                        timing
                    end
                    before = live_record(session)
                    copied = @timed deepcopy(session.topology.scene)
                    live_record(session) == before || error("preparing a snapshot changed the live source/runtime/RNG")
                    source_sha = digest(before)
                    push!(snapshots, (
                        profile=profile, horizon=horizon, scene=copied.value,
                        parameters=session.parameters, source_sha256=source_sha,
                        architecture_rng_sha256=before.architecture_rng.sha256,
                        architecture_rng_serialized_hex=before.architecture_rng.serialized_hex,
                    ))
                    row = Dict{String,Any}(
                        "profile" => string(profile), "horizon" => horizon,
                        "source_sha256" => source_sha,
                        "architecture_rng_sha256" => before.architecture_rng.sha256,
                        "architecture_rng_serialized_hex" => before.architecture_rng.serialized_hex,
                        "snapshot_copy" => metric(copied),
                        "live_source_runtime_rng_unchanged" => true,
                    )
                    horizon == 0.0 && (row["initialization"] = metric(initialization))
                    advance === nothing || (row["simulation_increment"] = metric(advance))
                    push!(metadata["snapshots"], row)
                    println("PERF3_PREPARE profile=", profile, " horizon=", horizon,
                        " snapshots=", length(snapshots), " elapsed_seconds=", (time_ns()-started)/1e9)
                    flush(stdout)
                    checkpoint(metadata, metadata_path)
                end
            finally
                Growth.close!(session)
            end
        end
        check_budget(started, soft_seconds, hard_seconds, "serialize frozen inputs")
        open(output * ".partial", "w") do io
            Serialization.serialize(io, snapshots)
        end
        mv(output * ".partial", output; force=false)
        metadata["serialized_inputs_sha256"] = sha(output)
        metadata["snapshot_count"] = length(snapshots)
        metadata["status"] = "passed_preparation"
    catch exception
        metadata["status"] = exception isa GeometryBudgetExceeded ? "budget_exceeded" : "failed"
        metadata["error"] = sprint(showerror, exception)
        rethrow()
    finally
        after_hashes = Dict(path => sha(path) for path in keys(hashes))
        metadata["source_sha256_after"] = after_hashes
        metadata["source_files_unchanged"] = hashes == after_hashes
        metadata["elapsed_seconds_excluding_initial_imports"] = (time_ns()-started)/1e9
        metadata["elapsed_seconds_since_driver_include"] = (time_ns()-INCLUDED_AT_NS)/1e9
        if hashes != after_hashes
            metadata["status"] = "failed_source_changed"
            checkpoint(metadata, metadata_path)
            error("source changed while preparing frozen inputs")
        end
        checkpoint(metadata, metadata_path)
    end
    return metadata
end

"""Freeze geometry fields without rounding or Julia Serialization object IDs."""
function freeze_geometry(value)
    Base.@nospecialize value
    if value === nothing || value === missing || value isa Number ||
       value isa AbstractString || value isa Symbol || value isa Enum
        return value
    elseif value isa AbstractDict
        return [(freeze_geometry(key), freeze_geometry(value[key]))
                for key in sort!(collect(keys(value)); by=repr)]
    elseif value isa NamedTuple
        return (type=string(typeof(value)), fields=[
            (name, freeze_geometry(getproperty(value, name))) for name in keys(value)
        ])
    elseif value isa Tuple
        return map(freeze_geometry, value)
    elseif value isa AbstractArray
        return (type=string(typeof(value)), size=size(value), values=map(freeze_geometry, collect(value)))
    elseif !(value isa Function) && isstructtype(typeof(value))
        return (type=string(typeof(value)), fields=[
            (name, freeze_geometry(getfield(value, name))) for name in fieldnames(typeof(value))
        ])
    end
    throw(ArgumentError("unsupported exact geometry field $(typeof(value))"))
end

function mesh_record(mesh)
    return (
        coordinate_type=string(eltype(GB.coordinates(mesh))),
        face_type=string(eltype(GB.faces(mesh))),
        vertices=collect(GB.coordinates(mesh)), faces=collect(GB.faces(mesh)),
    )
end

function detached_record(detached, geometry_rng)
    nodes = MTG.traverse(detached, identity)
    sorted_nodes = sort!(collect(nodes); by=MTG.node_id)
    attributes = [
        (node_id=MTG.node_id(node), values=sort!([
            (string(name), repr(value)) for (name, value) in pairs(MTG.node_attributes(node))
            if Symbol(name) !== :geometry && !startswith(string(name), "_scene_")
        ]; by=first)) for node in sorted_nodes
    ]
    owners = filter(PlantGeom.has_geometry, sorted_nodes)
    objects = [(node_id=MTG.node_id(node), geometry=freeze_geometry(node[:geometry])) for node in owners]
    per_owner = @timed [
        (node_id=MTG.node_id(node), mesh=mesh_record(PlantGeom.refmesh_to_mesh(node)))
        for node in owners
    ]
    # Keep the empty-stage case explicit; PlantGeom's scene merger expects at
    # least one geometry owner. No display buffer conversion is performed.
    merged = @timed isempty(owners) ? nothing : PlantGeom.build_merged_mesh_with_map(detached)
    merged_record = if merged.value === nothing
        (vertices=(), faces=(), owners=Int[])
    else
        mesh, map = merged.value
        length(map) == length(GB.faces(mesh)) || error("merged face owner count mismatch")
        (mesh=mesh_record(mesh), owners=Int.(map))
    end
    table = AMAPSim.geometry_table(detached; include_inactive=true, require_geometry=false)
    semantic = (
        attributes=attributes, geometry_objects=objects,
        geometry_table=table, per_owner_meshes=per_owner.value,
        merged_mesh=merged_record, geometry_rng=rng_record(geometry_rng),
    )
    return semantic, metric(per_owner), metric(merged), length(owners)
end

function measured_call(reconstruct, session)
    copied = @timed deepcopy(session.topology.scene)
    geometry_rng = Xoshiro(0)
    geometry = @timed Base.invokelatest(
        reconstruct, copied.value;
        parameters=session.parameters, rng=geometry_rng,
        internode_sides=8, cap_ends=false,
    )
    semantic, owner_metric, merged_metric, owner_count = detached_record(copied.value, geometry_rng)
    record = Dict{String,Any}(
        "snapshot_copy" => metric(copied), "geometry" => metric(geometry),
        "per_owner_materialization" => owner_metric, "merged_mesh" => merged_metric,
        "geometry_owner_count" => owner_count,
        "semantic_sha256" => digest(semantic),
        "geometry_rng_serialized_hex" => semantic.geometry_rng.serialized_hex,
        "geometry_rng_sha256" => semantic.geometry_rng.sha256,
        "geometry_objects_sha256" => digest(semantic.geometry_objects),
        "persisted_attributes_sha256" => digest(semantic.attributes),
        "geometry_table_sha256" => digest(semantic.geometry_table),
        "per_owner_mesh_sha256" => digest(semantic.per_owner_meshes),
        "merged_mesh_sha256" => digest(semantic.merged_mesh),
    )
    return semantic, record
end

function first_difference(reference, candidate)
    for name in keys(reference)
        isequal(getproperty(reference, name), getproperty(candidate, name)) || return string(name)
    end
    return nothing
end

"""
    run_comparison(; baseline_source, output, samples=3, max_horizon=3.0)

Compare the pinned reference and production function on identical incremental
snapshots at seed 1, spacing 0.25, for Rauh then Merisier. Each horizon gets one
declared first/priming pair and at most three warm pairs with alternating order.
Geometry timers exclude copy, fingerprints, mesh materialization and report I/O.
No timings are obtained by subtracting reported compiler time from wall time.
Optional `baseline_revision` and `baseline_source_sha256` pin a later source
for another optimization; defaults retain the original baseline.
The same four renamed functions and unchanged-helper checks still apply.
The controlling Kaimon process must enforce the declared hard deadline.
"""
function run_comparison(;
    baseline_source::AbstractString,
    output::AbstractString,
    prepared_inputs::Union{Nothing,AbstractString}=nothing,
    baseline_revision::AbstractString=BASELINE_REVISION,
    baseline_source_sha256::AbstractString=BASELINE_SOURCE_SHA256,
    samples::Integer=3,
    max_horizon::Real=3.0,
    soft_seconds::Real=500.0,
    hard_seconds::Real=600.0,
)
    VERSION >= v"1.11" || throw(ArgumentError("compiler counters require Julia >= 1.11"))
    samples isa Bool && throw(ArgumentError("samples must be in 1:3"))
    1 <= samples <= 3 || throw(ArgumentError("samples must be in 1:3"))
    max_horizon isa Bool && throw(ArgumentError("max_horizon must be a multiple of 0.25 in (0,3]"))
    isfinite(max_horizon) && 0 < max_horizon <= 3 && isinteger(4 * max_horizon) ||
        throw(ArgumentError("max_horizon must be a multiple of 0.25 in (0,3]"))
    0 < soft_seconds <= 500 && soft_seconds < hard_seconds <= 600 ||
        throw(ArgumentError("invalid bounded process budget"))
    output, baseline_source = abspath(output), abspath(baseline_source)
    !ispath(output) && !ispath(output * ".partial") || throw(ArgumentError("output must be new"))
    isfile(baseline_source) || throw(ArgumentError("baseline_source must be a saved source file"))
    root = realpath(joinpath(@__DIR__, ".."))
    realpath(pkgdir(AMAPSim)) == root || error("AMAPSim loaded from the wrong checkout")
    for (_, relative, expected) in INPUTS
        sha(joinpath(root, relative)) == expected || error("pinned FPA input changed: $relative")
    end
    mkpath(dirname(output))
    paths = source_paths(baseline_source)
    if prepared_inputs !== nothing
        prepared_inputs = abspath(prepared_inputs)
        isfile(prepared_inputs) && isfile(prepared_inputs * ".toml") ||
            throw(ArgumentError("prepared_inputs and its adjacent .toml receipt must exist"))
        append!(paths, [prepared_inputs, prepared_inputs * ".toml"])
    end
    before_hashes = Dict(path => sha(path) for path in paths)
    started = time_ns()
    report = Dict{String,Any}(
        "schema_version" => 1, "kind" => "perf3_exact_geometry_comparison", "status" => "running",
        "baseline_revision" => baseline_revision, "baseline_source" => baseline_source,
        "reference_functions" => sort!(string.(collect(keys(REFERENCE_NAMES)))),
        "baseline_source_sha256" => baseline_source_sha256,
        "julia_version" => string(VERSION), "machine" => Sys.MACHINE,
        "cpu_model" => first(Sys.cpu_info()).model,
        "active_project" => something(Base.active_project(), "unavailable"),
        "amapsim_source" => pathof(AMAPSim), "amapsim_version" => string(Base.pkgversion(AMAPSim)),
        "plantgeom_source" => pathof(PlantGeom), "plantgeom_version" => string(Base.pkgversion(PlantGeom)),
        "plant_sim_engine_version" => string(Base.pkgversion(PSE)),
        "multi_scale_tree_graph_version" => string(Base.pkgversion(MTG)),
        "thread_id" => Threads.threadid(), "threads" => Threads.nthreads(),
        "opt_level" => Int(Base.JLOptions().opt_level),
        "compile_enabled" => Int(Base.JLOptions().compile_enabled),
        "inline_enabled" => Int(Base.JLOptions().can_inline),
        "seed" => 1, "geometry_seed" => 0, "internode_sides" => 8,
        "cap_ends" => false, "profile_order" => [string(input[1]) for input in INPUTS],
        "targets" => collect(0.0:0.25:Float64(max_horizon)), "warm_samples_per_horizon" => samples,
        "soft_budget_seconds" => Float64(soft_seconds), "hard_budget_seconds" => Float64(hard_seconds),
        "imports" => metric(IMPORT_TIMING), "controller_include" => metric(ENGINE_INCLUDE_TIMING),
        "source_sha256_before" => before_hashes,
        "input_sha256" => Dict(input[2] => input[3] for input in INPUTS),
        "geometry_timer_scope" => "build_geometry! only on fresh detached scene, Xoshiro(0), sides8; no float conversion",
        "sample_scope" => "one incremental architecture per profile; identical current scene copied separately for every call",
        "rng_encoding" => "Julia Serialization of copy(rng), same Julia version only",
        "pairs" => Dict{String,Any}[], "profile_setup" => Dict{String,Any}[],
    )
    try
        prepared = if prepared_inputs === nothing
            nothing
        else
            metadata = TOML.parsefile(prepared_inputs * ".toml")
            metadata["status"] == "passed_preparation" && metadata["source_files_unchanged"] ||
                error("frozen input preparation did not pass")
            metadata["julia_version"] == string(VERSION) || error("frozen inputs use another Julia version")
            metadata["serialized_inputs_sha256"] == sha(prepared_inputs) || error("frozen inputs changed after preparation")
            metadata["seed"] == 1 && metadata["max_horizon"] == max_horizon && metadata["step"] == 0.25 ||
                error("frozen inputs do not match this bounded protocol")
            loaded = @timed open(Serialization.deserialize, prepared_inputs)
            entries = loaded.value
            entries isa AbstractVector || error("frozen input dataset must be a vector")
            expected = [(input[1], horizon) for input in INPUTS for horizon in report["targets"]]
            [(entry.profile, entry.horizon) for entry in entries] == expected ||
                error("frozen input profile/horizon grid differs")
            length(metadata["snapshots"]) == length(entries) || error("frozen metadata count differs")
            for (entry, receipt) in zip(entries, metadata["snapshots"])
                string(entry.profile) == receipt["profile"] && entry.horizon == receipt["horizon"] &&
                    entry.source_sha256 == receipt["source_sha256"] &&
                    entry.architecture_rng_sha256 == receipt["architecture_rng_sha256"] &&
                    entry.architecture_rng_serialized_hex == receipt["architecture_rng_serialized_hex"] ||
                    error("frozen input per-snapshot provenance differs")
            end
            report["prepared_inputs"] = prepared_inputs
            report["prepared_inputs_sha256"] = sha(prepared_inputs)
            report["prepared_inputs_metadata_sha256"] = sha(prepared_inputs * ".toml")
            report["prepared_input_deserialization"] = metric(loaded)
            report["sample_scope"] = "fresh copies of frozen incremental scenes; full source/runtime/RNG guard ran in preparation; this child guards scenes and parameters"
            entries
        end
        reference_loading = @timed load_reference(baseline_source;
            baseline_revision, baseline_source_sha256)
        reference, shared = reference_loading.value
        report["reference_loading"] = metric(reference_loading)
        report["unchanged_shared_declarations"] = shared
        checkpoint(report, output)
        for (profile, _, _) in INPUTS
            check_budget(started, soft_seconds, hard_seconds, "$profile setup")
            initialization = @timed prepared === nothing ? Growth.GrowthSession(profile; seed=1,
                max_horizon=Float64(max_horizon), step=0.25) : nothing
            session = initialization.value
            push!(report["profile_setup"], Dict("profile" => string(profile), "initialization" => metric(initialization)))
            try
                for (horizon_index, horizon) in enumerate(report["targets"])
                    frozen = prepared === nothing ? nothing : only(filter(
                        entry -> entry.profile === profile && entry.horizon == horizon, prepared))
                    observed_session = frozen === nothing ? session : (
                        parameters=frozen.parameters, topology=(scene=frozen.scene,),
                    )
                    advance = if frozen !== nothing || horizon == 0.0
                        nothing
                    else
                        check_budget(started, soft_seconds, hard_seconds, "$profile $horizon simulation")
                        timing = @timed Base.invokelatest(AMAPSim.advance_to!, session.simulation, horizon)
                        session.live_horizon = horizon
                        timing
                    end
                    source_before = frozen === nothing ? live_record(session) : prepared_record(frozen)
                    for repetition in 0:samples
                        check_budget(started, soft_seconds, hard_seconds, "$profile $horizon pair $repetition")
                        order = iseven(repetition + horizon_index) ? (:reference, :candidate) : (:candidate, :reference)
                        semantics = Dict{Symbol,Any}()
                        row = Dict{String,Any}(
                            "profile" => string(profile), "horizon" => horizon,
                            "repetition" => repetition,
                            "sample_kind" => repetition == 0 ? "first_pair_at_horizon" : "warm_pair",
                            "order" => string.(collect(order)), "status" => "running",
                            "source_state_sha256" => digest(source_before),
                        )
                        if frozen !== nothing
                            row["prepared_live_source_sha256"] = frozen.source_sha256
                            row["prepared_architecture_rng_sha256"] = frozen.architecture_rng_sha256
                        end
                        if repetition == 0 && advance !== nothing
                            row["simulation_increment"] = metric(advance)
                        end
                        push!(report["pairs"], row)
                        for implementation in order
                            check_budget(started, soft_seconds, hard_seconds, "$profile $horizon $implementation")
                            function_value = implementation === :reference ? reference : AMAPSim.build_geometry!
                            semantic, observation = measured_call(function_value, observed_session)
                            semantics[implementation] = semantic
                            row[string(implementation)] = observation
                            (frozen === nothing ? live_record(session) : prepared_record(frozen)) == source_before ||
                                error("$profile horizon $horizon: $implementation changed live source/runtime/RNG")
                        end
                        difference = first_difference(semantics[:reference], semantics[:candidate])
                        if difference !== nothing
                            row["status"] = "diverged"
                            row["first_difference"] = difference
                            error("$profile horizon $horizon pair $repetition: first divergence in $difference")
                        end
                        row["status"] = "exact_match"
                        row[frozen === nothing ? "live_source_runtime_rng_unchanged" : "frozen_scene_parameters_unchanged"] = true
                        checkpoint(report, output)
                    end
                    println("PERF3_GEOMETRY profile=", profile, " horizon=", horizon,
                        " pairs=", samples + 1, " exact=true elapsed_seconds=", (time_ns()-started)/1e9)
                    flush(stdout)
                end
            finally
                session === nothing || Growth.close!(session)
            end
        end
        report["status"] = "passed_exact_comparison"
    catch exception
        report["status"] = exception isa GeometryBudgetExceeded ? "budget_exceeded" : "failed"
        report["error"] = sprint(showerror, exception)
        rethrow()
    finally
        after_hashes = Dict(path => sha(path) for path in keys(before_hashes))
        report["source_sha256_after"] = after_hashes
        report["source_files_unchanged"] = before_hashes == after_hashes
        report["elapsed_seconds_excluding_initial_imports"] = (time_ns()-started)/1e9
        report["elapsed_seconds_since_driver_include"] = (time_ns()-INCLUDED_AT_NS)/1e9
        if before_hashes != after_hashes
            report["status"] = "failed_source_changed"
            checkpoint(report, output)
            error("measured source or environment changed during A/B comparison")
        end
        checkpoint(report, output)
    end
    return report
end

end
