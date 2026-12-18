# Generate only into Documenter's build folder. Historical symbols stay
# outside version control and outside CI builds, even with a populated depot.
import JSON, PlantGeom

function export_mesh_gallery(folder; historical=false)
    gb = PlantGeom.GeometryBasics
    rows = mesh_catalogue(; historical)
    if historical && !any(row -> row.source == :smb, rows)
        error("Install the local drawing library before exporting historical meshes.")
    end
    drawings = map(rows) do row
        mesh = reference_mesh(row.name).mesh
        points = Float32[x for p in gb.coordinates(mesh) for x in p]
        faces = Int[Int(i)-1 for face in gb.faces(mesh) for i in face]
        all(isfinite, points) && !isempty(faces) &&
            all(i -> 0 <= i < length(points) ÷ 3, faces) || error("Invalid drawing $(row.name)")
        return (; row..., points, faces)
    end
    # The gallery is the only page that loads this data. No server API is needed.
    open(joinpath(folder, "assets", "mesh-data.js"), "w") do io
        print(io, "window.amapDrawings=", JSON.json(drawings), ";")
    end
    return length(drawings)
end
