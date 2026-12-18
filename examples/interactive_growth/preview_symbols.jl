# Display surfaces for the architecture editor. The detached MTG retains the
# botanical owner and pose computed by AMAPSim for each drawn organ.
include(joinpath(@__DIR__, "..", "..", "ext", "shared", "fpa_drawing_library.jl"))

function preview_symbols(parameters)
    companion = splitext(parameters.source.path)[1] * ".headeropf"
    if isfile(companion)
        refs = read_fpa_shapes(read(companion))
        return (; refs=Dict(id => AMAPSim._linetree_reference(ref) for (id, ref) in refs),
            label=basename(companion), complete=true)
    end
    profile = get(DEMO_SYMBOLS, parameters.source.sha256, nothing)
    if isnothing(profile)
        return (; refs=Dict{Int,PlantGeom.RefMesh}(), label="PlantGeom organ geometry", complete=false)
    end
    refs = Dict(id => AMAPSim._linetree_reference(ref)
                for (id, ref) in AMAPSim._drawing_references(profile))
    return (; refs, label="PlantGeom · AMAPSim drawings", complete=false)
end

function dress_preview!(nodes, parameters, symbols)
    counts = Dict{Int,Int}()
    for node in nodes
        PlantGeom.has_geometry(node) || continue
        unit = node
        while !isnothing(unit) && MTG.symbol(unit) !== AMAPSim.AMAPSIM_MTG_SYMBOLS.growth_unit
            unit = parent(unit)
        end
        isnothing(unit) && continue
        # GeomBrancAMAP::findSymbole uses the current growth unit's age.
        age = unit[:PhysiologicalAge]
        isnothing(age) && continue
        id = trunc(Int, AMAPSim.valueat(parameters.axis.topology.symbol_number, trunc(Int, age) - 1))
        counts[id] = get(counts, id, 0) + 1
        ref = get(symbols.refs, id, nothing)
        if isnothing(ref)
            symbols.complete && throw(ArgumentError("FPA requests missing shape $id in $(symbols.label)"))
            continue
        end
        # Reviewed profiles already have their drawing from build_geometry!.
        # A local user library always takes priority over that choice.
        geometry = node[:geometry]
        !symbols.complete && node[:GeometryPrototype] === Symbol(ref.name) && continue
        len = Float64(node[:Length])
        top = Float64(node[:Width])
        bottom = top * Float64(node[:BaseDiameterRatio])
        # Native LineTree tapered symbol coordinates use the source's full
        # transverse factor. Reference meshes retain their authored width.
        warp = let len=len, top=top, bottom=bottom
            point -> begin
                x, y, z = point
                diameter = bottom + x * (top - bottom)
                (len * x, diameter * y, diameter * z)
            end
        end
        node[:geometry] = PlantGeom.PointMappedGeometry(ref, warp;
            transformation=geometry.transformation)
    end
    return counts
end
