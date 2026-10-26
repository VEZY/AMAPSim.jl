"""Benchmark-only mutation recording. Include the replay backends first.

Use only in a disposable Kaimon child: interception temporarily replaces seven
loaded methods. `record!` restores their saved source definitions in `finally`.
Recording is not a timing sample, and does not launch a Julia process.
"""
module AMAPSimMutationReplayRecorder

import PlantSimEngine as PSE
import MultiScaleTreeGraph as MTG
import ..AMAPSimMutationReplayBackends: Mutation

export install!, start!, stop!, restore!, record!

struct SavedDefinition
    owner::Module
    expression::Expr
    hook::Symbol
end

const ORIGINAL_WORLD = Ref{UInt}(0)
const ACTIVE_STORE = Ref{Any}(nothing)
const RECORDING = Ref(false)
const INSTALLED = Ref(false)
const MAX_MUTATIONS = Ref(typemax(Int))
const MUTATIONS = Mutation[]
const SAVED_DEFINITIONS = SavedDefinition[]

_original(f, args...; kwargs...) =
    Base.invoke_in_world(ORIGINAL_WORLD[], f, args...; kwargs...)

function _tracked_attributes(attrs)
    RECORDING[] || return false
    attrs isa MTG.ColumnarAttrs || return false
    reference = getfield(attrs, :ref)
    return getfield(reference, :node_id) > 0 &&
           getfield(reference, :store) === ACTIVE_STORE[]
end

_tracked_node(node::MTG.Node) = _tracked_attributes(MTG.node_attributes(node))
_tracked_node(::Nothing) = false

function _tracked_model(model)
    RECORDING[] || return false
    adapter = model.source_adapter
    return adapter isa PSE.MTGObjectAdapter && _tracked_node(adapter.root)
end

function _append!(mutation::Mutation)
    length(MUTATIONS) < MAX_MUTATIONS[] || error(
        "mutation recording exceeded max_mutations=$(MAX_MUTATIONS[]); discard this capture",
    )
    push!(MUTATIONS, mutation)
    return nothing
end

function _unsupported(value)
    throw(ArgumentError(
        "mutation replay cannot retain $(typeof(value)); use detached scalar/container attributes",
    ))
end

# Preserve creation container types and aliases. In particular, converting a
# NamedTuple to Dict changes Node's staging path and would bias the replay.
# Copying a Dict before replacing its values retains its original key order.
function _detach(value, memo::IdDict{Any,Any})
    value isa MTG.Node && return _unsupported(value)
    value isa PSE.Status && return _unsupported(value)
    value isa Union{Function,Module,Type,Ptr} && return _unsupported(value)
    if value === nothing || value === missing || value isa Symbol ||
       value isa AbstractString || isbitstype(typeof(value))
        return value
    elseif value isa Union{BigInt,BigFloat}
        return deepcopy(value)
    elseif value isa NamedTuple
        return map(item -> _detach(item, memo), value)
    elseif value isa Tuple
        return map(item -> _detach(item, memo), value)
    elseif value isa Dict
        haskey(memo, value) && return memo[value]
        detached = copy(value)
        memo[value] = detached
        for (key, item) in value
            # Mutable keys could retain external identity or change hash-table
            # order when reconstructed. Architecture attributes use Symbols.
            (key isa Union{Symbol,AbstractString} || isbitstype(typeof(key))) ||
                _unsupported(key)
            _detach(key, memo)
            detached[key] = _detach(item, memo)
        end
        isequal(collect(keys(detached)), collect(keys(value))) || error(
            "detaching attributes changed Dict key iteration order",
        )
        return detached
    elseif value isa Array
        haskey(memo, value) && return memo[value]
        detached = copy(value)
        memo[value] = detached
        for index in eachindex(value)
            detached[index] = _detach(value[index], memo)
        end
        return detached
    end
    return _unsupported(value)
end

_detach(value) = _detach(value, IdDict{Any,Any}())

function _source_id(model, source)
    source === nothing && return 0
    node = PSE.source_node(model, source)
    _tracked_node(node) || error("mutation references a node outside the recorded MTG store")
    return Int(MTG.node_id(node))
end

function _capture_add(parent_node, runtime, link, organ_symbol, mtg_scale;
    index=0, id=nothing, attributes=NamedTuple(), initial_status=NamedTuple(),
    use_status_adapter=true, kind=nothing, species=nothing, name=nothing)
    tracked = _tracked_node(parent_node)
    payload = if tracked
        id === nothing || throw(ArgumentError(
            "the architecture replay records automatic PSE IDs; explicit id= is unsupported",
        ))
        memo = IdDict{Any,Any}()
        (link=_detach(link, memo), symbol=_detach(organ_symbol, memo),
            scale=_detach(mtg_scale, memo), index=_detach(index, memo),
            attributes=_detach(attributes, memo), initial_status=_detach(initial_status, memo),
            use_status_adapter=use_status_adapter, kind=_detach(kind, memo),
            species=_detach(species, memo), name=_detach(name, memo))
    else
        nothing
    end
    parent_id = tracked ? Int(MTG.node_id(parent_node)) : 0
    result = _original(PSE.add_organ!, parent_node, runtime, link, organ_symbol, mtg_scale;
        index, id, attributes, initial_status, use_status_adapter, kind, species, name)
    if tracked
        node = PSE.source_node(runtime, result)
        _tracked_node(node) || error("created node does not belong to the recorded MTG store")
        _append!(Mutation(:add, Int(MTG.node_id(node)), parent_id, payload))
    end
    return result
end

function _capture_pse_reparent(model, id, new_parent)
    tracked = _tracked_model(model)
    node_id = tracked ? _source_id(model, id) : 0
    parent_id = tracked ? _source_id(model, new_parent) : 0
    result = _original(PSE.reparent_object!, model, id, new_parent)
    tracked && _append!(Mutation(:pse_reparent, node_id, parent_id, nothing))
    return result
end

function _capture_pse_remove(model, id; recursive=true)
    tracked = _tracked_model(model)
    node_id = tracked ? _source_id(model, id) : 0
    result = _original(PSE.remove_object!, model, id; recursive)
    tracked && _append!(Mutation(:pse_remove, node_id, 0, (recursive=recursive,)))
    return result
end

function _capture_mtg_reparent(node, p)
    tracked = _tracked_node(node)
    tracked && p !== nothing && !_tracked_node(p) && error(
        "cross-store reparenting is unsupported in the architecture replay",
    )
    node_id = tracked ? Int(MTG.node_id(node)) : 0
    parent_id = tracked && p !== nothing ? Int(MTG.node_id(p)) : 0
    result = _original(MTG.reparent!, node, p)
    tracked && _append!(Mutation(:mtg_reparent, node_id, parent_id, nothing))
    return result
end

function _capture_mtg_prune(node)
    tracked = _tracked_node(node)
    # Pruning invalidates the attribute reference, so retain the raw ID now.
    node_id = tracked ? Int(MTG.node_id(node)) : 0
    result = _original(MTG.prune!, node)
    tracked && _append!(Mutation(:mtg_prune, node_id, 0, nothing))
    return result
end

function _capture_write(attrs, value, key)
    tracked = _tracked_attributes(attrs)
    node_id = tracked ? Int(getfield(getfield(attrs, :ref), :node_id)) : 0
    detached = tracked ? _detach(value) : nothing
    result = _original(Base.setindex!, attrs, value, key)
    tracked && _append!(Mutation(:write, node_id, 0, (key=key, value=detached)))
    return result
end

function _capture_delete(attrs, key)
    tracked = _tracked_attributes(attrs)
    node_id = tracked ? Int(getfield(getfield(attrs, :ref), :node_id)) : 0
    normalized_key = tracked ? Symbol(key) : nothing
    result = _original(Base.delete!, attrs, key)
    tracked && _append!(Mutation(:delete_attribute, node_id, 0, (key=normalized_key,)))
    return result
end

function _function_name(signature)
    signature isa Expr || return nothing
    signature.head in (:where, :(::)) && return _function_name(first(signature.args))
    signature.head === :call || return nothing
    name = first(signature.args)
    name isa Symbol && return name
    if name isa Expr && name.head === :.
        tail = last(name.args)
        return tail isa QuoteNode ? tail.value : tail
    end
    return nothing
end

function _find_definitions!(found, expression, name)
    expression isa Expr || return found
    if expression.head === :function && _function_name(first(expression.args)) === name
        push!(found, expression)
        return found
    end
    for argument in expression.args
        _find_definitions!(found, argument, name)
    end
    return found
end

function _saved_definition(f, argument_types, hook)
    method = which(f, argument_types)
    path = String(method.file)
    isfile(path) || error("loaded method source is unavailable: $path")
    parsed = Meta.parseall(read(path, String); filename=path)
    definitions = _find_definitions!(Expr[], parsed, method.name)
    length(definitions) == 1 || error(
        "expected one source definition of $(method.name) in $path; found $(length(definitions))",
    )
    return SavedDefinition(method.module, deepcopy(only(definitions)), hook)
end

function _wrapper_body(hook)
    target = GlobalRef(@__MODULE__, hook)
    hook === :_capture_add && return quote
        return $target(parent_node, runtime, link, organ_symbol, mtg_scale;
            index, id, attributes, initial_status, use_status_adapter, kind, species, name)
    end
    hook === :_capture_pse_reparent && return :(return $target(model, id, new_parent))
    hook === :_capture_pse_remove && return :(return $target(model, id; recursive))
    hook === :_capture_mtg_reparent && return :(return $target(node, p))
    hook === :_capture_mtg_prune && return :(return $target(node))
    hook === :_capture_write && return :(return $target(attrs, value, key))
    hook === :_capture_delete && return :(return $target(attrs, key))
    error("unknown mutation recorder hook $hook")
end

"""Install exact-signature interceptors, without starting collection.

All original methods must be available as single long-form source definitions.
The recorder deliberately refuses unknown source layouts rather than restoring
an approximation. Only the supplied topology's bound attribute store is traced.
"""
function install!(topology; max_mutations::Integer=typemax(Int))
    INSTALLED[] && error("mutation recorder is already installed")
    max_mutations > 0 || throw(ArgumentError("max_mutations must be positive"))
    scene = topology isa MTG.Node ? topology : topology.scene
    attrs = MTG.node_attributes(scene)
    attrs isa MTG.ColumnarAttrs || error("mutation recording requires a columnar MTG")
    reference = getfield(attrs, :ref)
    store = getfield(reference, :store)
    store === nothing && error("mutation recording requires bound MTG attributes")
    node_type = typeof(scene)
    definitions = [
        _saved_definition(PSE.add_organ!, Tuple{MTG.Node,Any,Any,Any,Integer}, :_capture_add),
        _saved_definition(PSE.reparent_object!, Tuple{PSE.CompositeModel,Any,Any}, :_capture_pse_reparent),
        _saved_definition(PSE.remove_object!, Tuple{PSE.CompositeModel,Any}, :_capture_pse_remove),
        _saved_definition(MTG.reparent!, Tuple{node_type,Nothing}, :_capture_mtg_reparent),
        _saved_definition(MTG.prune!, Tuple{node_type}, :_capture_mtg_prune),
        _saved_definition(Base.setindex!, Tuple{MTG.ColumnarAttrs,Float64,Symbol}, :_capture_write),
        _saved_definition(Base.delete!, Tuple{MTG.ColumnarAttrs,Symbol}, :_capture_delete),
    ]
    ORIGINAL_WORLD[] = Base.get_world_counter()
    ACTIVE_STORE[] = store
    MAX_MUTATIONS[] = Int(max_mutations)
    empty!(MUTATIONS)
    empty!(SAVED_DEFINITIONS)
    INSTALLED[] = true
    try
        for definition in definitions
            wrapper = deepcopy(definition.expression)
            wrapper.args[2] = _wrapper_body(definition.hook)
            # Save before evaluation so cleanup can also recover a partially
            # evaluated definition if Core.eval itself raises an exception.
            push!(SAVED_DEFINITIONS, definition)
            Core.eval(definition.owner, wrapper)
        end
    catch
        restore!()
        rethrow()
    end
    return nothing
end

"""Start a fresh tape after installation; invoke the workload with invokelatest."""
function start!()
    INSTALLED[] || error("install the mutation recorder first")
    RECORDING[] && error("mutation recorder is already recording")
    empty!(MUTATIONS)
    RECORDING[] = true
    return nothing
end

"""Stop collection and return an independently owned mutation vector."""
function stop!()
    RECORDING[] = false
    tape = copy(MUTATIONS)
    empty!(MUTATIONS)
    return tape
end

"""Restore every intercepted method from its original loaded source AST."""
function restore!()
    RECORDING[] = false
    failures = Any[]
    remaining = SavedDefinition[]
    for definition in Iterators.reverse(SAVED_DEFINITIONS)
        try
            Core.eval(definition.owner, deepcopy(definition.expression))
        catch exception
            push!(failures, exception)
            push!(remaining, definition)
        end
    end
    empty!(SAVED_DEFINITIONS)
    append!(SAVED_DEFINITIONS, Iterators.reverse(remaining))
    INSTALLED[] = !isempty(remaining)
    isempty(remaining) && (ACTIVE_STORE[] = nothing)
    isempty(failures) || throw(CompositeException(failures))
    return nothing
end

"""Record one untimed workload and restore interception even when it fails.

The workload receives no arguments; close over its prepared model. Calls are
made in the latest world so the just-installed interception is visible.
"""
function record!(f, topology; max_mutations::Integer=typemax(Int))
    install!(topology; max_mutations)
    try
        start!()
        Base.invokelatest(f)
        return stop!()
    finally
        RECORDING[] = false
        restore!()
    end
end

end
