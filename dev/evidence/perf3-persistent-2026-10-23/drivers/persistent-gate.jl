"""Short persistent-view rejection gate; start this child through Kaimon only."""
module AMAPSimPersistentGeometryGate

const INCLUDED_AT_NS = time_ns()
const IMPORTS = @timed @eval begin
    using AMAPSim, LinearAlgebra, Random, SHA, Serialization, TOML
    import MultiScaleTreeGraph as MTG
    import PlantGeom
end
const HELPERS = @timed include(joinpath(pkgdir(AMAPSim), "benchmark", "perf3_geometry.jl"))
const G = AMAPSimPerf3Geometry
const PROTOTYPE_PATH = joinpath(pkgdir(AMAPSim), "benchmark", "persistent_geometry_view.jl")
const PROTOTYPE_INCLUDE = @timed include(PROTOTYPE_PATH)
const INSTALL = @timed AMAPSimPersistentView.install!(G)
const RECONSTRUCT = INSTALL.value
const INPUTS = "/Users/rvezy/Documents/dev/AMAPSim/archive/validation/perf3-geometry-2026-10-22/inputs/frozen-inputs.bin"
const INPUT_SHA = "37a99ca55f44ce4f0918fa89785d81a6de4922ad8eeee7b05a8536d8f6db4667"
const METADATA_SHA = "b2b8ef941cf84ebd65d1be4aaf809ea8169867a7e490fe061cf52c121f7acfca"
const REGISTERED_PG_TREE = "b0530e2c65a9d04df263417f89a23627fc34259a"
const PHASES = ("geometry", "materialization", "frame_total")
const METRIC_NAMES = ("seconds", "compile_seconds", "recompile_seconds",
    "allocated_bytes", "allocation_count", "gc_seconds")

sha(path) = bytes2hex(sha256(read(path)))
digest(value) = bytes2hex(sha256(repr(value)))
metric(value) = G.metric(value)

function checkpoint(report, output)
    open(output * ".partial", "w") do io
        TOML.print(io, report; sorted=true)
    end
    mv(output * ".partial", output; force=true)
end

function require_budget(seconds, phase)
    (time_ns() - INCLUDED_AT_NS) / 1e9 < seconds || error("soft budget reached at $phase")
end

function ordinary_materialize(scene)
    any(MTG.traverse(scene, PlantGeom.has_geometry)) || return nothing
    return PlantGeom.build_merged_mesh_with_map(scene)
end

function merged_record(value)
    value === nothing && return (vertices=(), faces=(), owners=Int[])
    mesh, owners = value
    length(owners) == length(PlantGeom.GeometryBasics.faces(mesh)) || error("face-owner mismatch")
    return (mesh=G.mesh_record(mesh), owners=Int.(owners))
end

function load_inputs(profile)
    sha(INPUTS) == INPUT_SHA || error("frozen input bytes changed")
    sha(INPUTS * ".toml") == METADATA_SHA || error("frozen metadata bytes changed")
    metadata = TOML.parsefile(INPUTS * ".toml")
    metadata["status"] == "passed_preparation" && metadata["source_files_unchanged"] ||
        error("frozen preparation did not pass")
    metadata["julia_version"] == string(VERSION) || error("frozen Julia version differs")
    metadata["seed"] == 1 && metadata["serialized_inputs_sha256"] == INPUT_SHA ||
        error("frozen protocol differs")
    timed = @timed open(Serialization.deserialize, INPUTS)
    entries = [entry for entry in timed.value if entry.profile === profile && entry.horizon in (2.0, 2.25)]
    length(timed.value) == 26 && length(entries) == 2 || error("wrong frozen state count")
    [entry.horizon for entry in entries] == [2.0, 2.25] || error("wrong transition")
    for entry in entries
        receipt = only(filter(row -> row["profile"] == string(profile) && row["horizon"] == entry.horizon,
            metadata["snapshots"]))
        entry.source_sha256 == receipt["source_sha256"] &&
            entry.architecture_rng_sha256 == receipt["architecture_rng_sha256"] &&
            entry.architecture_rng_serialized_hex == receipt["architecture_rng_serialized_hex"] ||
            error("frozen per-state provenance differs")
    end
    return entries, metric(timed)
end

function registered_environment()
    project = something(Base.active_project(), "")
    isfile(project) || error("active project is unavailable")
    manifest = TOML.parsefile(joinpath(dirname(project), "Manifest.toml"))
    pg = only(manifest["deps"]["PlantGeom"])
    pg["git-tree-sha1"] == REGISTERED_PG_TREE && !haskey(pg, "path") ||
        error("this gate requires registered PlantGeom")
    Base.pkgversion(PlantGeom) == v"0.20.0" || error("wrong PlantGeom version")
    return pg
end

function phase_sum(constructor, frames)
    # A sum of nonoverlapping measured stages, not wall time spanning diagnostics.
    return Dict{String,Any}(name => constructor[name] + sum(frame["frame_total"][name] for frame in frames)
        for name in METRIC_NAMES)
end

Base.@noinline function measured_frame(scene, entry, buffer)
    rng = Xoshiro(0)
    total = @timed begin
        geometry = @timed if buffer === nothing
            Base.invokelatest(AMAPSim.build_geometry!, scene;
                parameters=entry.parameters, rng, internode_sides=8, cap_ends=false)
        else
            Base.invokelatest(RECONSTRUCT, scene, buffer;
                parameters=entry.parameters, rng)
        end
        merged = @timed ordinary_materialize(scene)
        (geometry=geometry, merged=merged)
    end
    actual = merged_record(total.value.merged.value)
    semantic, owner_metric, diagnostic_merge, count = G.detached_record(scene, rng)
    isequal(actual, semantic.merged_mesh) || error("actual merged output differs from ordinary diagnostic")
    record = Dict{String,Any}(
        "horizon" => entry.horizon, "geometry" => metric(total.value.geometry),
        "materialization" => metric(total.value.merged), "frame_total" => metric(total),
        "diagnostic_owner_materialization" => owner_metric,
        "diagnostic_merge" => diagnostic_merge, "owner_count" => count,
        "semantic_sha256" => digest(semantic), "attributes_sha256" => digest(semantic.attributes),
        "geometry_objects_sha256" => digest(semantic.geometry_objects),
        "geometry_table_sha256" => digest(semantic.geometry_table),
        "per_owner_mesh_sha256" => digest(semantic.per_owner_meshes),
        "merged_mesh_sha256" => digest(actual),
        "geometry_rng_serialized_hex" => semantic.geometry_rng.serialized_hex,
        "geometry_rng_sha256" => semantic.geometry_rng.sha256,
        "actual_merged_matches_ordinary_diagnostic" => true,
        "frozen_architecture_rng_serialized_hex" => entry.architecture_rng_serialized_hex,
        "frozen_architecture_rng_sha256" => entry.architecture_rng_sha256,
    )
    refs = buffer === nothing ? WeakRef[] : WeakRef[WeakRef(node) for node in MTG.traverse(scene, identity)]
    return semantic, record, refs
end

Base.@noinline function run_transition(entries, cycle, started, soft_seconds)
    order = iseven(cycle) ? (:full, :persistent) : (:persistent, :full)
    copies = Dict(side => [deepcopy(entry.scene) for entry in entries] for side in order)
    constructors = Dict{Symbol,Any}()
    buffers = Dict{Symbol,Any}()
    records = Dict(side => Dict{String,Any}[] for side in order)
    node_refs = WeakRef[]
    for side in order
        timed = @timed side === :full ? nothing : AMAPSimPersistentView.Buffer()
        buffers[side] = timed.value
        constructors[side] = metric(timed)
    end
    for (index, entry) in enumerate(entries)
        require_budget(soft_seconds, "cycle=$cycle horizon=$(entry.horizon)")
        frozen_before = G.prepared_record(entry)
        semantics = Dict{Symbol,Any}()
        for side in order
            semantic, record, refs = measured_frame(copies[side][index], entry, buffers[side])
            semantics[side] = semantic
            push!(records[side], record)
            append!(node_refs, refs)
            isequal(G.prepared_record(entry), frozen_before) || error("$side changed frozen inputs")
            if cycle > 0
                for phase in PHASES
                    iszero(record[phase]["compile_seconds"]) && iszero(record[phase]["recompile_seconds"]) ||
                        error("compilation in declared warm $side $phase")
                end
            end
        end
        difference = G.first_difference(semantics[:full], semantics[:persistent])
        difference === nothing || error("first exact divergence cycle=$cycle horizon=$(entry.horizon): $difference")
        println("PERSISTENT_EXACT cycle=", cycle, " horizon=", entry.horizon,
            " elapsed_seconds=", (time_ns() - started) / 1e9)
        flush(stdout)
    end
    paths = Dict{String,Any}()
    for side in order
        if cycle > 0
            iszero(constructors[side]["compile_seconds"]) && iszero(constructors[side]["recompile_seconds"]) ||
                error("compilation in warm constructor")
        end
        paths[string(side)] = Dict("constructor" => constructors[side], "frames" => records[side],
            "startup_inclusive_stage_sum" => phase_sum(constructors[side], records[side]))
    end
    buffer = buffers[:persistent]
    row = Dict{String,Any}("cycle" => cycle, "sample_kind" => cycle == 0 ? "priming" : "warm",
        "order" => collect(string.(order)), "status" => "passed_exact", "paths" => paths,
        "source_node_weakref_count" => length(node_refs))
    return row, buffer, node_refs
end

function speed_gate(rows)
    warm = filter(row -> row["cycle"] > 0, rows)
    length(warm) == 2 || error("need two warm transitions")
    comparisons = Dict{String,Any}[]
    for row in warm
        paths = row["paths"]
        full, candidate = paths["full"], paths["persistent"]
        target_full, target_candidate = last(full["frames"])["frame_total"], last(candidate["frames"])["frame_total"]
        total_full, total_candidate = full["startup_inclusive_stage_sum"], candidate["startup_inclusive_stage_sum"]
        push!(comparisons, Dict("cycle" => row["cycle"],
            "target_time_lower" => target_candidate["seconds"] < target_full["seconds"],
            "target_bytes_lower" => target_candidate["allocated_bytes"] < target_full["allocated_bytes"],
            "startup_inclusive_time_lower" => total_candidate["seconds"] < total_full["seconds"],
            "startup_inclusive_bytes_lower" => total_candidate["allocated_bytes"] < total_full["allocated_bytes"],
            "target_time_ratio" => target_candidate["seconds"] / target_full["seconds"],
            "target_bytes_ratio" => target_candidate["allocated_bytes"] / target_full["allocated_bytes"],
            "startup_inclusive_time_ratio" => total_candidate["seconds"] / total_full["seconds"],
            "startup_inclusive_bytes_ratio" => total_candidate["allocated_bytes"] / total_full["allocated_bytes"]))
    end
    passed = all(row -> all(row[key] for key in ("target_time_lower", "target_bytes_lower",
        "startup_inclusive_time_lower", "startup_inclusive_bytes_lower")), comparisons)
    return Dict("passed" => passed, "kind" => "cheap_rejection_gate_not_statistical_validation",
        "criteria" => "both warm transitions improve target and startup-inclusive time and allocated bytes",
        "comparisons" => comparisons)
end

function run_gate()
    LinearAlgebra.BLAS.set_num_threads(1)
    Threads.nthreads() == 1 && Int(Base.JLOptions().opt_level) == 2 &&
        Int(Base.JLOptions().can_inline) == 1 || error("single-thread ordinary O2 required")
    profile = Symbol(get(ENV, "AMAPSIM_PERSISTENT_PROFILE", "rauh"))
    profile in (:rauh, :merisier) || error("invalid profile")
    output = joinpath(ENV["AMAPSIM_PERF3_OUTPUT_DIR"], "gate.toml")
    ispath(output) && error("report must be new")
    hard_seconds = parse(Float64, get(ENV, "AMAPSIM_RETRY_HARD_SECONDS", "120"))
    20 < hard_seconds <= 240 || error("invalid child cap")
    soft_seconds = hard_seconds - 12
    registered = registered_environment()
    paths = G.source_paths(@__FILE__)
    append!(paths, [PROTOTYPE_PATH, INPUTS, INPUTS * ".toml"])
    unique!(paths)
    before = Dict(path => sha(path) for path in paths)
    started = time_ns()
    report = Dict{String,Any}("schema_version" => 1, "kind" => "persistent_view_short_gate",
        "status" => "running", "profile" => string(profile), "horizons" => [2.0, 2.25],
        "cycles" => [0, 1, 2], "seed" => 1, "geometry_seed" => 0,
        "internode_sides" => 8, "cap_ends" => false,
        "julia_version" => string(VERSION), "cpu_model" => first(Sys.cpu_info()).model,
        "active_project" => something(Base.active_project(), "unavailable"),
        "amapsim_source" => pathof(AMAPSim), "plantgeom_source" => pathof(PlantGeom),
        "plantgeom_version" => string(Base.pkgversion(PlantGeom)), "registered_plantgeom" => registered,
        "imports" => metric(IMPORTS), "helpers_include" => metric(HELPERS),
        "prototype_include" => metric(PROTOTYPE_INCLUDE), "prototype_install" => metric(INSTALL),
        "soft_seconds" => soft_seconds, "hard_seconds" => hard_seconds,
        "prepared_inputs" => INPUTS, "prepared_inputs_sha256" => INPUT_SHA,
        "prepared_metadata_sha256" => METADATA_SHA,
        "source_sha256_before" => before, "transitions" => Dict{String,Any}[],
        "scope" => "ordinary geometry plus merge versus persistent view synchronization, geometry and ordinary merge",
        "startup_scope" => "sum of nonoverlapping constructor and both frame totals; excludes equal source copies and exact diagnostics",
        "scientific_scope" => "frozen architecture provenance, all persisted attributes/geometry/meshes and full geometry RNG; no architecture simulation")
    try
        entries, deserialization = load_inputs(profile)
        report["deserialization"] = deserialization
        checkpoint(report, output)
        for cycle in 0:2
            require_budget(soft_seconds, "cycle=$cycle")
            row, buffer, node_refs = run_transition(entries, cycle, started, soft_seconds)
            # Let the producing function return before collecting: its local
            # source copies and argument temporaries must be out of scope.
            GC.gc(true); GC.gc(true)
            all(ref -> ref.value === nothing, node_refs) || error("populated persistent buffer retains source nodes")
            row["source_nodes_collected_with_populated_buffer"] = true
            row["buffer_size_bytes_before_clear"] = Base.summarysize(buffer)
            empty!(buffer)
            row["buffer_size_bytes_after_clear"] = Base.summarysize(buffer)
            push!(report["transitions"], row)
            checkpoint(report, output)
        end
        report["performance_gate"] = speed_gate(report["transitions"])
        report["status"] = "passed_exact_short_gate"
    catch exception
        report["status"] = "failed"
        report["error"] = sprint(showerror, exception)
        rethrow()
    finally
        after = Dict(path => sha(path) for path in keys(before))
        report["source_sha256_after"] = after
        report["source_files_unchanged"] = before == after
        report["elapsed_seconds_excluding_initial_imports"] = (time_ns() - started) / 1e9
        report["elapsed_seconds_since_driver_include"] = (time_ns() - INCLUDED_AT_NS) / 1e9
        before == after || (report["status"] = "failed_source_changed")
        checkpoint(report, output)
        before == after || error("protected source/input changed")
    end
    return nothing
end
end

AMAPSimPersistentGeometryGate.run_gate()
