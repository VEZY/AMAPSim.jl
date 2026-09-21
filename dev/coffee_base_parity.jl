# Temporary CI evidence driver; the generated scenario is the unchanged base code.
using Pkg, TOML
mode, source_root, evidence = ARGS
mode in ("resolve", "generate") || error("Unknown mode")
base = joinpath(source_root, "AMAPSim", "AMAPSim.jl")
example = joinpath(base, "examples", "coffee")
realpath(Base.active_project()) == realpath(joinpath(example, "Project.toml")) || error("Wrong project")
snapshot = TOML.parsefile(joinpath(base, "dev", "dependencies.toml"))
mkpath(evidence)
if mode == "resolve"
    project_path = joinpath(example, "Project.toml")
    original_project = read(project_path, String)
    specs = [Pkg.PackageSpec(name=name,
                path=relpath(joinpath(source_root, metadata["relative_path"]), example))
             for (name, metadata) in snapshot["packages"]]
    cd(example) do
        Pkg.develop(specs)
        Pkg.rm("PlantMeteo") # Keep the declared transitive dependency transitive.
    end
    # Pkg sorts TOML entries while adding/removing the transitive pin. Restore
    # exact original bytes only after proving every parsed declaration unchanged.
    TOML.parsefile(project_path) == TOML.parse(original_project) ||
        error("Resolution changed the base Project declarations")
    write(project_path, original_project)
    Pkg.resolve()
    Pkg.instantiate()
end
using AMAPSim, PlantSimEngine, PlantGeom, MultiScaleTreeGraph
realpath(pkgdir(AMAPSim)) == realpath(base) || error("Wrong AMAPSim source")
records = Dict{String,Any}()
for (name, metadata) in snapshot["packages"]
    info = only(filter(x -> x.name == name, collect(values(Pkg.dependencies()))))
    expected_path = joinpath(source_root, metadata["relative_path"])
    realpath(info.source) == realpath(expected_path) || error("Wrong source for $name")
    revision = readchomp(`git -C $expected_path rev-parse HEAD`)
    revision == metadata["commit"] || error("Wrong revision for $name")
    isempty(readchomp(`git -C $expected_path status --porcelain`)) || error("Dirty $name")
    records[name] = Dict("revision" => revision, "path" => info.source, "version" => string(info.version))
end
for filename in ("Project.toml", "Manifest.toml")
    cp(joinpath(example, filename), joinpath(evidence, filename); force=true)
end
open(joinpath(evidence, "sources.toml"), "w") do io
    TOML.print(io, Dict("base_revision" => ENV["BASE_REVISION"],
        "checkpoint" => readchomp(`git -C $base rev-parse HEAD`),
        "julia_version" => string(VERSION), "packages" => records); sorted=true)
end
if mode == "generate"
    isempty(readchomp(`git -C $base status --porcelain`)) || error("Dirty base checkpoint")
    include(joinpath(example, "workflow.jl"))
    software = CoffeeScientificWorkflow._software_records()
    CoffeeScientificWorkflow._require_reproducible_run(
        CoffeeScientificWorkflow._software_reproducibility_problems(software), false)
    open(joinpath(evidence, "verified-software.toml"), "w") do io
        TOML.print(io, software; sorted=true)
    end
    CoffeeScientificWorkflow.main(output_dir=joinpath(evidence, "generated"))
    isempty(readchomp(`git -C $base status --porcelain`)) || error("Generation mutated base")
end
