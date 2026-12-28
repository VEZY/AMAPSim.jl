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

function check_clock(times, ages)
    length(times) == length(ages) && !isempty(times) ||
        throw(ArgumentError("Provide one age per development time"))
    for xs in (times, ages)
        all(x->x isa Real && isfinite(x),xs) && all(>(0),diff(xs)) ||
            throw(ArgumentError("A sequence requires strictly increasing, finite coordinates"))
    end
    first(times) >= 0 || throw(ArgumentError("Negative development time"))
end

"""
    trajectory(observe, profile, times; ages=times, seed=2026)

Advance one individual. The observation receives (frame, plant) and returns
measurements for that frame. Save copies of values, never the live plant.
The caller supplies the observation clock and documents its units and origin.
Replay the endpoint independently and check the full event trace and summary.
"""
function trajectory(observe, profile, times; ages=times, seed=2026)
    check_clock(times, ages)
    p = generate_plant(profile; seed)
    rows = map(eachindex(times)) do i
        advance_to!(p, times[i])
        events = event_table(p)
        state = only(summary_table(p))
        result = observe(i, p)
        isequal(events,event_table(p)) && isequal(state,only(summary_table(p))) ||
            error("Observation changed development at frame $i")
        (; frame=i, time=times[i], age=ages[i], leaves=state.leaf_count,
           events=length(events), result)
    end
    t = last(times)
    ref = if isinteger(t)
        generate_plant(profile; seed, stage=Int(t))
    else
        advance_to!(generate_plant(profile; seed), t)
    end
    isequal(event_table(p),event_table(ref)) && isequal(summary_table(p),summary_table(ref)) ||
        error("The sampled trajectory disagrees with direct growth at $t")
    rows
end
end
