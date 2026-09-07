using Pkg
using TOML

const PACKAGE_ROOT = normpath(joinpath(@__DIR__, ".."))
const DOCS_ROOT = joinpath(PACKAGE_ROOT, "docs")
const APP_ROOT = joinpath(PACKAGE_ROOT, "app")
const BENCHMARK_ROOT = joinpath(PACKAGE_ROOT, "benchmark")
const SNAPSHOT_PATH = joinpath(@__DIR__, "dependencies.toml")
const DEFAULT_DEV_ROOT = normpath(joinpath(@__DIR__, "..", "..", ".."))
const SETUP_FLAGS = Set((
    "--app",
    "--benchmark",
    "--clone-missing",
    "--core-only",
    "--docs",
))

function _readchomp_command(command::Cmd)
    path, io = mktemp()
    try
        run(pipeline(command; stdout=io))
        close(io)
        return chomp(read(path, String))
    finally
        isopen(io) && close(io)
        rm(path; force=true)
    end
end

function package_path(name::String, metadata::Dict{String,Any}, dev_root::String)
    variable = "AMAPSIM_" * uppercase(name) * "_PATH"
    return normpath(get(ENV, variable, joinpath(dev_root, metadata["relative_path"])))
end

function clone_checkout(name::String, metadata::Dict{String,Any}, path::String)
    ispath(path) && error("Cannot clone $name: target already exists at $path")
    mkpath(dirname(path))

    try
        run(
            `git clone --no-checkout --single-branch --branch $(metadata["branch"]) $(metadata["url"]) $path`,
        )
        run(`git -C $path checkout --detach $(metadata["commit"])`)
    catch
        ispath(path) && rm(path; recursive=true, force=true)
        rethrow()
    end

    return path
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

    commit = _readchomp_command(`git -C $path rev-parse HEAD`)
    if commit != metadata["commit"] && get(ENV, "AMAPSIM_ALLOW_UNPINNED_DEV", "false") != "true"
        error(
            "$name is at $commit, expected $(metadata["commit"]). " *
            "Review the new revision and update dev/dependencies.toml, or set " *
            "AMAPSIM_ALLOW_UNPINNED_DEV=true for an intentional local experiment.",
        )
    end
    return path
end

function provision_checkout(
    name::String,
    metadata::Dict{String,Any},
    path::String;
    clone_missing::Bool=false,
)
    project_path = joinpath(path, "Project.toml")
    if !isfile(project_path) && clone_missing
        clone_checkout(name, metadata, path)
    end
    return validate_checkout(name, metadata, path)
end

function develop_environment(
    project::String,
    packages::Vector{Pair{String,String}};
    transitive::Vector{String}=String[],
)
    Pkg.activate(project)
    cd(project) do
        specs = [
            Pkg.PackageSpec(name=name, path=relpath(path, project))
            for (name, path) in packages
        ]
        Pkg.develop(specs)
        foreach(Pkg.rm, transitive)
        Pkg.resolve()
    end
    return nothing
end

function main(args=ARGS)
    unknown_flags = setdiff(Set(args), SETUP_FLAGS)
    isempty(unknown_flags) || error(
        "Unknown setup flag(s): $(join(sort!(collect(unknown_flags)), ", "))",
    )

    snapshot = TOML.parsefile(SNAPSHOT_PATH)
    dev_root = normpath(get(ENV, "AMAPSIM_DEV_ROOT", DEFAULT_DEV_ROOT))
    clone_missing = "--clone-missing" in args
    selected = Pair{String,String}[]

    for (name, metadata) in sort!(collect(snapshot["packages"]); by=first)
        path = package_path(name, metadata, dev_root)
        provision_checkout(name, metadata, path; clone_missing)
        push!(selected, name => path)
    end

    core = filter(pair -> snapshot["packages"][first(pair)]["environment"] == "core", selected)
    develop_environment(PACKAGE_ROOT, core; transitive=["PlantMeteo"])

    if "--docs" in args
        develop_environment(DOCS_ROOT, ["AMAPSim" => PACKAGE_ROOT; core])
    end

    if "--app" in args
        develop_environment(APP_ROOT, ["AMAPSim" => PACKAGE_ROOT; core])
    end

    if "--benchmark" in args
        develop_environment(BENCHMARK_ROOT, ["AMAPSim" => PACKAGE_ROOT; core])
    end

    if "--core-only" ∉ args
        integration = filter(
            pair -> snapshot["packages"][first(pair)]["environment"] == "integration",
            selected,
        )
        develop_environment(@__DIR__, ["AMAPSim" => PACKAGE_ROOT; integration])
    end

    return nothing
end

abspath(PROGRAM_FILE) == abspath(@__FILE__) && main()
