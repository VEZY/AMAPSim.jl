abstract type AbstractBotanicalSelector end

"""Select plant objects in a native AMAPSim definition."""
struct Plant <: AbstractBotanicalSelector end

"""
    Axes(; category=nothing)

Select axes, optionally restricting them to one stable [`AxisCategory`](@ref)
identifier. Category names are user-defined and have no built-in rank meaning.
"""
struct Axes <: AbstractBotanicalSelector
    category::Union{Nothing,Symbol}
end

function _selector_category_identifier(category)
    category === nothing && return nothing
    category isa Union{AxisCategory,Symbol,AbstractString} || throw(ArgumentError(
        "botanical selector category must be an AxisCategory, symbol, or string",
    ))
    identifier = category isa AxisCategory ? category.id : Symbol(category)
    isempty(String(identifier)) && throw(ArgumentError(
        "botanical selector category identifier must not be empty",
    ))
    return identifier
end

Axes(; category=nothing) = Axes(_selector_category_identifier(category))

"""
    ApicalMeristems(; bearer=Axes())

Select apical meristems by properties of their bearer axes. The selected
meristems do not themselves acquire an axis category.
"""
struct ApicalMeristems <: AbstractBotanicalSelector
    bearer::Axes
end

function ApicalMeristems(; bearer=Axes())
    bearer isa Axes || throw(ArgumentError(
        "ApicalMeristems bearer must be an Axes selector",
    ))
    return ApicalMeristems(bearer)
end

"""
    GrowthUnits(; axis=Axes())

Select growth units by properties of the axis that produced them.
"""
struct GrowthUnits <: AbstractBotanicalSelector
    axis::Axes
end

function GrowthUnits(; axis=Axes())
    axis isa Axes || throw(ArgumentError(
        "GrowthUnits axis must be an Axes selector",
    ))
    return GrowthUnits(axis)
end

"""
    Leaves(; axis=Axes())

Select leaves by properties of their bearer axes.
"""
struct Leaves <: AbstractBotanicalSelector
    axis::Axes
end

function Leaves(; axis=Axes())
    axis isa Axes || throw(ArgumentError(
        "Leaves axis must be an Axes selector",
    ))
    return Leaves(axis)
end

function _many_by_scale_and_category(scale::Symbol, category)
    category === nothing && return PlantSimEngine.Many(; scale)
    return PlantSimEngine.Many(; scale, kind=category)
end

_lower_botanical_selector(::Plant) = PlantSimEngine.Many(; scale=:Plant)
_lower_botanical_selector(selector::Axes) =
    _many_by_scale_and_category(:Axis, selector.category)
_lower_botanical_selector(selector::ApicalMeristems) =
    _many_by_scale_and_category(:Bud, selector.bearer.category)
_lower_botanical_selector(selector::GrowthUnits) =
    _many_by_scale_and_category(:GrowthUnit, selector.axis.category)
_lower_botanical_selector(selector::Leaves) =
    _many_by_scale_and_category(:Leaf, selector.axis.category)
_lower_botanical_selector(selector::PlantSimEngine.AbstractObjectMultiplicity) = selector

function _lower_botanical_selector(selector)
    throw(ArgumentError(
        "application target must be Plant(), Axes(...), " *
        "ApicalMeristems(...), GrowthUnits(...), Leaves(...), or a " *
        "PlantSimEngine object-multiplicity selector; got $(typeof(selector))",
    ))
end

function _application_name(name)
    name isa Union{Symbol,AbstractString} || throw(ArgumentError(
        "application name must be a symbol or string",
    ))
    identifier = Symbol(name)
    text = String(identifier)
    isempty(text) && throw(ArgumentError("application name must not be empty"))
    Base.isidentifier(text) || throw(ArgumentError(
        "application name $(repr(identifier)) must follow Julia identifier syntax",
    ))
    return identifier
end

"""
    Apply(name, model; on, inputs=NamedTuple(), calls=NamedTuple(),
          environment=nothing, every=nothing,
          environment_bindings=NamedTuple(), environment_window=nothing,
          output_routing=NamedTuple(), updates=())

Declare one named, replaceable model application in a native plant definition.

`name` is operational: it is the stable key used by template, plant-instance,
and object overrides. It must be unique in its compilation scope and follow
Julia identifier syntax. `on` is a botanical selector or a direct
PlantSimEngine object-multiplicity selector.

All remaining keywords retain their PlantSimEngine `ModelSpec` meaning.
`Apply` does not introduce a second scheduler or dependency language.
"""
struct Apply{M,S,IN,CA,EV,TS,MB,MW,OR,UP}
    name::Symbol
    model::M
    on::S
    inputs::IN
    calls::CA
    environment::EV
    every::TS
    environment_bindings::MB
    environment_window::MW
    output_routing::OR
    updates::UP
end

function Apply(
    name,
    model::PlantSimEngine.AbstractModel;
    on,
    inputs=NamedTuple(),
    calls=NamedTuple(),
    environment=nothing,
    every=nothing,
    environment_bindings=NamedTuple(),
    environment_window=nothing,
    output_routing=NamedTuple(),
    updates=(),
)
    application = Apply(
        _application_name(name),
        model,
        on,
        inputs,
        calls,
        environment,
        every,
        environment_bindings,
        environment_window,
        output_routing,
        updates,
    )
    _lower_application(application)
    return application
end

function _lower_application(application::Apply)
    return PlantSimEngine.ModelSpec(
        application.model;
        name=application.name,
        on=_lower_botanical_selector(application.on),
        inputs=application.inputs,
        calls=application.calls,
        environment=application.environment,
        every=application.every,
        environment_bindings=application.environment_bindings,
        environment_window=application.environment_window,
        output_routing=application.output_routing,
        updates=application.updates,
    )
end

PlantSimEngine.ModelSpec(application::Apply) = _lower_application(application)

function _validated_applications(applications)
    realized = applications isa Tuple ?
               applications :
               applications isa AbstractVector ? Tuple(applications) : (applications,)
    seen = Dict{Symbol,Int}()
    for (position, application) in pairs(realized)
        application isa Apply || throw(ArgumentError(
            "application at position $position must be an Apply, got " *
            "$(typeof(application))",
        ))
        previous = get(seen, application.name, nothing)
        previous === nothing || throw(ArgumentError(
            "duplicate application name $(repr(application.name)) at " *
            "positions $previous and $position",
        ))
        seen[application.name] = position
    end
    return realized
end

function _lower_applications(applications)
    return map(_lower_application, _validated_applications(applications))
end
