"""
Inspectable, non-calibrated models for the growth-intention example.

The caller supplies every development rate, potential dry mass and construction
cost. These models introduce no FPA allometry, allocation rule or respiration
model. Loading this module starts no simulation.
"""
module GrowthDemandModels

import AMAPSim
import PlantSimEngine

export FixedDevelopmentRate, MassConstructionDemand
export physical_development_increment, construction_carbon_demand
export CURRENT_DEMAND_CONTRACT, DEMAND_HISTORY_CONTRACT

PlantSimEngine.@process "physical_development_increment" verbose = false

const CURRENT_DEMAND_CONTRACT = PlantSimEngine.VariableContract(
    unit=:g_carbon,
    basis=:plant,
    temporal=:event,
    aggregation=:total,
    extent=:extensive,
)
const DEMAND_HISTORY_CONTRACT = PlantSimEngine.VariableContract(
    unit=:growth_demand_record,
    basis=:organ,
    temporal=:event,
    aggregation=:history,
    extent=:extensive,
)

function _finite_nonnegative(value, label)
    value isa Real && !(value isa Bool) || throw(ArgumentError("$label must be real"))
    isfinite(value) || throw(ArgumentError("$label must be finite"))
    value >= zero(value) || throw(DomainError(value, "$label cannot be negative"))
    return value
end

function _finite_result(value, label)
    isfinite(value) || throw(ArgumentError("$label cannot be represented as a finite value"))
    return value
end

"""
    physical_development_increment(rate_per_second, duration_seconds)

Convert an explicit nonnegative duration in seconds to an increment of AMAPSim's
virtual developmental coordinate. The rate is in developmental stages per
second, with no inferred calendar or thermal-time calibration. Both arguments
and their product must be finite. Two Float32 inputs produce Float32 output.
"""
function physical_development_increment(rate_per_second, duration_seconds)
    rate = _finite_nonnegative(rate_per_second, "rate_per_second")
    duration = _finite_nonnegative(duration_seconds, "duration_seconds")
    rate, duration = promote(float(rate), float(duration))
    return _finite_result(rate * duration, "development increment")
end

"""
    construction_carbon_demand(potential_dry_mass_g, construction_cost_gC_per_gDM)

Return the integrated demand in gC for a supplied potential dry-mass increment
in grams and an explicit construction cost in gC/gDM. Zero mass or zero cost is
an explicit zero-demand case. Negative, nonfinite and non-real inputs are
rejected. This arithmetic does not infer respiration or maintenance demand.
"""
function construction_carbon_demand(potential_dry_mass_g, construction_cost_gC_per_gDM)
    mass = _finite_nonnegative(potential_dry_mass_g, "potential_dry_mass_g")
    cost = _finite_nonnegative(construction_cost_gC_per_gDM, "construction_cost_gC_per_gDM")
    mass, cost = promote(float(mass), float(cost))
    return _finite_result(mass * cost, "carbon demand")
end

"""
    FixedDevelopmentRate(; rate_per_second)

An externally supplied constant rate, not a fitted phenological model. The
environment must provide `duration_seconds` for each execution. Duration and
output use the rate parameter's floating-point type; an unrepresentable
duration or result is rejected before the output is changed.
"""
struct FixedDevelopmentRate{T<:Real} <: AbstractPhysical_Development_IncrementModel
    rate_per_second::T
end

function FixedDevelopmentRate(; rate_per_second)
    rate = _finite_nonnegative(rate_per_second, "rate_per_second")
    return FixedDevelopmentRate(float(rate))
end

PlantSimEngine.environment_inputs_(model::FixedDevelopmentRate) = (
    duration_seconds=zero(model.rate_per_second),
)
PlantSimEngine.outputs_(model::FixedDevelopmentRate) = (
    development_increment=zero(model.rate_per_second),
)
PlantSimEngine.variable_contracts_(::FixedDevelopmentRate) = (
    duration_seconds=PlantSimEngine.VariableContract(
        unit=:second,
        temporal=:step,
        aggregation=:total,
        extent=:intensive,
    ),
    development_increment=AMAPSim.DEVELOPMENT_INCREMENT_CONTRACT,
)

function PlantSimEngine.run!(model::FixedDevelopmentRate, status, environment, constants, context)
    duration = _finite_nonnegative(environment.duration_seconds, "duration_seconds")
    T = typeof(model.rate_per_second)
    typed_duration = try
        convert(T, duration)
    catch exception
        throw(ArgumentError("duration_seconds cannot be represented as $T: " *
                            sprint(showerror, exception)))
    end
    _finite_nonnegative(typed_duration, "duration_seconds in $T")
    increment = physical_development_increment(model.rate_per_second, typed_duration)
    status.development_increment = increment
    return nothing
end

"""
    MassConstructionDemand(; organs)

Supply an explicit configuration for every intended organ symbol, for example
`organs=(Internode=(potential_dry_mass_g=0.02, construction_cost_gC_per_gDM=0.5),
Leaf=(potential_dry_mass_g=0.01, construction_cost_gC_per_gDM=0.6))`. The numbers
are illustrative, not calibrated. Each configuration contains exactly those
two coefficients. A symbol without a configuration raises an error; there is
no default mass or cost and no allometry inferred from a phytomer or FPA.

Compute the supplied potential dry-mass increment separately for each organ
intention. The input `growth_intents` is AMAPSim's temporary pre-creation slot. The output
`current_demand_gC` totals its distinct intentions for the current plant/event;
an empty slot sets this output to zero.
Between hard calls it retains the last quoted event demand; it is not carbon
consumption per outer timestep.

`demand_history` retains one immutable record per `growth_intent_key`, containing
the identity, organ symbol/index, mass, cost and demand. Re-evaluation with the same identity
and parameters reuses the record; a different mass or cost for an existing key
raises an error. This prototype never silently revises a previously quoted
demand and never counts a repeated key twice in one call. History and the
current demand are assigned to status only after validating the entire input batch.
Each organ configuration preserves its promoted floating-point type; the
current total uses the promoted type of all configured organs.
"""
struct MassConstructionDemand{T<:Real,O} <: PlantSimEngine.Examples.AbstractCarbon_DemandModel
    organs::O
end

function MassConstructionDemand(; organs)
    organs isa NamedTuple && !isempty(organs) || throw(ArgumentError(
        "organs must be a nonempty named tuple of explicit organ configurations",
    ))
    normalized = map(organs) do configuration
        configuration isa NamedTuple && length(configuration) == 2 &&
            haskey(configuration, :potential_dry_mass_g) &&
            haskey(configuration, :construction_cost_gC_per_gDM) || throw(ArgumentError(
                "each organ configuration must contain only potential_dry_mass_g " *
                "and construction_cost_gC_per_gDM",
            ))
        mass = _finite_nonnegative(configuration.potential_dry_mass_g, "potential_dry_mass_g")
        cost = _finite_nonnegative(
            configuration.construction_cost_gC_per_gDM,
            "construction_cost_gC_per_gDM",
        )
        mass, cost = promote(float(mass), float(cost))
        construction_carbon_demand(mass, cost)
        return (; potential_dry_mass_g=mass, construction_cost_gC_per_gDM=cost)
    end
    T = promote_type(map(configuration -> typeof(configuration.potential_dry_mass_g),
                        values(normalized))...)
    return MassConstructionDemand{T,typeof(normalized)}(normalized)
end

PlantSimEngine.inputs_(::MassConstructionDemand) = (
    growth_intents=PlantSimEngine.Required(AbstractVector),
)
PlantSimEngine.outputs_(::MassConstructionDemand{T}) where {T} = (
    current_demand_gC=zero(T),
    demand_history=NamedTuple[],
)
PlantSimEngine.variable_contracts_(::MassConstructionDemand) = (
    growth_intents=AMAPSim.GROWTH_INTENT_CONTRACT,
    current_demand_gC=CURRENT_DEMAND_CONTRACT,
    demand_history=DEMAND_HISTORY_CONTRACT,
)

function PlantSimEngine.run!(model::MassConstructionDemand{T}, status, environment, constants, context) where {T}
    next_history = copy(status.demand_history)
    seen = Set{Any}()
    current = zero(T)
    for intent in status.growth_intents
        intent isa AMAPSim.GrowthIntent || throw(ArgumentError(
            "growth_intents must contain only AMAPSim.GrowthIntent values",
        ))
        haskey(model.organs, intent.organ_symbol) || throw(ArgumentError(
            "no mass and construction-cost configuration for organ $(repr(intent.organ_symbol))",
        ))
        configuration = model.organs[intent.organ_symbol]
        demand = construction_carbon_demand(
            configuration.potential_dry_mass_g,
            configuration.construction_cost_gC_per_gDM,
        )
        key = AMAPSim.growth_intent_key(intent)
        record = (
            intent_key=key,
            organ_symbol=intent.organ_symbol,
            organ_index=intent.organ_index,
            potential_dry_mass_g=copy(configuration.potential_dry_mass_g),
            construction_cost_gC_per_gDM=copy(configuration.construction_cost_gC_per_gDM),
            demand_gC=copy(demand),
        )
        previous = findfirst(row -> row.intent_key == key, next_history)
        if previous === nothing
            push!(next_history, record)
        elseif next_history[previous] != record
            throw(ArgumentError(
                "growth intention $key already has a demand with different mass or cost",
            ))
        end
        key in seen && continue
        push!(seen, key)
        current = _finite_result(current + demand, "current carbon demand")
    end
    status.demand_history = next_history
    status.current_demand_gC = current
    return nothing
end

end
