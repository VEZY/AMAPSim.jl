"""Abstract interface for a reusable child-axis category-selection model."""
abstract type AbstractAxisCategoryInitiationModel end

"""
    AxisInitiationContext(; kwargs...)

Read-only botanical context supplied when one emitted child axis needs its
stable category. The bearer category and current meristem physiological age
are distinct from the growth-unit physiological-age snapshot and from the
legacy-compatible proposed child age.
"""
struct AxisInitiationContext{T,E}
    bearer_axis_id::Int
    bearer_category::Union{Nothing,Symbol}
    bearer_current_physiological_age::Float64
    growth_unit_physiological_age::Float64
    position::Float64
    zone::Int
    branching_type::Symbol
    lateral_production::Int
    slot::Int
    time::T
    environment::E
    proposed_initial_physiological_age::Float64
end

function AxisInitiationContext(;
    bearer_axis_id,
    bearer_category=nothing,
    bearer_current_physiological_age,
    growth_unit_physiological_age,
    position,
    zone,
    branching_type,
    lateral_production,
    slot,
    time,
    environment=nothing,
    proposed_initial_physiological_age,
)
    bearer_axis_id isa Integer && !(bearer_axis_id isa Bool) || throw(ArgumentError(
        "axis-initiation bearer_axis_id must be an integer",
    ))
    normalized_category = bearer_category === nothing ? nothing :
                          _selector_category_identifier(bearer_category)
    bearer_age = Float64(_validated_physiological_age(
        bearer_current_physiological_age,
        "axis-initiation bearer current physiological age",
    ))
    growth_unit_age = Float64(_validated_physiological_age(
        growth_unit_physiological_age,
        "axis-initiation growth-unit physiological age",
    ))
    proposed_age = Float64(_validated_physiological_age(
        proposed_initial_physiological_age,
        "axis-initiation proposed initial physiological age",
    ))
    position isa Real && !(position isa Bool) && isfinite(position) ||
        throw(ArgumentError("axis-initiation position must be finite and real"))
    zone isa Integer && !(zone isa Bool) && zone >= 1 || throw(ArgumentError(
        "axis-initiation zone must be a positive integer",
    ))
    lateral_production isa Integer && !(lateral_production isa Bool) &&
        lateral_production >= 1 || throw(ArgumentError(
        "axis-initiation lateral_production must be a positive integer",
    ))
    slot isa Integer && !(slot isa Bool) && slot >= 1 || throw(ArgumentError(
        "axis-initiation slot must be a positive integer",
    ))
    branching_type isa Union{Symbol,AbstractString} || throw(ArgumentError(
        "axis-initiation branching_type must be a symbol or string",
    ))
    time isa Real && !(time isa Bool) && isfinite(time) || throw(ArgumentError(
        "axis-initiation time must be finite and real",
    ))
    return AxisInitiationContext(
        Int(bearer_axis_id),
        normalized_category,
        bearer_age,
        growth_unit_age,
        Float64(position),
        Int(zone),
        Symbol(branching_type),
        Int(lateral_production),
        Int(slot),
        time,
        environment,
        proposed_age,
    )
end

"""
    select_axis_category(model, context, categories, rng)

Return an [`AxisCategory`](@ref), its symbol, or its string identifier for one
emitted child axis. Packages defining a reusable initiation model extend this
function for their subtype of [`AbstractAxisCategoryInitiationModel`](@ref).
"""
function select_axis_category(
    model::AbstractAxisCategoryInitiationModel,
    context::AxisInitiationContext,
    categories,
    rng,
)
    throw(MethodError(select_axis_category, (model, context, categories, rng)))
end

"""
    CategoryInitiationModel(rule)

Wrap a script-defined category-selection rule. `rule` may accept `(context)`,
`(context, categories)`, or `(context, categories, rng)`. The last form is the
explicit stochastic extension point. Registry-backed named model types are
preferable for TOML exchange.
"""
struct CategoryInitiationModel{R} <: AbstractAxisCategoryInitiationModel
    rule::R
end

function select_axis_category(
    model::CategoryInitiationModel,
    context::AxisInitiationContext,
    categories,
    rng,
)
    rule = model.rule
    applicable(rule, context, categories, rng) &&
        return rule(context, categories, rng)
    applicable(rule, context, categories) && return rule(context, categories)
    applicable(rule, context) && return rule(context)
    throw(ArgumentError(
        "category initiation rule must accept context, context and categories, " *
        "or context, categories, and RNG",
    ))
end

"""
    PhysiologicalAgeInitiation()

Select the unique category whose initial physiological age equals the proposed
child age in [`AxisInitiationContext`](@ref). This is useful for adapting a
numeric physiological-age model. If several categories share that age, an
explicit selection model is required because physiological age is not a
category identifier.
"""
struct PhysiologicalAgeInitiation <: AbstractAxisCategoryInitiationModel end

function select_axis_category(
    ::PhysiologicalAgeInitiation,
    context::AxisInitiationContext,
    categories,
    rng,
)
    matches = filter(categories) do category
        category.initial_physiological_age ==
            context.proposed_initial_physiological_age
    end
    isempty(matches) && throw(ArgumentError(
        "no axis category has initial physiological age " *
        "$(context.proposed_initial_physiological_age)",
    ))
    length(matches) == 1 || throw(ArgumentError(
        "several axis categories share initial physiological age " *
        "$(context.proposed_initial_physiological_age); use an explicit " *
        "category-initiation model",
    ))
    return only(matches)
end

function _resolved_selected_axis_category(result, categories)
    result isa Union{AxisCategory,Symbol,AbstractString} || throw(ArgumentError(
        "axis-category initiation must return an AxisCategory, symbol, or " *
        "string identifier, got $(typeof(result))",
    ))
    identifier = result isa AxisCategory ? result.id : Symbol(result)
    match = findfirst(category -> category.id == identifier, categories)
    match === nothing && throw(ArgumentError(
        "axis-category initiation selected unknown category $(repr(identifier)); " *
        "available categories are " *
        "$(Tuple(sort!(Symbol[category.id for category in categories]; by=string)))",
    ))
    category = categories[match]
    if result isa AxisCategory && result.initial_physiological_age !=
                                     category.initial_physiological_age
        throw(ArgumentError(
            "selected AxisCategory $(repr(identifier)) conflicts with the " *
            "template definition",
        ))
    end
    return category
end
