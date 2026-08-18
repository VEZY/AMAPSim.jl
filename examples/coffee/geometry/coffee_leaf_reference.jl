using PlantGeom

const COFFEE_LEAF_TOTAL_LENGTH_CM = 13.0
const COFFEE_LEAF_BLADE_LENGTH_CM = 12.0
const COFFEE_LEAF_WIDTH_CM = 5.0
const COFFEE_LEAF_CURVATURE_DEPTH_CM = 0.35
const COFFEE_LEAF_PETIOLE_FRACTION =
    (COFFEE_LEAF_TOTAL_LENGTH_CM - COFFEE_LEAF_BLADE_LENGTH_CM) /
    COFFEE_LEAF_TOTAL_LENGTH_CM

function _coffee_leaf_half_width(u::Float64)
    if u <= COFFEE_LEAF_PETIOLE_FRACTION
        return 0.025
    end
    blade_position =
        (u - COFFEE_LEAF_PETIOLE_FRACTION) /
        (1.0 - COFFEE_LEAF_PETIOLE_FRACTION)
    elliptic_acuminate = sinpi(blade_position)^0.72
    asymmetric_taper = 1.0 - 0.12 * blade_position
    basal_transition = 0.08 * (1.0 - blade_position)^2
    return 0.5 * (0.92 * elliptic_acuminate * asymmetric_taper + basal_transition)
end

function coffee_leaf_refmesh(; n_long::Integer=28, n_half::Integer=5)
    n_long >= 4 || throw(DomainError(n_long, "n_long must be at least four"))
    n_half >= 1 || throw(DomainError(n_half, "n_half must be positive"))

    GB = PlantGeom.GeometryBasics
    Point3 = GB.Point{3,Float64}
    Face3 = GB.TriangleFace{Int}
    column_count = 2 * Int(n_half) + 1
    vertices = Point3[]
    faces = Face3[]

    for longitudinal_index in 0:Int(n_long)
        u = longitudinal_index / Int(n_long)
        half_width = _coffee_leaf_half_width(u)
        blade_position = clamp(
            (u - COFFEE_LEAF_PETIOLE_FRACTION) /
            (1.0 - COFFEE_LEAF_PETIOLE_FRACTION),
            0.0,
            1.0,
        )
        midrib_camber = 0.08 * sinpi(blade_position)
        for transverse_index in -Int(n_half):Int(n_half)
            transverse_fraction = transverse_index / Int(n_half)
            y = half_width * transverse_fraction
            cross_camber =
                0.035 * transverse_fraction^2 * sinpi(blade_position)
            push!(vertices, Point3(u, y, midrib_camber - cross_camber))
        end
    end

    vertex_index(longitudinal_index, transverse_index) =
        longitudinal_index * column_count + transverse_index + Int(n_half) + 1
    for longitudinal_index in 0:(Int(n_long) - 1)
        for transverse_index in -Int(n_half):(Int(n_half) - 1)
            a = vertex_index(longitudinal_index, transverse_index)
            b = vertex_index(longitudinal_index, transverse_index + 1)
            c = vertex_index(longitudinal_index + 1, transverse_index + 1)
            d = vertex_index(longitudinal_index + 1, transverse_index)
            push!(faces, Face3(a, b, c))
            push!(faces, Face3(a, c, d))
        end
    end

    mesh = GB.Mesh(vertices, faces)
    default_material = PlantGeom.RefMesh("coffee leaf material template", mesh).material
    leaf_material = typeof(default_material)(0.12, 0.40, 0.15)
    return PlantGeom.RefMesh(
        "AMAPSim original coffee leaf",
        mesh,
        leaf_material,
    )
end

const COFFEE_LEAF_REF_MESH = coffee_leaf_refmesh()
const COFFEE_LEAF_PROTOTYPE = PlantGeom.RefMeshPrototype(
    COFFEE_LEAF_REF_MESH;
    normalize=true,
    warn=false,
    length_axis=:x,
)

coffee_leaf_prototype() = COFFEE_LEAF_PROTOTYPE
