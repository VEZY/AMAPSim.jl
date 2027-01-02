function _check_series_clock(times, ages)
    length(times) == length(ages) && !isempty(times) ||
        throw(ArgumentError("Provide one age per development time"))
    for xs in (times, ages)
        all(x->x isa Real && isfinite(x),xs) && all(>(0),diff(xs)) ||
            throw(ArgumentError("A sequence requires strictly increasing, finite coordinates"))
    end
    first(times) >= 0 || throw(ArgumentError("Negative development time"))
end

"""
    profile_series(observe, profile, times; ages=times, seed=2026)

Advance one individual. The observation receives (frame, plant) and returns
measurements for that frame. Save copies of values, never the live plant.
The caller supplies the observation clock and documents its units and origin.
Replay the endpoint independently and check the full event trace and summary.
"""
function profile_series(observe, profile, times; ages=times, seed=2026)
    _check_series_clock(times, ages)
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

"""
    profile_series(profile, times; ages=times, seed=2026)

Observe the emitted site count and number of AMAPSim events of a single
individual on a development grid. Pass a do-block `(i, plant) -> ...` to
extract more, for example `profile_dimensions(plant)` on calibrated profiles.
Ages label the observations and do not drive development.
"""
profile_series(profile,times;kwargs...) = profile_series((_,_)->nothing,profile,times;kwargs...)

"""
    profile_dimensions(plant; scene=profile_geometry(plant), azimuths=0:60:300)

Return the above-ground height, lateral widths and minimum z in metres.
The origin is the plant's local z=0. Widths are orthographic spans of mesh
vertices on or above the floor, along each horizontal screen axis in degrees.
`parts` counts visible mesh objects by symbol, independently of leaf sites.
Use an individual grown at the origin, without additional ground geometry.
"""
function profile_dimensions(plant::ProfiledPlant; scene=profile_geometry(plant), azimuths=0:60:300)
    angles = collect(azimuths)
    !isempty(angles) && all(isfinite,angles) || throw(ArgumentError("Invalid azimuths"))
    factor = haskey(plant.profile.models,:rachis) ? 1.0 : 0.01
    directions = sincosd.(Float64.(angles))
    lo, hi = fill(Inf,length(angles)), fill(-Inf,length(angles))
    low, high = Inf,-Inf
    parts = Dict{Symbol,Int}()
    for n in traverse(scene,identity)
        PlantGeom.has_geometry(n) || continue
        parts[symbol(n)] = get(parts,symbol(n),0) + 1
        mesh = PlantGeom.refmesh_to_mesh(n)
        for p in PlantGeom.GeometryBasics.coordinates(mesh)
            all(isfinite,p) || throw(ArgumentError("Non-finite mesh vertex"))
            low = min(low,p[3])
            p[3] < 0 && continue
            high = max(high,p[3])
            for (i,(s,c)) in enumerate(directions)
                q = c*p[1] + s*p[2]
                lo[i] = min(lo[i],q)
                hi[i] = max(hi[i],q)
            end
        end
    end
    return (height_m=isfinite(high) ? high*factor : missing,
        widths_m=isfinite(high) ? (hi .- lo).*factor : fill(missing,length(lo)),
        min_z_m=isfinite(low) ? low*factor : missing, azimuths=angles, parts=parts)
end
