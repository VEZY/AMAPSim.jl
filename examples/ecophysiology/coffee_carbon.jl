"""Two Rubi coffee trees sharing the sky and paying for growth independently."""
module CoffeeCarbon

using AMAPSim
using Dates
using PlantBiophysics: Fvcb, Medlyn, Monteith
using PlantMeteo: Atmosphere
using PlantSimEngine: ModelSpec, One, Many, Self, HoldLast
import PlantSimEngine as PSE
import ArchimedLight as AL
import MultiScaleTreeGraph as MTG
import PlantGeom as PG
import GeometryBasics as GB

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
include("coffee_diameter.jl")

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

function establish(stage, x_m, allocation, parameters, leaf_construction, wood_construction=nothing;
                   y_m=0.0)
    parameters = wood_parameters(parameters, wood_construction)
    seed = UInt64(Rubi.CANONICAL_SEED)
    topology = build_initial_topology(parameters; position=(100 * x_m, 100 * y_m, 0.))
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
    potential_dimensions!(tree, stage, wood_construction)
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

leaf_models() = (
    energy_balance=Monteith(maxiter=MAX_ITERATIONS, ΔT=TEMPERATURE_TOLERANCE_C),
    photosynthesis=Fvcb(VcMaxRef=80.0, JMaxRef=140.0, RdRef=1.0),
    stomatal_conductance=Medlyn(0.03, 12.0),
)

function optical_options(pixel_size_m; cache_radiation=false)
    # The writer uses component identities. We never export the optional MTG
    # attribute table, which would otherwise be rebuilt after every growth step.
    return AL.LightOptions(; turtle_sectors=16, all_in_turtle=false, pixel_size=pixel_size_m,
        toricity=false, scattering=false, nir_interception=true, include_sky_fraction=true,
        store_node_metadata=false, cache_radiation, cache_pixel_table=false)
end

function exchange_model(sim, plants, forcing)
    scene = sim.scene
    writer = Light.light_writer(sim, (:aPPFD, :Ra_SW_f, :sky_fraction, :area))
    models = leaf_models()
    applications = (
        writer,
        ModelSpec(models.energy_balance;
            name=:energy_balance, on=Many(scale=:Leaf),
            inputs=(Ra_SW_f=own(:archimed_light, :Ra_SW_f),
                    sky_fraction=own(:archimed_light, :sky_fraction)),
            calls=(photosynthesis=One(within=Self(), application=:photosynthesis),)),
        ModelSpec(models.photosynthesis;
            name=:photosynthesis, on=Many(scale=:Leaf),
            inputs=(aPPFD=own(:archimed_light, :aPPFD),),
            calls=(stomatal_conductance=One(within=Self(), application=:stomatal_conductance),)),
        ModelSpec(models.stomatal_conductance; name=:stomatal_conductance, on=Many(scale=:Leaf)),
        ModelSpec(LeafNetCarbon(); name=:leaf_carbon, on=Many(scale=:Leaf),
            inputs=(A=own(:energy_balance, :A), area_m2=own(:archimed_light, :area))),
    )
    # Geometry stays fixed during each exchange. Convert width once per leaf
    # at import so PlantBiophysics can dispatch directly on Monteith.
    widths_m = Dict((i, MTG.node_id(n)) => DynamicPhysiologyModels.leaf_dimension_m(n[:Width])
        for (i, tree) in enumerate(plants)
        for n in MTG.traverse(tree.topology.plant, identity)
        if MTG.symbol(n) === :Leaf && PG.has_geometry(n))
    function initial(node)
        MTG.symbol(node) === :Leaf || return PSE.Status()
        root = parent(node)
        return PSE.Status(d=widths_m[(root[:coffee_plant], root[:coffee_organ])])
    end
    runtime = PSE.CompositeModel(scene.mtg; applications, environment=forcing, status=initial)
    return runtime, widths_m
end

function collect_exchange(runtime, scene, tips, widths_m)
    readings = Light.readings(runtime, scene, tips; leaf_record=exchange)
    owners = [(r.plant, r.organ_id) for r in readings.leaves]
    length(owners) == length(widths_m) && Set(owners) == keys(widths_m) ||
        error("each active Rubi leaf must receive exactly one light and carbon record")
    return readings
end

include("fixed_canopy.jl")
include("coffee_canopy.jl")

function sample(plants, forcing; leaf_executor=nothing, pixel_size_m=0.001, interception_backend=:raster_cpu,
                domain=(-2., -2., 2., 2.))
    tips = canopy_tips(plants)
    scene = C.light_scene(plants, tips; domain)
    sim = Light.light_simulation(scene, optical_options(pixel_size_m); interception_backend)
    runtime, widths_m = exchange_model(sim, plants, forcing)
    PSE.run!(runtime; outputs=:none, executor=leaf_executor)
    return collect_exchange(runtime, scene, tips, widths_m)
end

# Finish all exchanges before any plant changes the shared canopy.
function map_growth(f, ids, threaded::Bool)
    if !threaded || length(ids) < 2 || Threads.nthreads(:default) == 1
        return map(f, ids)
    end
    # Each plant owns its topology, stochastic streams and carbon account.
    # Join even if one task fails. Fetch in planting order, never completion order.
    tasks = @sync map(ids) do i
        Threads.@spawn f(i)
    end
    return map(fetch, tasks)
end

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
            potential_dimensions!(tree, age, wood_construction)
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
                  wood_construction=nothing, leaf_executor=nothing, incremental=true)

Start two Rubi trees at stages 1 and 2. Each PAR value (W m⁻²) drives one
hour of leaf exchange. The default clock advances 1/16 virtual stage per
hour. Pass `thermal_profile()...` to drive growth with the same air temperature
as leaf exchange. Supply one temperature per PAR value. Both budgets
exclude the organs already present. Set `neighbour_x_m=nothing` and supply
one reserve for an isolated control. Pass `leaf_construction=LeafConstruction()`
to pay for blade area progressively and/or `wood_construction=WoodConstruction()`
to pay for internode elongation and thickening. Each option replaces its
organ's fixed fee at birth. Use `WoodConstruction(branch_diameter=:rubi_s3)`
to change the primary branch diameters and the minimum wood volume at birth.
Leaf exchange runs on the CPU by default. After loading a GPU driver,
pass `leaf_executor=PlantSimEngine.GPU(strict=true)` to require device
execution for each canopy. ArchimedLight and growth keep their own execution paths.
Multi-hour runs keep the coupled model and update the optical scene after growth.
Set `incremental=false` to rebuild from the plants at every hour.
Set `threaded_growth=true` to establish and grow independent trees on Julia threads.
All trees finish establishment before the first light calculation. Growth waits
for all exchanges and reads the shared observations without modifying them.
Custom parameters and construction rules shared by trees must be safe to read
concurrently.
"""
function run_example(; par=(400., 400., 400., 400.), reserves_gC=(0.04, 0.04),
                     neighbour_x_m=0.20, sensitivity=0.3, elongation=true,
                     temperature_C=fill(25., length(par)), clock=ACCELERATED_CLOCK,
                     parameters=Rubi.coffee_parameters(), leaf_construction=nothing,
                     wood_construction=nothing, leaf_executor=nothing, incremental=true,
                     threaded_growth::Bool=false)
    isnothing(neighbour_x_m) || (neighbour_x_m isa Real && !(neighbour_x_m isa Bool) &&
        isfinite(neighbour_x_m) && !iszero(neighbour_x_m)) ||
        throw(ArgumentError("use a nonzero neighbour offset in metres or nothing"))
    positions = isnothing(neighbour_x_m) ? (0.0,) : (0.0, neighbour_x_m)
    plots = ntuple(i -> (; stage=i, x_m=positions[i], y_m=0.0), length(positions))
    return simulate(plots; par, reserves_gC, sensitivity, elongation, temperature_C, clock,
        parameters, leaf_construction, wood_construction, leaf_executor, incremental,
        threaded_growth)
end

function simulate(plots; par, reserves_gC, sensitivity, elongation, temperature_C, clock,
                  parameters, leaf_construction, wood_construction, leaf_executor,
                  pixel_size_m=0.001, interception_backend=:raster_cpu, domain=(-2., -2., 2., 2.),
                  incremental=true, partial_mesh=isdefined(PG, :refresh_scene),
                  threaded_growth::Bool=false, measure=FixedCanopy.untimed)
    valid(x) = x isa Real && !(x isa Bool) && isfinite(x) && x >= 0
    par isa Union{Tuple,AbstractVector} && !isempty(par) && all(valid, par) ||
        throw(ArgumentError("provide a sequence of finite nonnegative PAR values"))
    temperatures = checked_temperatures(temperature_C)
    length(temperatures) == length(par) ||
        throw(ArgumentError("provide one air temperature per PAR value"))
    valid(sensitivity) || throw(ArgumentError("invalid turn sensitivity"))
    reserves_gC isa Union{Tuple,AbstractVector} && length(reserves_gC) == length(plots) &&
        all(valid, reserves_gC) ||
        throw(ArgumentError("provide a nonnegative initial reserve for each plant"))
    # All plants see the same air and share one clock across successive scenes.
    environment = [weather(i, par[i], temperatures[i]) for i in eachindex(temperatures)]
    timer = PSE.CompositeModel(clock; environment)
    simulation = PSE.run!(timer; steps=0, outputs=:none)
    time_status = only(PSE.model_objects(timer)).status
    allocators = map(c -> PhotosyntheticReserveAllocation(initial_reserve_gC=Float64(c)), reserves_gC)
    ids = plots isa Tuple ? ntuple(identity, length(plots)) : eachindex(plots)
    plants = measure(:establishment) do
        map_growth(ids, threaded_growth) do i
            plot = plots[i]
            establish(plot.stage, plot.x_m, allocators[i], parameters,
                leaf_construction, wood_construction; y_m=plot.y_m)
        end
    end
    elapsed = 0.0
    trajectory = nothing
    frames = map(enumerate(environment)) do (step, forcing)
        PSE.step!(simulation)
        elapsed += time_status.development_increment
        sampled_at = map(tree -> account(tree).development_time, plants)
        ages = map(tree -> tree.requested_stage + elapsed, plants)
        readings = measure(:exchange) do
            if incremental && length(environment) > 1
                if step == 1
                    trajectory = prepare_canopy(plants, environment; leaf_executor,
                        pixel_size_m, domain, interception_backend)
                else
                    trajectory, _ = measure(:refresh) do
                        refresh_canopy!(trajectory, plants; partial_mesh)
                    end
                end
                FixedCanopy.step!(trajectory; measure)
            else
                sample(plants, forcing; leaf_executor, pixel_size_m, domain, interception_backend)
            end
        end
        results = measure(:growth) do
            map_growth(ids, threaded_growth) do i
                grow!(plants[i], i, ages[i], readings, sensitivity, elongation,
                    leaf_construction, allocators[i], wood_construction)
            end
        end
        (; step, forcing, sampled_at, ages, timing(time_status)..., readings...,
           leaf_growth=reduce(vcat, map(r -> r.leaf_growth, results)),
           wood_growth=reduce(vcat, map(r -> r.wood_growth, results)),
           budgets=map(r -> r.budget, results), growth=reduce(vcat, map(r -> r.growth, results)))
    end
    return (; plants, frames)
end

include("coffee_plantation.jl")

end # module
