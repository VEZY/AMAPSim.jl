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
end
