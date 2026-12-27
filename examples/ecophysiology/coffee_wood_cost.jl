"""
    WoodConstruction(; density_g_cm3=0.608, carbon_fraction=0.4911,
                      growth_multiplier=1.20, branch_diameter=:gallery)

Price each additional cm³ of internode volume. The wood basic density
(Pereira et al. 2014, Table I) and dry-mass carbon fraction (Marroquín
Morales et al. 2024, Table 4) are transfers from arabica stems. DynACof's
resprout multiplier is a provisional allowance for growth respiration.
Use `branch_diameter=:rubi_s3` for the fit to primary branch bases of
irrigated Rubi at the third harvest. Keep the profile fixed throughout a run.
"""
struct WoodConstruction
    density_g_cm3::Float64
    carbon_fraction::Float64
    growth_multiplier::Float64
    branch_diameter::Symbol
    function WoodConstruction(; density_g_cm3=0.608, carbon_fraction=0.4911,
                              growth_multiplier=1.20, branch_diameter=:gallery)
        for value in (density_g_cm3, carbon_fraction, growth_multiplier)
            value isa Real && !(value isa Bool) && isfinite(Float64(value)) && Float64(value) > 0 ||
                throw(ArgumentError("wood traits must be finite and positive"))
        end
        carbon_fraction <= 1 || throw(ArgumentError("carbon fraction cannot exceed one"))
        growth_multiplier >= 1 || throw(ArgumentError("growth multiplier must cover structural carbon"))
        branch_diameter in (:gallery, :rubi_s3) ||
            throw(ArgumentError("choose :gallery or :rubi_s3 for branch_diameter"))
        return new(density_g_cm3, carbon_fraction, growth_multiplier, branch_diameter)
    end
end

function dry_mass_g(model::WoodConstruction, volume_cm3)
    volume = GrowthDemandModels._finite_nonnegative(volume_cm3, "internode volume in cm³")
    return GrowthDemandModels._finite_result(volume * model.density_g_cm3, "wood dry mass")
end
wood_cost_gC(model::WoodConstruction, volume_cm3) =
    GrowthDemandModels.construction_carbon_demand(dry_mass_g(model, volume_cm3),
        model.carbon_fraction * model.growth_multiplier)

# Reconstruction joins successive tip diameters within an axis. The first
# internode of a lateral axis starts with its own diameter.
section_cm2(base, tip) = π * (base^2 + base * tip + tip^2) / 12
volume_cm3(length_cm, base, tip) = length_cm * section_cm2(base, tip)

"""
    wood_inventory(tree, model::WoodConstruction)

Read the standing dry mass of a placed Rubi tree, including its initial
stock. For comparison, keep the same lengths and replace all diameters
with the primary diameters recorded before secondary growth.
"""
function wood_inventory(tree, model::WoodConstruction)
    rows = filter(r -> r.organ_symbol == :Internode, geometry_table(tree))
    sort!(rows; by=r -> (r.axis_id, r.axis_internode_index))
    volume = primary = 0.0
    previous_axis = previous_tip = nothing
    for r in rows
        volume += volume_cm3(r.model_length, r.base_width, r.top_width)
        n = MTG.get_node(tree.topology.scene, r.organ_id)
        tip = n[:PrimaryGrowthDiameter]
        base = r.axis_id == previous_axis ? previous_tip : tip
        primary += volume_cm3(r.model_length, base, tip)
        previous_axis, previous_tip = r.axis_id, tip
    end
    return (; internodes=length(rows), volume_cm3=volume, dry_mass_g=dry_mass_g(model, volume),
        primary_volume_cm3=primary, primary_dry_mass_g=dry_mass_g(model, primary))
end

# The birth transaction uses one minimum cylinder across all woody ages.
# At the 25% elongation floor PA3 is smallest in the gallery, PA2 in the fit.
const EMERGENCE_CM3 = volume_cm3(2.2 * 0.25, 0.28, 0.28)
function emergence_cm3(model::WoodConstruction)
    model.branch_diameter === :gallery && return EMERGENCE_CM3
    d = S3_MIN_DIAMETER_MM / 10
    return volume_cm3(3.3 * 0.25, d, d)
end
organ_costs(leaf, ::Nothing) = organ_costs(leaf)
organ_costs(leaf, model::WoodConstruction) = merge(organ_costs(leaf), (Internode=(
    potential_dry_mass_g=dry_mass_g(model, emergence_cm3(model)),
    construction_cost_gC_per_gDM=model.carbon_fraction * model.growth_multiplier),))

wood_stock(tree) = Dict(MTG.node_id(n) => (length=n[:Length], tip=n[:Width],
    area=n[:PipeModelCrossSectionArea]) for n in Rubi._developed_internodes(tree.topology.scene))

struct WoodDimensions
    length::Float64
    base::Float64
    tip::Float64
end
volume_cm3(d::WoodDimensions) = volume_cm3(d.length, d.base, d.tip)

struct WoodRequest{N}
    node::N
    axis_id::Int
    born::Bool
    start::WoodDimensions
    target::WoodDimensions
    paid_cm3::Float64
end

function wood_requests(tree, opening, model)
    birth_volume = emergence_cm3(model)
    requests = WoodRequest{typeof(tree.topology.scene)}[]
    for axis in Rubi._axes(tree)
        AMAPSim.organ_is_active(axis) || continue
        previous = nothing
        for n in AMAPSim._pipe_model_axis_internodes(axis)
            AMAPSim.organ_is_active(n) || continue
            before = get(opening, MTG.node_id(n), nothing)
            born = isnothing(before)
            tip = born ? n[:PrimaryGrowthDiameter] : before.tip
            base = isnothing(previous) ? tip : previous.start.tip
            length_cm = born ? birth_volume / section_cm2(base, tip) : before.length
            start = WoodDimensions(length_cm, base, tip)
            # Maturation may skip an unchanged age. Preserve the light-adjusted
            # target so deferred elongation can resume even at that same age.
            potential = max(n[:Length], something(n[:WoodPotentialLength], 0.0))
            width = max(tip, n[:PipeModelDiameter])
            target = WoodDimensions(potential, isnothing(previous) ? width : previous.target.tip, width)
            length_cm <= potential + 1e-12 ||
                error("internode $(MTG.node_id(n)) is too small for the Rubi emergence volume")
            paid = born ? birth_volume : volume_cm3(start)
            previous = WoodRequest(n, MTG.node_id(axis), born, start, target, paid)
            push!(requests, previous)
        end
    end
    return requests
end

function dimensions(r, fraction)
    iszero(fraction) && return r.start
    isone(fraction) && return r.target
    interpolate(a, b) = a + fraction * (b - a)
    return WoodDimensions(interpolate(r.start.length, r.target.length),
        interpolate(r.start.base, r.target.base), interpolate(r.start.tip, r.target.tip))
end
extra_cm3(r, f) = max(0.0, volume_cm3(dimensions(r, f)) - r.paid_cm3)
wood_demand(model, requests, f) =
    wood_cost_gC(model, sum(r -> extra_cm3(r, f), requests; init=0.0))

# Reserve a share for both sinks in proportion to their full-size requests.
# Undo the preview's irreversible area floor before rerunning the pipe model
# on funded blades. No placement or light computation occurs in between.
function blade_share(tree, opening, model, demand)
    available = account(tree).remaining_carbon_gC
    (iszero(demand) || iszero(available)) && return 0.0
    apply_diameters!(tree, model)
    requests = wood_requests(tree, opening, model)
    for r in requests
        area = r.born ? π * r.start.tip^2 / 4 : opening[MTG.node_id(r.node)].area
        r.node[:PipeModelCrossSectionArea] = area
    end
    total = demand + wood_demand(model, requests, 1.0)
    return total <= available ? demand : available * (demand / total)
end

# One fraction keeps the basal and distal diameters at every joint equal.
# Volume is monotonic but nonlinear in both dimensions. Search on the
# numeric requests, without mutating the graph or rerunning the pipe model.
function wood_fraction(model, requests, demand, payment)
    payment == demand && return 1.0
    iszero(payment) && return 0.0
    lo, hi = 0.0, 1.0
    for _ in 1:53
        mid = (lo + hi) / 2
        if wood_demand(model, requests, mid) <= payment
            lo = mid
        else
            hi = mid
        end
    end
    return lo
end

function expand_wood!(rows, tree, plant, opening, model, allocator)
    requests = wood_requests(tree, opening, model)
    demand = wood_demand(model, requests, 1.0)
    payment = DynamicPhysiologyModels.fund_expansion!(allocator, account(tree), demand)
    fraction = wood_fraction(model, requests, demand, payment)
    for r in requests
        n = r.node
        organ_id = MTG.node_id(n)
        d = dimensions(r, fraction)
        area = if isone(fraction)
            n[:PipeModelCrossSectionArea]
        elseif !r.born && d.tip == r.start.tip
            opening[organ_id].area
        else
            π * d.tip^2 / 4
        end
        PG.set_growth_attributes!(n, (Length=d.length, Width=d.tip, Thickness=d.tip,
            WoodPotentialLength=r.target.length, PipeModelCrossSectionArea=area,
            PipeModelDiameter=d.tip); bump_scene=false)
        status = PSE.model_status(tree.model, n)
        status.Length = d.length
        status.Width = d.tip
        status.Thickness = d.tip

        r.born || extra_cm3(r, 1.0) > 0 || continue
        opening_volume_cm3 = r.born ? 0.0 : r.paid_cm3
        volume = volume_cm3(d)
        dry_mass_increment_g = dry_mass_g(model, volume - opening_volume_cm3)
        structural_gC = dry_mass_increment_g * model.carbon_fraction
        push!(rows, (; plant, organ_id, axis_id=r.axis_id, opening_volume_cm3,
            volume_cm3=volume, potential_volume_cm3=volume_cm3(r.target),
            length_cm=d.length, potential_length_cm=r.target.length,
            base_cm=d.base, tip_cm=d.tip, dry_mass_increment_g, structural_gC,
            respiration_gC=structural_gC * (model.growth_multiplier - 1),
            emergence_gC=wood_cost_gC(model, r.paid_cm3 - opening_volume_cm3),
            expansion_gC=wood_cost_gC(model, extra_cm3(r, fraction)),
            demand_gC=wood_cost_gC(model, extra_cm3(r, 1.0))))
    end
    PG.bump_scene_version!(tree.topology.scene)
    return tree
end
