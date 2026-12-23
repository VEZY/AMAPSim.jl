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
using .DynamicPhysiologyModels.GrowthDemandModels: MassConstructionDemand,
    FixedDevelopmentRate, ThermalDevelopment

const Light = CoffeeLightModel
const C = Light.CoffeePhototropism
const Rubi = C.Rubi
const MAX_ITERATIONS = 100
const TEMPERATURE_TOLERANCE_C = 0.05
const ACCELERATED_CLOCK = FixedDevelopmentRate(rate_per_second=C.DT / 3600)

include("coffee_development.jl")

# Authored potential dry masses per new organ. Existing organs are the opening
# stock, so their construction is outside the simulated carbon budget.
const ORGANS = (
    Internode=(potential_dry_mass_g=0.02, construction_cost_gC_per_gDM=0.5),
    Leaf=(potential_dry_mass_g=0.01, construction_cost_gC_per_gDM=0.5),
)
include("coffee_leaf_cost.jl")
include("coffee_wood_cost.jl")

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

function establish(stage, x_m, allocation, parameters, leaf_construction, wood_construction=nothing)
    seed = UInt64(Rubi.CANONICAL_SEED)
    topology = build_initial_topology(parameters; position=(100 * x_m, 0., 0.))
    topology.plant[:cumulative_carbon_supply_gC] = 0.0
    topology.plant[:cumulative_carbon_loss_gC] = 0.0
    organs = organ_costs(leaf_construction, wood_construction)
    stock = map(o -> merge(o, (potential_dry_mass_g=0.0,)), organs)
    demand = EstablishedDemand(MassConstructionDemand(organs=stock),
        MassConstructionDemand(organs=organs))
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

function weather(step, par, temperature_C)
    row = Atmosphere(date=DateTime(2023, 6, 21, 10) + Hour(step - 1),
        duration=Hour(1), T=Float64(temperature_C), Wind=2.0, P=101.3, Rh=0.65, Cₐ=400.0,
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

function sample(plants, forcing)
    tips = [t for (i, tree) in enumerate(plants) for t in C.apices(tree, i)]
    scene = C.light_scene(plants, tips)
    options = AL.LightOptions(; turtle_sectors=16, all_in_turtle=false, pixel_size=0.001,
        toricity=false, scattering=false, nir_interception=true, include_sky_fraction=true,
        cache_radiation=false, cache_pixel_table=false)
    sim = Light.light_simulation(scene, options)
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
    PSE.run!(runtime; outputs=:none)
    readings = Light.readings(runtime, scene, tips; leaf_record=exchange)
    owners = [(r.plant, r.organ_id) for r in readings.leaves]
    length(owners) == length(widths) && Set(owners) == keys(widths) ||
        error("each active Rubi leaf must receive exactly one light and carbon record")
    return readings
end

# All exchanges are frozen before either plant changes the shared canopy.
function grow!(tree, plant, target, sample, sensitivity, elongation, leaf_construction, allocator,
               wood_construction=nothing)
    s = account(tree)
    opening_gC = s.remaining_carbon_gC
    spent = s.spent_carbon_gC
    expanded = s.spent_expansion_gC
    paid = length(s.allocation_history)
    fluxes = [r.carbon_step_gC for r in sample.leaves if r.plant == plant]
    gain_gC = sum(c -> max(c, 0.0), fluxes; init=0.0)
    loss_gC = sum(c -> max(-c, 0.0), fluxes; init=0.0)
    s.cumulative_carbon_supply_gC += gain_gC
    s.cumulative_carbon_loss_gC += loss_gC
    leaf_growth = NamedTuple[]
    wood_growth = NamedTuple[]
    # Maturation can reset all primary dimensions during advance_to!.
    opening = isnothing(wood_construction) ? nothing : wood_stock(tree)
    function finalize!(tree, age)
        if isnothing(leaf_construction)
            Rubi.finalize_coffee!(tree, age)
        else
            expand_leaves!(leaf_growth, tree, plant, age, leaf_construction, allocator,
                wood_construction, opening)
        end
        if !isnothing(wood_construction)
            expand_wood!(wood_growth, tree, plant, opening, wood_construction, allocator)
        end
        return tree
    end
    growth = C._grow!(tree, plant, target, sample.measurements, sensitivity, 0.2,
        elongation, C.EnvironmentResponses.shoot_response; finalize!)
    # Settlements include all newly constructed organs, even those with no
    # apical reading. The growth table records only measured extensions.
    made = s.allocation_history[paid+1:end]
    birth_gC = s.spent_carbon_gC - spent
    expansion_gC = s.spent_expansion_gC - expanded
    leaf_demand = sum(r -> r.demand_gC, leaf_growth; init=0.0)
    wood_demand = sum(r -> r.demand_gC, wood_growth; init=0.0)
    budget = (; plant, opening_gC, gain_gC, loss_gC, net_gC=gain_gC-loss_gC,
        birth_gC, expansion_gC, expansion_demand_gC=leaf_demand+wood_demand,
        leaf_expansion_gC=sum(r -> r.expansion_gC, leaf_growth; init=0.0),
        wood_expansion_gC=sum(r -> r.expansion_gC, wood_growth; init=0.0),
        construction_gC=birth_gC+expansion_gC, reserve_gC=s.remaining_carbon_gC,
        new_leaves=count(r -> r.organ_symbol === :Leaf, made),
        new_internodes=count(r -> r.organ_symbol === :Internode, made),
        pending=length(s.pending_growth_plans))
    return (; growth, budget, leaf_growth, wood_growth)
end

"""
    run_example(; par=(400., 400., 400., 400.), reserves_gC=(0.04, 0.04),
                  neighbour_x_m=0.20, sensitivity=0.3, elongation=true,
                  temperature_C=fill(25., length(par)), clock=ACCELERATED_CLOCK,
                  parameters=Rubi.coffee_parameters(), leaf_construction=nothing,
                  wood_construction=nothing)

Start two Rubi trees at stages 1 and 2. Each PAR value (W m⁻²) drives one
hour of leaf exchange. The default clock advances 1/16 virtual stage per
hour. Pass `thermal_profile()...` to drive growth with the same air temperature
as leaf exchange. Supply one temperature per PAR value. Both budgets
exclude the organs already present. Set `neighbour_x_m=nothing` and supply
one reserve for an isolated control. Pass `leaf_construction=LeafConstruction()`
to pay for blade area progressively and/or `wood_construction=WoodConstruction()`
to pay for internode elongation and thickening. Each option replaces its
organ's fixed fee at birth. These are illustrative parameters.
"""
function run_example(; par=(400., 400., 400., 400.), reserves_gC=(0.04, 0.04),
                     neighbour_x_m=0.20, sensitivity=0.3, elongation=true,
                     temperature_C=fill(25., length(par)), clock=ACCELERATED_CLOCK,
                     parameters=Rubi.coffee_parameters(), leaf_construction=nothing,
                     wood_construction=nothing)
    valid(x) = x isa Real && !(x isa Bool) && isfinite(x) && x >= 0
    par isa Union{Tuple,AbstractVector} && !isempty(par) && all(valid, par) ||
        throw(ArgumentError("provide a sequence of finite nonnegative PAR values"))
    temperatures = checked_temperatures(temperature_C)
    length(temperatures) == length(par) ||
        throw(ArgumentError("provide one air temperature per PAR value"))
    valid(sensitivity) || throw(ArgumentError("invalid turn sensitivity"))
    isnothing(neighbour_x_m) || (neighbour_x_m isa Real && !(neighbour_x_m isa Bool) &&
        isfinite(neighbour_x_m) && !iszero(neighbour_x_m)) ||
        throw(ArgumentError("use a nonzero neighbour offset in metres or nothing"))
    positions = isnothing(neighbour_x_m) ? (0.0,) : (0.0, neighbour_x_m)
    reserves_gC isa Union{Tuple,AbstractVector} && length(reserves_gC) == length(positions) &&
        all(valid, reserves_gC) ||
        throw(ArgumentError("provide a nonnegative initial reserve for each plant"))
    # Keep one clock across successive optical scenes. Both plants see the
    # same air and start from different established stages.
    environment = [weather(i, par[i], temperatures[i]) for i in eachindex(temperatures)]
    timer = PSE.CompositeModel(clock; environment)
    simulation = PSE.run!(timer; steps=0, outputs=:none)
    time_status = only(PSE.model_objects(timer)).status
    allocators = map(c -> PhotosyntheticReserveAllocation(initial_reserve_gC=Float64(c)), reserves_gC)
    plants = ntuple(i -> establish(i, positions[i], allocators[i], parameters,
        leaf_construction, wood_construction), length(positions))
    elapsed = 0.0
    frames = map(enumerate(environment)) do (step, forcing)
        PSE.step!(simulation)
        elapsed += time_status.development_increment
        sampled_at = map(tree -> account(tree).development_time, plants)
        ages = map(tree -> tree.requested_stage + elapsed, plants)
        readings = sample(plants, forcing)
        results = ntuple(i -> grow!(plants[i], i, ages[i], readings, sensitivity, elongation,
            leaf_construction, allocators[i], wood_construction), length(plants))
        (; step, forcing, sampled_at, ages, timing(time_status)..., readings...,
           leaf_growth=reduce(vcat, map(r -> r.leaf_growth, results)),
           wood_growth=reduce(vcat, map(r -> r.wood_growth, results)),
           budgets=map(r -> r.budget, results), growth=reduce(vcat, map(r -> r.growth, results)))
    end
    return (; plants, frames)
end

end # module
