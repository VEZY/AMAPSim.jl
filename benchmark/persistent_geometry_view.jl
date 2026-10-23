"""Experimental reusable storage for the ordinary temporary geometry view.

This benchmark-only prototype installs two renamed functions in a controlled
Julia child. It does not replace production methods or cache scientific work.
Run through Kaimon; use the paired gate before considering public integration.
"""
module AMAPSimPersistentView

import AMAPSim
import MultiScaleTreeGraph as MTG

mutable struct Buffer{N}
    root::N
    nodes::Vector{N}
    cursor::Int
end

function Buffer()
    root = MTG.Node(MTG.NodeMTG(:/, :AMAPSimGeometry, 1, 0),
        (Schema="AMAPSim.jl geometry view",))
    return Buffer(root, typeof(root)[], 0)
end

function Base.empty!(buffer::Buffer)
    # The scratch component is private: no consumer may read it during reset.
    # Invalidate registered traversal caches before rebuilding all edges.
    for node in buffer.nodes
        MTG._discard_traversal_cache!(node)
        empty!(MTG.children(node))
        setfield!(node, :parent, nothing)
        empty!(MTG.node_attributes(node))
    end
    MTG._discard_traversal_cache!(buffer.root)
    empty!(MTG.children(buffer.root))
    empty!(MTG.node_attributes(buffer.root))
    buffer.root[:Schema] = "AMAPSim.jl geometry view"
    MTG._mark_structure_mutation!(buffer.root)
    buffer.cursor = 0
    return buffer
end

begin_view!(buffer::Buffer) = (empty!(buffer); buffer.root)

function attributes!(buffer::Buffer, source, geometry_symbol)
    # Node rows are tied to symbol buckets. The target profiles use the default
    # Internode geometry for every owner; custom prototypes are not supported.
    geometry_symbol === :Internode || error("persistent prototype requires Internode views")
    buffer.cursor += 1
    if buffer.cursor > length(buffer.nodes)
        node = MTG.Node(buffer.cursor + 1, buffer.root,
            MTG.NodeMTG(:/, geometry_symbol, 0, 1), MTG.ColumnarAttrs())
        push!(buffer.nodes, node)
    end
    node = buffer.nodes[buffer.cursor]
    attrs = MTG.node_attributes(node)
    for (name, value) in pairs(MTG.node_attributes(source))
        value === nothing && continue
        attribute = Symbol(name)
        attribute in AMAPSim._GEOMETRY_SOURCE_ATTRIBUTE_DENYLIST && continue
        attrs[attribute] = value
    end
    return attrs
end

function finish_node!(buffer::Buffer, parent, encoding, attrs)
    node = buffer.nodes[buffer.cursor]
    MTG.node_attributes(node) === attrs || error("wrong persistent attribute row")
    MTG.node_id(node) == buffer.cursor + 1 || error("persistent node ID changed")
    MTG.symbol(node) === getfield(encoding, :symbol) || error("symbol bucket mismatch")
    MTG.node_mtg!(node, encoding)
    if MTG.parent(node) !== nothing
        # A newly reserved row was temporarily attached to the root by Node.
        MTG.parent(node) === buffer.root || error("unexpected temporary parent")
        last(MTG.children(buffer.root)) === node || error("unexpected child order")
        pop!(MTG.children(buffer.root))
    end
    setfield!(node, :parent, parent)
    push!(MTG.children(parent), node)
    return node
end

function rebuild_ready!(buffer::Buffer)
    MTG._mark_structure_mutation!(buffer.root)
    return nothing
end

"""Derive the two experimental functions from the exact current implementation.

Only view allocation, attribute staging and node allocation are replaced. All
sampling, hooks, per-organ rules and write-back statements remain shared. The
ordinary public function is untouched. Fail closed if the expected syntax moves.
"""
function install!(helpers)
    path = joinpath(pkgdir(AMAPSim), "src", "geometry", "reconstruction.jl")
    definitions = Dict{Symbol,Expr}()
    for entry in helpers.parsed_entries(path)
        definition = helpers.documented_function(entry)
        definition === nothing && continue
        name = helpers.function_name(first(definition.args))
        name in (:_build_geometry_view, :build_geometry!) || continue
        definitions[name] = deepcopy(definition)
    end
    length(definitions) == 2 || error("persistent prototype source functions missing")
    counts = Dict(:root=>0, :attrs=>0, :node=>0, :viewcall=>0, :rebuild=>0)
    function rewrite(x)
        x isa Expr || return x
        if x.head === :(=) && x.args[1] === :view &&
           x.args[2] isa Expr && x.args[2].head === :call && x.args[2].args[1] === :Node
            counts[:root] += 1
            return Expr(:(=), :view, Expr(:call, GlobalRef(@__MODULE__, :begin_view!), :view_buffer))
        elseif x.head === :(=) && x.args[1] === :view_internode &&
               x.args[2] isa Expr && x.args[2].head === :call && x.args[2].args[1] === :Node
            counts[:node] += 1
            args = x.args[2].args
            length(args) == 5 || error("unexpected view Node constructor")
            return Expr(:(=), :view_internode,
                Expr(:call, GlobalRef(@__MODULE__, :finish_node!), :view_buffer,
                    rewrite(args[3]), rewrite(args[4]), rewrite(args[5])))
        elseif x.head === :call && x.args[1] === :_geometry_attribute_copy
            counts[:attrs] += 1
            return Expr(:call, GlobalRef(@__MODULE__, :attributes!), :view_buffer,
                only(x.args[2:end]), :geometry_symbol)
        elseif x.head === :call && x.args[1] === :_build_geometry_view
            counts[:viewcall] += 1
            args = map(rewrite, x.args[2:end])
            return Expr(:call, :_perf3_persistent_build_view!, args..., :view_buffer)
        elseif x.head === :call && x.args[1] == :(PlantGeom.rebuild_geometry!)
            counts[:rebuild] += 1
            return Expr(:block,
                Expr(:call, GlobalRef(@__MODULE__, :rebuild_ready!), :view_buffer),
                Expr(:call, map(rewrite, x.args)...))
        end
        return Expr(x.head, map(rewrite, x.args)...)
    end
    for (old, new) in ((:_build_geometry_view, :_perf3_persistent_build_view!),
                       (:build_geometry!, :_perf3_persistent_build_geometry!))
        definition = definitions[old]
        signature = first(definition.args)
        signature.args[1] = new
        push!(signature.args, :view_buffer)
        definition.args[2] = rewrite(definition.args[2])
        if old === :build_geometry!
            # Unsupported calls fail before any source mutation or RNG draw.
            pushfirst!(definition.args[2].args,
                :(organ_prototypes === nothing || throw(ArgumentError("persistent prototype supports default prototypes only"))))
        end
        Core.eval(AMAPSim, definition)
    end
    all(==(1), values(counts)) || error("unexpected persistent rewrites: $counts")
    return getfield(AMAPSim, :_perf3_persistent_build_geometry!)
end

end
