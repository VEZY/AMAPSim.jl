module HistoricalWorkshopReplay

import AMAPSim
include(joinpath(pkgdir(AMAPSim), "dev", "native", "native.jl"))

const BRANCH_FATES = ("immediate", "cycle_delayed", "delayed_type_1", "delayed_type_2", "traumatic")

function bearing_paths(plant, ::Type{Path}) where {Path}
    paths = Vector{Path}(undef, length(plant.axes))
    for (id, axis) in pairs(plant.axes)
        axis.active || continue
        if axis.parent == 0
            paths[id] = Path()
            continue
        end
        # Parents precede children. The arena preserves their original IDs
        # even after pruning siblings. axis_organ is the physical, one-based
        # internode rank, while slot is stored zero-based in the native arena.
        bearer = plant.sites[axis.bearer_site]
        kind = Int(axis.branching_kind)
        kind in eachindex(BRANCH_FATES) || throw(ArgumentError("Unknown historical branching mechanism ($kind)."))
        step = (production=Int(axis.lateral_index), fate=BRANCH_FATES[kind],
            rank=Int(bearer.axis_organ), slot=Int(axis.slot) + 1)
        paths[id] = [paths[axis.parent]; step]
    end
    return paths
end

function capture!(frame, plant, parameters, compare_sites)
    paths = compare_sites ? bearing_paths(plant, eltype(frame.segment_sites)) : nothing
    point = eltype(frame.points)
    # Match the active-organ projection in NativeAMAP.observations without
    # allocating the exported frame vectors and diameter fields for every stage.
    for organ in plant.organs
        organ.active || continue
        axis = plant.axes[organ.axis]
        axis.active || continue
        push!(frame.points, point(organ.base...), point(organ.tip...))
        push!(frame.production, axis.lateral_index)
        # LegacyParameter.valueat truncates the zero-based query like the C++
        # int argument to AxisReference::val1DParameter.
        source = eltype(frame.sources)
        site = plant.sites[organ.site]
        gu = plant.growth_units[site.gu]
        position = NativeAMAP.NativeAMAPPlantGeometry.geometry_position(parameters, site, gu)
        symbol_age = trunc(Int, gu.reference_age) + 1
        event = axis.emission
        emission = isnothing(event) ? nothing :
            (; age=Float64(trunc(Int,event.age)+1), position=Float64(trunc(Int,event.position)+1), event.zone, event.law)
        push!(frame.sources, source(Int(organ.rank)+1, :Internode, axis.initial_age,
            trunc(Int, axis.initial_age-1) + 1, symbol_age, trunc(Int, site.reference_age) + 1, position + 1, emission))
        symbol_id = trunc(Int, AMAPSim.valueat(parameters.axis.topology.symbol_number, gu.reference_age))
        placement = eltype(frame.placements)
        push!(frame.placements, placement(organ.diameter_bottom, organ.diameter_top,
            organ.frame[2], organ.frame[3], symbol_id))
        if !isnothing(paths)
            path = paths[organ.axis]
            push!(frame.segment_sites, path)
            frame.sites[path] = get(frame.sites, path, 0) + 1
        end
    end
    return frame
end

"""Capture successive stages using the historical LP64 sampler and native analytic geometry."""
function historical_axis_frames(parameters, stages, seed; compare_sites=false)
    ext = Base.get_extension(AMAPSim, :AMAPSimReferenceAxisExt)
    isnothing(ext) && throw(ArgumentError("Load Bonito and WGLMakie to open the workshop."))
    n = length(parameters.lateral_productions)
    n <= 3 || throw(ArgumentError("Historical replay supports up to three lateral productions. This model contains $n."))
    try
        model = NativeAMAP.NativeModel(parameters; seed)
        return map(stages) do stage
            NativeAMAP.advance_to!(model, stage)
            frame = ext.StageSkeleton()
            capture!(frame, model.plant, model.geometry_parameters, compare_sites)
        end
    catch err
        err isa ArgumentError || rethrow()
        throw(ArgumentError("Historical replay failed for this model or these stages. " * err.msg))
    end
end

end
