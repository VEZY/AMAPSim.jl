"""Length and top diameter computed for one realized AMAPSim internode."""
struct InternodeDimensions{T<:Real}
    length::T
    diameter::T
end

"""
    SympodialTransition(deviates, planar)

Result of one legacy sympody trial. `planar` records the mode encoded by a
negative source probability and remains meaningful even when the Bernoulli
trial does not produce a deviation.
"""
struct SympodialTransition
    deviates::Bool
    planar::Bool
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

"""
    sample_sympodial_transition(rng, signed_probability; policy=StandardSampling())

Sample the source sympody law. The absolute value is the Bernoulli probability;
a negative sign requests a deviation constrained to one persistent plane.
"""
function sample_sympodial_transition(
    rng::AbstractRNG,
    signed_probability::Real;
    policy::AbstractSamplingPolicy=StandardSampling(),
)
    isfinite(signed_probability) || throw(ArgumentError(
        "signed sympodial probability must be finite",
    ))
    -1 <= signed_probability <= 1 || throw(DomainError(
        signed_probability,
        "signed sympodial probability must lie between minus one and one",
    ))
    probability = abs(signed_probability)
    return SympodialTransition(
        sample_bernoulli(rng, probability; policy),
        signed_probability < 0,
    )
end

"""
    sample_sympodial_direction_sign(rng; policy=StandardSampling())

Sample the source's equiprobable direction sign for one realized sympodial
deviation. The geometry stream is intentionally supplied separately from the
bud-development stream. The result is either `-1` or `1` and consumes exactly
one Bernoulli trial.
"""
function sample_sympodial_direction_sign(
    rng::AbstractRNG;
    policy::AbstractSamplingPolicy=StandardSampling(),
)
    return sample_bernoulli(rng, 0.5; policy) ? -1 : 1
end

"""
    sympodial_angle(geometry, reference_age, index_from_theoretical_end)

Compute the signed sympodial deviation angle at a unit boundary. The angle
changes linearly from `initial_sympodial_angle` at the theoretical tip to
`final_sympodial_angle` across `sympodial_angle_variation_zone`, then remains
at the final value. All angles are in radians and parameter coordinates are
zero based.
"""
function sympodial_angle(
    geometry::ParameterGroup,
    reference_age::Real,
    index_from_theoretical_end::Real,
)
    _geometry_input(reference_age, "sympodial reference age")
    _geometry_input(
        index_from_theoretical_end,
        "sympodial index from theoretical end",
    )
    initial_angle = valueat(geometry.initial_sympodial_angle, reference_age)
    final_angle = valueat(geometry.final_sympodial_angle, reference_age)
    variation_zone = valueat(
        geometry.sympodial_angle_variation_zone,
        reference_age,
    )
    all(isfinite, (initial_angle, final_angle, variation_zone)) || throw(
        ArgumentError("sympodial angle parameters must be finite"),
    )
    variation_zone >= 0 || throw(DomainError(
        variation_zone,
        "sympodial angle variation zone cannot be negative",
    ))
    if index_from_theoretical_end < variation_zone
        progress = index_from_theoretical_end / variation_zone
        return initial_angle * (one(progress) - progress) + final_angle * progress
    end
    return variation_zone > 0 ? final_angle : initial_angle
end

sympodial_angle(
    parameters::AMAPSimParameters,
    reference_age::Real,
    index_from_theoretical_end::Real,
) = sympodial_angle(
    parameters.axis.geometry,
    reference_age,
    index_from_theoretical_end,
)

"""
    advance_phyllotaxy(current_angle, lateral, bearer_growth_unit_physiological_age)

Advance one lateral production's cumulative phyllotaxy after a bearer
internode. The inspected source indexes this particular curve with the growth
unit's one-based physiological age.
"""
function advance_phyllotaxy(
    current_angle::Real,
    lateral::LateralProductionParameters,
    bearer_growth_unit_physiological_age::Real,
)
    isfinite(current_angle) || throw(ArgumentError(
        "current phyllotaxy angle must be finite",
    ))
    _geometry_input(
        bearer_growth_unit_physiological_age,
        "bearer growth-unit physiological age",
    )
    step = valueat(
        lateral.global_parameters.phyllotaxy_angle,
        bearer_growth_unit_physiological_age,
    )
    isfinite(step) || throw(ArgumentError("phyllotaxy step must be finite"))
    return current_angle + step
end

"""
    branch_azimuth(
        current_phyllotaxy, lateral, bearer_reference_age, slot, slot_count;
        initial_angle=0,
    )

Compute a child axis's normalized azimuth from the bearer's accumulated
phyllotaxy, the lateral production's phase angle, and its one-based position in
the axillary whorl. The result is in radians in `[0, 2π)`.
"""
function branch_azimuth(
    current_phyllotaxy::Real,
    lateral::LateralProductionParameters,
    bearer_reference_age::Real,
    slot::Integer,
    slot_count::Integer;
    initial_angle::Real=0.0,
)
    isfinite(current_phyllotaxy) || throw(ArgumentError(
        "current phyllotaxy angle must be finite",
    ))
    isfinite(initial_angle) || throw(ArgumentError(
        "initial phyllotaxy angle must be finite",
    ))
    _geometry_input(bearer_reference_age, "bearer reference age")
    slot_count > 0 || throw(DomainError(
        slot_count,
        "axillary whorl size must be positive",
    ))
    1 <= slot <= slot_count || throw(DomainError(
        slot,
        "axillary whorl slot must lie between one and the whorl size",
    ))
    phase = valueat(
        lateral.global_parameters.axillary_phase_angle,
        bearer_reference_age,
    )
    isfinite(phase) || throw(ArgumentError("axillary phase angle must be finite"))
    within_whorl = 2π * (slot - 1) / slot_count
    return mod(initial_angle + current_phyllotaxy + phase + within_whorl, 2π)
end

function _legacy_truncated_linear(
    first_position,
    first_value,
    last_position,
    last_value,
    position,
)
    first_position == last_position && return max(last_value, first_value)
    if last_position < first_position
        first_position, last_position = last_position, first_position
        first_value, last_value = last_value, first_value
    end
    position < first_position && return last_value
    position > last_position && return first_value
    weight = (position - first_position) / (last_position - first_position)
    return (one(weight) - weight) * last_value + weight * first_value
end

"""
    branch_insertion_angle(geometry, child_initial_reference_age, position_from_tip)

Compute the source insertion-angle maturation for a child axis. The unaged
angle is `initial_organ_insertion_angle`; after the configured lag it changes
linearly to that angle multiplied by `insertion_angle_variation_ratio`, then
stays at the mature value. `position_from_tip` is the caller's legacy
growth-unit position and may be negative for a newly delayed branch.
"""
function branch_insertion_angle(
    geometry::ParameterGroup,
    child_initial_reference_age::Real,
    position_from_tip::Real,
)
    _geometry_input(child_initial_reference_age, "child initial reference age")
    isfinite(position_from_tip) || throw(ArgumentError(
        "insertion-angle position from tip must be finite",
    ))
    initial_angle = valueat(
        geometry.initial_organ_insertion_angle,
        child_initial_reference_age,
    )
    variation_ratio = valueat(
        geometry.insertion_angle_variation_ratio,
        child_initial_reference_age,
    )
    lag = valueat(
        geometry.insertion_angle_variation_lag,
        child_initial_reference_age,
    )
    all(isfinite, (initial_angle, variation_ratio, lag)) || throw(ArgumentError(
        "insertion-angle parameters must be finite",
    ))
    mature_angle = initial_angle * variation_ratio
    position_from_tip > lag || return initial_angle
    interpolation_lag = _truncate_parameter_integer(
        lag,
        "insertion-angle variation lag",
    )
    interpolation_end = _truncate_parameter_integer(
        valueat(
            geometry.insertion_angle_variation_zone,
            child_initial_reference_age,
        ),
        "insertion-angle variation zone",
    )
    position = _truncate_parameter_integer(
        position_from_tip,
        "insertion-angle position from tip",
    )
    return _legacy_truncated_linear(
        interpolation_lag,
        mature_angle,
        interpolation_end,
        initial_angle,
        position,
    )
end

branch_insertion_angle(
    parameters::AMAPSimParameters,
    child_initial_reference_age::Real,
    position_from_tip::Real,
) = branch_insertion_angle(
    parameters.axis.geometry,
    child_initial_reference_age,
    position_from_tip,
)
