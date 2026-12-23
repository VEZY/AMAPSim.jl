"""
    AxisCategory(id; initial_physiological_age)

Define one stable, user-named category of botanical axes.

`initial_physiological_age` is the one-based physiological age assigned when
an axis of this category is emitted. Both the category and that initial age
remain fixed for the lifetime of the axis; the current physiological age of
its apical meristem is separate dynamic state.

Category identifiers have no built-in botanical meaning. Names such as
`:orthotropic`, `:plagiotropic`, or `:short_shoot` are conventions chosen by a
plant-template author, not universal trunk, primary, or secondary ranks.

# Examples

```jldoctest
julia> orthotropic = AxisCategory(:orthotropic; initial_physiological_age=1)
AxisCategory(:orthotropic; initial_physiological_age=1)

julia> short_shoot = AxisCategory("short_shoot"; initial_physiological_age=4)
AxisCategory(:short_shoot; initial_physiological_age=4)

julia> orthotropic.initial_physiological_age
1
```
"""
struct AxisCategory
    id::Symbol
    initial_physiological_age::Int

    function AxisCategory(id::Symbol, initial_physiological_age::Int)
        isempty(String(id)) && throw(ArgumentError(
            "axis category identifier must not be empty",
        ))
        initial_physiological_age >= 1 || throw(DomainError(
            initial_physiological_age,
            "axis category initial physiological age must be at least one",
        ))
        return new(id, initial_physiological_age)
    end
end

function AxisCategory(
    id::Union{Symbol,AbstractString};
    initial_physiological_age,
)
    initial_physiological_age isa Integer &&
        !(initial_physiological_age isa Bool) || throw(ArgumentError(
        "axis category initial physiological age must be an integer",
    ))
    age = try
        Int(initial_physiological_age)
    catch
        throw(ArgumentError(
            "axis category initial physiological age must fit in Int",
        ))
    end
    return AxisCategory(Symbol(id), age)
end

function Base.show(io::IO, category::AxisCategory)
    print(
        io,
        "AxisCategory(",
        repr(category.id),
        "; initial_physiological_age=",
        category.initial_physiological_age,
        ")",
    )
end

function _validated_axis_categories(categories)
    realized = categories isa AxisCategory ?
               (categories,) :
               categories isa Tuple ? categories : Tuple(categories)
    isempty(realized) && throw(ArgumentError(
        "a plant definition must contain at least one axis category",
    ))

    seen = Dict{Symbol,Int}()
    for (position, category) in pairs(realized)
        category isa AxisCategory || throw(ArgumentError(
            "axis category at position $position must be an AxisCategory, " *
            "got $(typeof(category))",
        ))
        previous = get(seen, category.id, nothing)
        previous === nothing || throw(ArgumentError(
            "duplicate axis category identifier $(repr(category.id)) at " *
            "positions $previous and $position",
        ))
        seen[category.id] = position
    end
    return realized
end

function _category_by_id(categories, id::Symbol)
    match = findfirst(category -> category.id === id, categories)
    return match === nothing ? nothing : categories[match]
end

_category_description(categories) =
    Tuple(sort!(Symbol[category.id for category in categories]; by=string))
