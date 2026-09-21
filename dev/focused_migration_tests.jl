# Temporary validation driver; it is not part of the migration PR.
using Pkg
using TOML

length(ARGS) == 2 || error("Usage: focused_migration_tests.jl environment|tests OUTPUT")
mode, output_directory = ARGS
repository = dirname(@__DIR__)
expected_versions = Dict(
    "PlantSimEngine" => v"0.15.0",
    "PlantGeom" => v"0.20.0",
    "MultiScaleTreeGraph" => v"0.16.0",
    "PlantMeteo" => v"0.9.0",
)
dependencies = Pkg.dependencies()
for (name, expected_version) in expected_versions
    info = only(filter(info -> info.name == name, collect(values(dependencies))))
    info.version == expected_version || error("Unexpected $name version: $(info.version)")
    info.is_tracking_registry || error("$name is not registered")
end
using AMAPSim
realpath(pkgdir(AMAPSim)) == realpath(repository) || error("Wrong AMAPSim source")

if mode == "environment"
    mkpath(output_directory)
    project_path = Base.active_project()
    cp(project_path, joinpath(output_directory, "Project.toml"); force=true)
    # Julia 1.12 workspaces can share their manifest with the root project.
    manifest_path = Pkg.Types.Context().env.manifest_file
    cp(manifest_path, joinpath(output_directory, "Manifest.toml"); force=true)
    open(joinpath(output_directory, "source.toml"), "w") do io
        TOML.print(io, Dict(
            "candidate" => ENV["AMAP_CANDIDATE"],
            "validation_commit" => readchomp(`git -C $repository rev-parse HEAD`),
            "julia_version" => string(VERSION),
            "amapsim_source" => pkgdir(AMAPSim),
            "active_project" => project_path,
            "manifest_path" => manifest_path,
            "complete_test_files" => ["test-branching-kernels.jl", "test-coffee-workflow.jl"],
        ); sorted=true)
    end
elseif mode == "tests"
    using TestItemRunner
    files = Set(["test-branching-kernels.jl", "test-coffee-workflow.jl"])
    TestItemRunner.run_tests(repository; filter=item -> basename(item.filename) in files, verbose=true)
else
    error("Unknown mode: $mode")
end
