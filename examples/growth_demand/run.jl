module GrowthDemandExample

using AMAPSim
using PlantSimEngine

include("models.jl")
using .GrowthDemandModels

"""A tiny retained branching case with explicitly authored lateral Leaf products."""
function mixed_parameters()
    parsed = read_parameters(joinpath(
        pkgdir(AMAPSim), "test", "fixtures", "reference",
        "synthetic_immediate_stage1", "input", "synthetic.fpa",
    ))
    laterals = [
        AMAPSim.Modeling.LateralProductionParameters(
            lateral.name, lateral.global_parameters, lateral.branching_models,
            lateral.zones; organ_symbol=:Leaf,
        ) for lateral in parsed.lateral_productions
    ]
    return AMAPSimParameters(
        parsed.source, parsed.initialization, parsed.axis, laterals, parsed.legacy,
    )
end

"""
    scenario(; rate_per_second, duration_seconds, organs, parameters=nothing,
               initial_reserve_gC=nothing, cumulative_carbon_supply_gC=nothing, seed=7)

Build one deterministic microplant, unbranched by default. `duration_seconds` supplies one
positive, identical physical duration for each outer execution, matching the
PlantSimEngine forcing table's fixed base step. Its execution index
is not relabelled as seconds. The constant development rate maps these durations
to virtual increments from an origin of zero. All biological coefficients are
explicit, illustrative inputs, without empirical calibration. `organs` supplies
a dry mass and construction cost for every organ symbol that may be created.
Supplying `parameters` replaces the default unbranched parameter set.

Supplying `initial_reserve_gC` enables whole-organ allocation. Supply a matching
vector of monotonically increasing `cumulative_carbon_supply_gC` amounts to
credit additional carbon once, even when several events run in one execution.
Omitting the reserve keeps the demand-only scenario. Coefficients and supply
are illustrative, with no inferred photosynthesis or maintenance sink.
"""
function scenario(;
    rate_per_second,
    duration_seconds,
    organs,
    parameters=nothing,
    initial_reserve_gC=nothing,
    cumulative_carbon_supply_gC=nothing,
    seed=7,
)
    clock = FixedDevelopmentRate(; rate_per_second)
    demand = MassConstructionDemand(; organs)
    allocation = initial_reserve_gC === nothing ? nothing :
        CarbonReserveAllocation(; initial_reserve_gC)
    durations = duration_seconds isa Real ? [duration_seconds] : collect(duration_seconds)
    isempty(durations) && throw(ArgumentError("supply at least one physical duration"))
    for duration in durations
        physical_development_increment(clock.rate_per_second, duration)
        duration > 0 || throw(DomainError(duration, "the simulation base duration must be positive"))
    end
    all(==(first(durations)), durations) || throw(ArgumentError(
        "the forcing table requires identical physical durations; compare subdivisions in separate runs",
    ))
    if parameters === nothing
        parameters = read_parameters(joinpath(
            pkgdir(AMAPSim), "test", "fixtures", "reference",
            "synthetic_unbranched_stage1", "input", "synthetic.fpa",
        ))
    end
    if allocation === nothing
        cumulative_carbon_supply_gC === nothing || throw(ArgumentError(
            "a carbon supply requires an explicit initial_reserve_gC",
        ))
        supplies = nothing
    else
        supplies = cumulative_carbon_supply_gC === nothing ?
            fill(zero(allocation.initial_reserve_gC), length(durations)) :
            collect(cumulative_carbon_supply_gC)
        length(supplies) == length(durations) || throw(ArgumentError(
            "supply one cumulative carbon amount per execution",
        ))
        previous = zero(allocation.initial_reserve_gC)
        for value in supplies
            GrowthDemandModels._carbon_amount(typeof(allocation.initial_reserve_gC), value, "cumulative carbon supply")
            value >= previous || throw(ArgumentError("cumulative carbon supply cannot decrease"))
            previous = value
        end
    end
    applications = (
        ModelSpec(clock; name=:physical_development, on=Many(scale=:Plant)),
        ModelSpec(
            demand;
            name=:growth_demand,
            on=Many(scale=:Plant),
            inputs=(growth_intents=One(
                within=Self(), application=:architecture_development, var=:growth_intents,
            ),),
        ),
    )
    if allocation !== nothing
        applications = (applications..., ModelSpec(
            allocation; name=:growth_allocation, on=Many(scale=:Plant),
            inputs=(
                growth_intents=One(within=Self(), application=:architecture_development,
                    var=:growth_intents),
                realized_growth_intents=One(within=Self(), application=:architecture_development,
                    var=:realized_growth_intents),
                demand_history=One(within=Self(), application=:growth_demand,
                    var=:demand_history),
            ),
        ))
    end
    topology = build_initial_topology(parameters)
    T = typeof(clock.rate_per_second)
    model = build_model(
        topology;
        parameters,
        seed,
        time_type=T,
        development_increment=zero(T),
        development_increment_contract=AMAPSim.DEVELOPMENT_INCREMENT_CONTRACT,
        environment=allocation === nothing ?
            [(duration=d, duration_seconds=d) for d in durations] :
            [(duration=d, duration_seconds=d, cumulative_carbon_supply_gC=c)
             for (d, c) in zip(durations, supplies)],
        applications,
        growth_allocation_call=allocation === nothing ? nothing :
            One(within=Self(), application=:growth_allocation),
        before_growth_calls=(
            growth_demand=One(within=Self(), application=:growth_demand),
        ),
    )
    return (; model, topology, clock, demand, allocation, durations)
end

"""Run the scenario and return its quoted demands and optional allocation setup."""
function run_demo(; kwargs...)
    setup = scenario(; kwargs...)
    simulation = PlantSimEngine.run!(setup.model; steps=length(setup.durations), outputs=:none)
    status = only(model_objects(setup.model; scale=:Plant)).status
    history = copy(status.demand_history)
    # Planned event dates mapped by this explicit constant rate and zero origin.
    # Deferred realization can happen in a later outer execution.
    potential_event_seconds = [
        row.time / setup.clock.rate_per_second for row in status.event_trace
        if hasproperty(row, :organ_id) && row.organ_id !== nothing
    ]
    physical_event_seconds = potential_event_seconds # Compatibility for the demand-only example.
    initial_demand = PlantSimEngine.outputs_(setup.demand).current_demand_gC
    total_demand_gC = sum((row.demand_gC for row in history); init=initial_demand)
    demand_by_organ_gC = NamedTuple{keys(setup.demand.organs)}(Tuple(
        sum((row.demand_gC for row in history if row.organ_symbol === symbol); init=initial_demand)
        for symbol in keys(setup.demand.organs)
    ))
    return (; setup..., simulation, history, potential_event_seconds, physical_event_seconds, total_demand_gC,
            demand_by_organ_gC)
end

end

if abspath(PROGRAM_FILE) == @__FILE__
    result = GrowthDemandExample.run_demo(
        rate_per_second=1.0,
        duration_seconds=fill(1.0, 3),
        parameters=GrowthDemandExample.mixed_parameters(),
        initial_reserve_gC=0.01,
        cumulative_carbon_supply_gC=[0.0, 0.0, 0.02],
        organs=(
            Internode=(potential_dry_mass_g=0.02, construction_cost_gC_per_gDM=0.5),
            Leaf=(potential_dry_mass_g=0.01, construction_cost_gC_per_gDM=0.6),
        ),
    )
    status = only(GrowthDemandExample.PlantSimEngine.model_objects(result.model; scale=:Plant)).status
    println((intentions=length(result.history), demand_gC=result.total_demand_gC,
             spent_gC=status.spent_carbon_gC, remaining_gC=status.remaining_carbon_gC,
             deferred_attempts=status.deferred_growth_count,
             demand_by_organ_gC=result.demand_by_organ_gC,
             potential_event_seconds=result.potential_event_seconds))
end
