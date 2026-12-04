"""A bounded example controller; the AMAPSim/PSE runtime remains the source of biology."""
module AMAPSimInteractiveGrowth

using AMAPSim, Random
import PlantGeom
import MultiScaleTreeGraph as MTG
const GB = PlantGeom.GeometryBasics

export GrowthSession, GrowthFrame, capture!, step!, reset!, cancel!, close!, select_frame
export session_from_parameters

const INPUTS = Dict(
    :rauh => "test/fixtures/rauh_stage2_extended_profile_replay/rauh_stage2/input.fpa",
    :merisier => "test/fixtures/categorical_profile_replay/merisier_stage2/input.fpa",
)

struct GrowthFrame
    profile::Symbol
    horizon::Float64
    generation::Int
    mesh::Any
    face_to_node::Vector{Int}
    node_count::Int
    metrics::Dict{String,Any}
end

# The abstract runtime boundary avoids specializing the UI on botanical callbacks.
mutable struct GrowthSession
    profile::Symbol
    seed::UInt64
    max_horizon::Float64
    step::Float64
    frame_capacity::Int
    metric_capacity::Int
    parameters::Any
    topology::Any
    model::Any
    simulation::Any
    targets::Vector{Float64}
    next_index::Int
    live_horizon::Float64
    frames::Vector{GrowthFrame}
    metrics::Vector{Dict{String,Any}}
    generation::Int
    playing::Bool
    closed::Bool
    busy::Bool
end

function metric(t)
    return Dict{String,Any}(
        "seconds"=>t.time, "compile_seconds"=>t.compile_time,
        "recompile_seconds"=>t.recompile_time, "allocated_bytes"=>t.bytes,
        "allocation_count"=>Base.gc_alloc_count(t.gcstats), "gc_seconds"=>t.gctime,
    )
end
zero_metric() = Dict{String,Any}(
    "seconds"=>0.0, "compile_seconds"=>0.0, "recompile_seconds"=>0.0,
    "allocated_bytes"=>0, "allocation_count"=>0, "gc_seconds"=>0.0,
)

function checked_options(profile, seed, horizon, step, frames, metrics)
    haskey(INPUTS, profile) || throw(ArgumentError("profile must be :rauh or :merisier"))
    seed isa Integer && !(seed isa Bool) && 0 <= seed <= typemax(UInt64) ||
        throw(ArgumentError("seed must fit UInt64"))
    horizon isa Real && !(horizon isa Bool) && isfinite(horizon) && 0 < horizon <= 3 ||
        throw(ArgumentError("this bounded example supports 0 < max_horizon <= 3"))
    step isa Real && !(step isa Bool) && isfinite(step) && 0 < step <= horizon ||
        throw(ArgumentError("step must be positive and no larger than max_horizon"))
    for (value,name) in ((frames,"frame_capacity"),(metrics,"metric_capacity"))
        value isa Integer && !(value isa Bool) && 1 <= value <= 256 ||
            throw(ArgumentError(name * " must be an integer in 1:256"))
    end
    ceil(horizon / step) <= 256 || throw(ArgumentError("at most 256 advancement targets"))
    return nothing
end

function initialize(profile, seed)
    parameters = Base.invokelatest(read_parameters, joinpath(pkgdir(AMAPSim), INPUTS[profile]))
    return initialize_parameters(parameters, seed)
end

function initialize_parameters(parameters, seed)
    topology = Base.invokelatest(build_initial_topology, parameters; stage=0)
    model = Base.invokelatest(build_model, topology;
        parameters, seed, development_increment=0.0)
    simulation = Base.invokelatest(advance_to!, model, 0.0; outputs=:none)
    return parameters, topology, model, simulation
end

"""Create a fresh editor-owned run from an independent parameter copy.

The bounded editor captures and closes this run; ordinary profile sessions and
their reset semantics remain unchanged. Frames carry `profile=:custom` because
the parameters can come from any FPA. Recreate a custom run with this factory
instead of resetting it to a predefined fixture.
"""
function session_from_parameters(parameters::AMAPSim.AMAPSimParameters; seed=1,
    max_horizon=1.0, step=max_horizon, frame_capacity=1, metric_capacity=1)
    checked_options(:rauh, seed, max_horizon, step, frame_capacity, metric_capacity)
    horizon, delta = Float64(max_horizon), Float64(step)
    targets = [min(i * delta, horizon) for i in 1:ceil(Int, horizon / delta)]
    targets[end] = horizon
    owned, topology, model, simulation = initialize_parameters(deepcopy(parameters), UInt64(seed))
    return GrowthSession(:custom, UInt64(seed), horizon, delta, Int(frame_capacity),
        Int(metric_capacity), owned, topology, model, simulation, targets, 1,
        0.0, GrowthFrame[], Dict{String,Any}[], 1, false, false, false)
end

function GrowthSession(profile::Symbol=:rauh; seed=1, max_horizon=3.0, step=0.25,
    frame_capacity=4, metric_capacity=64)
    checked_options(profile, seed, max_horizon, step, frame_capacity, metric_capacity)
    horizon, delta = Float64(max_horizon), Float64(step)
    targets = [min(i * delta, horizon) for i in 1:ceil(Int,horizon / delta)]
    targets[end] = horizon # Include events exactly at an inexact floating endpoint.
    parameters, topology, model, simulation = initialize(profile, UInt64(seed))
    return GrowthSession(profile, UInt64(seed), horizon, delta, Int(frame_capacity),
        Int(metric_capacity), parameters, topology, model, simulation, targets, 1,
        0.0, GrowthFrame[], Dict{String,Any}[], 1, false, false, false)
end

function available(session)
    session.closed && throw(ArgumentError("the growth session is closed"))
    session.busy && throw(ArgumentError("only one controller operation may run at a time"))
end

function bounded_push!(items, value, capacity)
    # Keep a stable backing window once full. Repeated push!/popfirst! can
    # retain vacated pointer-containing slots when Julia recenters a Vector.
    if length(items) == capacity
        capacity > 1 && copyto!(items, 1, items, 2, capacity - 1)
        items[end] = value
    else
        push!(items, value)
    end
    return value
end

empty_mesh() = GB.Mesh(GB.Point3f[], GB.GLTriangleFace[])

function display_buffers(merged)
    mesh, owners = merged
    points = GB.Point3f.(collect(GB.coordinates(mesh)))
    triangles = GB.GLTriangleFace.(collect(GB.faces(mesh)))
    return GB.Mesh(points, triangles), Int.(owners)
end

include("preview_symbols.jl")

function _capture!(session, simulation_metric, started; symbols=nothing)
    # Reconstruction writes geometry, draw records and scene versions. Never
    # expose the live MTG to it or to PlantGeom's materialization caches.
    snapshot = @timed deepcopy(session.topology.scene)
    detached = snapshot.value
    geometry = @timed Base.invokelatest(build_geometry!, detached;
        parameters=session.parameters, rng=Xoshiro(0), internode_sides=8)
    nodes = MTG.traverse(detached, identity)
    counts = isnothing(symbols) ? nothing : dress_preview!(nodes, session.parameters, symbols)
    drawable = any(PlantGeom.has_geometry, nodes)
    merged = @timed drawable ?
        Base.invokelatest(PlantGeom.build_merged_mesh_with_map, detached) :
        (empty_mesh(), Int[])
    copied = @timed display_buffers(merged.value)
    mesh, owners = copied.value
    record = Dict{String,Any}(
        "profile"=>string(session.profile), "horizon"=>session.live_horizon,
        "generation"=>session.generation, "simulation"=>simulation_metric,
        "snapshot_copy"=>metric(snapshot), "geometry"=>metric(geometry),
        "mesh"=>metric(merged), "cpu_buffers"=>metric(copied),
        "node_count"=>length(nodes),
        "vertex_count"=>length(GB.coordinates(mesh)),
        "triangle_count"=>length(GB.faces(mesh)),
        "pipeline_seconds"=>(time_ns()-started)/1e9,
    )
    if !isnothing(symbols)
        record["symbol_counts"] = counts
        record["display_symbols"] = symbols.label
    end
    length(owners) == record["triangle_count"] || error("face owner map mismatch")
    frame = GrowthFrame(session.profile, session.live_horizon, session.generation,
        mesh, owners, length(nodes), record)
    bounded_push!(session.frames, frame, session.frame_capacity)
    bounded_push!(session.metrics, record, session.metric_capacity)
    return frame
end

"""Observe the current horizon without advancing or writing to the live MTG."""
function capture!(session::GrowthSession)
    available(session)
    session.busy = true
    try
        return _capture!(session, zero_metric(), time_ns())
    finally
        session.busy = false
    end
end

"""Advance one bounded target, then publish a complete detached capture."""
function step!(session::GrowthSession; symbols=nothing)
    available(session)
    session.next_index > length(session.targets) && (session.playing=false; return nothing)
    session.busy = true
    started = time_ns()
    try
        target = session.targets[session.next_index]
        timing = @timed Base.invokelatest(advance_to!, session.simulation, target)
        session.live_horizon = target
        session.next_index += 1
        frame = _capture!(session, metric(timing), started; symbols)
        session.next_index > length(session.targets) && (session.playing=false)
        return frame
    finally
        session.busy = false
    end
end

"""Pause cooperatively: an already executing step is allowed to complete."""
cancel!(session::GrowthSession) = (session.playing=false; nothing)

function reset!(session::GrowthSession; profile=session.profile, seed=session.seed)
    available(session)
    profile === :custom && throw(ArgumentError(
        "custom-parameter runs must be recreated with session_from_parameters",
    ))
    checked_options(profile, seed, session.max_horizon, session.step,
        session.frame_capacity, session.metric_capacity)
    # Build first, preserving the last accepted session if initialization fails.
    parameters, topology, model, simulation = initialize(profile, UInt64(seed))
    session.parameters, session.topology = parameters, topology
    session.model, session.simulation = model, simulation
    session.profile, session.seed = profile, UInt64(seed)
    session.generation += 1
    session.next_index, session.live_horizon = 1, 0.0
    session.playing = false
    empty!(session.frames); empty!(session.metrics)
    return session
end

"""Select retained history only; this never rewinds the live simulation."""
select_frame(session::GrowthSession, index::Integer) = session.frames[index]

function close!(session::GrowthSession)
    session.busy && throw(ArgumentError("close between complete steps"))
    session.playing = false
    session.closed = true
    empty!(session.frames); empty!(session.metrics)
    return nothing
end
end
