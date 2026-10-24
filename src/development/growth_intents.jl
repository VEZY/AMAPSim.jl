"""An increment of the legacy developmental coordinate per plant and outer step."""
const DEVELOPMENT_INCREMENT_CONTRACT = PlantSimEngine.VariableContract(
    unit=:development_stage,
    basis=:plant,
    temporal=:step,
    aggregation=:total,
    extent=:intensive,
)

"""A collection of pre-creation organ intentions, identified within each event."""
const GROWTH_INTENT_CONTRACT = PlantSimEngine.VariableContract(
    unit=:growth_intent,
    basis=:organ,
    temporal=:event,
    aggregation=:state,
    extent=:extensive,
)

"""
    GrowthIntent

Immutable description of an organ before it is created. `plant_id` is the
complete PlantSimEngine object identity;
`bud_id` and `event_id` identify the existing source bud and scheduled action.
`phytomer_rank` locates the bearer phytomer on its axis. `organ_symbol` and
`organ_index` identify the organ kind and its local index within that phytomer.
Each organ has its own key and demand, even when several share an event.

The current apical event emits one primary organ at index 1. Primary organs on
lateral axes receive their own intentions when growth events create them.
Structural containers, branch birth and initial runtime scaffolds are not
organ growth requests.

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
    organ_index::Int
    development_time::T
end

"""Return the stable plant/bud/event/kind/index identity of an organ intention."""
growth_intent_key(intent::GrowthIntent) = (
    plant_id=intent.plant_id,
    bud_id=intent.bud_id,
    event_id=intent.event_id.value,
    organ_symbol=intent.organ_symbol,
    organ_index=intent.organ_index,
)
