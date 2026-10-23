"""Small deterministic mesh diagnostics; execute Julia through Kaimon.

Authored native polygons remain distinct from the explicitly declared portable
fan triangulation. No comparison establishes the native renderer's GPU triangles.
"""
module AMAPSimMeshQualification

using LinearAlgebra, SHA, TOML
import PlantGeom

export mesh_record, mesh_metrics, compare_meshes, triangulate_polygons,
    qualify_native_fixture, native_vertices, julia_geometry, mesh_arrays, compact_report

sha(path) = bytes2hex(sha256(read(path)))

function triangulate_polygons(polygons)
    triangles = Vector{Int}[]
    for polygon in polygons
        length(polygon) >= 3 || throw(ArgumentError("a polygon requires at least three indices"))
        for j in 2:(length(polygon) - 1)
            push!(triangles, [Int(polygon[1]), Int(polygon[j]), Int(polygon[j + 1])])
        end
    end
    return triangles
end

function mesh_record(vertices, polygons; length_unit, normals=nothing)
    length_unit in ("m", "cm", "mm", "reference") || throw(ArgumentError("declare m, cm, mm or source reference coordinates explicitly"))
    points = Vector{Float64}[]
    for point in vertices
        length(point) == 3 && all(x -> x isa Real && isfinite(x), point) ||
            throw(ArgumentError("mesh vertices must have three finite coordinates"))
        push!(points, Float64.(collect(point)))
    end
    faces = Vector{Int}[]
    for polygon in polygons
        length(polygon) >= 3 && all(x -> x isa Integer && !(x isa Bool) && 1 <= x <= length(points), polygon) ||
            throw(ArgumentError("polygon indices must be one-based integers within the vertex array"))
        push!(faces, Int.(collect(polygon)))
    end
    record = Dict{String,Any}("vertices" => points, "polygons" => faces,
        "length_unit" => length_unit,
        "triangulation" => "declared_first_vertex_fan_not_native_GPU_observation")
    if normals !== nothing
        all(n -> length(n) == 3 && all(x -> x isa Real && isfinite(x), n), normals) ||
            throw(ArgumentError("stored normals must have three finite coordinates"))
        record["stored_normals"] = [Float64.(collect(n)) for n in normals]
    end
    return record
end

function mesh_record(mesh; length_unit)
    return mesh_record(PlantGeom.GeometryBasics.coordinates(mesh),
        PlantGeom.GeometryBasics.faces(mesh); length_unit)
end

function edge_metrics(polygons)
    incidence = Dict{Tuple{Int,Int},Vector{Int}}()
    for polygon in polygons
        for j in eachindex(polygon)
            a, b = polygon[j], polygon[mod1(j + 1, length(polygon))]
            edge = minmax(a, b)
            push!(get!(incidence, edge, Int[]), a <= b ? 1 : -1)
        end
    end
    return Dict{String,Any}("edge_count" => length(incidence),
        "boundary_edges" => count(v -> length(v) == 1, values(incidence)),
        "nonmanifold_edges" => count(v -> length(v) > 2, values(incidence)),
        "inconsistent_shared_edge_orientation" => count(v -> length(v) == 2 && v[1] == v[2], values(incidence)),
        "collapsed_index_edges" => count(e -> e[1] == e[2], keys(incidence)))
end

function mesh_metrics(record)
    checked = mesh_record(record["vertices"], record["polygons"]; length_unit=record["length_unit"])
    vertices, polygons = checked["vertices"], checked["polygons"]
    triangles = triangulate_polygons(polygons)
    areas, normals, volume_terms = Float64[], Vector{Float64}[], Float64[]
    nonplanarity = Float64[]
    for triangle in triangles
        a, b, c = vertices[triangle]
        cross_product = cross(b - a, c - a)
        twice_area = norm(cross_product)
        push!(areas, twice_area / 2)
        push!(normals, iszero(twice_area) ? zeros(3) : cross_product / twice_area)
        push!(volume_terms, dot(a, cross(b, c)) / 6)
    end
    for polygon in polygons
        origin = vertices[first(polygon)]
        normal = zeros(3)
        for j in 2:(length(polygon) - 1)
            normal += cross(vertices[polygon[j]] - origin, vertices[polygon[j + 1]] - origin)
        end
        scale = norm(normal)
        push!(nonplanarity, iszero(scale) ? 0.0 : maximum(abs(dot(p - origin, normal / scale)) for p in vertices[polygon]))
    end
    edges = edge_metrics(polygons)
    bbox = isempty(vertices) ? Dict{String,Any}("available" => false) :
        Dict{String,Any}("available" => true,
            "minimum" => [minimum(v[j] for v in vertices) for j in 1:3],
            "maximum" => [maximum(v[j] for v in vertices) for j in 1:3])
    return Dict{String,Any}("vertex_count" => length(vertices), "polygon_count" => length(polygons),
        "derived_triangle_count" => length(triangles), "surface_area" => sum(areas),
        "area_unit" => record["length_unit"] * "^2",
        "degenerate_triangles" => count(iszero, areas),
        "repeated_index_polygons" => count(p -> length(unique(p)) != length(p), polygons),
        "maximum_polygon_nonplanarity" => isempty(nonplanarity) ? 0.0 : maximum(nonplanarity),
        "triangle_areas" => areas, "geometric_triangle_normals" => normals,
        "geometric_normal_contract" => "cross product of declared fan triangle edges; zero for collapsed triangles",
        "topology" => edges, "bounds" => bbox,
        "oriented_volume_of_declared_fan" => sum(volume_terms),
        "volume_interpretation" => edges["boundary_edges"] == 0 ? "closed_candidate_check_orientation_and_nonmanifold_counts" : "open_surface_not_a_solid_volume")
end

function vector_residuals(actual, reference)
    length(actual) == length(reference) || return Dict{String,Any}("available" => false,
        "actual_count" => length(actual), "reference_count" => length(reference))
    errors = [maximum(abs.(a .- b)) for (a, b) in zip(actual, reference)]
    return Dict{String,Any}("available" => true, "compared_vectors" => length(errors),
        "maximum_component_error" => isempty(errors) ? 0.0 : maximum(errors),
        "exact_vector_count" => count(isequal(a, b) for (a, b) in zip(actual, reference)))
end

function compare_meshes(actual, native; coordinate_atol=1.0e-6)
    actual["length_unit"] == native["length_unit"] || throw(ArgumentError("mesh length units differ; convert explicitly before comparing"))
    coordinate_atol isa Real && isfinite(coordinate_atol) && coordinate_atol >= 0 ||
        throw(ArgumentError("coordinate_atol must be finite and nonnegative"))
    a, b = mesh_metrics(actual), mesh_metrics(native)
    coordinates = vector_residuals(actual["vertices"], native["vertices"])
    coordinates["declared_atol"] = Float64(coordinate_atol)
    coordinates["within_declared_atol"] = coordinates["available"] && coordinates["maximum_component_error"] <= coordinate_atol
    same_polygons = actual["polygons"] == native["polygons"]
    same_triangles = triangulate_polygons(actual["polygons"]) == triangulate_polygons(native["polygons"])
    normals = same_triangles ? vector_residuals(a["geometric_triangle_normals"], b["geometric_triangle_normals"]) :
        Dict{String,Any}("available" => false, "reason" => "face correspondence differs")
    stored = haskey(actual, "stored_normals") && haskey(native, "stored_normals") ?
        vector_residuals(actual["stored_normals"], native["stored_normals"]) :
        Dict{String,Any}("available" => false, "reason" => "stored normal attributes not jointly observed")
    return Dict{String,Any}("coordinate_comparison" => coordinates,
        "authored_polygon_index_and_winding_identity" => same_polygons,
        "declared_fan_triangle_index_and_winding_identity" => same_triangles,
        "area_absolute_error" => abs(a["surface_area"] - b["surface_area"]),
        "geometric_normal_comparison" => normals, "stored_normal_comparison" => stored,
        "actual_metrics" => a, "native_metrics" => b,
        "global_native_mesh_parity_claim" => false,
        "triangulation_scope" => "authored native polygon records and declared fan only; native GPU tessellation unobserved")
end

native_vertices(case) = case["vertices"]
_native_polygons(asset) = haskey(asset, "native_polygons1based") ? asset["native_polygons1based"] : asset["native_polygons"]

function _native_affine(case)
    m = Float64.(case["native_matrix12"])
    length(m) == 12 && all(isfinite, m) || throw(ArgumentError("native_matrix12 must be a finite row-major 3x4 matrix"))
    linear = [m[1] m[2] m[3]; m[5] m[6] m[7]; m[9] m[10] m[11]]
    translation = [m[4], m[8], m[12]]
    # Final assignments in original Symbole::CalculerPoints: (y,z,-x)/100.
    # ObjFormat's earlier source-frame matrix gives the documented combined
    # (-worldX,worldZ,-worldY)/100 contract; do not apply that matrix twice.
    permutation = [0.0 1.0 0.0; 0.0 0.0 1.0; -1.0 0.0 0.0]
    return linear, translation, permutation
end

"""Materialize SOURCE SMB vertices under shared explicit placement inputs.

Native world outputs are observations only and never enter this constructor.
This is a validation adapter, not a production SMB importer or pose comparison.
"""
function julia_geometry(asset, case)
    GB = PlantGeom.GeometryBasics
    source = mesh_record(asset["reference_vertices"], _native_polygons(asset); length_unit="reference")
    faces = triangulate_polygons(source["polygons"])
    mesh = GB.Mesh(GB.Point{3,Float64}.(source["vertices"]), GB.TriangleFace{Int}.(Tuple.(faces)))
    reference = PlantGeom.RefMesh("native SMB source: " * asset["name"], mesh)
    bottom, top = Float64(case["bottom_diameter_cm"]), Float64(case["top_diameter_cm"])
    all(x -> isfinite(x) && x >= 0, (bottom, top)) || throw(ArgumentError("native diameters must be finite and nonnegative"))
    taper = point -> begin
        factor = bottom + Float64(point[1]) * (top - bottom)
        (Float64(point[1]), Float64(point[2]) * factor, Float64(point[3]) * factor)
    end
    linear, translation, permutation = _native_affine(case)
    transform = PlantGeom.AffineMap(permutation * linear / 100.0,
        permutation * translation / 100.0)
    return PlantGeom.PointMappedGeometry(reference, taper; transformation=transform)
end

function mesh_arrays(geometry)
    mesh = PlantGeom.geometry_to_mesh(geometry)
    return (vertices=[Float64.(collect(p)) for p in PlantGeom.GeometryBasics.coordinates(mesh)],
        triangles=[Int.(collect(f)) for f in PlantGeom.GeometryBasics.faces(mesh)])
end

function _normal_statistics(normals)
    lengths = norm.(normals)
    return Dict{String,Any}("count" => length(lengths), "zero_count" => count(iszero, lengths),
        "maximum_length_error_from_unit" => isempty(lengths) ? 0.0 : maximum(abs.(lengths .- 1)))
end

function _forward_source_normals(asset, case)
    linear, _, permutation = _native_affine(case)
    return map(asset["reference_normals"]) do source
        normal = linear * Float64.(source)
        magnitude = norm(normal)
        iszero(magnitude) ? zeros(3) : permutation * (normal / magnitude)
    end
end

function _verify_fixture_pins(document, path)
    package_root = dirname(@__DIR__)
    counts = Dict{String,Int}()
    for (table, root) in (("artifacts", dirname(path)), ("tools", package_root))
        records = get(document, table, nothing)
        records === nothing && throw(ArgumentError("native fixture lacks $table integrity records"))
        entries = records isa AbstractDict ? values(records) : records
        checked = 0
        for entry in entries
            relative = entry["path"]
            !isabspath(relative) && all(part -> part != "..", splitpath(relative)) ||
                throw(ArgumentError("native fixture integrity path leaves its root"))
            sha(joinpath(root, relative)) == entry["sha256"] ||
                throw(ArgumentError("native fixture $table hash differs: $relative"))
            checked += 1
        end
        counts[table] = checked
    end
    return counts
end

"""Qualify native SMB world surfaces under shared native placement inputs.

The result retains paired vertices and actual native polygons for rendering and
recomputation. Every polygon fan is explicitly derived, never reported as an
observation of the historical renderer's triangulation. Native stored normals
are a separate forward-transformed attribute contract, not surface normals.
"""
function qualify_native_fixture(path; coordinate_atol=1.0e-6)
    document = TOML.parsefile(path)
    document["schema_version"] == 1 || throw(ArgumentError("unsupported native symbol fixture"))
    startswith(document["expected_data_origin"], "original_cpp_") ||
        throw(ArgumentError("fixture is not declared original C++ symbol output"))
    startswith(document["native_matrix_layout"], "row-major 3x4") ||
        throw(ArgumentError("native matrix layout differs from the declared source contract"))
    document["length_unit"] == "m" || throw(ArgumentError("native export must explicitly declare metres"))
    document["polygon_index_base"] == 1 || throw(ArgumentError("native polygon indices must be one-based"))
    pins = _verify_fixture_pins(document, path)
    index_path = joinpath(dirname(path), "index.toml")
    isfile(index_path) || throw(ArgumentError("native fixture lacks companion integrity index"))
    index_pins = _verify_fixture_pins(TOML.parsefile(index_path), index_path)
    assets = Dict(asset["name"] => asset for asset in document["assets"])
    length(assets) == length(document["assets"]) || throw(ArgumentError("duplicate native asset name"))
    results = Dict{String,Any}[]
    for case in document["cases"]
        haskey(assets, case["asset_name"]) || throw(ArgumentError("native case references an unknown asset"))
        asset = assets[case["asset_name"]]
        geometry = julia_geometry(asset, case)
        mesh = PlantGeom.geometry_to_mesh(geometry)
        actual = mesh_record(mesh; length_unit="m")
        native = mesh_record(case["vertices"], _native_polygons(asset); length_unit="m", normals=case["normals"])
        comparison = compare_meshes(actual, native; coordinate_atol)
        forward = _forward_source_normals(asset, case)
        geometric_vertex = [Float64.(collect(n)) for n in PlantGeom.normals_vertex(mesh)]
        push!(results, Dict{String,Any}("name" => case["name"], "asset_name" => asset["name"],
            "scope" => case["scope"], "dta_label" => asset["dta_label"],
            "resource_sha256" => asset["resource_sha256"],
            "owner_context" => Dict{String,Any}(key => case[key] for key in
                ("profile", "axis_id", "axis_internode_index_zero_based") if haskey(case, key)),
            "uv_source_count" => length(asset["uv"]),
            "texture_parity_claim" => false,
            "comparison" => comparison, "actual" => actual, "native" => native,
            "input_case" => case,
            "source_reference_vertices" => asset["reference_vertices"],
            "forward_native_normal_formula_residual" => vector_residuals(forward, case["normals"]),
            "native_stored_normal_statistics" => _normal_statistics(case["normals"]),
            "geometric_vertex_vs_native_stored_normal_residual" => vector_residuals(geometric_vertex, case["normals"]),
            "normal_contract" => "native stored normals are normalized A*n then export permutation, without inverse-transpose or taper Jacobian; surface normals are recomputed from actual fan triangles and compared separately",
            "shared_placement_input" => true,
            "production_SMB_importer_claim" => false))
    end
    return Dict{String,Any}("schema_version" => 1, "fixture_sha256" => sha(path),
        "integrity" => merge(Dict{String,Any}("all_recorded_pins_verified" => true,
            "index_sha256" => sha(index_path), "companion_index_counts" => index_pins), pins),
        "length_unit" => "m", "area_unit" => "m^2", "cases" => results,
        "geometry_source" => "PlantGeom.PointMappedGeometry from source SMB vertices + public AffineMap",
        "scientific_scope" => "native asset materialization under shared explicit taper and placement inputs; architecture pose and production asset import remain separate",
        "native_GPU_triangulation_observed" => false,
        "global_native_mesh_parity_claim" => false)
end

"""Remove protected raw geometry from a portable numerical summary.

Full qualification results and figures can be retained in the external output
location. This summary contains hashes, counts, scalar metrics and residuals.
"""
function compact_report(report)
    compact = deepcopy(report)
    for row in compact["cases"]
        for key in ("actual", "native", "input_case", "source_reference_vertices")
            pop!(row, key, nothing)
        end
        for key in ("actual_metrics", "native_metrics")
            metrics = row["comparison"][key]
            pop!(metrics, "triangle_areas", nothing)
            pop!(metrics, "geometric_triangle_normals", nothing)
        end
    end
    return compact
end

end # module
