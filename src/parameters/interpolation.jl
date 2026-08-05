function interpolation_mode(mode::InterpolationMode)
    return mode
end

function interpolation_mode(mode::Integer)
    mode == 0 && return PreviousStep
    mode == 1 && return LinearInterpolation
    mode == 2 && return LegacyLinearInterpolation
    throw(ArgumentError(
        "interpolation mode must be 0 (previous step), 1 (linear), or 2 (legacy linear), got $mode",
    ))
end

function interpolation_mode(mode::Symbol)
    mode in (:step, :previous, :previous_step) && return PreviousStep
    mode in (:linear, :line) && return LinearInterpolation
    mode in (:legacy_linear, :legacy_nonzero) && return LegacyLinearInterpolation
    throw(ArgumentError("unknown interpolation mode: $mode"))
end

function _validate_grid(
    positions::Vector{Float64},
    values::AbstractVector;
    allow_duplicate_positions::Bool=false,
)
    isempty(positions) && throw(ArgumentError("a parameter curve needs at least one point"))
    length(positions) == length(values) ||
        throw(ArgumentError("positions and values must have the same length"))
    all(isfinite, positions) || throw(ArgumentError("curve positions must be finite"))
    all(isfinite, values) || throw(ArgumentError("curve values must be finite"))
    differences = diff(positions)
    if allow_duplicate_positions
        all(differences .>= 0) ||
            throw(ArgumentError("curve positions must be nondecreasing"))
    else
        all(differences .> 0) ||
            throw(ArgumentError("curve positions must be strictly increasing"))
    end
    return nothing
end

function _curve_interpolant(positions, values, mode::InterpolationMode)
    (length(positions) == 1 || any(iszero, diff(positions))) && return nothing
    scheme = mode == PreviousStep ? Gridded(Constant{Previous}()) : Gridded(Linear())
    return extrapolate(interpolate((positions,), values, scheme), Flat())
end

function ParameterCurve(
    positions::AbstractVector{<:Real},
    values::AbstractVector{<:Real};
    interpolation::Union{InterpolationMode,Integer,Symbol}=PreviousStep,
    source_positions::AbstractVector{<:Real}=positions,
    source_values::AbstractVector{<:Real}=values,
    provenance::ParameterProvenance=ParameterProvenance(),
    _allow_duplicate_positions::Bool=false,
)
    normalized_positions = Float64.(positions)
    normalized_values = Float64.(values)
    raw_positions = Float64.(source_positions)
    raw_values = Float64.(source_values)
    _validate_grid(
        normalized_positions,
        normalized_values;
        allow_duplicate_positions=_allow_duplicate_positions,
    )
    length(raw_positions) == length(normalized_positions) ||
        throw(ArgumentError("source positions must match normalized positions"))
    length(raw_values) == length(normalized_values) ||
        throw(ArgumentError("source values must match normalized values"))
    mode = interpolation_mode(interpolation)
    itp = _curve_interpolant(normalized_positions, normalized_values, mode)
    return ParameterCurve(
        normalized_positions,
        normalized_values,
        mode,
        itp,
        raw_positions,
        raw_values,
        provenance,
    )
end

"""Evaluate a curve using previous-neighbor or linear interpolation and flat endpoints."""
function valueat(curve::ParameterCurve, position::Real)
    isfinite(position) || throw(ArgumentError("parameter position must be finite"))
    length(curve.positions) == 1 && return only(curve.values)
    query = Float64(position)
    query <= first(curve.positions) && return first(curve.values)
    query >= last(curve.positions) && return last(curve.values)
    exact = searchsortedfirst(curve.positions, query)
    if exact <= length(curve.positions) && curve.positions[exact] == query
        return curve.values[exact]
    end
    upper = searchsortedfirst(curve.positions, query)
    lower = upper - 1
    curve.interpolation == PreviousStep && return curve.values[lower]
    curve.interpolant === nothing || return curve.interpolant(query)

    weight = (query - curve.positions[lower]) /
             (curve.positions[upper] - curve.positions[lower])
    return curve.values[lower] + (curve.values[upper] - curve.values[lower]) * weight
end

(curve::ParameterCurve)(position::Real) = valueat(curve, position)
parameter_value(curve::ParameterCurve, position::Real) = valueat(curve, position)

function ParameterSurface(
    physiological_ages::AbstractVector{<:Real},
    curves::AbstractVector{<:AbstractParameterCurve{T}};
    interpolation::Union{InterpolationMode,Integer,Symbol}=PreviousStep,
    source_physiological_ages::AbstractVector{<:Real}=physiological_ages,
    source_dummy_values::AbstractVector{<:Real}=zeros(length(physiological_ages)),
    provenance::ParameterProvenance=ParameterProvenance(),
) where {T<:Real}
    ages = Float64.(physiological_ages)
    source_ages = Float64.(source_physiological_ages)
    dummy_values = Float64.(source_dummy_values)
    isempty(ages) && throw(ArgumentError("a parameter surface needs at least one age level"))
    length(ages) == length(curves) ||
        throw(ArgumentError("physiological ages and curves must have the same length"))
    length(source_ages) == length(ages) ||
        throw(ArgumentError("source physiological ages must match normalized ages"))
    length(dummy_values) == length(ages) ||
        throw(ArgumentError("source dummy values must match normalized ages"))
    all(isfinite, ages) || throw(ArgumentError("physiological ages must be finite"))
    all(diff(ages) .> 0) ||
        throw(ArgumentError("physiological ages must be strictly increasing"))
    return ParameterSurface{T}(
        ages,
        AbstractParameterCurve{T}[curves...],
        interpolation_mode(interpolation),
        source_ages,
        dummy_values,
        provenance,
    )
end

"""
    valueat(surface, physiological_age, position)

Evaluate the two positional curves bracketing `physiological_age`, then apply
the surface's outer previous-step or linear interpolation. This deliberately
supports ragged positional grids.
"""
function valueat(surface::ParameterSurface, physiological_age::Real, position::Real)
    isfinite(physiological_age) ||
        throw(ArgumentError("physiological age must be finite"))
    age = Float64(physiological_age)
    ages = surface.physiological_ages

    age <= first(ages) && return valueat(first(surface.curves), position)
    age >= last(ages) && return valueat(last(surface.curves), position)

    upper = searchsortedfirst(ages, age)
    ages[upper] == age && return valueat(surface.curves[upper], position)
    lower = upper - 1
    surface.interpolation == PreviousStep &&
        return valueat(surface.curves[lower], position)

    lower_value = valueat(surface.curves[lower], position)
    upper_value = valueat(surface.curves[upper], position)
    weight = (age - ages[lower]) / (ages[upper] - ages[lower])
    return lower_value + (upper_value - lower_value) * weight
end

(surface::ParameterSurface)(physiological_age::Real, position::Real) =
    valueat(surface, physiological_age, position)
parameter_value(surface::ParameterSurface, physiological_age::Real, position::Real) =
    valueat(surface, physiological_age, position)
