"""Bounded same-process comparison; execute only through the Kaimon controller.

This prototype caches PlantGeom pure frame preparation/finalization while
preserving every hook, prototype constructor and geometry draw. Both paths use
ordinary uncached mesh materialization. No architecture simulation is recompiled
or executed: inputs are frozen states.
"""
module AMAPSimPartialGeometryComparison

const INCLUDED_AT_NS = time_ns()
const IMPORT_TIMING = @timed @eval begin
    using AMAPSim, Random, SHA, Serialization, TOML
    import MultiScaleTreeGraph as MTG
    import PlantGeom
end
const HELPERS_INCLUDE_TIMING = @timed include(joinpath(
    pkgdir(AMAPSim), "benchmark", "perf3_geometry.jl"))
const G = AMAPSimPerf3Geometry
const GB = PlantGeom.GeometryBasics

metric(t) = G.metric(t)
sha(path) = bytes2hex(sha256(read(path)))
digest(value) = bytes2hex(sha256(repr(value)))

toml_value(value) = value
toml_value(value::NamedTuple) = Dict{String,Any}(
    string(key) => toml_value(item) for (key, item) in pairs(value))

function stats_record(cache)
    stats = PlantGeom.reconstruction_frame_cache_stats(cache)
    return toml_value(stats)
end

function entry_count(stats)
    # The API has one public count; fail explicitly if that contract changes.
    haskey(stats, "entries") || error("cache statistics do not expose entries")
    return Int(stats["entries"])
end

function check_budget(started, seconds, phase)
    (time_ns() - started) / 1e9 < seconds || error("soft process budget reached at $phase")
    return nothing
end

function checkpoint(report, output)
    open(output * ".partial", "w") do io
        TOML.print(io, report; sorted=true)
    end
    mv(output * ".partial", output; force=true)
    return nothing
end

function merged_record(merged)
    merged === nothing && return (vertices=(), faces=(), owners=Int[])
    mesh, owners = merged
    length(owners) == length(GB.faces(mesh)) || error("actual merged face-owner count differs")
    return (mesh=G.mesh_record(mesh), owners=Int.(owners))
end

function materialize(scene)
    # Include the empty-stage scan and ordinary merged materialization on both
    # paths. The earlier materialization-cache prototype is deliberately unused.
    owners = MTG.traverse(scene, PlantGeom.has_geometry)
    any(owners) || return nothing
    return PlantGeom.build_merged_mesh_with_map(scene)
end

Base.@noinline function measured_call(entry, cache)
    copied = @timed deepcopy(entry.scene)
    scene = copied.value
    geometry_rng = Xoshiro(0)
    total = @timed begin
        geometry = @timed if cache === nothing
            Base.invokelatest(AMAPSim.build_geometry!, scene;
                parameters=entry.parameters, rng=geometry_rng,
                internode_sides=8, cap_ends=false)
        else
            Base.invokelatest(AMAPSim.build_geometry!, scene;
                parameters=entry.parameters, rng=geometry_rng,
                internode_sides=8, cap_ends=false, reconstruction_cache=cache)
        end
        merged = @timed Base.invokelatest(materialize, scene)
        (geometry=geometry, merged=merged)
    end
    # Freeze the ACTUAL result before calling the independent ordinary
    # materializer used by the diagnostic helper.
    actual_merged = merged_record(total.value.merged.value)
    semantic, per_owner_metric, diagnostic_merge_metric, owner_count =
        G.detached_record(scene, geometry_rng)
    isequal(actual_merged, semantic.merged_mesh) ||
        error("actual materializer output differs from the ordinary uncached diagnostic")
    record = Dict{String,Any}(
        "snapshot_copy" => metric(copied),
        "geometry" => metric(total.value.geometry),
        "materialization" => metric(total.value.merged),
        "geometry_and_materialization" => metric(total),
        "diagnostic_per_owner_materialization" => per_owner_metric,
        "diagnostic_ordinary_merge" => diagnostic_merge_metric,
        "geometry_owner_count" => owner_count,
        "semantic_sha256" => digest(semantic),
        "geometry_rng_serialized_hex" => semantic.geometry_rng.serialized_hex,
        "geometry_rng_sha256" => semantic.geometry_rng.sha256,
        "geometry_objects_sha256" => digest(semantic.geometry_objects),
        "persisted_attributes_sha256" => digest(semantic.attributes),
        "geometry_table_sha256" => digest(semantic.geometry_table),
        "per_owner_mesh_sha256" => digest(semantic.per_owner_meshes),
        "merged_mesh_sha256" => digest(actual_merged),
        "actual_materialization_matches_ordinary_diagnostic" => true,
    )
    node_refs = cache === nothing ? WeakRef[] :
        WeakRef[WeakRef(node) for node in MTG.traverse(scene, identity)]
    if cache !== nothing
        record["cache"] = stats_record(cache)
        0 <= entry_count(record["cache"]) <= owner_count + 1 ||
            error("frame cache grows beyond current view-node scope")
    end
    return semantic, record, node_refs
end

Base.@noinline function measured_pair(entry, cache, order, cycle)
    source_before = G.prepared_record(entry)
    semantics = Dict{Symbol,Any}()
    records = Dict{Symbol,Any}()
    node_refs = WeakRef[]
    for side in order
        semantic, record, refs = measured_call(entry, side === :full ? nothing : cache)
        semantics[side] = semantic
        records[side] = record
        append!(node_refs, refs)
        isequal(G.prepared_record(entry), source_before) ||
            error("$side changed frozen architecture attributes/parameters")
    end
    difference = G.first_difference(semantics[:full], semantics[:incremental])
    difference === nothing || error("first exact divergence: $difference")
    if cycle > 0
        for side in (:full, :incremental), phase in (
            "geometry", "materialization", "geometry_and_materialization")
            t = records[side][phase]
            iszero(t["compile_seconds"]) && iszero(t["recompile_seconds"]) ||
                error("compilation in a declared warm $side $phase timing")
        end
    end
    row = Dict{String,Any}(
        "profile" => string(entry.profile), "horizon" => entry.horizon,
        "cycle" => cycle, "sample_kind" => cycle == 0 ? "priming_trajectory" : "warm_trajectory",
        "order" => collect(string.(order)), "status" => "passed_exact",
        "frozen_architecture_rng_sha256" => entry.architecture_rng_sha256,
        "frozen_architecture_rng_serialized_hex" => entry.architecture_rng_serialized_hex,
        "frozen_preparation_source_sha256" => entry.source_sha256,
        "frozen_attributes_parameters_sha256" => digest(source_before),
        "frozen_attributes_parameters_unchanged" => true,
        "full" => records[:full], "incremental" => records[:incremental],
    )
    return row, node_refs
end

Base.@noinline function all_collected(refs)
    return all(ref -> ref.value === nothing, refs)
end

Base.@noinline function run_cycle!(report, output, entries, profile, cycle, started, soft_seconds)
    cache = PlantGeom.ReconstructionFrameCache()
    node_refs = WeakRef[]
    rows = Dict{String,Any}[]
    for (index, entry) in enumerate(entries)
        entry.profile === profile || continue
        check_budget(started, soft_seconds, "$profile cycle=$cycle horizon=$(entry.horizon)")
        order = iseven(index + cycle) ? (:full, :incremental) : (:incremental, :full)
        row, refs = measured_pair(entry, cache, order, cycle)
        append!(node_refs, refs)
        push!(rows, row)
        push!(report["pairs"], row)
        println("PARTIAL_PAIR profile=", profile, " cycle=", cycle,
            " horizon=", entry.horizon, " pairs=", length(report["pairs"]),
            " cache=", row["incremental"]["cache"],
            " elapsed_seconds=", (time_ns() - started) / 1e9)
        flush(stdout)
        checkpoint(report, output)
    end
    # No detached tree is owned by this scope: strict GC while the populated
    # cache is still alive checks that cached values do not retain source nodes.
    GC.gc(true); GC.gc(true)
    all_collected(node_refs) || error("populated frame cache retains detached source nodes")
    before_clear = stats_record(cache)
    cache_size_bytes_before_clear = Base.summarysize(cache)
    clear_timing = @timed empty!(cache)
    after_clear = stats_record(cache)
    entry_count(after_clear) == 0 || error("empty! did not clear reconstruction frame cache entries")
    memory = Dict{String,Any}(
        "profile" => string(profile), "cycle" => cycle,
        "source_node_weakref_count" => length(node_refs),
        "all_detached_source_nodes_collected_with_populated_cache" => true,
        "before_clear" => before_clear, "after_clear" => after_clear,
        "clear" => metric(clear_timing), "cache_entries_after_clear" => 0,
        "gc_live_bytes" => Int(Base.gc_live_bytes()),
        "cache_size_bytes_before_clear" => cache_size_bytes_before_clear,
        "cache_size_bytes_after_clear" => Base.summarysize(cache),
    )
    return memory, WeakRef(cache)
end

function load_inputs(path)
    metadata = TOML.parsefile(path * ".toml")
    metadata["status"] == "passed_preparation" && metadata["source_files_unchanged"] ||
        error("frozen preparation was not successful")
    metadata["julia_version"] == string(VERSION) || error("frozen Julia version differs")
    metadata["serialized_inputs_sha256"] == sha(path) || error("frozen inputs changed")
    metadata["seed"] == 1 && metadata["max_horizon"] == 3.0 && metadata["step"] == 0.25 ||
        error("frozen protocol differs")
    loaded = @timed open(Serialization.deserialize, path)
    entries = loaded.value
    expected = [(profile, horizon) for profile in (:rauh, :merisier) for horizon in 0.0:0.25:3.0]
    [(entry.profile, entry.horizon) for entry in entries] == expected || error("frozen state grid differs")
    length(entries) == length(metadata["snapshots"]) == 26 || error("frozen scene count differs")
    for (entry, receipt) in zip(entries, metadata["snapshots"])
        string(entry.profile) == receipt["profile"] && entry.horizon == receipt["horizon"] &&
            entry.source_sha256 == receipt["source_sha256"] &&
            entry.architecture_rng_sha256 == receipt["architecture_rng_sha256"] &&
            entry.architecture_rng_serialized_hex == receipt["architecture_rng_serialized_hex"] ||
            error("frozen per-state provenance differs")
    end
    return entries, metadata, metric(loaded)
end

function run_comparison(; output::AbstractString, prepared_inputs::AbstractString,
    expected_plantgeom_root::AbstractString,
    soft_seconds::Real=360.0, hard_seconds::Real=420.0)
    0 < soft_seconds < hard_seconds <= 900 || error("invalid bounded process budget")
    Int(Base.JLOptions().opt_level) == 2 || error("ordinary O2 is required")
    Int(Base.JLOptions().can_inline) == 1 || error("ordinary inlining is required")
    Threads.nthreads() == 1 || error("paired measurements require one Julia thread")
    realpath(pkgdir(PlantGeom)) == realpath(expected_plantgeom_root) ||
        error("PlantGeom loaded from the wrong prototype worktree")
    output, prepared_inputs = abspath(output), abspath(prepared_inputs)
    !ispath(output) && !ispath(output * ".partial") || error("output must be new")
    mkpath(dirname(output))
    sources = G.source_paths(@__FILE__)
    append!(sources, [prepared_inputs, prepared_inputs * ".toml"])
    unique!(sources)
    hashes = Dict(path => sha(path) for path in sources)
    started = time_ns()
    report = Dict{String,Any}(
        "schema_version" => 1, "kind" => "perf3_partial_frame_reconstruction_prototype",
        "status" => "running", "julia_version" => string(VERSION),
        "machine" => Sys.MACHINE, "cpu_model" => first(Sys.cpu_info()).model,
        "active_project" => something(Base.active_project(), "unavailable"),
        "amapsim_source" => pathof(AMAPSim), "plantgeom_source" => pathof(PlantGeom),
        "plantgeom_version" => string(Base.pkgversion(PlantGeom)),
        "threads" => Threads.nthreads(), "opt_level" => Int(Base.JLOptions().opt_level),
        "inline_enabled" => Int(Base.JLOptions().can_inline),
        "seed" => 1, "geometry_seed" => 0, "internode_sides" => 8, "cap_ends" => false,
        "profiles" => ["rauh", "merisier"], "targets" => collect(0.0:0.25:3.0),
        "cycles" => [0, 1, 2], "warm_samples_per_state" => 2,
        "imports" => metric(IMPORT_TIMING), "helpers_include" => metric(HELPERS_INCLUDE_TIMING),
        "soft_budget_seconds" => Float64(soft_seconds), "hard_budget_seconds" => Float64(hard_seconds),
        "source_sha256_before" => hashes,
        "geometry_scope" => "full versus partial AMAPSim.build_geometry!; candidate includes key scans/invalidation/frame restoration; both invoke every hook and constructor; fresh Xoshiro(0) per state",
        "materialization_scope" => "identical empty-stage scan plus ordinary uncached merged mesh API on both paths",
        "total_scope" => "complete geometry reconstruction and actual merged world mesh materialization; excludes input copy and exact diagnostic records",
        "scientific_scope" => "frozen architecture inputs and full geometry RNG; no architecture simulation runs in this child",
        "prototype_scope" => "pure prefix/postfix frame reuse; every hook/prototype call and full view construction remain; no mesh cache",
        "prepared_inputs" => prepared_inputs, "prepared_inputs_sha256" => sha(prepared_inputs),
        "prepared_metadata_sha256" => sha(prepared_inputs * ".toml"),
        "pairs" => Dict{String,Any}[], "memory_cycles" => Dict{String,Any}[],
    )
    try
        entries, metadata, deserialization = load_inputs(prepared_inputs)
        report["deserialization"] = deserialization
        report["prepared_snapshot_count"] = length(entries)
        checkpoint(report, output)
        for profile in (:rauh, :merisier), cycle in 0:2
            memory, cache_ref = run_cycle!(report, output, entries, profile, cycle, started, soft_seconds)
            GC.gc(true); GC.gc(true)
            all_collected((cache_ref,)) || error("completed cycle retains its cleared cache object")
            memory["cleared_cache_object_collected"] = true
            push!(report["memory_cycles"], memory)
            checkpoint(report, output)
        end
        length(report["pairs"]) == 78 || error("comparison did not complete all 78 pairs")
        length(report["memory_cycles"]) == 6 || error("comparison did not complete all six cache cycles")
        for profile in ("rauh", "merisier")
            prefix_hits = sum(row["incremental"]["cache"]["last"]["prefix_hits"]
                for row in report["pairs"] if row["profile"] == profile)
            postfix_hits = sum(row["incremental"]["cache"]["last"]["postfix_hits"]
                for row in report["pairs"] if row["profile"] == profile)
            prefix_hits + postfix_hits > 0 || error("no partial frame reuse observed for $profile")
            report[profile * "_observed_frame_reuse"] = Dict(
                "prefix_hits" => prefix_hits, "postfix_hits" => postfix_hits)
        end
        report["status"] = "passed_exact_partial_frame_prototype"
    catch exception
        report["status"] = "failed"
        report["error"] = sprint(showerror, exception)
        rethrow()
    finally
        after = Dict(path => sha(path) for path in keys(hashes))
        report["source_sha256_after"] = after
        report["source_files_unchanged"] = hashes == after
        report["elapsed_seconds_excluding_initial_imports"] = (time_ns() - started) / 1e9
        report["elapsed_seconds_since_driver_include"] = (time_ns() - INCLUDED_AT_NS) / 1e9
        hashes == after || (report["status"] = "failed_source_changed")
        checkpoint(report, output)
        hashes == after || error("protected source/input changed during comparison")
    end
    return report
end

end # module
