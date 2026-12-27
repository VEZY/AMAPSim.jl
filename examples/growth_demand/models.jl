"""
Inspectable, non-calibrated models for the growth-intention example.

The caller supplies every development rate, potential dry mass, construction
cost and carbon supply. The reserve allocator is an illustrative whole-organ
rule, with no FPA allometry or respiration model. Loading this module starts no
simulation.
"""
module GrowthDemandModels

import AMAPSim
import PlantSimEngine

export FixedDevelopmentRate, ThermalDevelopment, MassConstructionDemand, CarbonReserveAllocation
export physical_development_increment, construction_carbon_demand
export CURRENT_DEMAND_CONTRACT, DEMAND_HISTORY_CONTRACT
export ORGAN_ALLOCATION_DECISION_CONTRACT, ALLOCATION_HISTORY_CONTRACT
export CARBON_RESERVE_CONTRACT, CUMULATIVE_CARBON_CONTRACT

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
const ORGAN_ALLOCATION_DECISION_CONTRACT = PlantSimEngine.VariableContract(
    unit=:organ_allocation_decision,
    basis=:organ,
    temporal=:event,
    aggregation=:state,
    extent=:extensive,
)
const ALLOCATION_HISTORY_CONTRACT = PlantSimEngine.VariableContract(
    unit=:carbon_allocation_record,
    basis=:organ,
    temporal=:event,
    aggregation=:history,
    extent=:extensive,
)
const CARBON_RESERVE_CONTRACT = PlantSimEngine.VariableContract(
    unit=:g_carbon,
    basis=:plant,
    temporal=:instantaneous,
    aggregation=:state,
    extent=:extensive,
)
const CUMULATIVE_CARBON_CONTRACT = PlantSimEngine.VariableContract(
    unit=:g_carbon,
    basis=:plant,
    temporal=:since_start,
    aggregation=:total,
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
    ThermalDevelopment(; base_temperature_C, degree_days_per_stage)

Integrate positive temperature excess over each forcing interval. Supply
its mean air temperature `T` in °C and its physical `duration_seconds`.
The daily form follows the positive-part rule in Vézy et al. (2020),
Eq. 27. Subdaily clipping and the mapping to vegetative stages are explicit
modelling choices. The two increments apply to this interval only.
`thermal_time_increment` is in °C d. Accumulate in °C s to avoid rounding
each hourly contribution to a fraction of a day before summation.
"""
struct ThermalDevelopment{T<:AbstractFloat} <: AbstractPhysical_Development_IncrementModel
    base_temperature_C::T
    degree_days_per_stage::T
    function ThermalDevelopment(; base_temperature_C, degree_days_per_stage)
        base_temperature_C isa Real && !(base_temperature_C isa Bool) &&
            isfinite(base_temperature_C) || throw(ArgumentError("invalid base temperature"))
        _finite_nonnegative(degree_days_per_stage, "degree_days_per_stage") > 0 ||
            throw(ArgumentError("degree_days_per_stage must be positive"))
        # A full day in seconds cannot be represented in Float16.
        T = promote_type(Float32, typeof(float(base_temperature_C)), typeof(float(degree_days_per_stage)))
        return new{T}(T(base_temperature_C), T(degree_days_per_stage))
    end
end

PlantSimEngine.Authoring.model_metadata(::ThermalDevelopment) = (
    hypothesis="Positive temperature excess drives developmental time at an explicit stage scale.",
    reference="Vézy et al. (2020), Eq. 27, https://doi.org/10.1016/j.envsoft.2019.104609",
    maturity=:pedagogical_non_calibrated,
    validation=:structural_tests_only,
)
PlantSimEngine.Authoring.parameter_metadata(::ThermalDevelopment) = (
    base_temperature_C=(unit=:degree_celsius, description="Air temperature threshold for development."),
    degree_days_per_stage=(unit=:degree_C_day_per_stage,
        description="Positive thermal sum needed to advance one virtual stage."),
)

PlantSimEngine.environment_inputs_(::ThermalDevelopment{T}) where {T} =
    (T=zero(T), duration_seconds=zero(T))
PlantSimEngine.outputs_(::ThermalDevelopment{T}) where {T} =
    (thermal_time_increment=zero(T), cumulative_degree_seconds=zero(T), development_increment=zero(T))
PlantSimEngine.variable_contracts_(::ThermalDevelopment) = (
    T=PlantSimEngine.VariableContract(unit=:degree_celsius, basis=:air, temporal=:step,
        aggregation=:mean, extent=:intensive),
    duration_seconds=PlantSimEngine.VariableContract(unit=:second, basis=:environment, temporal=:step,
        aggregation=:total, extent=:intensive),
    thermal_time_increment=PlantSimEngine.VariableContract(unit=:degree_C_day,
        basis=:plant, temporal=:step, aggregation=:total, extent=:intensive),
    cumulative_degree_seconds=PlantSimEngine.VariableContract(unit=:degree_C_second,
        basis=:plant, temporal=:since_start, aggregation=:total, extent=:intensive),
    development_increment=AMAPSim.DEVELOPMENT_INCREMENT_CONTRACT,
)

function PlantSimEngine.run!(model::ThermalDevelopment{T}, status, environment, constants, context) where {T}
    temperature = environment.T
    temperature isa Real && !(temperature isa Bool) && isfinite(temperature) ||
        throw(ArgumentError("invalid mean temperature"))
    seconds = _finite_nonnegative(environment.duration_seconds, "duration_seconds")
    seconds > 0 || throw(ArgumentError("duration_seconds must be positive"))
    excess = max(zero(T), _finite_result(T(temperature), "temperature") - model.base_temperature_C)
    heat = _finite_result(excess * T(seconds), "degree seconds")
    # Difference the converted totals. Adding 1/160 stage every day otherwise
    # leaves day 160 just below stage 1 and postpones the eighth metamer.
    previous = status.cumulative_degree_seconds
    total = _finite_result(previous + heat, "thermal time")
    stage(value) = (value / T(86400)) / model.degree_days_per_stage
    increment = _finite_result(stage(total) - stage(previous), "development increment")
    status.thermal_time_increment = heat / T(86400)
    status.cumulative_degree_seconds = total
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

"""
    CarbonReserveAllocation(; initial_reserve_gC)

An illustrative whole-organ allocation rule. Every distinct intended organ is
either funded for its full quoted demand or deferred; partial funding changes
neither its size nor its construction cost. Organs are considered in the input
order, which must therefore express the scenario's priority. This model uses
no random numbers and keeps all changing state in the plant's status.

The environment supplies `cumulative_carbon_supply_gC`: a finite, nonnegative,
nondecreasing total credited since the simulation started, excluding
the initial reserve. This cumulative input makes repeated hard calls within an
outer step idempotent. There is no inferred photosynthesis, allocation
calibration, maintenance cost or respiration sink.

At the start of each architecture execution, both slots are empty: the model
updates the reserve from the cumulative supply even when no growth is due.
For each organ, AMAPSim then uses two phases. Before materialization, `growth_intents` is
nonempty and `realized_growth_intents` is empty: the model quotes
`organ_allocation_decisions`, with one `(intent_key, realized, allocated_gC)`
record per distinct organ. Quoting never spends carbon. After the architecture
event succeeds, only `realized_growth_intents` is nonempty: the model settles
the accepted quotes once, recording one immutable row per organ in
`allocation_history`. A failed materialization cannot spend its quote.

At each successful call, within floating-point arithmetic,
`initial_reserve_gC + credited_carbon_supply_gC ==
remaining_carbon_gC + spent_carbon_gC`. The spent total is the sum of unique
committed allocation rows. Missing or conflicting demands, invalid supplies,
and settlement without a matching accepted quote raise an error before any
status output is changed. An already committed organ can be settled again
without a second debit. All arithmetic uses the reserve parameter's floating
type; unrepresentable values are rejected.
"""
struct CarbonReserveAllocation{T<:Real} <: PlantSimEngine.Examples.AbstractCarbon_AllocationModel
    initial_reserve_gC::T
end

function CarbonReserveAllocation(; initial_reserve_gC)
    reserve = _finite_nonnegative(initial_reserve_gC, "initial_reserve_gC")
    return CarbonReserveAllocation(float(reserve))
end

PlantSimEngine.inputs_(::CarbonReserveAllocation) = (
    growth_intents=PlantSimEngine.Required(AbstractVector),
    realized_growth_intents=PlantSimEngine.Required(AbstractVector),
    demand_history=PlantSimEngine.Required(AbstractVector),
)
PlantSimEngine.environment_inputs_(model::CarbonReserveAllocation) = (
    cumulative_carbon_supply_gC=zero(model.initial_reserve_gC),
)
PlantSimEngine.outputs_(model::CarbonReserveAllocation) = (
    organ_allocation_decisions=NamedTuple[],
    remaining_carbon_gC=copy(model.initial_reserve_gC),
    spent_carbon_gC=zero(model.initial_reserve_gC),
    credited_carbon_supply_gC=zero(model.initial_reserve_gC),
    allocation_history=NamedTuple[],
)
PlantSimEngine.variable_contracts_(::CarbonReserveAllocation) = (
    growth_intents=AMAPSim.GROWTH_INTENT_CONTRACT,
    realized_growth_intents=AMAPSim.GROWTH_INTENT_CONTRACT,
    demand_history=DEMAND_HISTORY_CONTRACT,
    organ_allocation_decisions=ORGAN_ALLOCATION_DECISION_CONTRACT,
    remaining_carbon_gC=CARBON_RESERVE_CONTRACT,
    spent_carbon_gC=CUMULATIVE_CARBON_CONTRACT,
    credited_carbon_supply_gC=CUMULATIVE_CARBON_CONTRACT,
    cumulative_carbon_supply_gC=CUMULATIVE_CARBON_CONTRACT,
    allocation_history=ALLOCATION_HISTORY_CONTRACT,
)

function _carbon_amount(::Type{T}, value, label) where {T<:Real}
    _finite_nonnegative(value, label)
    # History entries normally have the target type already. Avoid formatting
    # a conversion label and validating the same value again at each step.
    typeof(value) === T && return value
    typed = try
        convert(T, value)
    catch exception
        throw(ArgumentError("$label cannot be represented as $T: " *
                            sprint(showerror, exception)))
    end
    value > zero(value) && iszero(typed) && throw(ArgumentError(
        "$label is positive but underflows to zero in $T",
    ))
    return _finite_nonnegative(typed, "$label in $T")
end

function _only_keyed_record(records, key, label)
    index = nothing
    for (candidate_index, row) in pairs(records)
        hasproperty(row, :intent_key) || throw(ArgumentError(
            "$label records require an intent_key",
        ))
        row.intent_key == key || continue
        index === nothing || throw(ArgumentError(
            "$label contains more than one record for growth intention $key",
        ))
        index = candidate_index
    end
    return index === nothing ? nothing : records[index]
end

function _quoted_organ_demand(::Type{T}, intent, history) where {T<:Real}
    intent isa AMAPSim.GrowthIntent || throw(ArgumentError(
        "growth intention slots must contain only AMAPSim.GrowthIntent values",
    ))
    key = AMAPSim.growth_intent_key(intent)
    record = _only_keyed_record(history, key, "demand_history")
    record === nothing && throw(ArgumentError("no demand was quoted for growth intention $key"))
    hasproperty(record, :demand_gC) && hasproperty(record, :organ_symbol) &&
        hasproperty(record, :organ_index) || throw(ArgumentError(
        "demand_history records require demand_gC, organ_symbol and organ_index",
    ))
    record.organ_symbol === intent.organ_symbol && record.organ_index == intent.organ_index ||
        throw(ArgumentError("quoted organ identity does not match growth intention $key"))
    return key, _carbon_amount(T, record.demand_gC, "organ demand_gC")
end

"""Validate and prepare one organ quote/settlement batch without changing status."""
function _organ_allocation_batch(status, ::Type{T}, budget, old_budget;
                                 expansion=zero(T)) where {T<:Real}
    quoting = !isempty(status.growth_intents)
    settling = !isempty(status.realized_growth_intents)
    quoting && settling && throw(ArgumentError(
        "growth_intents and realized_growth_intents cannot both be nonempty",
    ))

    next_history = copy(status.allocation_history)
    spent = zero(T)
    committed_keys = Set{Any}()
    for record in next_history
        hasproperty(record, :intent_key) && hasproperty(record, :allocated_gC) ||
            throw(ArgumentError("allocation_history records require intent_key and allocated_gC"))
        record.intent_key in committed_keys && throw(ArgumentError(
            "allocation_history contains a duplicate committed growth intention",
        ))
        push!(committed_keys, record.intent_key)
        spent = _finite_result(
            spent + _carbon_amount(T, record.allocated_gC, "committed allocated_gC"),
            "spent carbon",
        )
    end
    spent == status.spent_carbon_gC || throw(ArgumentError(
        "spent_carbon_gC disagrees with the committed allocation history",
    ))
    # Post-emergence expansion has its own ledger. It cannot be spent
    # again on a new organ or added to the immutable birth quote.
    old_budget - spent >= expansion || throw(ArgumentError("committed carbon exceeds the previous supply"))
    old_budget - spent - expansion == status.remaining_carbon_gC || throw(ArgumentError(
        "remaining_carbon_gC disagrees with the carbon ledger",
    ))

    decisions = NamedTuple[]
    seen = Set{Any}()
    quoted_total = spent
    active = settling ? status.realized_growth_intents : status.growth_intents
    for intent in active
        key, demand = _quoted_organ_demand(T, intent, status.demand_history)
        key in seen && continue
        push!(seen, key)
        if key in committed_keys
            committed = _only_keyed_record(next_history, key, "allocation_history")
            committed.allocated_gC == demand || throw(ArgumentError(
                "committed growth intention $key has a different demand",
            ))
            settling || push!(decisions, (intent_key=key, realized=true, allocated_gC=demand))
            continue
        end
        if settling
            quoted = _only_keyed_record(
                status.organ_allocation_decisions, key, "organ_allocation_decisions",
            )
            quoted !== nothing && hasproperty(quoted, :realized) &&
                quoted.realized === true && hasproperty(quoted, :allocated_gC) &&
                quoted.allocated_gC == demand || throw(ArgumentError(
                    "cannot settle growth intention $key without its accepted full-demand quote",
                ))
            next_spent = _finite_result(spent + demand, "spent carbon")
            budget - next_spent >= expansion || throw(ArgumentError(
                "settled carbon exceeds the supplied reserve",
            ))
            push!(next_history, (
                intent_key=key,
                organ_symbol=intent.organ_symbol,
                organ_index=intent.organ_index,
                allocated_gC=demand,
            ))
            spent = next_spent
        else
            next_total = _finite_result(quoted_total + demand, "quoted carbon")
            realized = budget - next_total >= expansion
            realized && (quoted_total = next_total)
            push!(decisions, (
                intent_key=key,
                realized=realized,
                allocated_gC=realized ? demand : zero(T),
            ))
        end
    end

    return (; decisions, next_history, spent)
end

function PlantSimEngine.run!(
    model::CarbonReserveAllocation{T}, status, environment, constants, context,
) where {T}
    credited = _carbon_amount(T, status.credited_carbon_supply_gC, "credited_carbon_supply_gC")
    supply = _carbon_amount(T, environment.cumulative_carbon_supply_gC, "cumulative_carbon_supply_gC")
    supply >= credited || throw(ArgumentError(
        "cumulative_carbon_supply_gC cannot decrease",
    ))
    budget = _finite_result(model.initial_reserve_gC + supply, "total supplied carbon")
    old_budget = _finite_result(model.initial_reserve_gC + credited, "previous supplied carbon")
    batch = _organ_allocation_batch(status, T, budget, old_budget)
    decisions, next_history, spent = batch.decisions, batch.next_history, batch.spent

    # Publish only after validating the complete quote or settlement batch.
    status.organ_allocation_decisions = decisions
    status.credited_carbon_supply_gC = supply
    status.remaining_carbon_gC = budget - spent
    status.spent_carbon_gC = spent
    status.allocation_history = next_history
    return nothing
end

end
