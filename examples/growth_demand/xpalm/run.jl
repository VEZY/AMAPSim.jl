module ThermalGrowthExample

using AMAPSim
using PlantSimEngine
using XPalm

include(joinpath(pkgdir(AMAPSim), "dev", "native", "native.jl"))
include(joinpath(pkgdir(AMAPSim), "dev", "native", "pse.jl"))
const Adapter = NativeAMAPPSE
include("organ_growth.jl")

"""Attach XPalm 0.7's documented daily °C d units to its plant-scale output."""
struct PlantDegreeDays{M<:XPalm.Models.DailyDegreeDays} <: XPalm.Models.AbstractThermal_TimeModel
    model::M
end
PlantSimEngine.inputs_(m::PlantDegreeDays) = PlantSimEngine.inputs_(m.model)
PlantSimEngine.environment_inputs_(m::PlantDegreeDays) = PlantSimEngine.environment_inputs_(m.model)
PlantSimEngine.outputs_(m::PlantDegreeDays) = PlantSimEngine.outputs_(m.model)
PlantSimEngine.variable_contracts_(m::PlantDegreeDays) = merge(
    PlantSimEngine.variable_contracts_(m.model), (TEff=Adapter.THERMAL_TIME_INCREMENT_CONTRACT,))
PlantSimEngine.run!(m::PlantDegreeDays, status, env, constants, context) =
    PlantSimEngine.run!(m.model, status, env, constants, context)

"""Five daily exchanges. The last two days supply carbon at a fixed developmental stage."""
function daily_forcing()
    cold = (Tmin=10.0, Tmax=14.0)
    warm = (Tmin=25.0, Tmax=27.0)
    carbon = (0.0, 0.0, 0.0, 0.5, 10.0)
    return [(; t..., duration_seconds=86400.0, cumulative_carbon_supply_gC=c)
            for (t, c) in zip((cold, warm, warm, cold, cold), carbon)]
end

"""Compose the XPalm clock and the native Merisier FPA in one ordinary PSE model."""
function scenario(weather; degree_days_per_stage, seed=1,
    allocation=Adapter.SequentialGrowthAllocation(; initial_reserve_gC=0.0))
    all(row -> row.duration_seconds == 86400, weather) ||
        throw(ArgumentError("XPalm.DailyDegreeDays requires daily forcing"))
    input = joinpath(pkgdir(AMAPSim), "test", "fixtures", "native_originals", "merisier.fpa")
    plant = Adapter.NativePlant(:merisier, input; seed, product_symbols=Dict("feuilles" => :Leaf))
    on = One(id=:merisier)
    thermal = ModelSpec(PlantDegreeDays(XPalm.Models.DailyDegreeDays()); name=:xpalm_thermal_time, on)
    clock = ModelSpec(Adapter.ThermalTimeDevelopment(; degree_days_per_stage);
        name=:development, on, inputs=(
            thermal_time_increment=One(within=Self(), application=:xpalm_thermal_time, var=:TEff),
        ))
    scales = (:Internode, :Leaf)
    mass = ModelSpec(MerisierOrganMass(); name=:organ_mass, on=Many(scale=scales))
    organ_input(var; scale=scales) = Many(; scale, within=Subtree(), application=:organ_mass, var)
    demand = ModelSpec(Adapter.OrganDemandCollector(); name=:native_demand, on, inputs=(
        native_ids=organ_input(:organ_growth_id), target_masses_gDM=organ_input(:target_mass_gDM),
        construction_costs_gC_per_gDM=organ_input(:construction_cost_gC_per_gDM)))
    allocate = ModelSpec(allocation; name=:native_allocation, on, inputs=(
        growth_demands=One(within=Self(), application=:native_demand, var=:growth_demands),))
    expand = ModelSpec(MerisierExpansion(); name=:native_expansion, on, inputs=(
        growth_allocation=One(within=Self(), application=:native_allocation, var=:growth_allocation),
        leaf_ids=organ_input(:organ_growth_id; scale=:Leaf)))
    role(plant_id, native_symbol, slot, record) = (; botanical_role=native_symbol)
    return Adapter.scenario(plant; mode=:coupled, realization=:models, status_factory=role,
        applications=(thermal, clock, mass, demand, allocate, expand), environment=weather)
end

function run_example(weather=daily_forcing(); degree_days_per_stage=20.0, kwargs...)
    model = scenario(weather; degree_days_per_stage, kwargs...)
    simulation = run!(model; steps=0, outputs=:none)
    state = Adapter.native_state(model, :merisier)
    status = model_status(model, :merisier)
    days = map(eachindex(weather)) do day
        step!(simulation)
        growth = state.organ_growth
        roles = Dict(model_status(model, obj).native_id => obj.scale
            for scale in (:Internode, :Leaf) for obj in model_objects(model; scale))
        organs = [(; id, role=roles[id], potential_length=growth.potential[id].length,
            realized_length=growth.realized[id].length, mass_gDM=growth.structural_mass_gDM[id])
            for id in eachindex(growth.active) if growth.active[id]]
        (; day, degree_days=status.TEff, stage=state.development.default_development, organs,
            demand_gC=sum(row -> row.carbon_gC, status.growth_demands.rows; init=0.0),
            spent_gC=status.spent_carbon_gC, reserve_gC=status.remaining_carbon_gC,
            rng_draws=state.native.plant.rng.draws)
    end
    return (; model, simulation, days)
end

end
