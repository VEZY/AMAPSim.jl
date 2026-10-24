module GrowthDemandExample

using AMAPSim
using PlantSimEngine

include("models.jl")
using .GrowthDemandModels

"""
    scenario(; rate_per_second, duration_seconds, potential_dry_mass_g,
               construction_cost_gC_per_gDM, seed=7)

Build one deterministic, unbranched microplant. `duration_seconds` supplies one
positive, identical physical duration for each outer execution, matching the
PlantSimEngine forcing table's fixed base step. Its execution index
is not relabelled as seconds. The constant development rate maps these durations
to virtual increments from an origin of zero. All biological coefficients are
explicit, illustrative inputs, without empirical calibration.
"""
function scenario(;
    rate_per_second,
    duration_seconds,
    potential_dry_mass_g,
    construction_cost_gC_per_gDM,
    seed=7,
)
    clock = FixedDevelopmentRate(; rate_per_second)
    demand = MassConstructionDemand(; potential_dry_mass_g, construction_cost_gC_per_gDM)
    durations = duration_seconds isa Real ? [duration_seconds] : collect(duration_seconds)
    isempty(durations) && throw(ArgumentError("supply at least one physical duration"))
    for duration in durations
        physical_development_increment(clock.rate_per_second, duration)
        duration > 0 || throw(DomainError(duration, "the simulation base duration must be positive"))
    end
    all(==(first(durations)), durations) || throw(ArgumentError(
        "the forcing table requires identical physical durations; compare subdivisions in separate runs",
    ))
    parameters = read_parameters(joinpath(
        pkgdir(AMAPSim), "test", "fixtures", "reference",
        "synthetic_unbranched_stage1", "input", "synthetic.fpa",
    ))
    topology = build_initial_topology(parameters)
    T = typeof(clock.rate_per_second)
    model = build_model(
        topology;
        parameters,
        seed,
        time_type=T,
        development_increment=zero(T),
        development_increment_contract=AMAPSim.DEVELOPMENT_INCREMENT_CONTRACT,
        environment=[(duration=duration, duration_seconds=duration) for duration in durations],
        applications=(
            ModelSpec(clock; name=:physical_development, on=Many(scale=:Plant)),
            ModelSpec(
                demand;
                name=:growth_demand,
                on=Many(scale=:Plant),
                inputs=(growth_intents=One(
                    within=Self(), application=:architecture_development, var=:growth_intents,
                ),),
            ),
        ),
        before_growth_calls=(
            growth_demand=One(within=Self(), application=:growth_demand),
        ),
    )
    return (; model, topology, clock, demand, durations)
end

"""Run the scenario and return its quoted demands; no carbon is allocated or spent."""
function run_demo(; kwargs...)
    setup = scenario(; kwargs...)
    simulation = PlantSimEngine.run!(setup.model; steps=length(setup.durations), outputs=:none)
    status = only(model_objects(setup.model; scale=:Plant)).status
    history = copy(status.demand_history)
    # This conversion is valid for this explicit constant rate and zero origin.
    physical_event_seconds = [
        row.time / setup.clock.rate_per_second for row in status.event_trace
        if hasproperty(row, :phytomer_id) && row.phytomer_id !== nothing
    ]
    total_demand_gC = sum((row.demand_gC for row in history); init=zero(setup.demand.potential_dry_mass_g))
    return (; setup..., simulation, history, physical_event_seconds, total_demand_gC)
end

end

if abspath(PROGRAM_FILE) == @__FILE__
    result = GrowthDemandExample.run_demo(
        rate_per_second=0.5,
        duration_seconds=fill(0.5, 4),
        potential_dry_mass_g=0.02,
        construction_cost_gC_per_gDM=0.5,
    )
    println((intentions=length(result.history), demand_gC=result.total_demand_gC,
             event_seconds=result.physical_event_seconds))
end
