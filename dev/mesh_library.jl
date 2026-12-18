"""Install an optional, local AMAPsim drawing library. No network or Git uploads."""
module MeshLibrary
import AMAPSim
import Pkg
using Pkg.Artifacts
using TOML, SHA

# Reviewed names used in the distributed example drawing tables. The label
# "entre-noeud" alone cannot establish what a symbol depicts (see Rauh).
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

function build(source::AbstractString; archive=nothing, pin=false)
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
                AMAPSim._read_smb_mesh(bytes)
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
    file = joinpath(pkgdir(AMAPSim), "Artifacts.toml")
    if pin
        bind_artifact!(file, "amapsim_symbols", hash; lazy=true, force=true)
    else
        artifact_hash("amapsim_symbols", file) == hash ||
            error("Different source library. Review the catalogue before updating its pin.")
    end
    archive === nothing || archive_artifact(hash, archive)
    return (; hash, names=length(index), unique_files=length(unique(r["sha256"] for r in values(index))),
            linked=length(uses), placements=sum(length, values(uses)), rejected)
end

function install(archive::AbstractString)
    hash = artifact_hash("amapsim_symbols", joinpath(pkgdir(AMAPSim), "Artifacts.toml"))
    restored = create_artifact() do dir
        Pkg.PlatformEngines.unpack(archive, dir)
    end
    hash == restored || error("The mesh archive does not match the pinned library")
    return restored
end
end
