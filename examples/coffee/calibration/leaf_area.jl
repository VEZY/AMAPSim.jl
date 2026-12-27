"""Fit the gallery's leaf-length multiplier to a published whole-tree mean."""
module RubiLeaves

include(joinpath(@__DIR__, "..", "run.jl"))

# Transform the existing draws so the two ensembles use the same organs and
# the same random variation. Changing the length also updates the pipe demand.
function leaf_rules(scale)
    isfinite(scale) && scale > 0 || throw(ArgumentError("Expected a positive length multiplier"))
    return map(COFFEE_LEAF_TRAIT_DISTRIBUTIONS) do rule
        rule.attribute === :MatureLengthScale || return rule
        AMAPSim.AttributeDistribution(
            rule.attribute, rule.distribution;
            transform=(x, node) -> scale * rule.transform(x, node),
        )
    end
end

function ensemble(scale)
    rules = leaf_rules(scale)
    lengths = Float64[]
    area = 0.0
    for seed in ENSEMBLE_SEEDS
        tree = grow_coffee(FINAL_HORIZON; seed, reconstruct_geometry=false,
                           leaf_trait_distributions=rules).result
        for leaf in _coffee_leaves(tree; active_only=true)
            push!(lengths, leaf[:LeafBladeLength])
            area += leaf[:EstimatedLeafAreaCm2]
        end
    end
    return lengths, area / (10_000 * length(ENSEMBLE_SEEDS))
end

"""
    fit(; target_m2=RUBI_S3_TARGETS.leaf_area_m2.mean)

Scale mature blade length across the 20 gallery trees, then grow them again to
check the mean one-sided leaf area. This single target fixes one parameter.
"""
function fit(; target_m2=RUBI_S3_TARGETS.leaf_area_m2.mean)
    isfinite(target_m2) && target_m2 > 0 || throw(ArgumentError("Expected a positive leaf area"))
    lengths, before_m2 = ensemble(1.0)
    # The allometry is monotone. Solve at fixed architecture without
    # simulating a new random population at every trial.
    area(s) = sum(l -> rubi_leaf_area_cm2(s * l), lengths) / (10_000 * length(ENSEMBLE_SEEDS))
    lo, hi = 0.0, max(1.0, target_m2 / before_m2)
    for _ in 1:55
        mid = (lo + hi) / 2
        if area(mid) < target_m2
            lo = mid
        else
            hi = mid
        end
    end
    scale = (lo + hi) / 2
    adjusted, after_m2 = ensemble(scale)
    @assert adjusted ≈ scale .* lengths
    @assert after_m2 ≈ target_m2
    return (; scale, before_m2, after_m2, trees=length(ENSEMBLE_SEEDS), blades=length(lengths))
end

end
