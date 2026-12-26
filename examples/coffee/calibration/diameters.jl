"""Diameter laws shared by the standalone group fit and individual-tree replay."""
module RubiDiameters

const D0 = 1.45
const LAWS = (:gallery, :term, :proportional, :section, :floor, :bend)
const INITIAL = (
    gallery=Float64[], term=Float64[], proportional=[10.0], section=[10.0, 0.5],
    fixed=[10.0, 0.5], floor=[3.55, 0.2], bend=[42.0, 0.02],
    linear=[2.0, 4.0], power=[1.5, 10.0, 0.5],
)

"""Predict basal diameter in mm from supported blade area in cm²."""
function predict(law::Symbol, area, p)
    x = area / 100
    if law === :gallery || law === :term
        added = 400 / π * 2.400041799384522 * (area / 1e4)^0.8250499944422907
        return sqrt((law === :gallery ? 4.5^2 : 0.0) + added)
    elseif law === :proportional
        return sqrt(D0^2 + p[1] * x)
    elseif law === :section || law === :fixed
        return sqrt(D0^2 + p[1] * x^p[2])
    elseif law === :floor
        return max(D0, p[1] * x^p[2])
    elseif law === :bend
        return sqrt(D0^2 + (4^2 - D0^2) * area / (area + p[1]) + p[2] * area)
    elseif law === :linear
        return sqrt(p[1]^2 + p[2] * x)
    elseif law === :power
        return sqrt(p[1]^2 + p[2] * x^p[3])
    end
    throw(ArgumentError("Unknown diameter law $law"))
end

# Nelder–Mead works across the kink at D0. Stop on simplex size, which is
# independent of the scale of the objective or the number of observations.
function minimize(f, start; maxiter=2000, tol=1e-10)
    x = collect(Float64, start)
    n = length(x)
    simplex = [copy(x) for _ in 1:n+1]
    for i in 1:n
        simplex[i+1][i] += 0.1 * max(1.0, abs(x[i]))
    end
    score(v) = (s = f(v); isfinite(s) ? Float64(s) : Inf)
    loss = score.(simplex)
    any(isfinite, loss) || throw(ArgumentError("No feasible starting point"))
    for _ in 1:maxiter
        order = sortperm(loss)
        best = simplex[first(order)]
        worst = last(order)
        all(v -> maximum(abs, v - best) <= tol * (1 + maximum(abs, best)), simplex) &&
            return best
        center = sum(simplex[order[1:n]]) / n
        reflected = 2center - simplex[worst]
        value = score(reflected)
        if value < loss[first(order)]
            expanded = 2reflected - center
            e = score(expanded)
            if e < value
                reflected, value = expanded, e
            end
        elseif value >= loss[order[n]]
            # Contract towards whichever candidate is closer in objective.
            if value >= loss[worst]
                reflected, value = simplex[worst], loss[worst]
            end
            contracted = (center + reflected) / 2
            c = score(contracted)
            if c >= value
                for i in order[2:end]
                    simplex[i] = (simplex[i] + best) / 2
                    loss[i] = score(simplex[i])
                end
                continue
            end
            reflected, value = contracted, c
        end
        simplex[worst], loss[worst] = reflected, value
    end
    error("Nelder–Mead failed to converge in $maxiter iterations")
end

"""
    fit(law, area_cm2, diameter_mm, weights)

Minimize weighted mean squared error in diameter, even for laws expressed in
cross-sectional area. Fit in log coordinates so all coefficients stay positive.
"""
function fit(law::Symbol, x, y, w)
    haskey(INITIAL, law) || throw(ArgumentError("Unknown diameter law $law"))
    length(x) == length(y) == length(w) || throw(DimensionMismatch("Unequal input lengths"))
    isempty(x) && throw(ArgumentError("No branches to fit"))
    all(a -> isfinite(a) && a >= 0, x) || throw(ArgumentError("Invalid area in cm²"))
    all(d -> isfinite(d) && d > 0, y) || throw(ArgumentError("Invalid diameter in mm"))
    all(v -> isfinite(v) && v >= 0, w) && maximum(w) > 0 ||
        throw(ArgumentError("Supply nonnegative weights with a positive sum"))
    initial = INITIAL[law]
    isempty(initial) && return Float64[]
    weights = collect(Float64, w) ./ maximum(w)
    weights ./= sum(weights)
    # Keep trial curves on a comparable domain even for very small shoots.
    # This avoids starting all predictions on the flat part of the floor law.
    scale = maximum(x) / 100
    scale > 0 || throw(ArgumentError("At least one positive area is needed"))
    area = x ./ scale
    function loss(logp)
        p = exp.(logp)
        return sum(weights[i] * (predict(law, area[i], p) - y[i])^2 for i in eachindex(x, y, w))
    end
    p = exp.(minimize(loss, log.(initial)))
    # Convert coefficients back to the original area units.
    if law === :bend
        p[1] *= scale
        p[2] /= scale
    else
        i = law in (:linear, :power) ? 2 : 1
        exponent = law in (:proportional, :linear) ? 1.0 : p[end]
        p[i] /= scale^exponent
    end
    return p
end

end
