function _validated_physiological_age(value, context::AbstractString)
    value isa Real && !(value isa Bool) || throw(ArgumentError(
        "$context must be a real number",
    ))
    isfinite(value) || throw(ArgumentError("$context must be finite"))
    value >= 1 || throw(DomainError(
        value,
        "$context must be at least one",
    ))
    return value
end

function _resolved_initial_physiological_age(
    category::Union{Nothing,AxisCategory},
    physiological_age,
    fallback,
)
    age = if physiological_age === nothing
        category === nothing ? fallback : category.initial_physiological_age
    else
        physiological_age
    end
    age = _validated_physiological_age(age, "axis initial physiological age")
    if category !== nothing && age != category.initial_physiological_age
        throw(ArgumentError(
            "axis category $(repr(category.id)) requires initial physiological " *
            "age $(category.initial_physiological_age), got $(repr(age))",
        ))
    end
    return age
end

function _axis_meristem_initialization_attributes(
    physiological_age;
    category::Union{Nothing,AxisCategory}=nothing,
)
    age = _validated_physiological_age(
        physiological_age,
        "axis and apical-meristem initial physiological age",
    )
    if category !== nothing && age != category.initial_physiological_age
        throw(ArgumentError(
            "axis category $(repr(category.id)) requires initial physiological " *
            "age $(category.initial_physiological_age), got $(repr(age))",
        ))
    end
    axis = (InitialPhysiologicalAge=age,)
    if category !== nothing
        axis = merge((AxisCategory=category.id,), axis)
    end
    meristem = (CurrentPhysiologicalAge=age,)
    return (; axis, meristem)
end

function _read_explicit_or_legacy_age(
    attributes,
    explicit_name::Symbol,
    context::AbstractString;
    allow_legacy::Bool=true,
)
    explicit = get(attributes, explicit_name, nothing)
    legacy = get(attributes, :PhysiologicalAge, nothing)
    if explicit !== nothing && !ismissing(explicit)
        explicit = _validated_physiological_age(explicit, "$context $explicit_name")
        if legacy !== nothing && !ismissing(legacy)
            allow_legacy || throw(ArgumentError(
                "$context cannot retain legacy PhysiologicalAge when $explicit_name is required",
            ))
            legacy = _validated_physiological_age(
                legacy,
                "$context legacy PhysiologicalAge",
            )
            explicit == legacy || throw(ArgumentError(
                "$context has inconsistent $explicit_name=$(repr(explicit)) " *
                "and legacy PhysiologicalAge=$(repr(legacy))",
            ))
        end
        return explicit
    end
    allow_legacy || throw(ArgumentError(
        "$context is missing required $explicit_name",
    ))
    (legacy === nothing || ismissing(legacy)) && throw(ArgumentError(
        "$context is missing both $explicit_name and legacy PhysiologicalAge",
    ))
    return _validated_physiological_age(
        legacy,
        "$context legacy PhysiologicalAge",
    )
end

function _axis_initial_physiological_age(axis; allow_legacy::Bool=true)
    return _read_explicit_or_legacy_age(
        MultiScaleTreeGraph.node_attributes(axis),
        :InitialPhysiologicalAge,
        "axis node $(node_id(axis))";
        allow_legacy,
    )
end

function _meristem_current_physiological_age(meristem; allow_legacy::Bool=true)
    return _read_explicit_or_legacy_age(
        MultiScaleTreeGraph.node_attributes(meristem),
        :CurrentPhysiologicalAge,
        "apical-meristem node $(node_id(meristem))";
        allow_legacy,
    )
end

function _axis_category_identifier(axis)
    value = get(
        MultiScaleTreeGraph.node_attributes(axis),
        :AxisCategory,
        nothing,
    )
    (value === nothing || ismissing(value)) && return nothing
    value isa Union{Symbol,AbstractString} || throw(ArgumentError(
        "axis node $(node_id(axis)) AxisCategory must be a symbol or string",
    ))
    identifier = Symbol(value)
    isempty(String(identifier)) && throw(ArgumentError(
        "axis node $(node_id(axis)) AxisCategory must not be empty",
    ))
    return identifier
end

function _set_meristem_current_physiological_age!(meristem, physiological_age)
    age = _validated_physiological_age(
        physiological_age,
        "apical-meristem current physiological age",
    )
    attributes = MultiScaleTreeGraph.node_attributes(meristem)
    attributes[:CurrentPhysiologicalAge] = age
    return age
end

function _normalized_axis_meristem_ages(root; allow_legacy::Bool)
    updates = NamedTuple[]
    for node in traverse(root, identity)
        node_symbol = symbol(node)
        if node_symbol == AMAPSIM_MTG_SYMBOLS.axis
            push!(updates, (
                node=node,
                name=:InitialPhysiologicalAge,
                value=_axis_initial_physiological_age(node; allow_legacy),
            ))
        elseif node_symbol == AMAPSIM_MTG_SYMBOLS.bud
            push!(updates, (
                node=node,
                name=:CurrentPhysiologicalAge,
                value=_meristem_current_physiological_age(node; allow_legacy),
            ))
        end
    end
    return updates
end

function _apply_normalized_axis_meristem_ages!(updates)
    for update in updates
        attributes = MultiScaleTreeGraph.node_attributes(update.node)
        attributes[update.name] = update.value
        legacy = get(attributes, :PhysiologicalAge, nothing)
        (legacy === nothing || ismissing(legacy)) ||
            delete!(attributes, :PhysiologicalAge)
    end
    return updates
end

function _validate_physiological_age_state(
    root;
    categories=nothing,
    allow_legacy::Bool=true,
)
    category_index = if categories === nothing
        nothing
    else
        Dict(category.id => category for category in _validated_axis_categories(categories))
    end

    for node in traverse(root, identity)
        node_symbol = symbol(node)
        if node_symbol == AMAPSIM_MTG_SYMBOLS.axis
            initial_age = _axis_initial_physiological_age(node; allow_legacy)
            identifier = _axis_category_identifier(node)
            if category_index !== nothing
                identifier === nothing && throw(ArgumentError(
                    "axis node $(node_id(node)) is missing AxisCategory",
                ))
                category = get(category_index, identifier, nothing)
                category === nothing && throw(ArgumentError(
                    "axis node $(node_id(node)) references unknown category " *
                    repr(identifier),
                ))
                initial_age == category.initial_physiological_age || throw(
                    ArgumentError(
                        "axis node $(node_id(node)) initial physiological age " *
                        "$(repr(initial_age)) does not match category " *
                        "$(repr(identifier)) age " *
                        "$(category.initial_physiological_age)",
                    ),
                )
            end
        elseif node_symbol == AMAPSIM_MTG_SYMBOLS.bud
            _meristem_current_physiological_age(node; allow_legacy)
        elseif node_symbol == AMAPSIM_MTG_SYMBOLS.growth_unit
            attributes = MultiScaleTreeGraph.node_attributes(node)
            snapshot = get(attributes, :PhysiologicalAge, nothing)
            if snapshot !== nothing && !ismissing(snapshot)
                _validated_physiological_age(
                    snapshot,
                    "growth-unit node $(node_id(node)) physiological-age snapshot",
                )
            end
        end
    end
    return true
end
