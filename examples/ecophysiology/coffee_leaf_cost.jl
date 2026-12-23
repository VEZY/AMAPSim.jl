"""
    LeafConstruction(; sla_m2_kg=10.9, cost_gC_gDM=1.34 * 72 / 180)

Pay for each additional square centimetre of blade. The defaults are
approximate readings for well-watered sun leaves of Catuaí Vermelho IAC 44
(Cavatte et al. 2012, doi:10.1093/jxb/ers027, Figs. 1b and 3a, HH–FC).
The glucose-equivalent construction cost already includes growth respiration.
Use one set of traits throughout a run. Their transfer to Rubi and constancy
during expansion are hypotheses.
"""
struct LeafConstruction
    sla_m2_kg::Float64
    cost_gC_gDM::Float64
    function LeafConstruction(; sla_m2_kg=10.9, cost_gC_gDM=1.34 * 72 / 180)
        for value in (sla_m2_kg, cost_gC_gDM)
            value isa Real && !(value isa Bool) && isfinite(Float64(value)) && Float64(value) > 0 ||
                throw(ArgumentError("SLA and construction cost must be finite and positive"))
        end
        return new(sla_m2_kg, cost_gC_gDM)
    end
end

# Rubi predicts one-sided blade area in cm². Optical exchange uses the
# separate mesh surface. Convert cm² to m² and kg dry matter to grams.
function dry_mass_g(model::LeafConstruction, area_cm2)
    area = GrowthDemandModels._finite_nonnegative(area_cm2, "blade area in cm²")
    return GrowthDemandModels._finite_result(area * 0.1 / model.sla_m2_kg, "blade dry mass")
end
leaf_cost_gC(model::LeafConstruction, area_cm2) =
    GrowthDemandModels.construction_carbon_demand(dry_mass_g(model, area_cm2), model.cost_gC_gDM)

# Before the Leaf exists, only the lower bound is known. The Rubi example
# starts at 35% length with MatureLengthScale in [0.80, 1.06].
const EMERGENCE_CM2 = Rubi.rubi_leaf_area_cm2(Rubi.COFFEE_LEAF_BLADE_LENGTH_CM * 0.35 * 0.80)
organ_costs(::Nothing) = ORGANS
organ_costs(model::LeafConstruction) = merge(ORGANS, (Leaf=(
    potential_dry_mass_g=dry_mass_g(model, EMERGENCE_CM2),
    construction_cost_gC_per_gDM=model.cost_gC_gDM),))

function restrict_blade!(tree, leaf, area)
    # Stable positive root of the Rubi length–area relationship in cm.
    blade = 2 * area / (0.4616 + sqrt(0.4616^2 + 4 * 0.3067 * area))
    maturity = blade / (Rubi.COFFEE_LEAF_BLADE_LENGTH_CM * leaf[:MatureLengthScale])
    total = blade * Rubi.COFFEE_LEAF_TOTAL_LENGTH_CM / Rubi.COFFEE_LEAF_BLADE_LENGTH_CM
    width = Rubi.COFFEE_LEAF_WIDTH_CM * (0.55 + 0.45 * maturity) * leaf[:MatureWidthScale]
    PG.set_growth_attributes!(leaf, (MaturityScale=maturity, LeafBladeLength=blade,
        EstimatedLeafAreaCm2=area, PetioleLength=total-blade, Length=total, Width=width);
        bump_scene=false)
    status = PSE.model_status(tree.model, leaf)
    Rubi._sync_existing_coffee_status_field!(status, Val(:Length), total)
    Rubi._sync_existing_coffee_status_field!(status, Val(:Width), width)
end

function expand_leaves!(rows, tree, plant, target, model, allocator,
                        wood_construction=nothing, opening_wood=nothing)
    view = Rubi._coffee_leaf_program_view(tree)
    leaves = view.leaves
    opening = [leaf[:EstimatedLeafAreaCm2] for leaf in leaves]
    Rubi._realize_coffee_variability!(tree, Rubi.COFFEE_LEAF_TRAIT_DISTRIBUTIONS, view)
    Rubi._apply_leaf_dimensions!(tree, target, leaves)
    Rubi._update_coffee_leaf_states!(tree, target, leaves)

    requests = map(leaves, opening) do leaf, before
        paid = something(before, EMERGENCE_CM2)
        potential = leaf[:EstimatedLeafAreaCm2]
        potential >= paid || error("Rubi potential area fell below the funded area")
        # Keep the last funded area of fallen leaves for irreversible wood growth.
        if !AMAPSim.organ_is_active(leaf) && potential > paid
            restrict_blade!(tree, leaf, paid)
            potential = paid
        end
        extra = potential - paid
        (; leaf, before, paid, potential, extra)
    end
    demand = leaf_cost_gC(model, sum(r -> r.extra, requests; init=0.0))
    request = isnothing(wood_construction) ? demand :
        blade_share(tree, opening_wood, wood_construction, demand)
    payment = DynamicPhysiologyModels.fund_expansion!(allocator, account(tree), request)
    fraction = iszero(demand) ? 0.0 : payment / demand
    for r in requests
        area = if iszero(r.extra)
            r.paid
        elseif fraction == 1
            r.potential
        else
            min(r.potential, r.paid + fraction * r.extra)
        end
        area == r.potential || restrict_blade!(tree, r.leaf, area)
        isnothing(r.before) || r.extra > 0 || continue
        opening_cm2 = something(r.before, 0.0)
        push!(rows, (; plant, organ_id=MTG.node_id(r.leaf), opening_cm2, area_cm2=area,
            potential_cm2=r.potential, dry_mass_increment_g=dry_mass_g(model, area-opening_cm2),
            emergence_gC=leaf_cost_gC(model, r.paid-opening_cm2),
            expansion_gC=leaf_cost_gC(model, area-r.paid),
            demand_gC=leaf_cost_gC(model, r.extra)))
    end
    # Only funded surfaces may determine branch diameters or cast shadows.
    PG.bump_scene_version!(tree.topology.scene)
    return Rubi.apply_coffee_secondary_growth!(tree)
end
