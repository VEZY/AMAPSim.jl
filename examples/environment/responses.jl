module EnvironmentResponses

using LinearAlgebra: cross, dot, norm, normalize

# Experimental laws for one growth increment. Positions are in metres,
# angles in radians, forces in N. All inputs refer to the same frozen scene.
function unit(v)
    length(v) == 3 && all(isfinite, v) && norm(v) > 0 ||
        throw(ArgumentError("expected a finite nonzero 3D direction"))
    return normalize(collect(Float64, v))
end

"""Average incident directions for an experiment with a prescribed set of beams."""
function light_vector(directions, irradiances)
    length(directions) == length(irradiances) || throw(DimensionMismatch("one weight per direction"))
    light = zeros(3)
    for (direction, energy) in zip(directions, irradiances)
        isfinite(energy) && energy >= 0 || throw(DomainError(energy, "invalid irradiance"))
        light .+= energy .* unit(direction)
    end
    total = sum(irradiances)
    total > 0 && (light ./= total)
    return light
end

turn(tangent, directions, irradiances; kwargs...) =
    turn(tangent, light_vector(directions, irradiances); kwargs...)

"""Bend the next increment toward the incident PAR vector, within a turn budget."""
function turn(tangent, light; sensitivity, max_turn,
              target=tangent, restoring=0.0, previous_turn=zeros(3), straightening=0.0)
    all(x -> isfinite(x) && x >= 0, (sensitivity, restoring, straightening)) &&
        0 <= max_turn <= π || throw(ArgumentError("invalid turn sensitivity or limit"))
    length(light) == 3 && all(isfinite, light) && norm(light) <= 1 + 1e-8 ||
        throw(ArgumentError("expected a finite mean PAR vector of norm at most one"))
    t = unit(tangent)
    # Keep the magnitude of the resultant. An almost balanced sky should
    # produce an almost zero response, even if it has a well-defined azimuth.
    signal = sensitivity * light + restoring * unit(target) - straightening * previous_turn
    lateral = signal - dot(t, signal) * t
    amplitude = norm(lateral)
    amplitude <= eps(Float64) && return t
    angle = min(amplitude, max_turn)
    return cos(angle) * t + (sin(angle) / amplitude) * lateral
end

"""Fraction of a potential growth increment under a saturating light response."""
function vigor(irradiance, half_saturation)
    isfinite(irradiance) && irradiance >= 0 || throw(DomainError(irradiance))
    isfinite(half_saturation) && half_saturation > 0 || throw(DomainError(half_saturation))
    return irradiance / (irradiance + half_saturation)
end

"""
    shoot_response(par; reference_par=400.0, half_saturation=200.0, residual=0.25)

Map total incident PAR (W/m²) to relative shoot vigor and a fraction of
potential internode length. The reference irradiance stays fixed when
the sky dims. A positive residual keeps the segment defined in darkness.
These are illustrative parameters, independent of the light solver.
"""
function shoot_response(par; reference_par=400.0, half_saturation=200.0, residual=0.25)
    isfinite(reference_par) && reference_par > 0 ||
        throw(DomainError(reference_par, "positive reference PAR required"))
    isfinite(half_saturation) && half_saturation > 0 ||
        throw(DomainError(half_saturation, "positive half-saturation PAR required"))
    0 < residual <= 1 || throw(DomainError(residual, "residual must be in (0, 1]"))
    relative = min(1.0, vigor(par, half_saturation) / vigor(reference_par, half_saturation))
    return (vigor=relative, factor=residual + (1 - residual) * relative)
end

# Exact point-to-capsule distance. The reference experiment is small enough
# to test every segment. A grid can later prune candidates without changing it.
function clearance(point, segment)
    span = segment.tip - segment.base
    length2 = dot(span, span)
    u = iszero(length2) ? 0.0 : clamp(dot(point - segment.base, span) / length2, 0, 1)
    return norm(point - (segment.base + u * span)) - segment.radius
end

"""Evaluate all buds before applying decisions. Waiting is measured in growth steps."""
function compete(buds, stems; gap, max_wait)
    isfinite(gap) && gap >= 0 && max_wait isa Integer && max_wait > 0 ||
        throw(ArgumentError("invalid clearance or waiting time"))
    return map(buds) do bud
        bud.state === :dead && return bud
        blocked = any(s -> s.plant != bud.plant && clearance(bud.point, s) <= gap, stems)
        waits = blocked ? bud.waits + 1 : 0
        state = waits >= max_wait ? :dead : blocked ? :waiting : :active
        merge(bud, (; waits, state))
    end
end

"""Static drag at constant local velocity in m/s, with projected area in m²."""
function drag(velocity, projected_area; density=1.225, coefficient=1.0)
    all(x -> isfinite(x) && x >= 0, (density, coefficient, projected_area)) &&
        length(velocity) == 3 && all(isfinite, velocity) || throw(ArgumentError("invalid drag inputs"))
    return (0.5 * density * coefficient * projected_area * norm(velocity)) * velocity
end

"""Small-deflection cantilever under a transverse tip load. SI units."""
function bend(force, tangent, span, diameter, modulus)
    all(x -> isfinite(x) && x > 0, (span, diameter, modulus)) ||
        throw(ArgumentError("invalid beam properties"))
    t = unit(tangent)
    transverse = force - dot(t, force) * t
    inertia = π * diameter^4 / 64
    displacement = transverse * (span^3 / (3 * modulus * inertia))
    norm(displacement) <= 0.1 * span || throw(DomainError(norm(displacement),
        "deflection exceeds the small-deflection experiment's limit"))
    strain = norm(transverse) * span * diameter / (2 * modulus * inertia)
    return (; displacement, strain)
end

"""Illustrative strain memory and multipliers for future increments only."""
function acclimate(memory, strain; retention, scale, axial, radial)
    all(x -> isfinite(x) && x >= 0, (memory, strain, radial)) &&
        0 <= retention < 1 && isfinite(scale) && scale > 0 && 0 <= axial <= 1 ||
        throw(ArgumentError("invalid strain response"))
    updated = retention * memory + (1 - retention) * strain
    dose = updated / (scale + updated)
    return (memory=updated, elongation=1 - axial * dose, thickening=1 + radial * dose)
end

end
