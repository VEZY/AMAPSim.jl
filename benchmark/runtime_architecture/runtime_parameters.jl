"""Experimental compact runtime view of parsed FPA parameters.

Include through Kaimon. Preparation allocates the wrappers once and must be
charged separately from growth. No interpolation table or numerical cache is
introduced: the existing AMAPSim methods evaluate the original records.
"""
module AMAPSimRuntimeParameters

using AMAPSim

export prepare_runtime_parameters, source_parameter

# Mutable wrappers are stored by reference in the existing immutable grouped
# records. Their source fields are deliberately concrete, so a whole evaluation
# enters the original numerical kernel without an erased parameter-group copy.
mutable struct RuntimeCurveRef{T<:Real,P<:AMAPSim.ParameterCurve{T}} <: AMAPSim.AbstractParameterCurve{T}
    source::P
end

mutable struct RuntimeSurfaceRef{T<:Real,P<:AMAPSim.ParameterSurface{T}} <: AMAPSim.AbstractAMAPParameter
    source::P
end

mutable struct RuntimeScalarRef{T<:Real,P<:AMAPSim.ScalarParameter{T}} <: AMAPSim.AbstractAMAPParameter
    source::P
end

RuntimeCurveRef(source::AMAPSim.ParameterCurve{T}) where {T<:Real} =
    RuntimeCurveRef{T,typeof(source)}(source)
RuntimeSurfaceRef(source::AMAPSim.ParameterSurface{T}) where {T<:Real} =
    RuntimeSurfaceRef{T,typeof(source)}(source)
RuntimeScalarRef(source::AMAPSim.ScalarParameter{T}) where {T<:Real} =
    RuntimeScalarRef{T,typeof(source)}(source)

const RuntimeReference = Union{RuntimeCurveRef,RuntimeSurfaceRef,RuntimeScalarRef}

"""Recover the untouched parsed record referenced by one runtime field."""
source_parameter(reference::RuntimeReference) = getfield(reference, :source)

# Public scientific properties retain their original meanings and aliases.
# The implementation field is accessed only with getfield/source_parameter.
@inline Base.getproperty(reference::RuntimeReference, name::Symbol) =
    getproperty(getfield(reference, :source), name)
Base.propertynames(reference::RuntimeReference, private::Bool=false) =
    propertynames(getfield(reference, :source), private)

@inline AMAPSim.valueat(reference::RuntimeCurveRef, position::Real) =
    AMAPSim.valueat(getfield(reference, :source), position)
@inline AMAPSim.valueat(reference::RuntimeSurfaceRef, age::Real, position::Real) =
    AMAPSim.valueat(getfield(reference, :source), age, position)

(reference::RuntimeCurveRef)(position::Real) = AMAPSim.valueat(reference, position)
(reference::RuntimeSurfaceRef)(age::Real, position::Real) = AMAPSim.valueat(reference, age, position)

AMAPSim.parameter_value(reference::RuntimeCurveRef, position::Real) =
    AMAPSim.parameter_value(getfield(reference, :source), position)
AMAPSim.parameter_value(reference::RuntimeSurfaceRef, age::Real, position::Real) =
    AMAPSim.parameter_value(getfield(reference, :source), age, position)
AMAPSim.parameter_value(reference::RuntimeScalarRef) =
    AMAPSim.parameter_value(getfield(reference, :source))

# These two branching helpers require the concrete surface in the production
# implementation. Forward at this coarse boundary rather than duplicate math.
AMAPSim._surface_control_curve(reference::RuntimeSurfaceRef, age::Real) =
    AMAPSim._surface_control_curve(getfield(reference, :source), age)
AMAPSim._next_surface_control_position(reference::RuntimeSurfaceRef, age::Real, position::Real) =
    AMAPSim._next_surface_control_position(getfield(reference, :source), age, position)
AMAPSim._fpa_maximum_absolute_parameter_value(reference::RuntimeSurfaceRef) =
    AMAPSim._fpa_maximum_absolute_parameter_value(getfield(reference, :source))

_check_supported(::AMAPSim.ParameterCurve) = nothing
_check_supported(::AMAPSim.ScalarParameter) = nothing
function _check_supported(surface::AMAPSim.ParameterSurface)
    for curve in surface.curves
        _check_supported(curve)
    end
    return nothing
end
function _check_supported(parameter)
    throw(ArgumentError(
        "runtime parameter prototype does not support $(typeof(parameter)); " *
        "only parsed ParameterCurve, ParameterSurface and ScalarParameter records are supported",
    ))
end

function _wrap(parameter::AMAPSim.AbstractAMAPParameter, references::IdDict{Any,Any})
    _check_supported(parameter)
    return get!(references, parameter) do
        parameter isa AMAPSim.ParameterCurve && return RuntimeCurveRef(parameter)
        parameter isa AMAPSim.ParameterSurface && return RuntimeSurfaceRef(parameter)
        parameter isa AMAPSim.ScalarParameter && return RuntimeScalarRef(parameter)
        error("supported runtime parameter dispatch is incomplete")
    end
end
function _wrap(value, references::IdDict{Any,Any})
    throw(ArgumentError("unsupported runtime ParameterGroup field $(typeof(value))"))
end

function _prepare_group(group::AMAPSim.ParameterGroup, references)
    source_values = getfield(group, :values)
    values = map(parameter -> _wrap(parameter, references), Base.values(source_values))
    return AMAPSim.ParameterGroup(NamedTuple{keys(source_values)}(values))
end
function _prepare_group(group, references)
    throw(ArgumentError("runtime axis groups must be ParameterGroup, got $(typeof(group))"))
end

function _prepare_zone(zone::AMAPSim.LateralProductionZone, references)
    return AMAPSim.LateralProductionZone(zone.index, _prepare_group(zone.branching, references))
end

function _prepare_lateral(lateral::AMAPSim.LateralProductionParameters, references)
    zones = map(zone -> _prepare_zone(zone, references), lateral.zones)
    return AMAPSim.LateralProductionParameters(
        lateral.name,
        _prepare_group(lateral.global_parameters, references),
        lateral.branching_models,
        zones;
        organ_symbol=lateral.organ_symbol,
    )
end

"""
    prepare_runtime_parameters(parsed::AMAPSimParameters) -> AMAPSimParameters

Build an experimental runtime representation compatible with the existing
architecture kernels. Group fields become stable-reference wrappers; source,
initialization and the entire lossless legacy index remain the original values.

The wrappers forward all values and scientific properties to those records.
Their underlying arrays and provenance are shared intentionally; preparation
neither copies them nor mutates them. Do not mutate the wrappers' private fields.
Group record types and identities change, so use `source_parameter` when parsed
record identity is needed. Calling this on already-prepared parameters is not
supported. There is no global cache and preparation consumes no randomness.
"""
function prepare_runtime_parameters(parsed::AMAPSim.AMAPSimParameters)
    for parameter in values(parsed.legacy.entries)
        _check_supported(parameter)
    end
    references = IdDict{Any,Any}()
    axis = AMAPSim.AxisParameters(
        _prepare_group(parsed.axis.topology, references),
        _prepare_group(parsed.axis.differentiation, references),
        _prepare_group(parsed.axis.growth, references),
        _prepare_group(parsed.axis.geometry, references),
    )
    # Retain the current heterogeneous lateral container. This prototype tests
    # pointer-sized parameter fields rather than a different dispatch schedule.
    laterals = AMAPSim.LateralProductionParameters[]
    sizehint!(laterals, length(parsed.lateral_productions))
    for lateral in parsed.lateral_productions
        push!(laterals, _prepare_lateral(lateral, references))
    end
    return AMAPSim.AMAPSimParameters(
        parsed.source, parsed.initialization, axis, laterals, parsed.legacy,
    )
end

end # module AMAPSimRuntimeParameters
