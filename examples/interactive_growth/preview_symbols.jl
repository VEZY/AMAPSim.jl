# Display surfaces for the architecture editor. The detached MTG retains the
# botanical owner and pose computed by AMAPSim for each drawn organ.
include(joinpath(@__DIR__, "..", "..", "ext", "shared", "fpa_drawing_library.jl"))

# LineTree writes the symbol columns as main, normal, secondary. PlantGeom's
# local pose is main, secondary, normal. Swap the transverse coordinates once
# per prototype and retain its authored front under that reflection.
function preview_reference(ref)
    points = [GB.Point3d(x, z, y) for (x, y, z) in GB.coordinates(ref.mesh)]
    faces = [GB.GLTriangleFace(face[1], face[3], face[2]) for face in GB.faces(ref.mesh)]
    return PlantGeom.RefMesh(ref.name, GB.Mesh(points, faces), ref.material)
end

function preview_symbols(parameters)
    companion = splitext(parameters.source.path)[1] * ".headeropf"
    if isfile(companion)
        refs = read_fpa_shapes(read(companion))
        return (; refs=Dict(id => preview_reference(ref) for (id, ref) in refs),
            label=basename(companion), complete=true)
    end
    profile = get(DEMO_SYMBOLS, parameters.source.sha256, nothing)
    if isnothing(profile)
        return (; refs=Dict{Int,PlantGeom.RefMesh}(), label="generic organ tubes", complete=false)
    end
    # The profiles distributed without their drawing library get a schematic
    # blade. Use the reviewed FPA symbol IDs; Nature 2 also occurs in flowers.
    refs = Dict(id => preview_reference(PlantGeom.lamina_refmesh("schematic blade";
        length=1.0, max_width=width, n_long=8, n_half=2)) for (id, width) in demo_leaf_widths(profile))
    return (; refs, label="schematic leaf blades and organ tubes", complete=false)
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
        tube = node[:geometry]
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
            transformation=tube.transformation)
    end
    return counts
end
