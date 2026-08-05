function _geometry_scope(topology::AMAPSimTopology)
    return topology.scene
end

function _geometry_scope(node::Node)
    return node
end

function _geometry_attribute_copy(node)
    copied = Dict{Symbol,Any}()
    for (name, value) in pairs(MultiScaleTreeGraph.node_attributes(node))
        value === nothing && continue
        name === :geometry && continue
        copied[Symbol(name)] = value
    end
    return copied
end

function _internode_axis_index_value(node)
    for source in (node, parent(node))
        source === nothing && continue
        value = get(
            MultiScaleTreeGraph.node_attributes(source),
            :AxisInternodeIndex,
            nothing,
        )
        value === nothing || return value
    end
    return nothing
end

function _axis_geometry_internodes(axis)
    internodes = filter(traverse(axis, identity)) do node
        symbol(node) == AMAPSIM_MTG_SYMBOLS.internode || return false
        return _ancestor_with_symbol(node, AMAPSIM_MTG_SYMBOLS.axis) === axis
    end
    sort!(internodes; by=node -> begin
        axis_index = _internode_axis_index_value(node)
        (axis_index isa Integer ? Int(axis_index) : 0, node_id(node))
    end)
    missing_indices = count(internodes) do node
        _internode_axis_index_value(node) === nothing
    end
    missing_indices <= 1 || throw(ArgumentError(
        "an axis may have at most one initial internode without AxisInternodeIndex",
    ))
    return internodes
end

function _axis_bearer_id(axis)
    bearer_id = get(
        MultiScaleTreeGraph.node_attributes(axis),
        :BearerAxisID,
        nothing,
    )
    bearer_id === nothing && return nothing
    bearer_id isa Integer || throw(ArgumentError(
        "BearerAxisID must be an integer MTG node identifier",
    ))
    return Int(bearer_id)
end

function _axis_bearer_internode_index(axis)
    bearer_index = get(
        MultiScaleTreeGraph.node_attributes(axis),
        :BearerAxisInternodeIndex,
        nothing,
    )
    bearer_index isa Integer || throw(ArgumentError(
        "a lateral axis must have an integer BearerAxisInternodeIndex",
    ))
    bearer_index > 0 || throw(DomainError(
        bearer_index,
        "BearerAxisInternodeIndex must be positive",
    ))
    return Int(bearer_index)
end

function _axis_internode_index(node, fallback::Int)
    value = _internode_axis_index_value(node)
    value === nothing && return fallback
    value isa Integer || throw(ArgumentError(
        "AxisInternodeIndex must be an integer",
    ))
    value >= 0 || throw(DomainError(value, "AxisInternodeIndex cannot be negative"))
    return Int(value)
end

function _axis_plant_position(axis)
    plant = _ancestor_with_symbol(axis, AMAPSIM_MTG_SYMBOLS.plant)
    attributes = MultiScaleTreeGraph.node_attributes(plant)
    position = ntuple(3) do coordinate
        name = (:X, :Y, :Z)[coordinate]
        value = get(attributes, name, 0.0)
        value isa Real && isfinite(value) || throw(ArgumentError(
            "plant coordinate $name must be a finite real number",
        ))
        Float64(value)
    end
    return position
end

function _geometry_width(node)
    width = get(
        MultiScaleTreeGraph.node_attributes(node),
        :Width,
        nothing,
    )
    width isa Real && isfinite(width) || throw(ArgumentError(
        "internode Width must be a finite real number before geometry reconstruction",
    ))
    width >= 0 || throw(DomainError(width, "internode Width cannot be negative"))
    return Float64(width)
end

function _internode_extrusion_prototype(
    internode_sides::Int,
    cap_ends::Bool,
)
    return PlantGeom.ExtrusionPrototype(
        (parameters, _node) -> PlantGeom.ExtrudedTubeGeometry(
            [(0.0, 0.0, 0.0), (1.0, 0.0, 0.0)];
            n_sides=internode_sides,
            radii=[parameters.base_diameter_ratio, 1.0],
            torsion=false,
            cap_ends,
        );
        defaults=(base_diameter_ratio=1.0,),
        attr_aliases=(base_diameter_ratio=(:BaseDiameterRatio,),),
    )
end

const _HORIZONTAL_SYMPODIAL_WORLD_AXIS = (0.05, 0.05, 0.9)

function _sympodial_orientation!(attributes, rng, policy)
    get(attributes, :SympodialTransition, false) === true || return nothing

    angle = get(attributes, :SympodialAngle, nothing)
    angle isa Real && isfinite(angle) || throw(ArgumentError(
        "a sympodial boundary must have a finite real SympodialAngle",
    ))
    direction_sign = get(attributes, :SympodialDirectionSign, nothing)
    if direction_sign === nothing
        direction_sign = sample_sympodial_direction_sign(rng; policy)
    end
    direction_sign isa Real && isfinite(direction_sign) || throw(ArgumentError(
        "SympodialDirectionSign must be either -1 or 1",
    ))
    direction_sign in (-1, 1) || throw(DomainError(
        direction_sign,
        "SympodialDirectionSign must be either -1 or 1",
    ))

    existing_z = get(attributes, :ZEuler, 0.0)
    existing_z isa Real && isfinite(existing_z) || throw(ArgumentError(
        "internode ZEuler must be a finite real number",
    ))
    attributes[:SympodialDirectionSign] = Int(direction_sign)
    planar = get(attributes, :SympodialPlanar, false)
    planar isa Bool || throw(ArgumentError("SympodialPlanar must be a boolean"))
    initial_angle = get(attributes, :SympodialInitialAngle, nothing)
    if initial_angle !== nothing
        initial_angle isa Real && isfinite(initial_angle) || throw(ArgumentError(
            "SympodialInitialAngle must be a finite real number",
        ))
    end
    horizontal_world_rotation = planar === false &&
                                initial_angle isa Real &&
                                initial_angle < 0
    if horizontal_world_rotation
        attributes[:WorldAxisAngle] = Int(direction_sign) * Float64(angle)
        attributes[:WorldAxisX] = _HORIZONTAL_SYMPODIAL_WORLD_AXIS[1]
        attributes[:WorldAxisY] = _HORIZONTAL_SYMPODIAL_WORLD_AXIS[2]
        attributes[:WorldAxisZ] = _HORIZONTAL_SYMPODIAL_WORLD_AXIS[3]
    else
        attributes[:ZEuler] = Float64(existing_z) + Int(direction_sign) * Float64(angle)
    end
    return nothing
end

function _build_geometry_view(
    scope,
    internode_sides::Int,
    cap_ends::Bool,
    rng::AbstractRNG,
    policy::AbstractSamplingPolicy,
)
    view = Node(
        NodeMTG(:/, :AMAPSimGeometry, 1, 0),
        (Schema="AMAPSim.jl geometry view",),
    )
    axes = filter(traverse(scope, identity)) do node
        symbol(node) == AMAPSIM_MTG_SYMBOLS.axis
    end
    sort!(axes; by=node_id)

    pending = copy(axes)
    processed_axes = Set{Int}()
    view_by_bearer_position = Dict{Tuple{Int,Int},Node}()
    source_by_view = IdDict{Node,Node}()

    while !isempty(pending)
        progressed = false
        for axis in copy(pending)
            axis_id = node_id(axis)
            bearer_id = _axis_bearer_id(axis)
            bearer_id === nothing || bearer_id in processed_axes || continue

            source_internodes = _axis_geometry_internodes(axis)
            previous_view = nothing
            previous_width = nothing
            for (position, source_internode) in enumerate(source_internodes)
                attributes = _geometry_attribute_copy(source_internode)
                _sympodial_orientation!(
                    attributes,
                    rng,
                    policy,
                )
                current_width = _geometry_width(source_internode)
                base_width = isnothing(previous_width) ? current_width : previous_width
                base_ratio = iszero(current_width) ? 1.0 : base_width / current_width
                isfinite(base_ratio) || throw(ArgumentError(
                    "computed internode base-diameter ratio must be finite",
                ))
                attributes[:BaseDiameterRatio] = base_ratio
                attributes[:GeometryPrototype] = :Internode
                attributes[:SourceNodeID] = node_id(source_internode)

                first_on_axis = isnothing(previous_view)
                view_parent, view_link = if !first_on_axis
                    (previous_view, :<)
                elseif bearer_id === nothing
                    x, y, z = _axis_plant_position(axis)
                    attributes[:XX] = x
                    attributes[:YY] = y
                    attributes[:ZZ] = z
                    attributes[:OrientationReset] = true
                    (view, :/)
                else
                    bearer_index = _axis_bearer_internode_index(axis)
                    bearer_key = (bearer_id, bearer_index)
                    haskey(view_by_bearer_position, bearer_key) || throw(ArgumentError(
                        "bearer internode $(bearer_key) is absent from the geometry view",
                    ))
                    phyllotaxy = get(attributes, :Phyllotaxy, nothing)
                    if phyllotaxy isa Real
                        isfinite(phyllotaxy) || throw(ArgumentError(
                            "internode Phyllotaxy must be finite",
                        ))
                        attributes[:XInsertionAngle] = Float64(phyllotaxy)
                    end
                    attributes[:InsertionMode] = "CENTER"
                    (view_by_bearer_position[bearer_key], :+)
                end

                if !first_on_axis
                    for name in (
                        :Phyllotaxy,
                        :XInsertionAngle,
                        :YInsertionAngle,
                        :ZInsertionAngle,
                        :InsertionMode,
                    )
                        pop!(attributes, name, nothing)
                    end
                end

                axis_index = _axis_internode_index(source_internode, position - 1)
                view_internode = Node(
                    view_parent,
                    NodeMTG(view_link, AMAPSIM_MTG_SYMBOLS.internode, axis_index, 1),
                    attributes,
                )
                source_by_view[view_internode] = source_internode
                axis_key = (axis_id, axis_index)
                haskey(view_by_bearer_position, axis_key) && throw(ArgumentError(
                    "axis $(axis_id) has duplicate internode index $(axis_index)",
                ))
                view_by_bearer_position[axis_key] = view_internode
                previous_view = view_internode
                previous_width = current_width
            end

            push!(processed_axes, axis_id)
            filter!(candidate -> candidate !== axis, pending)
            progressed = true
        end
        progressed || throw(ArgumentError(
            "axis bearer relationships are cyclic or refer outside the geometry scope",
        ))
    end

    prototype = _internode_extrusion_prototype(internode_sides, cap_ends)
    PlantGeom.rebuild_geometry!(
        view,
        Dict(:Internode => prototype);
        convention=PlantGeom.default_amap_geometry_convention(angle_unit=:rad),
        verticil_mode=:none,
        amap_options=PlantGeom.AmapReconstructionOptions(
            verticil_mode=:none,
            world_axis_angle_unit=:rad,
            allometry_enabled=false,
            auto_compute_branching_order=false,
        ),
        warn_missing=false,
        root_align=true,
        bump_scene=false,
    )
    return view, source_by_view
end

"""
    build_geometry!(plant; internode_sides=8, cap_ends=false,
                    rng=Xoshiro(0), policy=StandardSampling())

Build PlantGeom geometry for every realized AMAPSim internode below `plant`.
The simulation's multiscale botanical hierarchy is left unchanged. AMAPSim
creates a temporary organ-only MTG view, delegates placement and procedural
tube construction to PlantGeom, then copies the resulting geometry objects
back to the corresponding source internodes.

The current validated slice applies length, top and basal diameter, branch
insertion angle, phyllotaxy, and sympodial deviation in radians. Negative
transition probabilities keep successive deviations in the inherited plane;
positive probabilities use the current local transverse frame and therefore
compose spatially with insertion and later orientation transforms. Pass a
dedicated `rng` to control the equiprobable sympodial direction signs; sampled
signs are persisted as `SympodialDirectionSign` and reused on reconstruction.
For nonplanar transitions whose initial sympodial angle is negative, the
source's fixed near-vertical world-axis rotation is applied through
PlantGeom's generic world-axis-angle reconstruction stage. Bending and the
remaining legacy insertion modes are retained as attributes but are not yet
applied.
"""
function build_geometry!(
    plant::Union{AMAPSimTopology,Node};
    internode_sides::Integer=8,
    cap_ends::Bool=false,
    rng::AbstractRNG=Xoshiro(0),
    policy::AbstractSamplingPolicy=StandardSampling(),
)
    internode_sides >= 3 || throw(DomainError(
        internode_sides,
        "internode_sides must be at least three",
    ))
    internode_sides <= typemax(Int) || throw(ArgumentError(
        "internode_sides does not fit in Int",
    ))
    scope = _geometry_scope(plant)
    _, source_by_view = _build_geometry_view(
        scope,
        Int(internode_sides),
        cap_ends,
        rng,
        policy,
    )
    for (view_internode, source_internode) in source_by_view
        geometry = get(
            MultiScaleTreeGraph.node_attributes(view_internode),
            :geometry,
            nothing,
        )
        isnothing(geometry) && throw(ArgumentError(
            "PlantGeom did not reconstruct internode $(node_id(source_internode))",
        ))
        source_internode[:geometry] = geometry
        source_internode[:BaseDiameterRatio] = view_internode[:BaseDiameterRatio]
        direction_sign = get(
            MultiScaleTreeGraph.node_attributes(view_internode),
            :SympodialDirectionSign,
            nothing,
        )
        if !isnothing(direction_sign)
            source_internode[:SympodialDirectionSign] = direction_sign
        end
    end
    !isempty(source_by_view) && PlantGeom.bump_scene_version!(scope)
    return plant
end
