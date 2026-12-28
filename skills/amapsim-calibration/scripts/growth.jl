module CalibrationGrowth
using AMAPSim
import AMAPSim: MultiScaleTreeGraph as MTG, PlantGeom

"""Resolve the delay for a view that can only start once a site exists.
All four inputs use the same clock. Pass the earliest *nonempty* sample
as first_seen. Its residual can include a visibility threshold as well as
sampling. Missing samples remain missing.
"""
function onset_lag(target, available; onset=max(target,available), first_seen=missing)
    all(isfinite,(target,available,onset)) && onset>=max(target,available) ||
        throw(ArgumentError("Onset must respect target and bearer availability"))
    ismissing(first_seen) || (isfinite(first_seen) && first_seen>=onset) ||
        throw(ArgumentError("Mesh visible before its declared onset"))
    (; site=max(available-target,zero(target)), expansion=onset-max(target,available),
       sampling=first_seen-onset, total=first_seen-target)
end

"""Check a detached scene whose mesh nodes each declare a botanical SourceID.
Returns the number of distinct contributing source nodes by *source* symbol.
One blade plus its vein counts once. This does not classify functional leaves.
"""
function contributors(plant, scene)
    sources = Dict(MTG.node_id(n)=>MTG.symbol(n)
                   for n in MTG.traverse(plant.result.topology.plant, identity))
    seen = Set{Int}()
    counts = Dict{Symbol,Int}()
    for n in MTG.traverse(scene, identity)
        PlantGeom.has_geometry(n) || continue
        id = get(MTG.node_attributes(n), :SourceID, nothing)
        haskey(sources,id) || error("Unknown or absent source $id for mesh $(MTG.node_id(n))")
        id in seen && continue
        push!(seen, id)
        counts[sources[id]] = get(counts,sources[id],0) + 1
    end
    counts
end

# Existing dossier entry points delegate to the public engine API.
const check_clock = AMAPSim._check_series_clock
const trajectory = AMAPSim.profile_series
end
