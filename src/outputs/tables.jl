"""
    event_table(model)

Return all normalized AMAPSim event-trace rows as a Tables.jl-compatible row
table. Rows are ordered by plant MTG node ID and then by processing order
within each plant. `plant_id`, `plant_index`, and `event_index` are prepended so
multi-plant outputs remain self-identifying.
"""
function event_table(model)
    plants = collect(PlantSimEngine.model_objects(
        model;
        scale=AMAPSIM_MTG_SYMBOLS.plant,
    ))
    sort!(plants; by=plant -> node_id(plant.status.node))
    rows = NamedTuple[]
    for plant in plants
        hasproperty(plant.status, :event_trace) || continue
        plant_id = node_id(plant.status.node)
        plant_index = index(plant.status.node)
        for (event_index, event) in enumerate(plant.status.event_trace)
            push!(rows, merge((; plant_id, plant_index, event_index), event))
        end
    end
    return Tables.rowtable(rows)
end

const _SNAPSHOT_STRUCTURAL_COLUMNS = (
    :plant_id,
    :plant_index,
    :node_id,
    :parent_id,
    :link,
    :symbol,
    :index,
    :scale,
)

_snapshot_scope(topology::AMAPSimTopology) = topology.scene
_snapshot_scope(node::Node) = node

function _snapshot_plant(node)
    current = node
    while current !== nothing
        symbol(current) == AMAPSIM_MTG_SYMBOLS.plant && return current
        current = parent(current)
    end
    return nothing
end

function _snapshot_attribute_names(nodes, attributes, include_geometry::Bool)
    names = if attributes === :all
        collected = Set{Symbol}()
        for node in nodes
            union!(collected, Symbol.(keys(MultiScaleTreeGraph.node_attributes(node))))
        end
        sort!(collect(collected); by=String)
    elseif attributes isa Symbol || attributes isa AbstractString
        [Symbol(attributes)]
    else
        unique!(Symbol.(collect(attributes)))
    end
    include_geometry || filter!(name -> name !== :geometry, names)
    return names
end

function _snapshot_attribute_columns(attribute_names)
    columns = Symbol[Symbol("attr_", name) for name in attribute_names]
    length(unique(columns)) == length(columns) || throw(ArgumentError(
        "snapshot attribute names do not produce unique flattened columns",
    ))
    isempty(intersect(Set(columns), Set(_SNAPSHOT_STRUCTURAL_COLUMNS))) ||
        throw(ArgumentError("snapshot attribute columns collide with structural columns"))
    return columns
end

"""
    snapshot_table(source; attributes=:all, include_geometry=false)

Return a deterministic Tables.jl-compatible row table for the MTG below
`source`. One row is emitted per node in stable node-ID order. Structural
columns contain plant identity, node identity, parent identity, link, symbol,
index, and scale. Selected MTG attributes are flattened with an `attr_` prefix.

By default, all attributes except the potentially large in-memory `geometry`
object are included. Pass an attribute name or collection to select columns,
or set `include_geometry=true` to retain `attr_geometry` when using
`attributes=:all`.
"""
function snapshot_table(
    source::Union{AMAPSimTopology,Node};
    attributes=:all,
    include_geometry::Bool=false,
)
    nodes = collect(traverse(_snapshot_scope(source), identity))
    sort!(nodes; by=node_id)
    attribute_names = _snapshot_attribute_names(nodes, attributes, include_geometry)
    attribute_columns = _snapshot_attribute_columns(attribute_names)
    row_names = (_SNAPSHOT_STRUCTURAL_COLUMNS..., attribute_columns...)

    rows = map(nodes) do node
        plant = _snapshot_plant(node)
        node_parent = parent(node)
        structural_values = (
            isnothing(plant) ? nothing : node_id(plant),
            isnothing(plant) ? nothing : index(plant),
            node_id(node),
            isnothing(node_parent) ? nothing : node_id(node_parent),
            link(node),
            symbol(node),
            index(node),
            scale(node),
        )
        node_attributes = MultiScaleTreeGraph.node_attributes(node)
        attribute_values = map(attribute_names) do name
            get(node_attributes, name, nothing)
        end
        NamedTuple{row_names}((structural_values..., attribute_values...))
    end
    return Tables.rowtable(rows)
end
