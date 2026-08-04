using Pkg
using TOML

const PACKAGE_ROOT = normpath(joinpath(@__DIR__, ".."))
const SNAPSHOT_PATH = joinpath(@__DIR__, "dependencies.toml")
const DEFAULT_DEV_ROOT = normpath(joinpath(@__DIR__, "..", "..", ".."))

function package_path(name::String, metadata::Dict{String,Any}, dev_root::String)
    variable = "AMAPSIM_" * uppercase(name) * "_PATH"
    return normpath(get(ENV, variable, joinpath(dev_root, metadata["relative_path"])))
end

function validate_checkout(name::String, metadata::Dict{String,Any}, path::String)
    project_path = joinpath(path, "Project.toml")
    isfile(project_path) || error(
        "Missing $name checkout at $path. Set AMAPSIM_DEV_ROOT or " *
        "AMAPSIM_$(uppercase(name))_PATH to its location.",
    )

    project = TOML.parsefile(project_path)
    get(project, "name", nothing) == name || error("Expected package $name at $path")
    get(project, "uuid", nothing) == metadata["uuid"] || error("Unexpected UUID for $name at $path")

    commit = readchomp(`git -C $path rev-parse HEAD`)
    if commit != metadata["commit"] && get(ENV, "AMAPSIM_ALLOW_UNPINNED_DEV", "false") != "true"
        error(
            "$name is at $commit, expected $(metadata["commit"]). " *
            "Review the new revision and update dev/dependencies.toml, or set " *
            "AMAPSIM_ALLOW_UNPINNED_DEV=true for an intentional local experiment.",
        )
    end
    return path
end

function develop_environment(project::String, packages::Vector{Pair{String,String}})
    Pkg.activate(project)
    cd(project) do
        specs = [
            Pkg.PackageSpec(name=name, path=relpath(path, project))
            for (name, path) in packages
        ]
        Pkg.develop(specs)
        Pkg.resolve()
    end
    return nothing
end

function main()
    snapshot = TOML.parsefile(SNAPSHOT_PATH)
    dev_root = normpath(get(ENV, "AMAPSIM_DEV_ROOT", DEFAULT_DEV_ROOT))
    selected = Pair{String,String}[]

    for (name, metadata) in sort!(collect(snapshot["packages"]); by=first)
        path = package_path(name, metadata, dev_root)
        validate_checkout(name, metadata, path)
        push!(selected, name => path)
    end

    core = filter(pair -> snapshot["packages"][first(pair)]["environment"] == "core", selected)
    develop_environment(PACKAGE_ROOT, core)

    if "--core-only" ∉ ARGS
        integration = filter(
            pair -> snapshot["packages"][first(pair)]["environment"] == "integration",
            selected,
        )
        develop_environment(@__DIR__, ["AMAPSim" => PACKAGE_ROOT; integration])
    end

    return nothing
end

main()
