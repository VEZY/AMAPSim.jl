"""Interpolation modes represented by version-2 AMAPSim parameter files."""
@enum InterpolationMode::UInt8 begin
    PreviousStep = 0
    LinearInterpolation = 1
    LegacyLinearInterpolation = 2
end

"""Branching-state models represented by the four flags of a lateral production."""
@enum BranchingModelKind::UInt8 begin
    MarkovModel = 0
    SemiMarkovModel = 1
end

"""
    ParameterProvenance

Location and legacy-schema metadata retained for one parsed parameter. `legacy_index`
uses the zero-based C++ vector index published in `corresp.h`.
"""
struct ParameterProvenance
    source::String
    line::Int
    legacy_index::Int
    legacy_name::Symbol
    unit::Symbol
    conversion::Float64
    raw_line::String
end

function ParameterProvenance(;
    source::AbstractString="<programmatic>",
    line::Integer=0,
    legacy_index::Integer=-1,
    legacy_name::Symbol=:programmatic,
    unit::Symbol=:unresolved,
    conversion::Real=1.0,
    raw_line::AbstractString="",
)
    return ParameterProvenance(
        String(source),
        Int(line),
        Int(legacy_index),
        legacy_name,
        unit,
        Float64(conversion),
        String(raw_line),
    )
end

abstract type AbstractAMAPParameter end
abstract type AbstractParameterCurve{T<:Real} <: AbstractAMAPParameter end

# Parameter records use stable references to avoid repeatedly copying/boxing
# their payloads through heterogeneous model storage. Const field bindings keep
# the previous rebinding contract; contained arrays retain their shallow aliases.

"""
    ParameterCurve(positions, values; interpolation=PreviousStep, ...)

One-dimensional AMAPSim parameter with clamped endpoints. Positions are stored
on the normalized, zero-based AMAPSim axis. Legacy source coordinates and values
are retained separately when the curve comes from an `.fpa` file.
"""
mutable struct ParameterCurve{T<:Real,I} <: AbstractParameterCurve{T}
    const positions::Vector{Float64}
    const values::Vector{T}
    const interpolation::InterpolationMode
    const interpolant::I
    const source_positions::Vector{Float64}
    const source_values::Vector{Float64}
    const provenance::ParameterProvenance
end

"""
    ParameterSurface

A ragged physiological-age surface. Each physiological-age level owns an
independent positional curve, matching the reference implementation.
"""
mutable struct ParameterSurface{T<:Real} <: AbstractAMAPParameter
    const physiological_ages::Vector{Float64}
    const curves::Vector{AbstractParameterCurve{T}}
    const interpolation::InterpolationMode
    const source_physiological_ages::Vector{Float64}
    const source_dummy_values::Vector{Float64}
    const provenance::ParameterProvenance
end

"""A scalar value retained in the lossless legacy-index view."""
mutable struct ScalarParameter{T<:Real} <: AbstractAMAPParameter
    const value::T
    const source_value::Float64
    const provenance::ParameterProvenance
end

"""
    ParameterGroup

Named, botanically grouped parameters. The contained `NamedTuple` keeps the
field names in the type, while this wrapper provides a uniform API across
topology, growth, differentiation, and geometry groups.
"""
mutable struct ParameterGroup{T<:NamedTuple}
    const values::T
end

function Base.getproperty(group::ParameterGroup, name::Symbol)
    name === :values && return getfield(group, :values)
    return getproperty(getfield(group, :values), name)
end

function Base.propertynames(group::ParameterGroup, private::Bool=false)
    names = propertynames(getfield(group, :values), private)
    return private ? (:values, names...) : names
end

Base.length(group::ParameterGroup) = length(getfield(group, :values))
Base.keys(group::ParameterGroup) = keys(getfield(group, :values))
Base.haskey(group::ParameterGroup, name::Symbol) = haskey(getfield(group, :values), name)
Base.getindex(group::ParameterGroup, name::Symbol) = getproperty(group, name)

"""Normalized plant-level initialization values from the six scalar records."""
struct PlantInitialization
    maximum_age::Int
    initial_physiological_age::Int
    initial_insertion_angle::Float64
    initial_truncated_internode_length::Float64
    lateral_production_count::Int
    initial_truncated_internode_diameter::Float64
end

"""Named parameter groups applying to the reference axis."""
struct AxisParameters{T,D,G,M}
    topology::T
    differentiation::D
    growth::G
    geometry::M
end

"""Parameters for one of the two production zones of a lateral production."""
struct LateralProductionZone{T<:ParameterGroup}
    index::Int
    branching::T
end

function _normalized_organ_symbol(value)
    value isa Union{Symbol,AbstractString} || throw(ArgumentError(
        "organ_symbol must be a Symbol or string",
    ))
    spelling = strip(String(value))
    isempty(spelling) && throw(ArgumentError("organ_symbol cannot be empty"))
    role = Symbol(spelling)
    Base.isidentifier(spelling) || throw(ArgumentError("Invalid product symbol $spelling"))
    role in (:Scene, :Plant, :Axis, :AnnualShoot, :GrowthUnit, :GrowthCycle, :Zone,
             :Phytomer, :Bud) && throw(ArgumentError("Reserved structural symbol $role"))
    return role
end

function _product_age_rules(rules)
    entries = Pair{Int,Symbol}[]
    for (key, value) in rules
        age = key isa AbstractString ? tryparse(Int, key) : key
        age isa Integer && !(age isa Bool) && 1 <= age <= typemax(Int) ||
            throw(ArgumentError("Invalid initial physiological age $(repr(key))"))
        any(p -> first(p) == age, entries) &&
            throw(ArgumentError("Duplicate initial physiological age $age"))
        push!(entries, Int(age) => _normalized_organ_symbol(value))
    end
    return Tuple(sort!(entries; by=first))
end

"""
One named lateral-production definition and its two production zones.

`organ_symbol` declares only the botanical identity of the product realized by
the child developmental program. Existing and legacy programs default to
`:Internode`; the declaration does not select geometry, lifecycle, physiology,
arrangement, or multiplicity. For a mixed program, `by_initial_age` overrides
the default at specific one-based physiological ages of the new axis at birth.
"""
mutable struct LateralProductionParameters{G<:ParameterGroup,Z<:Tuple}
    const name::String
    const global_parameters::G
    const branching_models::NTuple{4,BranchingModelKind}
    const zones::Z
    const organ_symbol::Symbol
    const by_initial_age::Tuple{Vararg{Pair{Int,Symbol}}}

    function LateralProductionParameters{G,Z}(
        name::String,
        global_parameters::G,
        branching_models::NTuple{4,BranchingModelKind},
        zones::Z,
        organ_symbol::Symbol=:Internode,
        by_initial_age=(),
    ) where {G<:ParameterGroup,Z<:Tuple}
        return new{G,Z}(
            name,
            global_parameters,
            branching_models,
            zones,
            _normalized_organ_symbol(organ_symbol),
            _product_age_rules(by_initial_age),
        )
    end
end

function LateralProductionParameters(
    name::AbstractString,
    global_parameters::G,
    branching_models::NTuple{4,BranchingModelKind},
    zones::Z;
    organ_symbol=:Internode,
    by_initial_age=(),
) where {G<:ParameterGroup,Z<:Tuple}
    return LateralProductionParameters{G,Z}(
        String(name),
        global_parameters,
        branching_models,
        zones,
        _normalized_organ_symbol(organ_symbol),
        by_initial_age,
    )
end

@inline function _product_at_birth(production::LateralProductionParameters, age)
    for (initial_age, role) in production.by_initial_age
        initial_age == age && return role
    end
    return production.organ_symbol
end

function LateralProductionParameters(
    name::AbstractString,
    global_parameters::G,
    branching_models::NTuple{4,BranchingModelKind},
    zones::Z,
    organ_symbol,
) where {G<:ParameterGroup,Z<:Tuple}
    return LateralProductionParameters(
        name,
        global_parameters,
        branching_models,
        zones;
        organ_symbol,
    )
end

# A DTA is local to one parameter set. Only keep the symbol index here,
# leaving the actual triangle meshes in the shared PlantGeom catalogue.
const _DrawingSpec = @NamedTuple{kind::Symbol, name::String}
struct _DrawingTable
    path::String
    sha256::String
    symbols::Dict{Int,_DrawingSpec}
    procedural::Vector{Int}
    unresolved::Dict{Int,String}
    undeclared::Vector{Int}
end

"""Source identity and content digest for a parameter set and its optional DTA."""
struct ParameterSource
    path::String
    sha256::String
    format::Symbol
    version::Int
    plant_name::String
    drawings::Union{Nothing,_DrawingTable}
end

ParameterSource(path, sha256, format, version, plant_name) =
    ParameterSource(path, sha256, format, version, plant_name, nothing)

"""
    LegacyParameterIndex

Lossless lookup from published C++ parameter indices to parsed scalar, curve,
or surface records. Unused holes in `corresp.h` are intentionally absent.
"""
struct LegacyParameterIndex
    entries::Dict{Int,AbstractAMAPParameter}
end

Base.haskey(index::LegacyParameterIndex, key::Integer) = haskey(index.entries, Int(key))
Base.getindex(index::LegacyParameterIndex, key::Integer) = index.entries[Int(key)]
Base.keys(index::LegacyParameterIndex) = keys(index.entries)
Base.length(index::LegacyParameterIndex) = length(index.entries)

"""Complete normalized parameters plus their lossless legacy-index view."""
struct AMAPSimParameters{A<:AxisParameters,L<:AbstractVector{<:LateralProductionParameters}}
    source::ParameterSource
    initialization::PlantInitialization
    axis::A
    lateral_productions::L
    legacy::LegacyParameterIndex
end

"""Return a parameter by its published C++ index."""
parameter_by_legacy_index(parameters::AMAPSimParameters, index::Integer) =
    parameters.legacy[index]

"""Return the normalized value of a scalar parameter record."""
parameter_value(parameter::ScalarParameter) = parameter.value

"""Source-aware error raised while parsing or validating a legacy parameter file."""
struct LegacyParameterError <: Exception
    source::String
    line::Int
    field::Symbol
    message::String
end

function Base.showerror(io::IO, error::LegacyParameterError)
    location = error.line > 0 ? "$(error.source):$(error.line)" : error.source
    print(io, location, ": ", error.field, ": ", error.message)
end
