@testitem "Package quality checks" begin
    using Aqua
    using TOML

    Aqua.test_all(
        AMAPSim;
        stale_deps=(;
            ignore=[
                :TOML,
                :Tables,
            ],
        ),
    )

    project = TOML.parsefile(joinpath(pkgdir(AMAPSim), "Project.toml"))
    citation = read(joinpath(pkgdir(AMAPSim), "CITATION.cff"), String)
    citation_version = match(r"(?m)^version:\s*([^\s]+)\s*$", citation)

    @test citation_version !== nothing
    if citation_version !== nothing
        @test only(citation_version.captures) == project["version"]
    end
    @test occursin(r"(?m)^license:\s+MIT\s*$", citation)
    @test occursin(
        r"(?m)^repository-code:\s+https://github\.com/VEZY/AMAPSim\.jl\s*$",
        citation,
    )
    @test !occursin("cff-initializer", lowercase(citation))

    benchmark_project = TOML.parsefile(
        joinpath(pkgdir(AMAPSim), "benchmark", "Project.toml"),
    )
    app_project = TOML.parsefile(joinpath(pkgdir(AMAPSim), "app", "Project.toml"))
    docs_project = TOML.parsefile(joinpath(pkgdir(AMAPSim), "docs", "Project.toml"))
    docs_preferences = TOML.parsefile(
        joinpath(pkgdir(AMAPSim), "docs", "LocalPreferences.toml"),
    )
    @test "benchmark" in project["workspace"]["projects"]
    @test benchmark_project["deps"]["AMAPSim"] == project["uuid"]
    @test haskey(benchmark_project["deps"], "BenchmarkTools")
    @test benchmark_project["sources"]["AMAPSim"]["path"] == ".."

    @test app_project["deps"]["AMAPSim"] == project["uuid"]
    @test haskey(app_project["deps"], "ArgParse")
    @test app_project["sources"]["AMAPSim"]["path"] == ".."
    @test !haskey(project["deps"], "ArgParse")
    @test !haskey(project["deps"], "PlantMeteo")

    @test docs_project["compat"]["Bonito"] == "5"
    @test docs_project["compat"]["WGLMakie"] == "0.13"
    @test haskey(docs_project["deps"], "Bonito")
    @test haskey(docs_project["deps"], "WGLMakie")
    @test docs_preferences["Bonito"]["precompile_workload"] === false
    @test docs_preferences["WGLMakie"]["precompile_workload"] === false
    @test !haskey(project["deps"], "Bonito")
    @test !haskey(project["deps"], "WGLMakie")
    @test !haskey(get(project, "weakdeps", Dict{String,Any}()), "Bonito")
    @test !haskey(get(project, "weakdeps", Dict{String,Any}()), "WGLMakie")
end
