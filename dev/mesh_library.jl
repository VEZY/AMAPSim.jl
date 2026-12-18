"""Build the optional local AMAPsim archive and compare its surfaces with C++."""
module MeshLibrary
import PlantGeom
import Pkg
using Pkg.Artifacts
using TOML, SHA

# Frozen metadata for byte-identical reproduction of the original archive.
# PlantGeom owns the curated names, categories and aliases shown to users.
const GROUPS = (
    leaf = ("feulit2", "feumeri", "feumeri1", "feumeri2", "feucecro", "feueucapf1",
            "feuipopulus", "aigu101", "debfcocod", "debfcocog", "finfcocod",
            "finfcocog", "milfcocod", "milfcocog"),
    stem = ("entn105", "entn106", "fentn105", "nentn105", "rachcoco"),
    flower = ("fleu101", "fleumeri", "fleumeri1", "fleumeri2", "fleumeri3", "fleulau"),
    fruit = ("frumeri", "frumeri1", "coconut", "abricot"),
)

function category(name)
    for (group, names) in pairs(GROUPS)
        name in names && return string(group)
    end
    return "unclassified"
end

function uses_by_symbol(folder)
    uses = Dict{String,Vector{String}}()
    isdir(folder) || return uses
    for (root, _, files) in walkdir(folder), file in sort(files)
        stem, ext = splitext(file)
        lowercase(ext) == ".dta" && isfile(joinpath(root, stem * ".fpa")) || continue
        lines = readlines(joinpath(root, file))
        count = parse(Int, first(split(first(lines))))
        for line in lines[2:count+1]
            fields = split(line)
            id = parse(Int, fields[2])
            name = string(fields[3])
            push!(get!(uses, name, String[]), "$stem #$id")
        end
    end
    return uses
end

function pinned_hash()
    file = joinpath(pkgdir(PlantGeom), "Artifacts.toml")
    hash = artifact_hash("amapsim_symbols", file)
    isnothing(hash) && error("This PlantGeom installation has no AMAPsim drawing collection")
    return hash
end

function build(source::AbstractString; archive=nothing)
    folder = joinpath(source, "symboles")
    uses = uses_by_symbol(joinpath(source, "bdd"))
    index = Dict{String,Any}()
    rejected = Dict{String,String}()
    hash = create_artifact() do dir
        for file in sort(readdir(folder))
            name, ext = splitext(file)
            lowercase(ext) == ".smb" || continue
            occursin(r"^[A-Za-z0-9_][A-Za-z0-9_.-]*\z", name) || error("Invalid file name $file")
            bytes = read(joinpath(folder, file))
            try
                PlantGeom._read_smb_mesh(bytes)
            catch e
                e isa ArgumentError || rethrow()
                rejected[name] = e.msg
                continue
            end
            write(joinpath(dir, name * ".smb"), bytes)
            index[name] = Dict("category"=>category(name), "sha256"=>bytes2hex(sha256(bytes)),
                               "uses"=>sort(get(uses, name, String[])))
        end
        isempty(index) && error("No readable SMB surfaces in $folder")
        missing = setdiff(keys(uses), keys(index))
        isempty(missing) || error("Missing shapes referenced by drawing tables: $(join(missing, ", "))")
        open(joinpath(dir, "catalogue.toml"), "w") do io
            TOML.print(io, Dict("symbols"=>index, "rejected"=>rejected); sorted=true)
        end
    end
    hash == pinned_hash() || error("Source library differs from the PlantGeom artifact")
    archive === nothing || archive_artifact(hash, archive)
    return (; hash, names=length(index), unique_files=length(unique(r["sha256"] for r in values(index))),
            linked=length(uses), placements=sum(length, values(uses)), rejected)
end

"""Write every original surface for comparison with the C++ reader, including hidden aliases."""
function write_surfaces(io::IO)
    hash = pinned_hash()
    artifact_exists(hash) || error("Install the PlantGeom drawing collection first")
    dir = artifact_path(hash)
    gb = PlantGeom.GeometryBasics
    for file in readdir(dir)
        name, ext = splitext(file)
        ext == ".smb" || continue
        mesh = PlantGeom._read_smb_mesh(read(joinpath(dir, file)))
        print(io, name, '\t')
        join(io, (Float64(x) for p in gb.coordinates(mesh) for x in p), ',')
        print(io, '\t')
        join(io, (Int(i) - 1 for face in gb.faces(mesh) for i in face), ',')
        println(io)
    end
end
end
