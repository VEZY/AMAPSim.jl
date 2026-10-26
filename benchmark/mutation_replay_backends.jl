"""Diagnostic mutation replay, independent of architectural decisions.

Prepare a fresh state before timing `replay!` and `finish!` separately. The
direct MTG arms are benchmark comparators, not alternative simulation engines.
No process is started here; include and execute through Kaimon.
"""
module AMAPSimMutationReplayBackends

using AMAPSim, SHA, Serialization
import MultiScaleTreeGraph as MTG
import PlantSimEngine as PSE

export Mutation, prepare, owned_tape, replay!, finish!, scientific_snapshot,
    scientific_fingerprint, noop_tape_scan, backend_metadata, RUNTIME_ATTRIBUTE_KEYS

"""One detached operation, in the original production call order."""
struct Mutation
    kind::Symbol
    id::Int
    parent_id::Int
    payload::Any
end

# Runtime references and rendering-cache invalidation are not scientific state.
const RUNTIME_ATTRIBUTE_KEYS = (
    :plantsimengine_status, :node, :_scene_version, :_scene_cache,
)

function _node_map(root)
    return Dict(MTG.node_id(node) => node for node in
        MTG.traverse(root, identity; type=typeof(root)))
end

function _dictionary_topology(topology)
    node_type = MTG.Node{MTG.NodeMTG,Dict{Symbol,Any}}
    nodes = Dict{Int,node_type}()
    for source in MTG.traverse(topology.scene, identity; type=typeof(topology.scene))
        source_parent = MTG.parent(source)
        parent_node = source_parent === nothing ? nothing : nodes[MTG.node_id(source_parent)]
        attributes = deepcopy(Dict{Symbol,Any}(pairs(MTG.node_attributes(source))))
        node = MTG.Node(
            MTG.node_id(source), parent_node, node_type[],
            MTG.NodeMTG(MTG.link(source), MTG.symbol(source), MTG.index(source), MTG.scale(source)),
            attributes, nothing,
        )
        parent_node === nothing || MTG.addchild!(parent_node, node)
        nodes[MTG.node_id(node)] = node
    end
    handles = map(fieldnames(typeof(topology))) do field
        source = getfield(topology, field)
        source === nothing ? nothing : nodes[MTG.node_id(source)]
    end
    return AMAPSim.AMAPSimTopology(handles...)
end

"""Prepare an equivalent initialized graph for `:mtg`, `:mtg_dict`, or `:pse`.

Both direct arms discard the temporary model after botanical initialization.
The PSE arm prepares its normal runtime with zero scheduled execution steps.
Preparation and seed-graph conversion belong outside mutation timing.
"""
function prepare(parameters; backend::Symbol=:mtg, seed=1)
    backend in (:mtg, :mtg_dict, :pse) || throw(ArgumentError("unknown replay backend $backend"))
    topology = AMAPSim.build_initial_topology(parameters; stage=0)
    model = AMAPSim.build_model(topology; parameters, seed, development_increment=0.0)
    if backend === :pse
        simulation = PSE.run!(model; steps=0, outputs=:none)
        return (; backend, topology, nodes=_node_map(topology.scene), model, simulation)
    end
    backend === :mtg_dict && (topology = _dictionary_topology(topology))
    return (; backend, topology, nodes=_node_map(topology.scene), model=nothing, simulation=nothing)
end

function _direct_add!(parent_node::MTG.Node{N,MTG.ColumnarAttrs}, operation::Mutation) where {N}
    payload = operation.payload
    return MTG.Node(
        operation.id, parent_node,
        MTG.NodeMTG(payload.link, payload.symbol, payload.index, payload.scale),
        payload.attributes,
    )
end

function _direct_add!(parent_node::MTG.Node{N,Dict{Symbol,Any}}, operation::Mutation) where {N}
    payload = operation.payload
    # High-level constructors in the measured MTG version select ColumnarAttrs.
    # The public full constructor and attachment API preserve a Dict-backed tree.
    node = MTG.Node(
        operation.id, parent_node, typeof(parent_node)[],
        MTG.NodeMTG(payload.link, payload.symbol, payload.index, payload.scale),
        Dict{Symbol,Any}(pairs(payload.attributes)), nothing,
    )
    MTG.addchild!(parent_node, node)
    return node
end

function _add!(state, operation::Mutation)
    payload = operation.payload
    parent_node = state.nodes[operation.parent_id]
    haskey(state.nodes, operation.id) && error("replay node $(operation.id) already exists")
    node = if state.backend === :pse
        status = PSE.add_organ!(
            parent_node, state.model, payload.link, payload.symbol, payload.scale;
            index=payload.index, attributes=payload.attributes,
            initial_status=payload.initial_status,
            use_status_adapter=payload.use_status_adapter,
            kind=payload.kind, species=payload.species, name=payload.name,
        )
        # Explicit PSE IDs perform an O(n) duplicate lookup. Production uses the
        # adapter's monotonic automatic IDs, whose agreement is checked here.
        PSE.source_node(state.model, status)
    else
        _direct_add!(parent_node, operation)
    end
    MTG.node_id(node) == operation.id || error(
        "automatic replay ID $(MTG.node_id(node)) differs from recorded ID $(operation.id)",
    )
    state.nodes[operation.id] = node
    return nothing
end

function _apply!(state, operation::Mutation)
    kind = operation.kind
    if kind === :add
        _add!(state, operation)
    elseif kind === :write
        MTG.node_attributes(state.nodes[operation.id])[operation.payload.key] = operation.payload.value
    elseif kind === :delete_attribute
        delete!(MTG.node_attributes(state.nodes[operation.id]), operation.payload.key)
    elseif kind === :pse_reparent
        if state.backend === :pse
            parent_id = iszero(operation.parent_id) ? nothing : operation.parent_id
            PSE.reparent_object!(state.model, operation.id, parent_id)
        end
    elseif kind === :mtg_reparent
        parent_node = iszero(operation.parent_id) ? nothing : state.nodes[operation.parent_id]
        MTG.reparent!(state.nodes[operation.id], parent_node)
    elseif kind === :pse_remove
        state.backend === :pse && PSE.remove_object!(
            state.model, operation.id; recursive=operation.payload.recursive,
        )
    elseif kind === :mtg_prune
        node = state.nodes[operation.id]
        MTG.parent(node) === nothing && error("cannot replay pruning of the scene root")
        removed_ids = MTG.traverse(node, MTG.node_id; type=Int)
        MTG.prune!(node)
        for id in removed_ids
            delete!(state.nodes, id)
        end
    else
        throw(ArgumentError("unsupported replay mutation $kind"))
    end
    return nothing
end

"""Detach a tape for one replay, preserving original attribute-container types.

Time this copy separately before each replay. Report mutation plus refresh cost
both with and without this common input-ownership cost.
"""
owned_tape(operations::AbstractVector{Mutation}) = deepcopy(operations)

"""Apply a privately owned tape without architectural decisions or RNG draws.

Call `owned_tape` once for each replay before timing this function. The common
ID lookup map, tape dispatch and map maintenance are included in both arms;
they are harness overhead rather than the ordinary production path. A final
runtime refresh is separate in `finish!`.
"""
function replay!(state, operations::AbstractVector{Mutation})
    for operation in operations
        _apply!(state, operation)
    end
    return state
end

"""Refresh the normal PSE runtime without scheduling any model execution."""
function finish!(state)
    state.backend === :pse && PSE.continue!(state.simulation; steps=0)
    return state
end

"""Tape-scan lower bound, not an exact overhead estimate to subtract from replay."""
function noop_tape_scan(operations::AbstractVector{Mutation})
    checksum = zero(UInt)
    for operation in operations
        checksum = xor(
            xor(checksum * UInt(33), hash(operation.kind)),
            xor(UInt(operation.id), UInt(operation.parent_id)),
        )
    end
    return checksum
end

function _canonical(value)
    if value === nothing || ismissing(value) || value isa Union{Number,Symbol,Enum}
        return value
    elseif value isa AbstractString
        # Each value is serialized independently of cross-attribute aliasing.
        return String(Vector{UInt8}(codeunits(value)))
    elseif value isa MTG.Node
        throw(ArgumentError("scientific replay attributes cannot contain live MTG nodes"))
    elseif value isa AbstractDict
        return (:dict, [(key, _canonical(value[key])) for key in sort!(collect(keys(value)); by=string)])
    elseif value isa NamedTuple
        return (:namedtuple, [(key, _canonical(getproperty(value, key))) for key in keys(value)])
    elseif value isa Tuple
        return (:tuple, map(_canonical, value))
    elseif value isa AbstractArray
        return (:array, size(value), [_canonical(item) for item in value])
    end
    throw(ArgumentError("unsupported scientific replay attribute type $(typeof(value))"))
end

function _scientific_row(node)
    attributes = MTG.node_attributes(node)
    names = sort!([key for key in keys(attributes) if key ∉ RUNTIME_ATTRIBUTE_KEYS]; by=string)
    parent_node = MTG.parent(node)
    return (
        id=MTG.node_id(node), parent_id=parent_node === nothing ? 0 : MTG.node_id(parent_node),
        children=map(MTG.node_id, MTG.children(node)),
        link=MTG.link(node), symbol=MTG.symbol(node), index=MTG.index(node), scale=MTG.scale(node),
        attributes=[(key, _canonical(attributes[key])) for key in names],
    )
end

"""Sorted scientific attributes and exact topology, including child order.

This deliberately excludes RNG, developmental ledgers and runtime caches: the
replay executes mutations rather than repeating architectural decisions.
"""
function scientific_snapshot(root::MTG.Node)
    nodes = sort!(MTG.traverse(root, identity; type=typeof(root)); by=MTG.node_id)
    return map(_scientific_row, nodes)
end

scientific_snapshot(state) = scientific_snapshot(state.topology.scene)

function scientific_fingerprint(root::MTG.Node)
    nodes = sort!(MTG.traverse(root, identity; type=typeof(root)); by=MTG.node_id)
    io = IOBuffer()
    context = SHA.SHA2_256_CTX()
    counts = Dict{String,Int}()
    for node in nodes
        # A fresh serializer per row prevents graph/cache sharing from becoming
        # part of scientific equality and avoids retaining a giant snapshot.
        serialize(io, _scientific_row(node))
        SHA.update!(context, take!(io))
        key = string(MTG.symbol(node))
        counts[key] = get(counts, key, 0) + 1
    end
    return (; sha256=bytes2hex(SHA.digest!(context)), node_count=length(nodes), counts)
end

scientific_fingerprint(state) = scientific_fingerprint(state.topology.scene)

function backend_metadata(state)
    return (
        backend=string(state.backend), root_type=string(typeof(state.topology.scene)),
        attributes_type=string(typeof(MTG.node_attributes(state.topology.scene))),
        public_pse_lifecycle=state.backend === :pse,
        refresh_boundary=state.backend === :pse ? "continue!(simulation; steps=0)" : "none",
        architecture_decisions_replayed=false,
        mutation_timing_includes="tape dispatch, node ID map, graph mutations and PSE lifecycle when selected",
        ownership_copy_timed_separately=true,
        noop_scan_is_lower_bound=true,
        fingerprint_excluded_keys=string.(RUNTIME_ATTRIBUTE_KEYS),
    )
end

end # module
