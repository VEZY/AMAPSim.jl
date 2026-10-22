"""Read-only local-mesh experiment. Launch through Kaimon with an external deadline.
No production methods are replaced. Defaults: 26 frozen scenes, at most 32 sample
geometries and 3 warm repetitions. This is a probe, not a cache implementation.
"""
module PERF3LocalMeshProbe

const INCLUDED_NS = time_ns()
using AMAPSim, PlantGeom, Random, Serialization, SHA, TOML, LinearAlgebra
import MultiScaleTreeGraph as MTG
const GB = PlantGeom.GeometryBasics

bits(x::Float64) = reinterpret(UInt64, x)
sha(path) = bytes2hex(sha256(read(path)))
function serialized_sha(x)
    io = IOBuffer()
    serialize(io, x)
    bytes2hex(sha256(take!(io)))
end

# Eligibility is deliberately narrow. Even an immutable custom map can consume
# RNG/state, so no PointMappedGeometry or generic geometry source is memoized.
function vector_key(x)
    x === nothing && return nothing
    x isa Vector{Float64} || return :unsupported
    all(isfinite, x) || return :unsupported
    Tuple(bits(v) for v in x)
end
function point_key(x)
    x === nothing && return nothing
    x isa Vector || return :unsupported
    values = Any[]
    for p in x
        p isa Union{GB.Point{3,Float64},GB.Vec{3,Float64},NTuple{3,Float64}} ||
            return :unsupported
        all(isfinite, p) || return :unsupported
        push!(values, (bits(p[1]), bits(p[2]), bits(p[3])))
    end
    Tuple(values)
end
local_key(::Any) = nothing
function local_key(g::PlantGeom.ExtrudedTubeGeometry)
    g.radius isa Float64 && isfinite(g.radius) || return nothing
    path, normals = point_key(g.path), point_key(g.path_normals)
    radii, widths, heights = vector_key(g.radii), vector_key(g.widths), vector_key(g.heights)
    any(isequal(:unsupported), (path, normals, radii, widths, heights)) && return nothing
    (g.n_sides, bits(g.radius), path, radii, widths, heights, normals, g.torsion, g.cap_ends)
end

# Same inputs and existing extrusion implementation; only world pose is omitted.
function original_local_mesh(g::PlantGeom.ExtrudedTubeGeometry)
    PlantGeom.extrude_tube_mesh(g.path;
        n_sides=g.n_sides, radius=g.radius, radii=g.radii,
        widths=g.widths, heights=g.heights, path_normals=g.path_normals,
        torsion=g.torsion, cap_ends=g.cap_ends)
end
function with_pose(g::PlantGeom.ExtrudedTubeGeometry, pose)
    PlantGeom.ExtrudedTubeGeometry(g.path;
        n_sides=g.n_sides, radius=g.radius, radii=g.radii,
        widths=g.widths, heights=g.heights, path_normals=g.path_normals,
        torsion=g.torsion, cap_ends=g.cap_ends, material=g.material,
        transformation=pose)
end
function mesh_record(m)
    (coordinates=collect(GB.coordinates(m)), faces=collect(GB.faces(m)))
end
function metric(t)
    Dict("seconds"=>t.time, "allocated_bytes"=>t.bytes,
        "allocation_count"=>Base.gc_alloc_count(t.gcstats),
        "compile_seconds"=>t.compile_time, "recompile_seconds"=>t.recompile_time,
        "gc_seconds"=>t.gctime)
end
function checkpoint(report, output)
    open(output * ".partial", "w") do io
        TOML.print(io, report; sorted=true)
    end
    mv(output * ".partial", output; force=true)
end
function guard_paths()
    paths = [@__FILE__]
    project = Base.active_project()
    project === nothing || append!(paths, [project, joinpath(dirname(project), "Manifest.toml")])
    for package in (AMAPSim, PlantGeom, MTG)
        for (dir, _, files) in walkdir(joinpath(pkgdir(package), "src"))
            for file in files
                endswith(file, ".jl") && push!(paths, joinpath(dir, file))
            end
        end
    end
    filter(isfile, unique(paths))
end

"""Simulate LRU entry limits only; this function is outside timed mesh kernels."""
function lru_counts(keys, capacity)
    lru = Any[]
    hits = 0
    for key in keys
        key === nothing && continue
        found = findfirst(isequal(key), lru)
        if found === nothing
            push!(lru, key)
            length(lru) > capacity && popfirst!(lru)
        else
            hits += 1
            value = popat!(lru, found)
            push!(lru, value)
        end
    end
    Dict("capacity_entries"=>capacity, "hits"=>hits, "retained_entries"=>length(lru))
end

function run_probe(;
    frozen_inputs=joinpath(dirname(@__DIR__), "perf3-geometry-2026-10-22",
        "inputs", "frozen-inputs.bin"),
    output=joinpath(get(ENV, "AMAPSIM_PERF3_OUTPUT_DIR", @__DIR__), "local-mesh-probe.toml"),
    soft_seconds=140.0,
)
    BLAS.set_num_threads(1)
    ispath(output) && error("output must be new")
    metadata = TOML.parsefile(frozen_inputs * ".toml")
    metadata["status"] == "passed_preparation" || error("inputs not validated")
    metadata["julia_version"] == string(VERSION) || error("input Julia version differs")
    metadata["serialized_inputs_sha256"] == sha(frozen_inputs) || error("frozen input changed")
    entries = open(deserialize, frozen_inputs)
    length(entries) == 26 || error("expected bounded 26-state dataset")
    source_hashes = Dict(path=>sha(path) for path in guard_paths())
    started = time_ns()
    check_budget() = (time_ns()-started)/1e9 < soft_seconds || error("soft probe budget reached")
    report = Dict{String,Any}(
        "kind"=>"resolved_local_mesh_reuse_probe", "status"=>"running",
        "amapsim_source"=>pathof(AMAPSim), "plantgeom_source"=>pathof(PlantGeom),
        "julia_version"=>string(VERSION), "threads"=>Threads.nthreads(),
        "opt_level"=>Int(Base.JLOptions().opt_level),
        "scope"=>"no biology simulation; geometry built once per frozen scene; no production method replacement",
        "frozen_inputs_sha256"=>sha(frozen_inputs), "soft_budget_seconds"=>soft_seconds,
        "source_sha256_before"=>source_hashes,
        "scenes"=>Dict{String,Any}[], "profiles"=>Dict{String,Any}[],
        "samples"=>Dict{String,Any}[])
    sample_geometries = Tuple{String,Any}[]
    sample_counts = Dict("rauh"=>0, "merisier"=>0)
    keys_by_profile = Dict("rauh"=>Any[], "merisier"=>Any[])
    previous = Dict("rauh"=>Set{Any}(), "merisier"=>Set{Any}())
    for entry in entries
        check_budget()
        profile = string(entry.profile)
        source_before = serialized_sha((entry.scene, entry.parameters))
        detached = deepcopy(entry.scene)
        rng = Xoshiro(0)
        timing = @timed AMAPSim.build_geometry!(detached;
            parameters=entry.parameters, rng, internode_sides=8, cap_ends=false)
        geometries = Any[]
        MTG.traverse!(detached) do node
            PlantGeom.has_geometry(node) && push!(geometries, node[:geometry])
        end
        key_timing = @timed map(local_key, geometries)
        keys = key_timing.value
        eligible = filter(!isnothing, keys)
        prior_hits = count(key->key in previous[profile], eligible)
        union!(previous[profile], eligible)
        append!(keys_by_profile[profile], keys)
        source_before == serialized_sha((entry.scene, entry.parameters)) ||
            error("geometry probe changed frozen source")
        # One eligible organ per nonzero scene avoids filling the sample solely
        # from the first small state. Every horizon/profile remains represented.
        selected = findlast(!isnothing, keys)
        if selected !== nothing && sample_counts[profile] < 16
            push!(sample_geometries, (profile, geometries[selected]))
            sample_counts[profile] += 1
        end
        push!(report["scenes"], Dict(
            "profile"=>profile, "horizon"=>entry.horizon,
            "geometry_count"=>length(geometries), "eligible_count"=>length(eligible),
            "unique_local_shapes"=>length(Set(eligible)), "matches_previous_scenes"=>prior_hits,
            "geometry_build"=>metric(timing), "key_scan"=>metric(key_timing),
            "full_geometry_rng_sha256"=>serialized_sha(rng),
            "frozen_source_unchanged"=>true))
        checkpoint(report, output)
    end
    for profile in ("rauh", "merisier")
        keys = keys_by_profile[profile]
        eligible = filter(!isnothing, keys)
        push!(report["profiles"], Dict(
            "profile"=>profile, "eligible_count"=>length(eligible),
            "unique_local_shapes"=>length(Set(eligible)),
            "unbounded_maximum_hits"=>length(eligible)-length(Set(eligible)),
            "lru_entry_count_only"=>[lru_counts(keys, n) for n in (64, 256, 1024)]))
    end
    for (index, (profile, g)) in enumerate(sample_geometries)
        check_budget()
        source_before = serialized_sha(g)
        local_mesh = original_local_mesh(g)
        translated = with_pose(g, PlantGeom._compose_transformation(
            PlantGeom.Translation(0.25, -0.5, 1.0), g.transformation))
        # Exact 90-degree matrix, no trig-rounding ambiguity in the fixture pose.
        quarter_turn = [0.0 -1.0 0.0; 1.0 0.0 0.0; 0.0 0.0 1.0]
        rotated = with_pose(g, PlantGeom._compose_transformation(
            PlantGeom.LinearMap(quarter_turn), g.transformation))
        for (pose_name, posed) in (("original", g), ("translation", translated), ("rotation", rotated))
            local_key(posed) == local_key(g) || error("pose leaked into local key")
            # Prime every kernel once; recorded warm calls must report zero compilation.
            reference = PlantGeom.geometry_to_mesh(posed)
            reused = PlantGeom.apply_transformation_to_mesh(posed.transformation, local_mesh)
            isequal(mesh_record(reference), mesh_record(reused)) || error("first mesh mismatch")
            local_key(posed)
            for repetition in 1:3
                check_budget()
                key_timing = @timed local_key(posed)
                order = isodd(repetition) ? ("original", "reused") : ("reused", "original")
                timings = Dict{String,Any}()
                records = Dict{String,Any}()
                for side in order
                    timing = if side == "original"
                        @timed PlantGeom.geometry_to_mesh(posed)
                    else
                        @timed PlantGeom.apply_transformation_to_mesh(posed.transformation, local_mesh)
                    end
                    records[side] = mesh_record(timing.value)
                    timings[side] = metric(timing)
                end
                isequal(records["original"], records["reused"]) || error("first warm mesh mismatch")
                push!(report["samples"], Dict(
                    "sample_index"=>index, "profile"=>profile, "pose"=>pose_name,
                    "repetition"=>repetition, "order"=>collect(order),
                    "key"=>metric(key_timing), "original"=>timings["original"],
                    "reused_local_mesh"=>timings["reused"],
                    "exact_ordered_mesh"=>true,
                    "vertex_count"=>length(GB.coordinates(local_mesh)),
                    "face_count"=>length(GB.faces(local_mesh))))
            end
        end
        source_before == serialized_sha(g) || error("sample geometry mutated")
    end
    report["source_sha256_after"] = Dict(path=>sha(path) for path in Base.keys(source_hashes))
    report["source_sha256_after"] == source_hashes || error("source changed during probe")
    report["elapsed_seconds_excluding_imports"] = (time_ns()-started)/1e9
    report["elapsed_seconds_since_include"] = (time_ns()-INCLUDED_NS)/1e9
    report["status"] = "passed_probe"
    checkpoint(report, output)
    println("PERF3_LOCAL_MESH_PROBE_COMPLETE output=", output,
        " samples=", length(report["samples"]),
        " elapsed_seconds=", report["elapsed_seconds_since_include"])
    nothing
end
end

if abspath(PROGRAM_FILE) == @__FILE__
    PERF3LocalMeshProbe.run_probe(;
        frozen_inputs=get(ENV, "PERF3_FROZEN_INPUTS",
            "/Users/rvezy/Documents/dev/AMAPSim/archive/validation/perf3-geometry-2026-10-22/inputs/frozen-inputs.bin"))
end
