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

function _required_physiological_age(node, name::Symbol, context::AbstractString)
    attributes = MultiScaleTreeGraph.node_attributes(node)
    value = get(attributes, name, nothing)
    (value === nothing || ismissing(value)) && throw(ArgumentError(
        "$context is missing required $name",
    ))
    legacy = get(attributes, :PhysiologicalAge, nothing)
    (legacy === nothing || ismissing(legacy)) || throw(ArgumentError(
        "$context cannot retain legacy PhysiologicalAge when $name is required",
    ))
    return _validated_physiological_age(value, "$context $name")
end

_axis_initial_physiological_age(axis) =
    _required_physiological_age(axis, :InitialPhysiologicalAge, "axis node $(node_id(axis))")

_meristem_current_physiological_age(meristem) =
    _required_physiological_age(meristem, :CurrentPhysiologicalAge, "apical-meristem node $(node_id(meristem))")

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

function _validate_physiological_age_state(
    root;
    categories=nothing,
)
    category_index = if categories === nothing
        nothing
    else
        Dict(category.id => category for category in _validated_axis_categories(categories))
    end

    for node in traverse(root, identity)
        node_symbol = symbol(node)
        if node_symbol == AMAPSIM_MTG_SYMBOLS.axis
            initial_age = _axis_initial_physiological_age(node)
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
            _meristem_current_physiological_age(node)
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
