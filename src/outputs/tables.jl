"""
    event_table(model)

Return all normalized AMAPSim event-trace rows as a Tables.jl-compatible row
table. Rows are ordered by plant MTG node ID and then by processing order
within each plant. `plant_id`, `plant_index`, and `event_index` are prepended so
multi-plant outputs remain self-identifying.
"""
function event_table(model)
    plants = collect(PlantSimEngine.model_objects(
        model;
        scale=AMAPSIM_MTG_SYMBOLS.plant,
    ))
    sort!(plants; by=plant -> node_id(plant.status.node))
    rows = NamedTuple[]
    for plant in plants
        hasproperty(plant.status, :event_trace) || continue
        plant_id = node_id(plant.status.node)
        plant_index = index(plant.status.node)
        for (event_index, event) in enumerate(plant.status.event_trace)
            push!(rows, merge((; plant_id, plant_index, event_index), event))
        end
    end
    return Tables.rowtable(rows)
end
