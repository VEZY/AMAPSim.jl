"""Exact pipeline diagnostics; call outside every measured frame phase.

Frozen input scenes are fixtures, never live controller scenes. Reference
reconstruction uses a temporary deepcopy and retains only numeric mesh buffers,
digests and counts. No reference aliases are installed and no process is started.
"""
module PipelineOracle

using AMAPSim, Random, SHA, Serialization, TOML
import MultiScaleTreeGraph as MTG
import PlantSimEngine as PSE
import PlantGeom

include(joinpath(pkgdir(AMAPSim), "benchmark", "perf3_geometry.jl"))
const Diagnostics = AMAPSimPerf3Geometry
const GB = PlantGeom.GeometryBasics
const Key = Tuple{Symbol,Float64}
const INPUT_SHA = "37a99ca55f44ce4f0918fa89785d81a6de4922ad8eeee7b05a8536d8f6db4667"
const METADATA_SHA = "b2b8ef941cf84ebd65d1be4aaf809ea8169867a7e490fe061cf52c121f7acfca"
const COMPARISON_SHA = "cfd54a2177ca1b65e2662f56e9f3ad40d3c3181e3e172515d3162f6983ab7fd7"

export create_oracle, verify_live!, verify_frame!, oracle_summary, close_oracle!

mutable struct Oracle
    entries::Dict{Key,Any}
    receipts::Dict{Key,Any}
    sources::Dict{Key,String}
    parameters::Dict{Key,String}
    expected::Dict{Key,Any}
    prior_geometry_rng::Dict{Key,String}
    provenance::Dict{String,Any}
    live_checks::Int
    frame_checks::Int
    reference_controllers::Dict{Symbol,Any}
    canonical_runtime::Dict{Key,Any}
end

sha(path) = bytes2hex(sha256(read(path)))
digest(value) = bytes2hex(sha256(repr(value)))

function demand(condition, message)
    condition || error("pipeline oracle: " * message)
    return nothing
end

function create_oracle(frozen_path, comparison_path)
    frozen_path, comparison_path = abspath(frozen_path), abspath(comparison_path)
    # The retained live fingerprint uses repr: type-name qualification follows
    # Main's imports. Match the original preparation driver's printing context.
    demand(isdefined(Main, :AMAPSim) && getfield(Main, :AMAPSim) === AMAPSim,
        "import AMAPSim into Main before loading the pipeline, as in the frozen preparation")
    metadata_path = frozen_path * ".toml"
    demand(sha(frozen_path) == INPUT_SHA, "frozen input SHA changed")
    demand(sha(metadata_path) == METADATA_SHA, "frozen preparation receipt changed")
    demand(sha(comparison_path) == COMPARISON_SHA, "preceding exact comparison changed")
    metadata = TOML.parsefile(metadata_path)
    prior = TOML.parsefile(comparison_path)
    demand(metadata["status"] == "passed_preparation" && metadata["source_files_unchanged"],
        "frozen preparation did not pass")
    demand(metadata["source_sha256_before"] == metadata["source_sha256_after"],
        "historical preparation source changed during preparation")
    demand(metadata["julia_version"] == string(VERSION), "Julia serialization version differs")
    demand(prior["status"] == "passed_exact_comparison" && prior["source_files_unchanged"],
        "preceding exact geometry comparison did not pass")
    demand(prior["source_sha256_before"] == prior["source_sha256_after"],
        "preceding comparison source guards differ")
    demand(prior["prepared_inputs_sha256"] == INPUT_SHA &&
        prior["prepared_inputs_metadata_sha256"] == METADATA_SHA,
        "preceding comparison uses different frozen inputs")
    demand(prior["seed"] == 1 && prior["geometry_seed"] == 0 &&
        prior["internode_sides"] == 8 && prior["cap_ends"] === false,
        "preceding comparison uses different seeds or geometry options")
    for relative in ("src/geometry/reconstruction.jl", "benchmark/perf3_geometry.jl")
        path = joinpath(pkgdir(AMAPSim), relative)
        demand(sha(path) == prior["source_sha256_after"][path],
            "protected source changed since exact geometry validation: " * relative)
    end
    for (_, relative, expected) in Diagnostics.INPUTS
        demand(sha(joinpath(pkgdir(AMAPSim), relative)) == expected, "FPA input changed")
    end
    loaded = open(Serialization.deserialize, frozen_path)
    expected_keys = [(profile, horizon) for profile in (:rauh, :merisier)
        for horizon in 0.0:0.25:3.0]
    demand([(entry.profile, entry.horizon) for entry in loaded] == expected_keys,
        "frozen scene grid differs")
    demand([(Symbol(row["profile"]), row["horizon"]) for row in metadata["snapshots"]] ==
        expected_keys, "frozen receipt grid differs")
    entries = Dict{Key,Any}((entry.profile, entry.horizon) => entry for entry in loaded)
    receipts = Dict{Key,Any}((Symbol(row["profile"]), row["horizon"]) => row
        for row in metadata["snapshots"])
    sources, parameters = Dict{Key,String}(), Dict{Key,String}()
    for key in expected_keys
        entry, receipt = entries[key], receipts[key]
        demand(entry.source_sha256 == receipt["source_sha256"] &&
            entry.architecture_rng_sha256 == receipt["architecture_rng_sha256"] &&
            entry.architecture_rng_serialized_hex == receipt["architecture_rng_serialized_hex"],
            "serialized scene provenance differs at $key")
        bytes = hex2bytes(receipt["architecture_rng_serialized_hex"])
        demand(!isempty(bytes) && bytes2hex(sha256(bytes)) == receipt["architecture_rng_sha256"],
            "full frozen architecture RNG bytes differ at $key")
        sources[key] = Diagnostics.source_record(entry.scene)
        parameters[key] = repr(entry.parameters)
    end
    rows = prior["pairs"]
    demand(length(rows) == 104, "preceding comparison does not contain 104 exact pairs")
    prior_rng = Dict{Key,String}()
    for row in rows
        key = (Symbol(row["profile"]), row["horizon"])
        demand(row["status"] == "exact_match" && row["frozen_scene_parameters_unchanged"],
            "preceding pair did not match at $key")
        reference, candidate = row["reference"], row["candidate"]
        bytes = hex2bytes(reference["geometry_rng_serialized_hex"])
        demand(!isempty(bytes) && reference["geometry_rng_serialized_hex"] ==
            candidate["geometry_rng_serialized_hex"] && bytes2hex(sha256(bytes)) ==
            reference["geometry_rng_sha256"] == candidate["geometry_rng_sha256"],
            "preceding full geometry RNG differs at $key")
        if haskey(prior_rng, key)
            demand(prior_rng[key] == reference["geometry_rng_serialized_hex"],
                "preceding geometry RNG is not repeatable at $key")
        else
            prior_rng[key] = reference["geometry_rng_serialized_hex"]
        end
    end
    demand(Set(keys(prior_rng)) == Set(expected_keys), "preceding comparison omits a scene")
    provenance = Dict{String,Any}(
        "frozen_inputs_sha256" => INPUT_SHA,
        "frozen_metadata_sha256" => METADATA_SHA,
        "preceding_comparison_sha256" => COMPARISON_SHA,
        "frozen_scene_count" => 26,
        "prior_exact_pair_count" => 104,
        "julia_version" => string(VERSION),
        "geometry_rng_scope" => "new reference reconstruction plus preceding 104 exact pairs; actual display capture RNG is internal and not observed directly",
        "diagnostic_timer_scope" => "all oracle calls must remain outside simulation, geometry, publication and synchronized-render timers",
    )
    provenance["runtime_oracle_scope"] = "all status properties, complete RNG and PSE step against independent unobserved incremental controllers; recursive struct fields preserved, unordered dictionary entries sorted, Node references represented by ID"
    provenance["historical_raw_runtime_repr_scope"] = "historical digest retained as provenance only; redundant raw status printing is not observed; complete runtime fields use the canonical structural encoding"
    return Oracle(entries, receipts, sources, parameters, Dict{Key,Any}(), prior_rng,
        provenance, 0, 0, Dict{Symbol,Any}(), Dict{Key,Any}())
end

function runtime_type(value)
    Base.@nospecialize value
    type = typeof(value)
    return string(parentmodule(type), ".", nameof(type))
end

"""Value-exact runtime encoding; unordered maps are sorted, never omitted.

All struct fields are retained. Nonstandard AbstractArrays such as interpolation
objects are reflected structurally, preserving their knots, method and boundary
policy instead of evaluating them as ordinary arrays. Node references are stable
IDs; their entire topology/attribute content has its separate frozen-scene guard.
"""
function stable_recursive_runtime(value)
    Base.@nospecialize value
    if value === nothing || value === missing
        return (kind=runtime_type(value),)
    elseif value isa MTG.Node
        return (kind=:node_reference, node_id=MTG.node_id(value))
    elseif value isa Enum
        return (kind=runtime_type(value), value=Int(value))
    elseif value isa Number || value isa AbstractString || value isa Symbol || value isa Char
        return (kind=runtime_type(value), value=value)
    elseif value isa Type
        return (kind=:type_value, value=string(value))
    elseif value isa AbstractDict
        entries = Any[]
        for (key, item) in pairs(value)
            push!(entries, (key=stable_recursive_runtime(key),
                value=stable_recursive_runtime(item)))
        end
        sort!(entries; by=entry -> repr(entry.key))
        return (kind=runtime_type(value), key_type=string(keytype(value)),
            value_type=string(valtype(value)),
            ordering=value isa AMAPSim.PriorityQueue ? stable_recursive_runtime(value.o) : nothing,
            entries=entries)
    elseif value isa NamedTuple
        return (kind=:named_tuple, fields=Any[
            (name=name, value=stable_recursive_runtime(getproperty(value, name)))
            for name in keys(value)])
    elseif value isa Tuple
        return (kind=:tuple, values=Any[stable_recursive_runtime(item) for item in value])
    elseif value isa Array || value isa BitArray
        return (kind=runtime_type(value), element_type=string(eltype(value)),
            shape=size(value), values=Any[stable_recursive_runtime(item) for item in value])
    elseif isstructtype(typeof(value))
        names = fieldnames(typeof(value))
        fields = Any[(name=name, value=stable_recursive_runtime(getfield(value, name)))
            for name in names]
        # Empty singleton structs can carry their value in type parameters,
        # e.g. Val{true}; retain that information as well.
        return (kind=runtime_type(value), concrete_type=string(typeof(value)),
            singleton_type=isempty(names) ? string(typeof(value)) : "",
            fields=fields)
    end
    error("pipeline oracle: unsupported canonical runtime value $(typeof(value))")
end

function runtime_record(controller)
    status = PSE.model_status(controller.model, controller.topology.plant)
    fields = Any[]
    field_digests = Dict{String,String}()
    for name in sort!(collect(propertynames(status)); by=string)
        name === :rng && continue
        encoded = stable_recursive_runtime(getproperty(status, name))
        push!(fields, (name=string(name), value=encoded))
        field_digests[string(name)] = digest(encoded)
    end
    rng = Diagnostics.rng_record(status.rng)
    step = PSE.current_step(controller.simulation)
    return (sha256=digest((status=fields, simulation_step=step, architecture_rng=rng)),
        field_sha256=field_digests, simulation_step=step, architecture_rng=rng)
end

"""Exact source/parameter/RNG/step observation without redundant status printing.

Every runtime property is separately encoded by `runtime_record`. Printing those
same properties first can expand Node references into entire trees; the historic
raw print digest was informational and was never a scientific equality gate.
"""
function scientific_record(controller)
    status = PSE.model_status(controller.model, controller.topology.plant)
    return (
        attributes=Diagnostics.source_record(controller.topology.scene),
        parameters=repr(controller.parameters),
        architecture_rng=Diagnostics.rng_record(status.rng),
        simulation_step=PSE.current_step(controller.simulation),
    )
end

function expected_runtime!(oracle, key)
    haskey(oracle.canonical_runtime, key) && return oracle.canonical_runtime[key]
    profile, horizon = key
    reference = get!(oracle.reference_controllers, profile) do
        Diagnostics.Growth.GrowthSession(profile; seed=1, max_horizon=3.0, step=0.25,
            frame_capacity=1, metric_capacity=1)
    end
    demand(horizon >= reference.live_horizon, "uncached runtime horizon went backwards at $key")
    if horizon > reference.live_horizon
        # Advance biology only. No frame capture, geometry, publication or
        # controller state is ever copied from the interactive run.
        AMAPSim.advance_to!(reference.simulation, horizon)
        reference.live_horizon = horizon
    end
    observed = scientific_record(reference)
    demand(observed.attributes == oracle.sources[key], "independent reference source differs at $key")
    demand(observed.parameters == oracle.parameters[key], "independent reference parameters differ at $key")
    demand(observed.architecture_rng.serialized_hex ==
        oracle.receipts[key]["architecture_rng_serialized_hex"],
        "independent reference full architecture RNG differs at $key")
    result = runtime_record(reference)
    oracle.canonical_runtime[key] = result
    return result
end

function checkpoint_key(oracle, controller)
    key = (controller.profile, Float64(controller.live_horizon))
    demand(haskey(oracle.entries, key), "unknown profile/horizon $key")
    demand(controller.seed == UInt64(1), "controller seed differs at $key")
    return key
end

"""Strict source, parameters, runtime/scheduler and complete architecture-RNG oracle."""
function verify_live!(oracle, controller)
    key = checkpoint_key(oracle, controller)
    current = scientific_record(controller)
    receipt = oracle.receipts[key]
    demand(current.attributes == oracle.sources[key], "source attributes/topology differ at $key")
    demand(current.parameters == oracle.parameters[key], "parameters differ at $key")
    demand(current.architecture_rng.serialized_hex == receipt["architecture_rng_serialized_hex"],
        "full architecture RNG bytes differ at $key")
    demand(current.architecture_rng.sha256 == receipt["architecture_rng_sha256"],
        "architecture RNG digest differs at $key")
    current_sha = Diagnostics.digest(current)
    reference_runtime = expected_runtime!(oracle, key)
    actual_runtime = runtime_record(controller)
    demand(Set(keys(actual_runtime.field_sha256)) == Set(keys(reference_runtime.field_sha256)),
        "runtime status property set differs at $key")
    for name in sort!(collect(keys(reference_runtime.field_sha256)))
        demand(actual_runtime.field_sha256[name] == reference_runtime.field_sha256[name],
            "canonical runtime status field $name differs at $key")
    end
    demand(actual_runtime.simulation_step == reference_runtime.simulation_step,
        "canonical PSE simulation step differs at $key")
    demand(actual_runtime.sha256 == reference_runtime.sha256,
        "canonical full runtime differs from independent unobserved reference at $key")
    oracle.live_checks += 1
    return Dict{String,Any}(
        "status" => "exact_live_match", "profile" => string(first(key)),
        "horizon" => last(key), "source_parameters_rng_step_sha256" => current_sha,
        "historical_raw_runtime_repr_observed" => false,
        "historical_raw_runtime_repr_sha256" => receipt["source_sha256"],
        "canonical_runtime_sha256" => actual_runtime.sha256,
        "reference_canonical_runtime_sha256" => reference_runtime.sha256,
        "canonical_runtime_status_property_count" => length(actual_runtime.field_sha256),
        "simulation_step" => actual_runtime.simulation_step,
        "frozen_source_attributes_sha256" => digest(current.attributes),
        "architecture_rng_sha256" => current.architecture_rng.sha256,
        "architecture_rng_serialized_hex" => current.architecture_rng.serialized_hex,
    )
end

function expected_frame!(oracle, key)
    haskey(oracle.expected, key) && return oracle.expected[key], false
    entry = oracle.entries[key]
    detached = deepcopy(entry.scene)
    reference_rng = Xoshiro(0)
    AMAPSim.build_geometry!(detached; parameters=entry.parameters, rng=reference_rng,
        internode_sides=8, cap_ends=false)
    nodes = MTG.traverse(detached, identity)
    points, faces, owners = if any(PlantGeom.has_geometry, nodes)
        mesh, owner_ids = PlantGeom.build_merged_mesh_with_map(detached)
        (GB.Point3f.(collect(GB.coordinates(mesh))),
            GB.GLTriangleFace.(collect(GB.faces(mesh))), Int.(owner_ids))
    else
        (GB.Point3f[], GB.GLTriangleFace[], Int[])
    end
    demand(length(faces) == length(owners), "reference owner map differs at $key")
    rng = Diagnostics.rng_record(reference_rng)
    demand(rng.serialized_hex == oracle.prior_geometry_rng[key],
        "new reference geometry RNG differs from preceding exact validation at $key")
    demand(Diagnostics.source_record(entry.scene) == oracle.sources[key] &&
        repr(entry.parameters) == oracle.parameters[key],
        "reference reconstruction changed frozen fixtures at $key")
    expected = (
        points=points, faces=faces, owners=owners,
        mesh_sha256=digest((points, faces, owners)), node_count=length(nodes),
        reference_geometry_rng_serialized_hex=rng.serialized_hex,
        reference_geometry_rng_sha256=rng.sha256,
    )
    oracle.expected[key] = expected
    return expected, true
end

"""Exact numeric display buffers/ownership against independent frozen reconstruction."""
function verify_frame!(oracle, controller, frame)
    key = checkpoint_key(oracle, controller)
    demand(frame.profile == first(key) && frame.horizon == last(key),
        "published frame profile/horizon differs at $key")
    demand(frame.generation == controller.generation, "stale frame generation at $key")
    expected, first_check = expected_frame!(oracle, key)
    points, faces = collect(GB.coordinates(frame.mesh)), collect(GB.faces(frame.mesh))
    owners = frame.face_to_node
    demand(eltype(points) == GB.Point3f && eltype(faces) == GB.GLTriangleFace,
        "display buffer element types differ at $key")
    demand(isequal(points, expected.points), "exact display vertices differ at $key")
    demand(isequal(faces, expected.faces), "exact display faces differ at $key")
    demand(isequal(owners, expected.owners), "exact ordered owner IDs differ at $key")
    demand(frame.node_count == expected.node_count, "frame node count differs at $key")
    observed_sha = digest((points, faces, owners))
    demand(observed_sha == expected.mesh_sha256, "display digest differs at $key")
    oracle.frame_checks += 1
    return Dict{String,Any}(
        "status" => "exact_frame_match", "profile" => string(first(key)),
        "horizon" => last(key), "mesh_sha256" => observed_sha,
        "node_count" => expected.node_count, "vertex_count" => length(points),
        "triangle_count" => length(faces), "first_reference_for_horizon" => first_check,
        "reference_geometry_rng_sha256" => expected.reference_geometry_rng_sha256,
        "reference_geometry_rng_serialized_hex" => expected.reference_geometry_rng_serialized_hex,
        "actual_capture_geometry_rng_directly_observed" => false,
    )
end

function oracle_summary(oracle)
    result = copy(oracle.provenance)
    result["live_check_count"] = oracle.live_checks
    result["frame_check_count"] = oracle.frame_checks
    result["independent_reference_reconstructions"] = length(oracle.expected)
    payload_bytes = 0
    for expected in values(oracle.expected)
        payload_bytes += sizeof(expected.points) + sizeof(expected.faces) + sizeof(expected.owners)
    end
    result["cached_numeric_mesh_payload_bytes"] = payload_bytes
    result["reference_cache_contains_scenes"] = false
    result["frozen_input_scenes_retained_as_fixtures"] = length(oracle.entries)
    result["independent_runtime_checkpoints"] = length(oracle.canonical_runtime)
    result["independent_runtime_controllers"] = length(oracle.reference_controllers)
    return result
end

function close_oracle!(oracle)
    for controller in values(oracle.reference_controllers)
        Diagnostics.Growth.close!(controller)
    end
    empty!(oracle.reference_controllers)
    return nothing
end

end # module
