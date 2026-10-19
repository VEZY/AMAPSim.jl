# CI-only preparation and evidence. Scientific generation remains in the example.
using Pkg
using TOML

length(ARGS) == 2 || error("Usage: coffee_ci.jl resolve|generate OUTPUT_DIRECTORY")
mode, output_directory = ARGS
mode in ("resolve", "generate") || error("Unknown coffee CI mode: $mode")
output_directory = abspath(output_directory)
repository = dirname(@__DIR__)
example_directory = joinpath(repository, "examples", "coffee")
realpath(Base.active_project()) == realpath(joinpath(example_directory, "Project.toml")) ||
    error("The active project must be examples/coffee")
mkpath(output_directory)

Pkg.instantiate()
using AMAPSim, MultiScaleTreeGraph, PlantGeom, PlantSimEngine
realpath(pkgdir(AMAPSim)) == realpath(repository) || error("AMAPSim must use this checkout")

dependencies = Pkg.dependencies()
expected_versions = Dict(
    "PlantSimEngine" => v"0.15.0",
    "PlantGeom" => v"0.20.0",
    "MultiScaleTreeGraph" => v"0.16.0",
    "PlantMeteo" => v"0.9.0",
)
package_records = Dict{String,Any}()
for (name, version) in expected_versions
    matches = filter(info -> info.name == name, collect(values(dependencies)))
    length(matches) == 1 || error("Expected one resolved dependency named $name")
    info = only(matches)
    info.version == version || error("Expected $name $version, resolved $(info.version)")
    info.is_tracking_registry || error("$name must come from the registry")
    isnothing(info.tree_hash) && error("$name has no registered tree hash")
    package_records[name] = Dict(
        "version" => string(info.version),
        "path" => info.source,
        "tree_hash" => info.tree_hash,
    )
end
for filename in ("Project.toml", "Manifest.toml")
    cp(joinpath(example_directory, filename), joinpath(output_directory, filename); force=true)
end
open(joinpath(output_directory, "resolved-sources.toml"), "w") do io
    TOML.print(io, Dict(
        "julia_version" => string(VERSION),
        "amapsim_commit" => readchomp(`git -C $repository rev-parse HEAD`),
        "amapsim_path" => pkgdir(AMAPSim),
        "packages" => package_records,
    ); sorted=true)
end

if mode == "generate"
    isempty(readchomp(`git -C $repository status --porcelain`)) ||
        error("Asset generation requires a clean committed source and Manifest")
    include(joinpath(example_directory, "workflow.jl"))
    software = CoffeeScientificWorkflow._software_records()
    problems = CoffeeScientificWorkflow._software_reproducibility_problems(software)
    CoffeeScientificWorkflow._require_reproducible_run(problems, false)
    open(joinpath(output_directory, "verified-software.toml"), "w") do io
        TOML.print(io, software; sorted=true)
    end
    @info "Generating the complete coffee scenario" seeds=20 render=true
    CoffeeScientificWorkflow.main(output_dir=joinpath(output_directory, "generated"))
    isempty(readchomp(`git -C $repository status --porcelain`)) ||
        error("Coffee generation changed source or fixture files")
end
