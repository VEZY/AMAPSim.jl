# Local reference geometry. Botany and placement are supplied by the caller.
const _GBMesh = PlantGeom.GeometryBasics
const _DRAWINGS = (
    "blade" => :leaf, "lanceolate" => :leaf, "internode" => :stem,
    "blossom" => :flower, "berry" => :fruit, "bud" => :bud,
)

function _drawing_artifact()
    path = joinpath(pkgdir(@__MODULE__), "Artifacts.toml")
    isfile(path) || return nothing
    hash = Artifacts.artifact_hash("amapsim_symbols", path)
    isnothing(hash) || !Artifacts.artifact_exists(hash) ? nothing : Artifacts.artifact_path(hash)
end

"""
    mesh_catalogue(; historical=true)

List the names, drawing categories, sources and recorded uses of the available
reference meshes. Built-in shapes are schematic. When the optional local
`amapsim_symbols` artifact is installed, historical names also appear.
An empty `uses` list means that the scanned drawing tables supplied no link.
A drawing category does not assign a botanical role to a simulated organ.
"""
function mesh_catalogue(; historical::Bool=true)
    rows = [(name=key, category=category, source=:builtin, uses=String[])
            for (key, category) in _DRAWINGS]
    historical || return rows
    dir = _drawing_artifact()
    isnothing(dir) && return rows
    data = TOML.parsefile(joinpath(dir, "catalogue.toml"))
    for name in sort!(collect(keys(data["symbols"])))
        item = data["symbols"][name]
        push!(rows, (name=name, category=Symbol(item["category"]), source=:smb,
                     uses=String[item["uses"]...]))
    end
    return rows
end

# Face records and point order follow Symbole::read (OutputObj). Only the
# reference surface is needed. Skip normals, display attributes and UV data.
_smb_int(io) = Int(ntoh(read(io, Int32)))
_smb_float(io) = reinterpret(Float32, ntoh(read(io, UInt32)))

function _read_smb_mesh(data::Vector{UInt8})
    io = IOBuffer(data)
    bytesavailable(io) >= 8 || throw(ArgumentError("Missing SMB header"))
    nf, nv = abs(_smb_int(io)), abs(_smb_int(io))
    # Bound counts by the input itself before allocating. A face header uses
    # eight bytes, a corner ten, and each point contains nine Float32 values.
    0 < nf && 0 < nv && 8nf + 36nv <= bytesavailable(io) ||
        throw(ArgumentError("Invalid SMB record counts"))
    faces = _GBMesh.TriangleFace{Int}[]
    start = length(data) - 36nv
    for _ in 1:nf
        position(io) + 8 <= start || throw(ArgumentError("Truncated SMB face"))
        n = _smb_int(io)
        skip(io, 4)
        0 < n && position(io) + 10n <= start || throw(ArgumentError("Invalid SMB face size"))
        first_id = last_id = 0
        for j in 1:n
            skip(io, 4)
            id = abs(_smb_int(io)) + 1
            id <= nv || throw(ArgumentError("Invalid SMB vertex index"))
            skip(io, 2)
            if j == 1
                first_id = id
            elseif j >= 3 && first_id != last_id && first_id != id && last_id != id
                # Use the same polygon fan as PlantGeom's OPF reader.
                push!(faces, (first_id, last_id, id))
            end
            last_id = id
        end
    end
    # entn101 has a single end marker after the point block.
    position(io) == start || (position(io) + 1 == start && last(data) == 0xff) ||
        throw(ArgumentError("Unexpected SMB record size"))
    points = Vector{_GBMesh.Point3f}(undef, nv)
    for i in eachindex(points)
        skip(io, 12)
        p = _GBMesh.Point3f(_smb_float(io), _smb_float(io), _smb_float(io))
        all(isfinite, p) || throw(ArgumentError("Nonfinite SMB vertex"))
        points[i] = p
        skip(io, 12)
    end
    filter!(faces) do f
        a, b, c = (points[i] for i in f)
        !iszero(LinearAlgebra.cross(b-a, c-a))
    end
    isempty(faces) && throw(ArgumentError("No surface triangles in this SMB file"))
    return _GBMesh.Mesh(points, faces)
end

function _lathe_mesh(rings, n=16)
    points = _GBMesh.Point3f[]
    faces = _GBMesh.TriangleFace{Int}[]
    for (x,r) in rings, j in 0:n-1
        push!(points, (x, r*cospi(2j/n), r*sinpi(2j/n)))
    end
    for i in 1:length(rings)-1, j in 1:n
        a, b = (i-1)*n+j, (i-1)*n+mod1(j+1,n)
        rings[i][2] > 0 && push!(faces, (a,b,a+n))
        rings[i+1][2] > 0 && push!(faces, (b,b+n,a+n))
    end
    return _GBMesh.Mesh(points, faces)
end

function _blossom_mesh()
    points = _GBMesh.Point3f[]
    faces = _GBMesh.TriangleFace{Int}[]
    for k in 0:4, i in 0:12, j in -3:3
        t, w = i/12, j/3
        r = 0.045 + 0.55t - 0.052w^2*t
        a = 2pi*k/5 + w*0.56*(1.0-0.45t^6)
        push!(points, (0.18 + 0.34t^2 + 0.06w^2, r*cos(a), r*sin(a)))
        b = length(points)
        if i > 0 && j > -3
            push!(faces, (b-8,b-1,b), (b-8,b,b-7))
        end
    end
    disk = _lathe_mesh([(0,0), (0.12,0.11), (0.24,0.14), (0.32,0)])
    base = length(points)
    append!(points, _GBMesh.coordinates(disk))
    for f in _GBMesh.faces(disk)
        push!(faces, Tuple(f) .+ base)
    end
    return _GBMesh.Mesh(points, faces)
end

"""
    reference_mesh(name)

Load a fresh `PlantGeom.RefMesh` by its exact catalogue name, without network
access. For example, `reference_mesh("blade").mesh` contains the triangulated
surface. Use `PlantGeom.RefMeshPrototype(reference_mesh("blade"))` to size it
with the dimensions of a `:Leaf` in `build_geometry!`. Historical SMB shapes
use the original longitudinal, normal and secondary coordinates.
"""
function reference_mesh(name::AbstractString)
    key = String(name)
    if key == "blade" || key == "lanceolate"
        return PlantGeom.lamina_refmesh(key; max_width=key == "blade" ? 0.42 : 0.18)
    end
    mesh = if key == "internode"
        _lathe_mesh([(0,0), (0,0.10), (1,0.075), (1,0)])
    elseif key == "berry"
        _lathe_mesh([(0.5-0.5cospi(i/20), 0.46sinpi(i/20)) for i in 0:20], 24)
    elseif key == "bud"
        _lathe_mesh([(0,0), (0.12,0.18), (0.32,0.22), (0.6,0.17), (1,0)])
    elseif key == "blossom"
        _blossom_mesh()
    else
        dir = _drawing_artifact()
        valid = occursin(r"^[A-Za-z0-9_][A-Za-z0-9_.-]*\z", key)
        valid && !isnothing(dir) && isfile(joinpath(dir, key*".smb")) ||
            throw(ArgumentError("Unknown drawing $(repr(key)). See mesh_catalogue() for available names."))
        _read_smb_mesh(read(joinpath(dir, key*".smb")))
    end
    return PlantGeom.RefMesh(key, mesh)
end
