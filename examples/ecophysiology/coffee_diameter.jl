# Irrigated Rubi, harvest S3. One power law for *total* PA2 diameter.
# The primary diameter is a lower bound, including before the first blade.
const S3_MIN_DIAMETER_MM = 1.45

"""
    rubi_branch_diameter_mm(area_cm2)

Estimate primary branch basal diameter from the area of its own leaves
and those on its descendants. Fitted to 237 branch bases on ten trees.
Using this relationship farther up the branch assumes the same taper law.
"""
function rubi_branch_diameter_mm(area_cm2)
    area = GrowthDemandModels._finite_nonnegative(area_cm2, "supported leaf area in cm²")
    return max(S3_MIN_DIAMETER_MM, 3.582806 * (area / 100)^0.2277475)
end

function rubi_section(pa, primary_cm2, supported_m2)
    pa == 2 || return nothing
    diameter_cm = rubi_branch_diameter_mm(supported_m2 * 10_000) / 10
    return max(primary_cm2, π * diameter_cm^2 / 4)
end

use_s3_fit(wood) = !isnothing(wood) && wood.branch_diameter === :rubi_s3

# Maturation reads the initial diameter again. Change the PA2 entry in a
# copy of the input profile so the old 4.5 mm cannot reappear at that step.
function wood_parameters(parameters, wood)
    use_s3_fit(wood) || return parameters
    axis = parameters.axis
    old = axis.geometry.initial_organ_diameter
    values = copy(old.values)
    values[only(findall(==(1), old.positions))] = S3_MIN_DIAMETER_MM / 10  # zero-based PA
    curve = AMAPSim.ParameterCurve(old.positions, values; interpolation=old.interpolation)
    geometry = AMAPSim.ParameterGroup(merge(axis.geometry.values, (initial_organ_diameter=curve,)))
    updated = AMAPSim.AxisParameters(axis.topology, axis.differentiation, axis.growth, geometry)
    return AMAPSimParameters(parameters.source, parameters.initialization, updated,
        parameters.lateral_productions, parameters.legacy)
end

function apply_diameters!(tree, wood)
    use_s3_fit(wood) || return Rubi.apply_coffee_secondary_growth!(tree)
    return AMAPSim.apply_pipe_model!(tree; Rubi.COFFEE_PIPE_MODEL..., section_law=rubi_section)
end

function potential_foliage!(tree, age, view)
    Rubi._realize_coffee_variability!(tree, Rubi.COFFEE_LEAF_TRAIT_DISTRIBUTIONS, view)
    Rubi._apply_leaf_dimensions!(tree, age, view.leaves)
    Rubi._update_coffee_leaf_states!(tree, age, view.leaves)
end

function potential_dimensions!(tree, age, wood)
    potential_foliage!(tree, age, Rubi._coffee_leaf_program_view(tree))
    return apply_diameters!(tree, wood)
end

"""
    harvest_tree(wood; seed=Rubi.CANONICAL_SEED)

Reconstruct one horizon-3 tree with the chosen diameter law before
carbon limitation. Use the same seed to compare standing wood stocks.
"""
function harvest_tree(wood::WoodConstruction; seed=Rubi.CANONICAL_SEED)
    parameters = wood_parameters(Rubi.coffee_parameters(), wood)
    tree = generate_plant(parameters; stage=3, seed, outputs=:none)
    potential_dimensions!(tree, 3, wood)
    return Rubi.reconstruct_coffee_geometry!(tree; parameters, seed)
end
