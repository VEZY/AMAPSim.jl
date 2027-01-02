const _ProfilePart = @NamedTuple{node_id::Int, part::Symbol, source_id::Int,
    source_symbol::Symbol, explicit_source::Bool, area_m2::Float64}

function _profile_mesh_area(mesh)
    gb = PlantGeom.GeometryBasics
    points = gb.coordinates(mesh)
    area = sum(f -> gb.area(points, f), gb.faces(mesh); init=0.0)
    isfinite(area) || throw(ArgumentError("Non-finite profile mesh area"))
    return area
end

"""
    profile_parts(plant::ProfiledPlant; scene=profile_geometry(plant))

Return one named tuple per mesh in traversal order. Pass an unmodified scene
from the current plant and stage, without additional ground geometry.

`node_id` and `part` identify the visual node and its symbol. `source_id`
and `source_symbol` identify the botanical node in the original plant.
`explicit_source` records whether the view supplies a `SourceID`. A native
mesh without one must have the same ID and symbol as a botanical node.

`area_m2` sums the areas of all faces in that mesh in square metres. This
includes closed surfaces, dry tissue and any parts below ground. Select the
relevant blade meshes before summing leaf area. Several meshes can share
one source, and one mesh can contain multiple leaflets, flowers or fruits.
For example, count distinct leaf sites contributing geometry with
`length(unique(r.source_id for r in profile_parts(plant) if r.source_symbol === :Leaf))`.
"""
function profile_parts(plant::ProfiledPlant; scene=profile_geometry(plant))
    sources = Dict(node_id(n) => symbol(n) for n in traverse(plant.result.topology.plant, identity))
    shape = plant.profile.shape
    detached = shape isa Union{ProfileModel{:shape,:pinnate},_SheathingShape}
    area_scale = shape isa ProfileModel{:shape,:pinnate} ? 1.0 : 1e-4
    rows = _ProfilePart[]
    for n in traverse(scene, identity)
        PlantGeom.has_geometry(n) || continue
        attrs = MultiScaleTreeGraph.node_attributes(n)
        id, part = node_id(n), symbol(n)
        explicit = haskey(attrs, :SourceID)
        source = get(attrs, :SourceID, id)
        source isa Integer && haskey(sources, source) ||
            throw(ArgumentError("Invalid source $source for profile mesh $id"))
        origin = sources[source]
        if !explicit && (detached || get(attrs, :VisualPart, false) || origin !== part)
            throw(ArgumentError("Missing SourceID for derived profile mesh $id"))
        end
        area = area_scale * _profile_mesh_area(PlantGeom.refmesh_to_mesh(n))
        push!(rows, _ProfilePart((id,part,source,origin,explicit,area)))
    end
    return rows
end
