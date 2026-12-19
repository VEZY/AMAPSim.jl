module BranchingMeshes

using AMAPSim: PlantGeom
import JSON

# Export the unit shapes once. The browser reuses them at every node.
# Local +X follows the organ. The tube section has unit diameter.
function prototype(name)
    if name === :stem
        return PlantGeom.extrude_tube_mesh([(0., 0., 0.), (1., 0., 0.)];
            n_sides=10, cap_ends=true, torsion=false)
    elseif name in (:broadleaf, :lobed)
        return PlantGeom.reference_mesh(name; length=1.0, width=1.0).mesh
    end
    return PlantGeom.reference_mesh(name).mesh
end

function pack(name)
    mesh = prototype(name)
    points = [round(Int, x * 10000) for point in PlantGeom.GeometryBasics.coordinates(mesh) for x in point]
    faces = [Base.to_index(i) - 1 for face in PlantGeom.GeometryBasics.faces(mesh) for i in face]
    return (; points, faces)
end

function generate(path)
    names = (:stem, :bud, :broadleaf, :lobed, :blossom, :berry)
    shapes = NamedTuple{names}(map(pack, names))
    license = read(joinpath(pkgdir(PlantGeom), "LICENSE"), String)
    open(io -> JSON.json(io, (; license, shapes...)), path, "w")
    return path
end

end
