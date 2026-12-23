# An age is a coordinate in an FPA law. In particular 9999 may be a stop
# threshold, and an interpolation knot may precede the first positive age.
# Provide indexable neutral identifiers without instantiating a tuple of
# thousands of categories, interning their symbols or specializing on N.
struct _NeutralFPAAges <: AbstractVector{AxisCategory}
    last_age::Int
end

# Iteration covers the nominal age range in the file. A jump on the last
# event can emit a child outside it (including the historical age 99_999).
# Resolve those ages by identity, without speculating about possible jumps.
_neutral_fpa_category(age::Int) = AxisCategory(
    Symbol("fpa_pa_", age); initial_physiological_age=age,
)

Base.size(ages::_NeutralFPAAges) = (ages.last_age,)
Base.IndexStyle(::Type{_NeutralFPAAges}) = IndexLinear()
function Base.getindex(ages::_NeutralFPAAges, age::Int)
    checkbounds(ages, age)
    return _neutral_fpa_category(age)
end

_validated_axis_categories(ages::_NeutralFPAAges) = ages
_category_description(::_NeutralFPAAges) = "fpa_pa_<positive integer>"

function _category_by_id(::_NeutralFPAAges, id::Symbol)
    name = String(id)
    startswith(name, "fpa_pa_") || return nothing
    age = tryparse(Int, chop(name; head=length("fpa_pa_"), tail=0))
    (age === nothing || age < 1) && return nothing
    category = _neutral_fpa_category(age)
    return category.id === id ? category : nothing
end

function select_axis_category(
    ::PhysiologicalAgeInitiation, context::AxisInitiationContext, ::_NeutralFPAAges, rng,
)
    age = context.proposed_initial_physiological_age
    isinteger(age) && 1 <= age < typemax(Int) || throw(ArgumentError(
        "no neutral FPA category for physiological age $age",
    ))
    return _neutral_fpa_category(Int(age))
end

function _mapped_fpa_categories(parameters, category_mapping)
    initial = _validated_physiological_age(
        parameters.initialization.initial_physiological_age, "FPA initial physiological age",
    )
    if category_mapping === nothing
        upper = maximum(parameters.axis.topology.maximum_axis_physiological_age.values)
        bound = max(initial, Float64(upper) + 1)
        isfinite(bound) && bound < typemax(Int) || throw(ArgumentError(
            "FPA physiological age bound must fit in Int",
        ))
        return _NeutralFPAAges(ceil(Int, bound))
    end
    category_mapping isa AbstractDict || throw(ArgumentError(
        "FPA category_mapping must be a dictionary from physiological age to " *
        "AxisCategory",
    ))
    normalized = Dict{Int,AxisCategory}()
    for (age, category) in pairs(category_mapping)
        age isa Integer && !(age isa Bool) && age > 0 || throw(ArgumentError(
            "FPA category_mapping keys must be positive integers",
        ))
        category isa AxisCategory || throw(ArgumentError(
            "FPA category_mapping value for age $age must be an AxisCategory",
        ))
        normalized_age = Int(age)
        category.initial_physiological_age == normalized_age || throw(ArgumentError(
            "FPA category_mapping age $normalized_age conflicts with category " *
            "$(repr(category.id)) initial physiological age " *
            "$(category.initial_physiological_age)",
        ))
        normalized[normalized_age] = category
    end
    haskey(normalized, initial) || throw(ArgumentError(
        "FPA category_mapping is missing initial physiological age $initial",
    ))
    # A user-supplied botanical catalogue need only cover ages actually
    # emitted. PhysiologicalAgeInitiation diagnoses an unmapped child at birth.
    sorted_ages = sort!(collect(keys(normalized)))
    return _validated_axis_categories(Tuple(normalized[age] for age in sorted_ages))
end

function _fpa_template_initialization(parameters, initialization)
    initialization isa NamedTuple || throw(ArgumentError(
        "FPA template initialization must be a named tuple",
    ))
    defaults = (
        internode_length=
            parameters.initialization.initial_truncated_internode_length,
        internode_width=
            parameters.initialization.initial_truncated_internode_diameter,
        runtime_scaffold=true,
    )
    return merge(defaults, initialization)
end

"""
    import_fpa(parameters; id, category_mapping=nothing, product_symbols=nothing, applications=(),
               species=nothing, initialization=NamedTuple(),
               warn_on_neutral_categories=true)
    import_fpa(path; id, drawings=:auto, kwargs...)
    import_fpa(io; id, source="<io>", drawings=nothing, kwargs...)

Import legacy version-2 FPA parameters into a native [`PlantTemplate`](@ref).
The source `AMAPSimParameters`, including its path, SHA-256 digest, raw records,
units, and line provenance, remains available as `template.parameters`.

FPA identifies axes numerically by physiological age; it does not contain
stable user-defined botanical category names. Without `category_mapping`, the
adapter resolves neutral identifiers on demand, named
`fpa_pa_1`, `fpa_pa_2`, and so on. Iteration covers the nominal age range.
A final jump beyond that range still receives its actual numeric identifier.
An explicit mapping must associate every emitted age with an
[`AxisCategory`](@ref) having the same initial age.
Missing child ages are diagnosed at initiation.
Legacy `Order`, `Nature`, bearer rank, and branching mechanism remain explicit
per-axis runtime attributes; the adapter does not reinterpret them as
botanical category names.

Use `product_symbols` as in [`read_parameters`](@ref) to declare the botanical
products of lateral programs independently of axis categories.

The returned template contains an `ArchitectureDevelopment{Float64}`
application and is directly usable in a [`SceneDefinition`](@ref). This is a
one-way import boundary: it does not promise FPA round-trip compatibility.
"""
function import_fpa(
    parameters::AMAPSimParameters;
    id,
    category_mapping=nothing,
    product_symbols=nothing,
    applications=(),
    species=nothing,
    initialization=NamedTuple(),
    warn_on_neutral_categories::Bool=true,
)
    parameters = _with_product_symbols(parameters, product_symbols)
    categories = _mapped_fpa_categories(parameters, category_mapping)
    initial_age = parameters.initialization.initial_physiological_age
    initial_category = categories isa _NeutralFPAAges ? categories[initial_age] : only(
        category for category in categories
        if category.initial_physiological_age == initial_age
    )
    if category_mapping === nothing && warn_on_neutral_categories
        @warn "FPA has numeric physiological ages but no stable named axis " *
              "categories; the importer created neutral adapter categories" source =
            parameters.source.path sha256 = parameters.source.sha256 categories =
            _category_description(categories)
    end
    architecture = Apply(
        :architecture_development,
        ArchitectureDevelopment{Float64}();
        on=Plant(),
    )
    additional_applications = _validated_applications(applications)
    imported_applications = _validated_applications((
        architecture,
        additional_applications...,
    ))
    return PlantTemplate(
        id;
        axis_categories=categories,
        initial_axis_category=initial_category,
        initiation=PhysiologicalAgeInitiation(),
        applications=imported_applications,
        species,
        initialization=_fpa_template_initialization(parameters, initialization),
        parameters,
    )
end

function import_fpa(path::AbstractString; id, drawings=:auto, kwargs...)
    return import_fpa(read_parameters(path; drawings); id, kwargs...)
end

function import_fpa(io::IO; id, source::AbstractString="<io>", drawings=nothing, kwargs...)
    return import_fpa(read_parameters(io; source, drawings); id, kwargs...)
end
