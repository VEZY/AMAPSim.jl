# Coffee botanical traits, lifecycle projection, and geometry construction.
function _coffee_leaf_program_axes(result)
    profile = _coffee_leaf_profile(result)
    profile.organ_symbol in (:Internode, :Leaf) || throw(ArgumentError(
        "coffee leaf profile must emit Internode compatibility products or " *
        "native Leaves; got $(repr(profile.organ_symbol))",
    ))
    axes = filter(_axes(result)) do axis
        get(
            _attributes(axis),
            :LateralProductionIndex,
            nothing,
        ) == COFFEE_LEAF_PRODUCTION_INDEX
    end
    for axis in axes
        slot = _coffee_integral(
            get(_attributes(axis), :WhorlSlot, nothing),
            "coffee leaf-program WhorlSlot",
        )
        slot in (1, 2) || throw(DomainError(
            slot,
            "coffee leaf-program WhorlSlot must be one or two",
        ))
        _coffee_integral(
            get(_attributes(axis), :WhorlSize, nothing),
            "coffee leaf-program WhorlSize",
        ) == 2 || throw(ArgumentError(
            "coffee leaf program requires opposite pairs with WhorlSize=2",
        ))
    end
    sort!(axes; by=MultiScaleTreeGraph.node_id)
    return axes
end

function _coffee_axis_direct_leaf_product(axis, traversal_stack)
    empty!(traversal_stack)
    push!(traversal_stack, axis)
    product = nothing
    while !isempty(traversal_stack)
        node = pop!(traversal_stack)
        if node !== axis && MultiScaleTreeGraph.symbol(node) == :Axis
            continue
        end
        if MultiScaleTreeGraph.symbol(node) == :Phytomer &&
           _owning_axis(node) === axis
            for child in MultiScaleTreeGraph.children(node)
                child_symbol = MultiScaleTreeGraph.symbol(child)
                child_symbol in (:Bud, :Axis) && continue
                product === nothing || throw(ArgumentError(
                    "coffee leaf-program Axis " *
                    "$(MultiScaleTreeGraph.node_id(axis)) realized more than " *
                    "one direct botanical product",
                ))
                product = child
            end
        end
        node_children = MultiScaleTreeGraph.children(node)
        @inbounds for index in lastindex(node_children):-1:firstindex(node_children)
            child = node_children[index]
            child_symbol = MultiScaleTreeGraph.symbol(child)
            child_symbol == :Axis && continue
            push!(traversal_stack, child)
        end
    end
    product === nothing && return nothing
    return _validate_coffee_leaf_program_product(axis, product)
end

function _coffee_axis_direct_leaf_product(axis)
    return _coffee_axis_direct_leaf_product(axis, typeof(axis)[])
end

function _coffee_axis_direct_leaf_products(axis)
    product = _coffee_axis_direct_leaf_product(axis)
    products = typeof(axis)[]
    product === nothing || push!(products, product)
    return products
end

function _validate_coffee_leaf_program_product(axis, product)
    product_symbol = MultiScaleTreeGraph.symbol(product)
    product_symbol === :Leaf || throw(ArgumentError(
        "coffee leaf-program Axis $(MultiScaleTreeGraph.node_id(axis)) " *
        "must realize :Leaf, not $(repr(product_symbol))",
    ))
    MultiScaleTreeGraph.scale(product) == AMAPSim.AMAPSIM_MTG_SCALES.organ ||
        throw(ArgumentError(
            "coffee leaf-program product must use the organ MTG scale",
        ))
    MultiScaleTreeGraph.link(product) == :/ || throw(ArgumentError(
        "coffee leaf-program product must use the / link from its Phytomer",
    ))
    MultiScaleTreeGraph.index(product) == 1 || throw(ArgumentError(
        "coffee leaf-program product MTG index must equal one",
    ))
    _coffee_integral(
        get(_attributes(product), :OrganIndex, nothing),
        "coffee leaf-program product OrganIndex",
    ) == 1 || throw(ArgumentError(
        "coffee leaf-program product OrganIndex must equal one",
    ))
    return product
end

function _coffee_leaf_program_view(result)
    profile = _coffee_leaf_profile(result)
    profile.organ_symbol === :Leaf || throw(ArgumentError(
        "coffee leaf consumers require profile $COFFEE_LEAF_PRODUCTION_INDEX " *
        "to emit :Leaf directly; got $(repr(profile.organ_symbol))",
    ))
    leaf_program_axes = _coffee_leaf_program_axes(result)
    node_type = typeof(result.topology.scene)
    realized_type = NamedTuple{
        (:axis, :leaf),
        Tuple{node_type,node_type},
    }
    realized = realized_type[]
    leaves = node_type[]
    traversal_stack = node_type[]
    for axis in leaf_program_axes
        leaf = _coffee_axis_direct_leaf_product(axis, traversal_stack)
        leaf === nothing && continue
        push!(realized, (; axis, leaf))
        push!(leaves, leaf)
    end
    sort!(realized; by=pair -> MultiScaleTreeGraph.node_id(pair.axis))
    sort!(leaves; by=MultiScaleTreeGraph.node_id)
    return (; axes=leaf_program_axes, realized, leaves)
end

function _coffee_leaf_variability_view(result)
    _coffee_leaf_profile(result).organ_symbol === :Leaf &&
        return _coffee_leaf_program_view(result)
    axes = _coffee_leaf_program_axes(result)
    node_type = typeof(result.topology.scene)
    realized_type = NamedTuple{
        (:axis, :leaf),
        Tuple{node_type,node_type},
    }
    return (;
        axes,
        realized=realized_type[],
        leaves=node_type[],
    )
end

function _coffee_leaves(result; active_only::Bool=false)
    leaves = _coffee_leaf_program_view(result).leaves
    active_only && filter!(AMAPSim.organ_is_active, leaves)
    return leaves
end

function _coffee_integral(value, context::AbstractString)
    value isa Real && !(value isa Bool) || throw(ArgumentError(
        "$context must be a real integer value",
    ))
    isfinite(value) || throw(ArgumentError("$context must be finite"))
    isinteger(value) || throw(ArgumentError("$context must be integer-valued"))
    typemin(Int) <= value <= typemax(Int) || throw(ArgumentError(
        "$context does not fit in Int",
    ))
    return Int(value)
end

function _coffee_finite_real(value, context::AbstractString)
    value isa Real && !(value isa Bool) || throw(ArgumentError(
        "$context must be real",
    ))
    isfinite(value) || throw(ArgumentError("$context must be finite"))
    return Float64(value)
end

function _coffee_leaf_lifecycle_state(target, horizon::Real)
    attributes = _attributes(target)
    birth_time = _coffee_finite_real(
        get(attributes, :BirthTime, nothing),
        "coffee leaf BirthTime",
    )
    lifespan = _coffee_finite_real(
        get(attributes, :Lifespan, nothing),
        "coffee leaf Lifespan",
    )
    lifespan >= 0 || throw(DomainError(
        lifespan,
        "coffee leaf Lifespan cannot be negative",
    ))
    time = _coffee_finite_real(horizon, "coffee leaf horizon")
    age = time - birth_time
    return age < 0 ? :not_emerged : age < lifespan ? :active : :abscised
end

function _coffee_leaf_status(result, leaf)
    status = PlantSimEngine.model_status(result.model, leaf)
    status isa PlantSimEngine.Status || throw(ArgumentError(
        "coffee Leaf must have a PlantSimEngine Status registered by its model",
    ))
    return status
end

function _validate_coffee_leaf_dimension_inputs(result, leaf)
    attributes = _attributes(leaf)
    status = _coffee_leaf_status(result, leaf)
    _coffee_finite_real(
        get(attributes, :BirthTime, nothing),
        "coffee leaf BirthTime",
    )
    _coffee_finite_real(
        get(attributes, :MatureLengthScale, nothing),
        "coffee leaf MatureLengthScale",
    )
    _coffee_finite_real(
        get(attributes, :MatureWidthScale, nothing),
        "coffee leaf MatureWidthScale",
    )
    _coffee_finite_real(
        get(attributes, :LeafCurvatureScale, nothing),
        "coffee leaf LeafCurvatureScale",
    )
    _coffee_finite_real(
        get(attributes, :LeafPitchOffset, nothing),
        "coffee leaf LeafPitchOffset",
    )
    _coffee_finite_real(
        get(attributes, :LeafRollOffset, nothing),
        "coffee leaf LeafRollOffset",
    )
    return status
end

@inline function _set_coffee_leaf_derived_field!(
    attributes,
    ::Val{name},
    value::Float64,
) where {name}
    isequal(get(attributes, name, nothing), value) && return false
    attributes[name] = value
    return true
end

@inline function _sync_existing_coffee_status_field!(
    status::S,
    ::Val{name},
    value::Float64,
) where {S<:PlantSimEngine.Status,name}
    hasproperty(status, name) || return false
    current = getproperty(status, name)
    # A ColumnarAttrs bucket can expose a column created by an older Leaf when a
    # later developmental event is registered. PlantSimEngine then correctly
    # captures that row's `nothing` as `Ref{Nothing}`; it cannot be extended to
    # the eventual post-simulation trait type. The MTG remains authoritative for
    # such late traits, while concrete event-time Status fields stay synchronized.
    (current === nothing || ismissing(current)) && return false
    value isa typeof(current) || return false
    isequal(current, value) && return false
    setproperty!(status, name, value)
    return true
end

function _primary_branch_axes(result)
    return filter(_axes(result)) do axis
        get(_attributes(axis), :LateralProductionIndex, nothing) == 1
    end
end

function _secondary_branch_axes(result)
    return filter(_axes(result)) do axis
        get(_attributes(axis), :LateralProductionIndex, nothing) == 2
    end
end

function _axis_apical_bud(axis)
    buds = filter(MultiScaleTreeGraph.traverse(axis, identity)) do node
        MultiScaleTreeGraph.symbol(node) == :Bud || return false
        return _owning_axis(node) === axis
    end
    length(buds) == 1 || error("Expected exactly one apical bud on each coffee axis.")
    return only(buds)
end

function _axis_apical_bud_state(result, axis)
    plant_status = PlantSimEngine.model_status(result.model, result.topology.plant)
    bud_id = UInt64(MultiScaleTreeGraph.node_id(_axis_apical_bud(axis)))
    haskey(plant_status.bud_states, bud_id) ||
        error("Coffee axis apical bud has no AMAPSim developmental state.")
    return plant_status.bud_states[bud_id]
end

function _group_axes_by_bearer(axes)
    groups = Dict{Int,Vector{Any}}()
    for axis in axes
        bearer = Int(get(_attributes(axis), :BearerInternodeID, 0))
        push!(get!(groups, bearer, Any[]), axis)
    end
    return groups
end

function _coffee_leaf_trait_names(leaf_rules)
    trait_names = Symbol[]
    for rule in leaf_rules
        hasproperty(rule, :attribute) || throw(ArgumentError(
            "coffee leaf trait rules must declare one attribute",
        ))
        name = getproperty(rule, :attribute)
        name isa Symbol || throw(ArgumentError(
            "coffee leaf trait attributes must be Symbols",
        ))
        push!(trait_names, name)
    end
    allunique(trait_names) || throw(ArgumentError(
        "coffee leaf trait rules must target distinct attributes",
    ))
    return trait_names
end

function _project_coffee_leaf_traits!(result, trait_names, leaf_program_view)
    _coffee_leaf_profile(result).organ_symbol === :Leaf || return false

    # Validate the complete projection before the first Leaf mutation. Trait
    # sampling already happened on the program Axes so the pending axes keep
    # their deterministic RNG positions, but a malformed realized value cannot
    # leave only a prefix of Leaves updated or the scene version stale.
    for pair in leaf_program_view.realized
        axis_attributes = _attributes(pair.axis)
        for name in trait_names
            value = get(axis_attributes, name, nothing)
            (value === nothing || ismissing(value)) && throw(ArgumentError(
                "coffee leaf-program Axis " *
                "$(MultiScaleTreeGraph.node_id(pair.axis)) has no realized " *
                "$name trait",
            ))
        end
    end

    changed = false
    for pair in leaf_program_view.realized
        axis = pair.axis
        leaf = pair.leaf
        axis_attributes = _attributes(axis)
        leaf_attributes = _attributes(leaf)
        for name in trait_names
            value = axis_attributes[name]
            if !isequal(get(leaf_attributes, name, nothing), value)
                leaf_attributes[name] = value
                changed = true
            end
        end
    end
    changed && PlantGeom.bump_scene_version!(result.topology.scene)
    return changed
end

function _realize_coffee_variability!(
    result,
    leaf_rules,
    leaf_program_view;
    primary_pair_rules=COFFEE_PRIMARY_PAIR_DISTRIBUTIONS,
    axis_posture_rules=COFFEE_AXIS_POSTURE_DISTRIBUTIONS,
)
    leaf_program_axes = leaf_program_view.axes
    trait_names = _coffee_leaf_trait_names(leaf_rules)
    # Model identity is independent of sampling. Validate every realized Leaf
    # before mutating the program Axes so a foreign MTG node fails atomically.
    foreach(
        pair -> _coffee_leaf_status(result, pair.leaf),
        leaf_program_view.realized,
    )
    AMAPSim.realize_attributes!(
        leaf_program_axes,
        leaf_rules;
        seed=result.seed,
        stream=:coffee_leaf_traits,
        overwrite=true,
    )
    _project_coffee_leaf_traits!(result, trait_names, leaf_program_view)
    primary_groups = _group_axes_by_bearer(_primary_branch_axes(result))
    paired_axes = sort(
        reduce(
            vcat,
            filter(group -> length(group) == 2, collect(values(primary_groups)));
            init=Any[],
        );
        by=MultiScaleTreeGraph.node_id,
    )
    AMAPSim.realize_grouped_attributes!(
        paired_axes,
        primary_pair_rules;
        seed=result.seed,
        stream=:coffee_primary_pairs,
        overwrite=true,
    )
    structural_laterals = sort(
        vcat(_primary_branch_axes(result), _secondary_branch_axes(result));
        by=MultiScaleTreeGraph.node_id,
    )
    AMAPSim.realize_attributes!(
        structural_laterals,
        axis_posture_rules;
        seed=result.seed,
        stream=:coffee_axis_posture,
        overwrite=true,
    )
    for axis in structural_laterals
        insertion = Float64(axis[:PostureInsertionAngle])
        0.0 <= insertion <= π || throw(DomainError(
            insertion,
            "coffee posture insertion angles must lie between zero and pi radians",
        ))
        upturn = Float64(axis[:TropicUpturnAngle])
        0.0 <= upturn <= π || throw(DomainError(
            upturn,
            "coffee tropic upturn angles must lie between zero and pi radians",
        ))
        axis[:YInsertionAngle] = insertion
        internodes = _axis_internodes(axis)
        isempty(internodes) || (first(internodes)[:YInsertionAngle] = insertion)
    end
    for axis in paired_axes
        for internode in Iterators.take(_axis_internodes(axis), 1)
            for attribute in (
                :PairOppositionResidual,
                :PairCentrePhyllotaxy,
                :Phyllotaxy,
            )
                internode[attribute] = axis[attribute]
            end
        end
    end
    return result
end

function realize_coffee_variability!(
    result,
    leaf_rules=COFFEE_LEAF_TRAIT_DISTRIBUTIONS;
    primary_pair_rules=COFFEE_PRIMARY_PAIR_DISTRIBUTIONS,
    axis_posture_rules=COFFEE_AXIS_POSTURE_DISTRIBUTIONS,
)
    return _realize_coffee_variability!(
        result,
        leaf_rules,
        _coffee_leaf_variability_view(result);
        primary_pair_rules,
        axis_posture_rules,
    )
end

function apply_coffee_tropic_upturn!(result)
    axes = vcat(_primary_branch_axes(result), _secondary_branch_axes(result))
    for axis in axes
        internodes = _axis_internodes(axis)
        isempty(internodes) && continue
        total_upturn = Float64(axis[:TropicUpturnAngle])
        increment = if length(internodes) == 1
            0.0
        else
            total_upturn / (length(internodes) - 1)
        end
        for (position, internode) in enumerate(internodes)
            realized = position == 1 ? 0.0 : increment
            internode[:TropicUpturnAngle] = total_upturn
            internode[:TropicUpturnIncrement] = realized
            internode[:GravityBendingAngle] = realized
        end
    end
    return result
end

function _update_coffee_leaf_states!(result, horizon::Real, leaves)
    foreach(leaf -> _coffee_leaf_status(result, leaf), leaves)
    previous_states = [
        get(_attributes(leaf), :OrganState, nothing) for leaf in leaves
    ]
    AMAPSim.update_organ_states!(leaves, horizon)
    any(
        !isequal(previous, leaf[:OrganState]) for
        (previous, leaf) in zip(previous_states, leaves)
    ) && PlantGeom.bump_scene_version!(result.topology.scene)
    return result
end

function update_coffee_leaf_states!(result, horizon::Real)
    return _update_coffee_leaf_states!(
        result,
        horizon,
        _coffee_leaf_program_view(result).leaves,
    )
end

function _apply_leaf_dimensions!(result, horizon::Real, leaves)
    time = _coffee_finite_real(horizon, "coffee leaf horizon")
    statuses = map(
        leaf -> _validate_coffee_leaf_dimension_inputs(result, leaf),
        leaves,
    )

    mtg_changed = false
    for (leaf, status) in zip(leaves, statuses)
        attributes = _attributes(leaf)
        birth_time = Float64(get(attributes, :BirthTime, nothing))
        mature_length_scale = Float64(get(
            attributes,
            :MatureLengthScale,
            nothing,
        ))
        mature_width_scale = Float64(get(
            attributes,
            :MatureWidthScale,
            nothing,
        ))
        curvature_scale = Float64(get(
            attributes,
            :LeafCurvatureScale,
            nothing,
        ))
        maturity = clamp(
            (time - birth_time) / LEAF_EXPANSION_HORIZON,
            0.35,
            1.0,
        )
        blade_length =
            COFFEE_LEAF_BLADE_LENGTH_CM * maturity * mature_length_scale
        estimated_area_cm2 = rubi_leaf_area_cm2(blade_length)
        petiole_length =
            (COFFEE_LEAF_TOTAL_LENGTH_CM - COFFEE_LEAF_BLADE_LENGTH_CM) *
            maturity * mature_length_scale
        length = COFFEE_LEAF_TOTAL_LENGTH_CM * maturity * mature_length_scale
        width = COFFEE_LEAF_WIDTH_CM *
                (0.55 + 0.45 * maturity) * mature_width_scale
        thickness = COFFEE_LEAF_CURVATURE_DEPTH_CM * curvature_scale

        mtg_changed |= _set_coffee_leaf_derived_field!(
            attributes,
            Val(:MaturityScale),
            maturity,
        )
        mtg_changed |= _set_coffee_leaf_derived_field!(
            attributes,
            Val(:LeafBladeLength),
            blade_length,
        )
        mtg_changed |= _set_coffee_leaf_derived_field!(
            attributes,
            Val(:EstimatedLeafAreaCm2),
            estimated_area_cm2,
        )
        mtg_changed |= _set_coffee_leaf_derived_field!(
            attributes,
            Val(:PetioleLength),
            petiole_length,
        )
        mtg_changed |= _set_coffee_leaf_derived_field!(
            attributes,
            Val(:Length),
            length,
        )
        mtg_changed |= _set_coffee_leaf_derived_field!(
            attributes,
            Val(:Width),
            width,
        )
        mtg_changed |= _set_coffee_leaf_derived_field!(
            attributes,
            Val(:Thickness),
            thickness,
        )

        _sync_existing_coffee_status_field!(
            status,
            Val(:Length),
            length,
        )
        _sync_existing_coffee_status_field!(
            status,
            Val(:Width),
            width,
        )
        _sync_existing_coffee_status_field!(
            status,
            Val(:Thickness),
            thickness,
        )
    end
    mtg_changed && PlantGeom.bump_scene_version!(result.topology.scene)
    return result
end


function apply_leaf_dimensions!(result, horizon::Real)
    return _apply_leaf_dimensions!(
        result,
        horizon,
        _coffee_leaf_program_view(result).leaves,
    )
end

function apply_coffee_secondary_growth!(result)
    AMAPSim.apply_pipe_model!(
        result;
        demand_attribute=COFFEE_PIPE_MODEL.demand_attribute,
        woody_physiological_ages=COFFEE_PIPE_MODEL.woody_physiological_ages,
        demand_scale=COFFEE_PIPE_MODEL.demand_scale,
        area_coefficient=COFFEE_PIPE_MODEL.area_coefficient,
        demand_exponent=COFFEE_PIPE_MODEL.demand_exponent,
        include_inactive_demand=true,
        irreversible=true,
    )
    return result
end

function finalize_coffee!(
    result,
    horizon::Real;
    leaf_trait_distributions=COFFEE_LEAF_TRAIT_DISTRIBUTIONS,
    primary_pair_distributions=COFFEE_PRIMARY_PAIR_DISTRIBUTIONS,
    axis_posture_distributions=COFFEE_AXIS_POSTURE_DISTRIBUTIONS,
)
    leaf_program_view = _coffee_leaf_program_view(result)
    _realize_coffee_variability!(
        result,
        leaf_trait_distributions,
        leaf_program_view;
        primary_pair_rules=primary_pair_distributions,
        axis_posture_rules=axis_posture_distributions,
    )
    _apply_leaf_dimensions!(result, horizon, leaf_program_view.leaves)
    _update_coffee_leaf_states!(result, horizon, leaf_program_view.leaves)
    apply_coffee_secondary_growth!(result)
    return result
end

function orient_leaf_laminae!(result)
    world_up = [0.0, 0.0, 1.0]
    for leaf in _coffee_leaves(result; active_only=true)
        geometry = leaf[:geometry]
        geometry isa PlantGeom.Geometry ||
            error("Leaf dorsiventral orientation requires reference-mesh geometry.")
        transformation = geometry.transformation
        matrix = PlantGeom.get_transformation_matrix(
            transformation;
            coordinate_scale=1.0,
        )
        linear = matrix[1:3, 1:3]
        scales = [norm(linear[:, index]) for index in 1:3]
        all(>(0.0), scales) || error("Leaf transformation scales must be positive.")

        midrib = linear[:, 1] / scales[1]
        normal = world_up - dot(world_up, midrib) * midrib
        if norm(normal) <= 1.0e-10
            normal = linear[:, 3] / scales[3]
        else
            normal /= norm(normal)
        end
        secondary = cross(normal, midrib)
        secondary /= norm(secondary)
        normal = cross(midrib, secondary)
        normal /= norm(normal)

        pitch = Float64(leaf[:LeafPitchOffset])
        pitched_midrib =
            cos(pitch) * midrib + sin(pitch) * cross(secondary, midrib)
        pitched_normal =
            cos(pitch) * normal + sin(pitch) * cross(secondary, normal)
        midrib = pitched_midrib / norm(pitched_midrib)
        normal = pitched_normal / norm(pitched_normal)

        roll = Float64(leaf[:LeafRollOffset])
        normal = cos(roll) * normal + sin(roll) * cross(midrib, normal)
        normal /= norm(normal)
        secondary = cross(normal, midrib)
        secondary /= norm(secondary)
        normal = cross(midrib, secondary)
        normal /= norm(normal)
        normal[3] < 0 && (secondary .*= -1; normal .*= -1)

        oriented_linear = hcat(
            midrib * scales[1],
            secondary * scales[2],
            normal * scales[3],
        )
        oriented_transformation = PlantGeom.AffineMap(
            oriented_linear,
            matrix[1:3, 4],
        )
        leaf[:geometry] = PlantGeom.Geometry(
            ref_mesh=geometry.ref_mesh,
            transformation=oriented_transformation,
            dUp=geometry.dUp,
            dDwn=geometry.dDwn,
        )
        leaf[:DorsiventralRollApplied] = true
    end
    return result
end

function reconstruct_coffee_geometry!(result; parameters=result.parameters, seed=result.seed)
    build_geometry!(
        result;
        parameters,
        rng=AMAPSim.stochastic_stream(seed, :coffee_geometry),
        internode_sides=8,
        cap_ends=true,
        organ_prototypes=Dict(:Leaf => coffee_leaf_prototype()),
    )
    apply_coffee_tropic_upturn!(result)
    build_geometry!(
        result;
        parameters=nothing,
        rng=AMAPSim.stochastic_stream(seed, :coffee_geometry),
        internode_sides=8,
        cap_ends=true,
        organ_prototypes=Dict(:Leaf => coffee_leaf_prototype()),
    )
    orient_leaf_laminae!(result)
    return result
end

function grow_coffee(
    horizon::Real=FINAL_HORIZON;
    seed::Integer=CANONICAL_SEED,
    parameters=coffee_parameters(),
    reconstruct_geometry::Bool=true,
    leaf_trait_distributions=COFFEE_LEAF_TRAIT_DISTRIBUTIONS,
    primary_pair_distributions=COFFEE_PRIMARY_PAIR_DISTRIBUTIONS,
    axis_posture_distributions=COFFEE_AXIS_POSTURE_DISTRIBUTIONS,
    outputs=:none,
)
    result = generate_plant(parameters; stage=horizon, seed, outputs)
    finalize_coffee!(
        result,
        horizon;
        leaf_trait_distributions,
        primary_pair_distributions,
        axis_posture_distributions,
    )
    if reconstruct_geometry
        reconstruct_coffee_geometry!(result; parameters, seed)
    end
    return (; horizon=Float64(horizon), seed=Int(seed), parameters, result)
end
