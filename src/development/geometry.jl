"""Length and top diameter computed for one realized AMAPSim internode."""
struct InternodeDimensions{T<:Real}
    length::T
    diameter::T
end

function _geometry_input(value::Real, label::AbstractString)
    isfinite(value) || throw(ArgumentError("$label must be finite"))
    value >= 0 || throw(DomainError(value, "$label cannot be negative"))
    return value
end

function _maturation_factor(index_from_end, lag, zone, mature_ratio)
    _geometry_input(lag, "geometry maturation lag")
    _geometry_input(zone, "geometry maturation zone")
    isfinite(mature_ratio) || throw(ArgumentError(
        "geometry mature ratio must be finite",
    ))

    index_from_end >= lag + zone && return mature_ratio
    index_from_end < lag && return one(mature_ratio)
    iszero(zone) && return mature_ratio
    progress = (index_from_end - lag) / zone
    return one(mature_ratio) + progress * (mature_ratio - one(mature_ratio))
end

"""
    internode_dimensions(
        geometry, axis_initial_reference_age, current_reference_age,
        topology_position, index_from_theoretical_end,
    )

Compute the legacy AMAPSim length and top diameter of one internode. Ages and
positions use the normalized zero-based parameter coordinates. The initial
length and diameter are indexed by the axis's initial reference age, positional
ratios use the current growth unit's reference age, and maturation uses the
number of theoretical tests remaining above the internode.

The sign of `diameter_variation_ratio` selects the reference parameter age as
in the inspected source: a non-negative current value uses the axis's initial
reference age for all diameter-maturation controls, while a negative value uses
the current reference age and its absolute magnitude.
"""
function internode_dimensions(
    geometry::ParameterGroup,
    axis_initial_reference_age::Real,
    current_reference_age::Real,
    topology_position::Real,
    index_from_theoretical_end::Real,
)
    _geometry_input(axis_initial_reference_age, "axis initial reference age")
    _geometry_input(current_reference_age, "current reference age")
    _geometry_input(topology_position, "geometry topology position")
    _geometry_input(index_from_theoretical_end, "index from theoretical end")

    initial_length = valueat(
        geometry.initial_organ_length,
        axis_initial_reference_age,
    )
    length_ratio = valueat(
        geometry.initial_length_ratio_along_growth_unit,
        current_reference_age,
        topology_position,
    )
    length_factor = _maturation_factor(
        index_from_theoretical_end,
        valueat(geometry.length_variation_lag, current_reference_age),
        valueat(geometry.length_variation_zone, current_reference_age),
        valueat(geometry.length_variation_ratio, current_reference_age),
    )
    length = initial_length * length_ratio * length_factor

    initial_diameter = valueat(
        geometry.initial_organ_diameter,
        axis_initial_reference_age,
    )
    diameter_ratio = valueat(
        geometry.initial_diameter_ratio_along_growth_unit,
        current_reference_age,
        topology_position,
    )
    current_diameter_variation = valueat(
        geometry.diameter_variation_ratio,
        current_reference_age,
    )
    diameter_parameter_age = current_diameter_variation >= 0 ?
                             axis_initial_reference_age :
                             current_reference_age
    diameter_factor = _maturation_factor(
        index_from_theoretical_end,
        valueat(geometry.diameter_variation_lag, diameter_parameter_age),
        valueat(geometry.diameter_variation_zone, diameter_parameter_age),
        abs(valueat(
            geometry.diameter_variation_ratio,
            diameter_parameter_age,
        )),
    )
    diameter = initial_diameter * diameter_ratio * diameter_factor

    _geometry_input(length, "computed internode length")
    _geometry_input(diameter, "computed internode diameter")
    return InternodeDimensions(length, diameter)
end

internode_dimensions(
    parameters::AMAPSimParameters,
    axis_initial_reference_age::Real,
    current_reference_age::Real,
    topology_position::Real,
    index_from_theoretical_end::Real,
) = internode_dimensions(
    parameters.axis.geometry,
    axis_initial_reference_age,
    current_reference_age,
    topology_position,
    index_from_theoretical_end,
)
