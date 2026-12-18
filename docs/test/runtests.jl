using Test

const DOCS_ROOT = normpath(joinpath(@__DIR__, ".."))
include(joinpath(DOCS_ROOT, "make.jl"))

@testset "Bonito documentation static export" begin
    home_path = joinpath(DOCS_ROOT, "build", "index.html")
    @test isfile(home_path)
    @test occursin("class=\"VPHome\"", read(home_path, String))
    @test isfile(joinpath(DOCS_ROOT, "build", "12-native-quickstart.html"))
    @test isfile(joinpath(DOCS_ROOT, "build", "65-interactive-visualization.html"))
    @test isfile(joinpath(DOCS_ROOT, "build", "meshes.html"))
    @test MESH_COUNT == (LOCAL_DRAWINGS ? 1030 : 6)
    data = read(joinpath(DOCS_ROOT, "build", "assets", "mesh-data.js"), String)
    @test startswith(data, "window.amapDrawings=")
    @test occursin("fleu101", data) == LOCAL_DRAWINGS
    editor_path = joinpath(DOCS_ROOT, "build", "66-native-editor.html")
    @test isfile(editor_path)
    @test occursin("amapsim-scene-editor", read(editor_path, String))
    @test isfile(joinpath(DOCS_ROOT, "build", "91-legacy-boundaries.html"))
    @test isfile(joinpath(DOCS_ROOT, "build", "92-release-checklist.html"))
    @test check_legacy_boundary_source(DOCS_ROOT) == (commands=20, plugins=39)
    @test check_release_fixture_ledger(DOCS_ROOT) == 12
end
