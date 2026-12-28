module CalibrationLamina

using LinearAlgebra
import AMAPSim: PlantGeom
const GB = PlantGeom.GeometryBasics
export blade_areas

"""
    blade_areas(mesh, dry_fraction; samples_per_section)

Partition one triangulated lamina into total, green and dry area in squared
mesh units. The vertices must be consecutive cross sections from base to tip,
equally spaced in longitudinal material coordinates. The distal dry fraction
is a fraction of exposed length. Clip triangles at the front, including the
two possible orientations of a diagonal. Pass only the one-sided blade mesh.
"""
function blade_areas(mesh, dry_fraction::Real; samples_per_section::Integer)
    0 <= dry_fraction <= 1 || throw(DomainError(dry_fraction))
    points = GB.coordinates(mesh)
    n = samples_per_section
    n >= 2 && length(points) % n == 0 && length(points) ÷ n >= 2 ||
        throw(ArgumentError("Expected complete cross sections in a blade strip"))
    front = (length(points) ÷ n - 1) * (1 - dry_fraction)
    total = green = 0.
    for face in GB.faces(mesh)
        length(face) == 3 || throw(ArgumentError("Triangulate the blade before measuring it"))
        x,y,z = map(i -> div(Int(i) - 1,n),face)
        lo,hi = min(x,y,z),max(x,y,z)
        left,right = extrema(i -> mod(Int(i) - 1,n),face)
        hi == lo + 1 && right == left + 1 ||
            throw(ArgumentError("Each triangle must span one cell of the blade strip"))
        q = clamp(front - lo,0.,1.)
        # For a single basal vertex the green area is a similar triangle.
        # With two basal vertices the complementary triangle is dry.
        weight = x + y + z == 3lo + 1 ? 1 - (1 - q)^2 : q^2
        a,b,c = points[face[1]],points[face[2]],points[face[3]]
        delta = Float64(norm(cross(b-a,c-a))) / 2
        total += delta
        green += weight * delta
    end
    return (;total,green,dry=total-green)
end
end
