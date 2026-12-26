const _PIPE_PRIMARY_DIAMETER_ATTRIBUTE = :PrimaryGrowthDiameter
const _PIPE_DEMAND_ATTRIBUTE = :PipeModelSupportedDemand
const _PIPE_AREA_ATTRIBUTE = :PipeModelCrossSectionArea
const _PIPE_DIAMETER_ATTRIBUTE = :PipeModelDiameter

_pipe_model_scope(topology::AMAPSimTopology) = topology.scene
_pipe_model_scope(result::GeneratedPlant) = result.topology.scene
_pipe_model_scope(node::Node) = node

function _pipe_model_owner_axis(node)
    current = MultiScaleTreeGraph.parent(node)
    while current !== nothing && symbol(current) != AMAPSIM_MTG_SYMBOLS.axis
        current = MultiScaleTreeGraph.parent(current)
    end
    return current
end

function _pipe_model_axis_internodes(axis)
    internodes = filter(traverse(axis, identity)) do node
        symbol(node) == AMAPSIM_MTG_SYMBOLS.internode || return false
        _pipe_model_owner_axis(node) === axis || return false
        return get(
            MultiScaleTreeGraph.node_attributes(node),
            :RuntimeScaffold,
            false,
        ) !== true
    end
    sort!(internodes; by=node -> begin
        position = _internode_axis_index_value(node)
        position isa Integer ? (0, Int(position), node_id(node)) : (1, 0, node_id(node))
    end)
    return internodes
end

function _pipe_model_axis_positions(axis, internodes)
    positions = Dict{Int,Int}()
    used = Set{Int}()
    for (fallback, internode) in enumerate(internodes)
        value = _internode_axis_index_value(internode)
        position = if value === nothing || ismissing(value)
            fallback
        else
            value isa Integer || throw(ArgumentError(
                "AxisInternodeIndex must be an integer for pipe-model allometry",
            ))
            Int(value)
        end
        position > 0 || throw(DomainError(
            position,
            "AxisInternodeIndex must be positive for pipe-model allometry",
        ))
        position in used && throw(ArgumentError(
            "axis $(node_id(axis)) has duplicate internode position $position",
        ))
        push!(used, position)
        positions[node_id(internode)] = position
    end
    return positions
end

function _pipe_model_bearer(axis)
    attributes = MultiScaleTreeGraph.node_attributes(axis)
    bearer_id = get(attributes, :BearerAxisID, nothing)
    bearer_id === nothing && return nothing
    bearer_id isa Integer || throw(ArgumentError(
        "BearerAxisID must be an integer for pipe-model allometry",
    ))
    bearer_position = get(attributes, :BearerAxisInternodeIndex, nothing)
    bearer_position isa Integer || throw(ArgumentError(
        "BearerAxisInternodeIndex must be an integer for pipe-model allometry",
    ))
    bearer_position > 0 || throw(DomainError(
        bearer_position,
        "BearerAxisInternodeIndex must be positive for pipe-model allometry",
    ))
    return (axis_id=Int(bearer_id), position=Int(bearer_position))
end

function _pipe_model_demand(
    node,
    demand_attribute::Symbol,
    demand_scale::Float64,
)
    value = get(
        MultiScaleTreeGraph.node_attributes(node),
        demand_attribute,
        nothing,
    )
    (value === nothing || ismissing(value)) && return 0.0
    value isa Real && isfinite(value) || throw(ArgumentError(
        "$demand_attribute must be a finite real number",
    ))
    value >= 0 || throw(DomainError(
        value,
        "$demand_attribute cannot be negative",
    ))
    return Float64(value) * demand_scale
end

function _pipe_model_axis_direct_product_demand(
    axis,
    demand_attribute::Symbol,
    demand_scale::Float64,
    include_inactive_demand::Bool,
    traversal_stack,
    direct_internodes,
    direct_leaves,
)
    empty!(traversal_stack)
    empty!(direct_internodes)
    empty!(direct_leaves)
    push!(traversal_stack, axis)
    while !isempty(traversal_stack)
        product = pop!(traversal_stack)
        product_symbol = symbol(product)
        if product !== axis && product_symbol == AMAPSIM_MTG_SYMBOLS.axis
            continue
        end
        if product_symbol == AMAPSIM_MTG_SYMBOLS.internode &&
           _pipe_model_owner_axis(product) === axis &&
           get(
               MultiScaleTreeGraph.node_attributes(product),
               :RuntimeScaffold,
               false,
           ) !== true
            push!(direct_internodes, product)
        elseif product_symbol == AMAPSIM_MTG_SYMBOLS.leaf &&
               _pipe_model_owner_axis(product) === axis
            push!(direct_leaves, product)
        end
        product_children = MultiScaleTreeGraph.children(product)
        @inbounds for index in lastindex(product_children):-1:firstindex(product_children)
            child = product_children[index]
            symbol(child) == AMAPSIM_MTG_SYMBOLS.axis && continue
            push!(traversal_stack, child)
        end
    end

    sort!(direct_internodes; by=node -> begin
        position = _internode_axis_index_value(node)
        position isa Integer ? (0, Int(position), node_id(node)) : (1, 0, node_id(node))
    end)
    demand = sum(direct_internodes; init=0.0) do internode
        (!include_inactive_demand && !organ_is_active(internode)) && return 0.0
        _pipe_model_demand(internode, demand_attribute, demand_scale)
    end
    leaf_demand = 0.0
    for leaf in direct_leaves
        phytomer = MultiScaleTreeGraph.parent(leaf)
        (
            phytomer !== nothing &&
            symbol(phytomer) == AMAPSIM_MTG_SYMBOLS.phytomer
        ) || throw(ArgumentError(
            "direct pipe-model Leaf $(node_id(leaf)) must be a child of a Phytomer",
        ))
        scale(leaf) == AMAPSIM_MTG_SCALES.organ || throw(ArgumentError(
            "direct pipe-model Leaf $(node_id(leaf)) must be at organ scale",
        ))
        if include_inactive_demand || organ_is_active(leaf)
            leaf_demand += _pipe_model_demand(
                leaf,
                demand_attribute,
                demand_scale,
            )
        end
    end
    demand += leaf_demand
    return demand
end

function _pipe_model_axis_direct_product_demand(
    axis,
    demand_attribute::Symbol,
    demand_scale::Float64,
    include_inactive_demand::Bool,
)
    return _pipe_model_axis_direct_product_demand(
        axis,
        demand_attribute,
        demand_scale,
        include_inactive_demand,
        typeof(axis)[],
        typeof(axis)[],
        typeof(axis)[],
    )
end

function _pipe_model_primary_diameter(node)
    attributes = MultiScaleTreeGraph.node_attributes(node)
    stored = get(attributes, _PIPE_PRIMARY_DIAMETER_ATTRIBUTE, nothing)
    diameter = if stored === nothing || ismissing(stored)
        get(attributes, :Width, nothing)
    else
        stored
    end
    diameter isa Real && isfinite(diameter) || throw(ArgumentError(
        "woody internode Width must be finite before applying pipe-model allometry",
    ))
    diameter >= 0 || throw(DomainError(
        diameter,
        "woody internode Width cannot be negative",
    ))
    return Float64(diameter)
end

function _pipe_model_axis_pa(axis)
    value = _axis_initial_physiological_age(axis)
    return isinteger(value) ? Int(value) : nothing
end

"""
    apply_pipe_model!(plant; demand_attribute, woody_physiological_ages,
        demand_scale=1.0, area_coefficient=1.0, demand_exponent=1.0,
        section_law=nothing, include_inactive_demand=true, irreversible=true)

Apply secondary radial growth to realized woody internodes using the distal
conductive demand that they support.

`demand_attribute` names a non-negative organ attribute such as leaf area.
Native `Leaf` products on non-woody developmental axes contribute at the woody
bearer position declared by their owning axis. FPA programs that realize
`Internode` products contribute the demand stored on those products.
`demand_scale` converts its stored unit into the unit expected by the allometry.
For each internode, AMAPSim accumulates demand from organs borne distally on the
same axis and from all descendant axes, then computes

```math
A = A_0 + k D^p,
```

where `A_0` is the cross-sectional area implied by the internode's primary
diameter, `k=area_coefficient`, `D` is supported demand, and
`p=demand_exponent`. The resulting diameter is written to `Width` and
`Thickness`; the original primary diameter and realized demand, area, and
diameter remain explicit MTG attributes. Repeated calls are idempotent. With
`irreversible=true`, a smaller later demand cannot shrink previously realized
wood.

For a different allometry, supply `section_law(pa, primary_area, demand)`.
It receives the initial physiological age of the woody axis, the primary
section and the scaled distal demand. Return the **total** target section
in squared source-width units, at least as large as the primary section.
Return `nothing` to use the power law above for that axis. The irreversible
floor applies to either result.

`woody_physiological_ages` must explicitly identify the PAs that represent
wood. Non-woody axes carrying `demand_attribute` contribute their demand at
their recorded bearer position. The allometric coefficients are deterministic;
if they are stochastic, sample them with AMAPSim's distribution APIs before
calling this function. PlantGeom is not involved in sampling or allometry.

All diameter and area units follow the source `Width` unit. Consequently,
`area_coefficient` must produce squared source-width units from the scaled
demand.
"""
function apply_pipe_model!(
    plant;
    demand_attribute::Symbol,
    woody_physiological_ages,
    demand_scale::Real=1.0,
    area_coefficient::Real=1.0,
    demand_exponent::Real=1.0,
    section_law=nothing,
    include_inactive_demand::Bool=true,
    irreversible::Bool=true,
)
    demand_scale isa Real && isfinite(demand_scale) && demand_scale > 0 ||
        throw(DomainError(demand_scale, "demand_scale must be finite and positive"))
    area_coefficient isa Real && isfinite(area_coefficient) && area_coefficient >= 0 ||
        throw(DomainError(
            area_coefficient,
            "area_coefficient must be finite and non-negative",
        ))
    demand_exponent isa Real && isfinite(demand_exponent) && demand_exponent > 0 ||
        throw(DomainError(
            demand_exponent,
            "demand_exponent must be finite and positive",
        ))
    demand_scale = Float64(demand_scale)
    area_coefficient = Float64(area_coefficient)
    demand_exponent = Float64(demand_exponent)
    woody_pas = Set(Int(pa) for pa in woody_physiological_ages)
    isempty(woody_pas) && throw(ArgumentError(
        "woody_physiological_ages cannot be empty",
    ))

    scope = _pipe_model_scope(plant)
    axes = filter(traverse(scope, identity)) do node
        symbol(node) == AMAPSIM_MTG_SYMBOLS.axis
    end
    axis_by_id = Dict(node_id(axis) => axis for axis in axes)
    woody_axis_ids = Set(
        node_id(axis) for axis in axes if _pipe_model_axis_pa(axis) in woody_pas
    )
    isempty(woody_axis_ids) && throw(ArgumentError(
        "no axis belongs to woody_physiological_ages",
    ))
    internodes_by_axis = Dict{Int,Vector{Node}}()
    positions_by_axis = Dict{Int,Dict{Int,Int}}()
    position_nodes_by_axis = Dict{Int,Dict{Int,Node}}()
    for axis_id in woody_axis_ids
        axis = axis_by_id[axis_id]
        internodes = _pipe_model_axis_internodes(axis)
        positions = _pipe_model_axis_positions(axis, internodes)
        internodes_by_axis[axis_id] = internodes
        positions_by_axis[axis_id] = positions
        position_nodes_by_axis[axis_id] = Dict(
            positions[node_id(internode)] => internode for internode in internodes
        )
    end

    local_demand = Dict{Tuple{Int,Int},Float64}()
    child_axes = Dict{Tuple{Int,Int},Vector{Int}}()
    for axis_id in woody_axis_ids
        axis = axis_by_id[axis_id]
        for internode in internodes_by_axis[axis_id]
            position = positions_by_axis[axis_id][node_id(internode)]
            demand = _pipe_model_demand(
                internode,
                demand_attribute,
                demand_scale,
            )
            iszero(demand) ||
                (local_demand[(axis_id, position)] = demand)
        end
        bearer = _pipe_model_bearer(axis)
        bearer === nothing && continue
        bearer.axis_id in woody_axis_ids || throw(ArgumentError(
            "woody axis $axis_id is borne by non-woody axis $(bearer.axis_id)",
        ))
        haskey(position_nodes_by_axis[bearer.axis_id], bearer.position) ||
            throw(ArgumentError(
                "axis $axis_id refers to missing bearer position $(bearer.position)",
            ))
        push!(get!(child_axes, (bearer.axis_id, bearer.position), Int[]), axis_id)
    end

    product_traversal_stack = typeof(scope)[]
    direct_internodes = typeof(scope)[]
    direct_leaves = typeof(scope)[]
    for axis in axes
        axis_id = node_id(axis)
        axis_id in woody_axis_ids && continue
        (!include_inactive_demand && !organ_is_active(axis)) && continue
        demand = _pipe_model_axis_direct_product_demand(
            axis,
            demand_attribute,
            demand_scale,
            include_inactive_demand,
            product_traversal_stack,
            direct_internodes,
            direct_leaves,
        )
        iszero(demand) && continue
        bearer = _pipe_model_bearer(axis)
        bearer === nothing && throw(ArgumentError(
            "demand-bearing axis $axis_id has no bearer axis",
        ))
        bearer.axis_id in woody_axis_ids || throw(ArgumentError(
            "demand-bearing axis $axis_id is borne by non-woody axis $(bearer.axis_id)",
        ))
        haskey(position_nodes_by_axis[bearer.axis_id], bearer.position) ||
            throw(ArgumentError(
                "demand axis $axis_id refers to missing bearer position $(bearer.position)",
            ))
        key = (bearer.axis_id, bearer.position)
        local_demand[key] = get(local_demand, key, 0.0) + demand
    end

    visiting = Set{Int}()
    solved = Dict{Int,Float64}()
    realized = Dict{Int,NamedTuple}()
    function solve_axis(axis_id::Int)
        haskey(solved, axis_id) && return solved[axis_id]
        axis_id in visiting && throw(ArgumentError(
            "pipe-model bearer relationships contain a cycle at axis $axis_id",
        ))
        push!(visiting, axis_id)
        internodes = internodes_by_axis[axis_id]
        position_nodes = position_nodes_by_axis[axis_id]
        pa = _pipe_model_axis_pa(axis_by_id[axis_id])
        distal_demand = 0.0
        for position in sort!(collect(keys(position_nodes)); rev=true)
            for child_id in get(child_axes, (axis_id, position), Int[])
                distal_demand += solve_axis(child_id)
            end
            distal_demand += get(local_demand, (axis_id, position), 0.0)
            internode = position_nodes[position]
            primary_diameter = _pipe_model_primary_diameter(internode)
            primary_area = pi * primary_diameter^2 / 4
            target = isnothing(section_law) ? nothing :
                     section_law(pa, primary_area, distal_demand)
            computed_area = if isnothing(target)
                primary_area + area_coefficient * distal_demand^demand_exponent
            else
                target isa Real && !(target isa Bool) && isfinite(Float64(target)) &&
                    Float64(target) >= primary_area || throw(DomainError(
                    target, "section_law must return a finite area at least as large as the primary section",
                ))
                Float64(target)
            end
            attributes = MultiScaleTreeGraph.node_attributes(internode)
            previous_area = get(attributes, _PIPE_AREA_ATTRIBUTE, nothing)
            area = if irreversible && previous_area isa Real && isfinite(previous_area)
                max(computed_area, Float64(previous_area))
            else
                computed_area
            end
            diameter = sqrt(4 * area / pi)
            realized[node_id(internode)] = (;
                internode,
                primary_diameter,
                demand=distal_demand,
                area,
                diameter,
            )
        end
        delete!(visiting, axis_id)
        solved[axis_id] = distal_demand
        return distal_demand
    end

    root_axis_ids = sort!(Int[
        axis_id for axis_id in woody_axis_ids
        if _pipe_model_bearer(axis_by_id[axis_id]) === nothing
    ])
    isempty(root_axis_ids) && throw(ArgumentError(
        "pipe-model topology has no root woody axis",
    ))
    solve_axis.(root_axis_ids)
    for axis_id in woody_axis_ids
        haskey(solved, axis_id) || solve_axis(axis_id)
    end

    for result in values(realized)
        attributes = MultiScaleTreeGraph.node_attributes(result.internode)
        attributes[_PIPE_PRIMARY_DIAMETER_ATTRIBUTE] = result.primary_diameter
        attributes[_PIPE_DEMAND_ATTRIBUTE] = result.demand
        attributes[_PIPE_AREA_ATTRIBUTE] = result.area
        attributes[_PIPE_DIAMETER_ATTRIBUTE] = result.diameter
        attributes[:Width] = result.diameter
        attributes[:Thickness] = result.diameter
        attributes[:SecondaryGrowthApplied] = true
    end
    isempty(realized) || PlantGeom.bump_scene_version!(scope)
    return plant
end
