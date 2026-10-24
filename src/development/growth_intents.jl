"""An increment of the legacy developmental coordinate per plant and outer step."""
const DEVELOPMENT_INCREMENT_CONTRACT = PlantSimEngine.VariableContract(
    unit=:development_stage,
    basis=:plant,
    temporal=:step,
    aggregation=:total,
    extent=:intensive,
)

"""A collection of pre-creation phytomer intentions, identified by event."""
const GROWTH_INTENT_CONTRACT = PlantSimEngine.VariableContract(
    unit=:growth_intent,
    basis=:phytomer,
    temporal=:event,
    aggregation=:state,
    extent=:extensive,
)

"""
    GrowthIntent

Immutable description of a realized apical test before its phytomer and primary
product are created. `plant_id` is the complete PlantSimEngine object identity;
`bud_id` and `event_id` identify the existing source bud and scheduled action.
`phytomer_rank` is the rank on the bearer axis. `organ_symbol` describes the
primary product; it does not enumerate future lateral branches or their costs.

`development_time` is the virtual developmental coordinate, not physical time.
The intention contains no future MTG ID, mass, dimensions, or carbon estimate.
Those quantities require explicit models and, when needed, a time adapter.
"""
struct GrowthIntent{T<:Real,I}
    plant_id::PlantSimEngine.ObjectId{I}
    bud_id::UInt64
    event_id::EventID
    phytomer_rank::Int
    organ_symbol::Symbol
    development_time::T
end

"""Return the stable plant/bud/event identity of a phytomer intention."""
growth_intent_key(intent::GrowthIntent) = (
    plant_id=intent.plant_id,
    bud_id=intent.bud_id,
    event_id=intent.event_id.value,
)
