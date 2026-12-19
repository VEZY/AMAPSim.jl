module CherryMeshes
import AMAPSim
import AMAPSim: PlantGeom
import JSON
const GB = PlantGeom.GeometryBasics

function generate(path)
    parameters = AMAPSim.read_parameters(joinpath(pkgdir(AMAPSim),"test","fixtures","native_originals","merisier.fpa"))
    drawing = AMAPSim._drawing_at_age(parameters, 600, :merisier)
    @assert drawing.kind === :leaf && drawing.name == "feumeri2"
    mesh = AMAPSim._linetree_reference(PlantGeom.reference_mesh(drawing.name)).mesh
    points = [round(Int,x*10000) for point in GB.coordinates(mesh) for x in point]
    faces = [Base.to_index(i)-1 for face in GB.faces(mesh) for i in face]
    credit = "AMAPSim symbol library, AMAP (CIRAD), via PlantGeom. LineTree axes and winding, coordinates rounded to 0.0001. CC BY 4.0 https://creativecommons.org/licenses/by/4.0/"
    write(path, JSON.json((;name=drawing.name, credit, points, faces)))
    return path
end
end
