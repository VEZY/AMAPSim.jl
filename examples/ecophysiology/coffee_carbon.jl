"""Two Rubi coffee trees sharing the sky and paying for growth independently."""
module CoffeeCarbon

using AMAPSim
using Dates
using PlantBiophysics: Fvcb, Medlyn
using PlantMeteo: Atmosphere
using PlantSimEngine: ModelSpec, One, Many, Self, HoldLast
import PlantSimEngine as PSE
import ArchimedLight as AL
import MultiScaleTreeGraph as MTG
import PlantGeom as PG

include("coffee_light_model.jl")
include("dynamic_models.jl")
using .DynamicPhysiologyModels
using .DynamicPhysiologyModels.GrowthDemandModels: MassConstructionDemand

const Light = CoffeeLightModel
const C = Light.CoffeePhototropism
const Rubi = C.Rubi
const MAX_ITERATIONS = 100
const TEMPERATURE_TOLERANCE_C = 0.05

# Authored potential dry masses per new organ. Existing organs are the opening
# stock, so their construction is outside the simulated carbon budget.
const ORGANS = (
    Internode=(potential_dry_mass_g=0.02, construction_cost_gC_per_gDM=0.5),
    Leaf=(potential_dry_mass_g=0.01, construction_cost_gC_per_gDM=0.5),
)
struct EstablishedDemand{M} <: PSE.Examples.AbstractCarbon_DemandModel
    stock::M
    new::M
end
PSE.inputs_(m::EstablishedDemand) = merge(PSE.inputs_(m.new), (establishing=PSE.Default(true),))
PSE.outputs_(m::EstablishedDemand) = PSE.outputs_(m.new)
PSE.variable_contracts_(m::EstablishedDemand) = PSE.variable_contracts_(m.new)
function PSE.run!(m::EstablishedDemand, status, environment, constants, context)
    # A lateral event may carry a botanical date earlier than its realization.
    # Only the initial advance is exempt from payment, regardless of that date.
    demand = status.establishing ? m.stock : m.new
    return PSE.run!(demand, status, environment, constants, context)
end

own(app, var) = One(within=Self(), application=app, var=var, policy=HoldLast())
account(tree) = PSE.model_status(tree.model, tree.topology.plant)

function establish(stage, x_m, reserve)
    parameters = Rubi.coffee_parameters()
    seed = UInt64(Rubi.CANONICAL_SEED)
    topology = build_initial_topology(parameters; position=(100 * x_m, 0., 0.))
    topology.plant[:cumulative_carbon_supply_gC] = 0.0
    topology.plant[:cumulative_carbon_loss_gC] = 0.0
    stock = map(o -> merge(o, (potential_dry_mass_g=0.0,)), ORGANS)
    demand = EstablishedDemand(MassConstructionDemand(organs=stock),
        MassConstructionDemand(organs=ORGANS))
    allocation = PhotosyntheticReserveAllocation(initial_reserve_gC=reserve)
    applications = (
        ModelSpec(demand; name=:growth_demand, on=Many(scale=:Plant),
            inputs=(growth_intents=own(:architecture_development, :growth_intents),)),
        ModelSpec(allocation; name=:growth_allocation, on=Many(scale=:Plant),
            inputs=(growth_intents=own(:architecture_development, :growth_intents),
                realized_growth_intents=own(:architecture_development, :realized_growth_intents),
                demand_history=own(:growth_demand, :demand_history))),
    )
    model = build_model(topology; parameters, seed, development_increment=0.0, applications,
        before_growth_calls=(growth_demand=One(within=Self(), application=:growth_demand),),
        growth_allocation_call=One(within=Self(), application=:growth_allocation))
    simulation = advance_to!(model, stage; outputs=:none)
    PSE.model_status(model, topology.plant).establishing = false
    topology.plant[:Stage] = stage
    tree = AMAPSim.GeneratedPlant(parameters, topology, model, simulation, stage, seed)
    Rubi.finalize_coffee!(tree, stage)
    return C.place!(tree)
end

function weather(step, par)
    row = Atmosphere(date=DateTime(2023, 6, 21, 10) + Hour(step - 1),
        duration=Hour(1), T=25.0, Wind=2.0, P=101.3, Rh=0.65, Cₐ=400.0,
        Ri_PAR_f=Float64(par), Ri_NIR_f=0.55 * par,
        sun_azimuth_deg=270.0, sun_elevation_deg=45.0, direct_fraction=0.65)
    return merge(NamedTuple(row), (duration_seconds=3600.0,))
end

function exchange(s)
    s.iter < MAX_ITERATIONS || error("Monteith failed to converge before growth")
    return (; aPPFD=s.aPPFD, area_m2=s.area_m2, sky_fraction=s.sky_fraction,
        Ra_SW_f=s.Ra_SW_f, d=s.d, Tₗ=s.Tₗ, A=s.A, Rn=s.Rn, H=s.H, λE=s.λE,
        iterations=s.iter, carbon_step_gC=s.carbon_step_gC)
end

function optical_options(pixel_size_m; cache_radiation=false)
    return AL.LightOptions(; turtle_sectors=16, all_in_turtle=false, pixel_size=pixel_size_m,
        toricity=false, scattering=false, nir_interception=true, include_sky_fraction=true,
        cache_radiation, cache_pixel_table=false)
end

function exchange_model(sim, plants, forcing)
    scene = sim.scene
    writer = Light.light_writer(sim, (:aPPFD, :Ra_SW_f, :sky_fraction, :area))
    applications = (
        writer,
        ModelSpec(LeafDimension(); name=:leaf_dimensions, on=Many(scale=:Leaf)),
        ModelSpec(SurfaceEnergyBalance(maxiter=MAX_ITERATIONS, ΔT=TEMPERATURE_TOLERANCE_C);
            name=:energy_balance, on=Many(scale=:Leaf),
            inputs=(d=own(:leaf_dimensions, :d), Ra_SW_f=own(:archimed_light, :Ra_SW_f),
                    sky_fraction=own(:archimed_light, :sky_fraction)),
            calls=(photosynthesis=One(within=Self(), application=:photosynthesis),)),
        ModelSpec(Fvcb(VcMaxRef=80.0, JMaxRef=140.0, RdRef=1.0);
            name=:photosynthesis, on=Many(scale=:Leaf),
            inputs=(aPPFD=own(:archimed_light, :aPPFD),),
            calls=(stomatal_conductance=One(within=Self(), application=:stomatal_conductance),)),
        ModelSpec(Medlyn(0.03, 12.0); name=:stomatal_conductance, on=Many(scale=:Leaf)),
        ModelSpec(LeafNetCarbon(); name=:leaf_carbon, on=Many(scale=:Leaf),
            inputs=(A=own(:energy_balance, :A), area_m2=own(:archimed_light, :area))),
    )
    widths = Dict((i, MTG.node_id(n)) => n[:Width] for (i, tree) in enumerate(plants)
        for n in MTG.traverse(tree.topology.plant, identity)
        if MTG.symbol(n) === :Leaf && PG.has_geometry(n))
    function initial(node)
        MTG.symbol(node) === :Leaf || return PSE.Status()
        root = parent(node)
        return PSE.Status(Width=widths[(root[:coffee_plant], root[:coffee_organ])])
    end
    runtime = PSE.CompositeModel(scene.mtg; applications, environment=forcing, status=initial)
    return runtime, widths
end

function collect_exchange(runtime, scene, tips, widths)
    readings = Light.readings(runtime, scene, tips; leaf_record=exchange)
    owners = [(r.plant, r.organ_id) for r in readings.leaves]
    length(owners) == length(widths) && Set(owners) == keys(widths) ||
        error("each active Rubi leaf must receive exactly one light and carbon record")
    return readings
end

function sample(plants, forcing; pixel_size_m=0.001, domain=(-2., -2., 2., 2.))
    tips = [t for (i, tree) in enumerate(plants) for t in C.apices(tree, i)]
    scene = C.light_scene(plants, tips; domain)
    sim = Light.light_simulation(scene, optical_options(pixel_size_m))
    runtime, widths = exchange_model(sim, plants, forcing)
    PSE.run!(runtime; outputs=:none)
    return collect_exchange(runtime, scene, tips, widths)
end

# All exchanges are frozen before either plant changes the shared canopy.
function grow!(tree, plant, target, sample, sensitivity, elongation)
    s = account(tree)
    opening_gC = s.remaining_carbon_gC
    spent = s.spent_carbon_gC
    paid = length(s.allocation_history)
    fluxes = [r.carbon_step_gC for r in sample.leaves if r.plant == plant]
    gain_gC = sum(c -> max(c, 0.0), fluxes; init=0.0)
    loss_gC = sum(c -> max(-c, 0.0), fluxes; init=0.0)
    s.cumulative_carbon_supply_gC += gain_gC
    s.cumulative_carbon_loss_gC += loss_gC
    growth = C._grow!(tree, plant, target, sample.measurements, sensitivity, 0.2,
        elongation, C.EnvironmentResponses.shoot_response)
    # Settlements include all newly constructed organs, even those with no
    # apical reading. The growth table records only measured extensions.
    made = s.allocation_history[paid+1:end]
    budget = (; plant, opening_gC, gain_gC, loss_gC, net_gC=gain_gC-loss_gC,
        construction_gC=s.spent_carbon_gC-spent, reserve_gC=s.remaining_carbon_gC,
        new_leaves=count(r -> r.organ_symbol === :Leaf, made),
        new_internodes=count(r -> r.organ_symbol === :Internode, made),
        pending=length(s.pending_growth_plans))
    return (; growth, budget)
end

"""
    run_example(; par=(400., 400., 400., 400.), reserves_gC=(0.04, 0.04),
                  neighbour_x_m=0.20, sensitivity=0.3, elongation=true)

Start two Rubi trees at stages 1 and 2. Each PAR value (W m⁻²) drives one
hour of leaf exchange and 1/16 virtual stage of development. Both budgets
exclude the organs already present. Set `neighbour_x_m=nothing` and supply
one reserve for an isolated control. These are illustrative parameters.
"""
function run_example(; par=(400., 400., 400., 400.), reserves_gC=(0.04, 0.04),
                     neighbour_x_m=0.20, sensitivity=0.3, elongation=true)
    valid(x) = x isa Real && !(x isa Bool) && isfinite(x) && x >= 0
    par isa Union{Tuple,AbstractVector} && !isempty(par) && all(valid, par) ||
        throw(ArgumentError("provide a sequence of finite nonnegative PAR values"))
    valid(sensitivity) || throw(ArgumentError("invalid turn sensitivity"))
    isnothing(neighbour_x_m) || (neighbour_x_m isa Real && !(neighbour_x_m isa Bool) &&
        isfinite(neighbour_x_m) && !iszero(neighbour_x_m)) ||
        throw(ArgumentError("use a nonzero neighbour offset in metres or nothing"))
    positions = isnothing(neighbour_x_m) ? (0.0,) : (0.0, neighbour_x_m)
    reserves_gC isa Union{Tuple,AbstractVector} && length(reserves_gC) == length(positions) &&
        all(valid, reserves_gC) ||
        throw(ArgumentError("provide a nonnegative initial reserve for each plant"))
    plants = ntuple(i -> establish(i, positions[i], Float64(reserves_gC[i])), length(positions))
    frames = map(enumerate(par)) do (step, irradiance)
        forcing = weather(step, irradiance)
        sampled_at = map(tree -> tree.requested_stage + (step-1) * C.DT, plants)
        ages = sampled_at .+ C.DT
        readings = sample(plants, forcing)
        results = ntuple(i -> grow!(plants[i], i, ages[i], readings, sensitivity, elongation),
            length(plants))
        (; step, forcing, sampled_at, ages, readings...,
           budgets=map(r -> r.budget, results), growth=reduce(vcat, map(r -> r.growth, results)))
    end
    return (; plants, frames)
end

end # module
