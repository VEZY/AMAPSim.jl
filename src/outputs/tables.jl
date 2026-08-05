"""
    event_table(model)

Return all normalized AMAPSim event-trace rows as a Tables.jl-compatible row
table. Rows are ordered by plant MTG node ID and then by processing order
within each plant. `plant_id`, `plant_index`, and `event_index` are prepended so
multi-plant outputs remain self-identifying. The deterministic union of event
fields is present on every row; fields that do not apply to an event kind are
`missing`.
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
    isempty(rows) && return Tables.rowtable(rows)

    columns = Symbol[]
    seen = Set{Symbol}()
    for row in rows
        for name in propertynames(row)
            name in seen && continue
            push!(columns, name)
            push!(seen, name)
        end
    end
    column_names = Tuple(columns)
    normalized = NamedTuple[]
    for row in rows
        values = Tuple(
            hasproperty(row, name) ? getproperty(row, name) : missing
            for name in column_names
        )
        push!(normalized, NamedTuple{column_names}(values))
    end
    return Tables.rowtable(normalized)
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

function _summary_plants(topology::AMAPSimTopology)
    return [topology.plant]
end

function _summary_plants(scope::Node)
    plants = filter(traverse(scope, identity)) do node
        symbol(node) == AMAPSIM_MTG_SYMBOLS.plant
    end
    if isempty(plants)
        containing_plant = _snapshot_plant(scope)
        isnothing(containing_plant) || push!(plants, containing_plant)
    end
    sort!(plants; by=node_id)
    return plants
end

function _summary_total_length(nodes)
    total = 0.0
    for node in nodes
        symbol(node) == AMAPSIM_MTG_SYMBOLS.internode || continue
        length_value = get(
            MultiScaleTreeGraph.node_attributes(node),
            :Length,
            nothing,
        )
        isnothing(length_value) && continue
        length_value isa Real && isfinite(length_value) || throw(ArgumentError(
            "internode Length must be a finite real number for plant summaries",
        ))
        length_value >= 0 || throw(DomainError(
            length_value,
            "internode Length cannot be negative for plant summaries",
        ))
        total += Float64(length_value)
    end
    return total
end

"""
    summary_table(source)

Return one deterministic Tables.jl-compatible summary row per plant in
`source`. Rows report the plant and stage identifiers, total node count,
botanical hierarchy counts, axis-state counts, and the sum of realized
internode `Length` attributes. The summary is structural and deliberately does
not assign a public meaning to AMAPSim development time.
"""
function summary_table(source::Union{AMAPSimTopology,Node})
    rows = map(_summary_plants(source)) do plant
        nodes = collect(traverse(plant, identity))
        axes = filter(node -> symbol(node) == AMAPSIM_MTG_SYMBOLS.axis, nodes)
        axis_states = map(axes) do axis
            get(MultiScaleTreeGraph.node_attributes(axis), :State, nothing)
        end
        state_count(state) = count(==(state), axis_states)
        known_state_count = sum(state_count, ("active", "ended", "dead", "pruned"))
        plant_attributes = MultiScaleTreeGraph.node_attributes(plant)
        (
            plant_id=node_id(plant),
            plant_index=index(plant),
            stage=get(plant_attributes, :Stage, nothing),
            node_count=length(nodes),
            axis_count=length(axes),
            active_axis_count=state_count("active"),
            ended_axis_count=state_count("ended"),
            dead_axis_count=state_count("dead"),
            pruned_axis_count=state_count("pruned"),
            other_axis_state_count=length(axes) - known_state_count,
            annual_shoot_count=count(
                node -> symbol(node) == AMAPSIM_MTG_SYMBOLS.annual_shoot,
                nodes,
            ),
            growth_unit_count=count(
                node -> symbol(node) == AMAPSIM_MTG_SYMBOLS.growth_unit,
                nodes,
            ),
            growth_cycle_count=count(
                node -> symbol(node) == AMAPSIM_MTG_SYMBOLS.growth_cycle,
                nodes,
            ),
            test_site_count=count(
                node -> symbol(node) == AMAPSIM_MTG_SYMBOLS.test_site,
                nodes,
            ),
            internode_count=count(
                node -> symbol(node) == AMAPSIM_MTG_SYMBOLS.internode,
                nodes,
            ),
            bud_count=count(
                node -> symbol(node) == AMAPSIM_MTG_SYMBOLS.bud,
                nodes,
            ),
            total_internode_length=_summary_total_length(nodes),
        )
    end
    return Tables.rowtable(rows)
end
