using Test
import JSON

const DOCS_ROOT = normpath(joinpath(@__DIR__, ".."))
include(joinpath(DOCS_ROOT, "make.jl"))

@testset "Bonito documentation static export" begin
    home_path = joinpath(DOCS_ROOT, "build", "index.html")
    @test isfile(home_path)
    @test occursin("class=\"VPHome\"", read(home_path, String))
    @test isfile(joinpath(DOCS_ROOT, "build", "12-native-quickstart.html"))
    @test isfile(joinpath(DOCS_ROOT, "build", "65-interactive-visualization.html"))
    page = read(joinpath(DOCS_ROOT, "build", "meshes.html"), String)
    @test occursin("organ-library/index.html", page)
    @test occursin("id=\"plantgeom-organ-library\"", page)
    library = joinpath(DOCS_ROOT, "build", "organ-library")
    @test isfile(joinpath(library, "index.html"))
    @test MESH_COUNT == length(PlantGeom.mesh_catalogue()) == 828
    @test occursin("creativecommons.org/licenses/by/4.0/",
                   read(joinpath(library, "AMAPSim-LICENSE.md"), String))
    @test all(f -> isfile(joinpath(library, f)),
              ("compound.js", "blades.js", "wind.js", "editor.js", "skeleton.js", "gltf.js"))
    data = read(joinpath(library, "catalogue.js"), String)
    @test occursin("window.plantCatalogue", data)
    @test occursin("pinnate", data) && occursin("palmate", data)
    @test occursin("bipinnate", data) && occursin("branch_bend", data)
    @test occursin("fleu101", data) && occursin("feumeri", data)
    @testset "PlantGeom guide examples" begin
        @test occursin("id=\"skeleton\"", read(joinpath(library, "index.html"), String))
        rows = JSON.parse(chopsuffix(chopprefix(strip(data), "window.plantCatalogue="), ";"))
        catalogue = Dict(row["name"] => row for row in rows)
        @test length(catalogue) == MESH_COUNT
        @test Set(row["skeleton"] for row in rows) ==
              Set(["compound", "blade", "traced", "procedural", "none"])
        html = replace(page, "&amp;" => "&")
        for (name, guide) in (("feujaca", "compound"), ("feucafe", "blade"))
            @test occursin("?mesh=$name&skeleton=$guide&overlay=skeleton#plantgeom-organ-library", html)
            row = catalogue[name]
            @test row["skeleton"] == guide
            @test "parametric" in row["modes"]
            chunk = strip(read(joinpath(library, row["chunk"]), String))
            payload = chopsuffix(chopprefix(chunk, "Object.assign(window.plantShapes,"), ");")
            drawing = JSON.parse(payload)[name]
            @test !isempty(drawing["points"])
            if guide == "compound"
                # Imported compound drawings store paths and a zero-based
                # path index for each vertex. Procedural leaves use bindings.
                tree = drawing["tree"]
                @test length(tree["paths"]) == 25 # rachis and 24 leaflets
                @test all(path -> length(path) >= 2, tree["paths"])
                @test length(tree["owners"]) * 3 == length(drawing["points"])
                @test all(i -> 0 <= i < length(tree["paths"]), tree["owners"])
            else
                @test length(drawing["guide"]) > 1
            end
        end
    end
    editor_path = joinpath(DOCS_ROOT, "build", "66-native-editor.html")
    @test isfile(editor_path)
    @test occursin("amapsim-scene-editor", read(editor_path, String))
    @test isfile(joinpath(DOCS_ROOT, "build", "91-legacy-boundaries.html"))
    @test isfile(joinpath(DOCS_ROOT, "build", "92-release-checklist.html"))
    @test check_legacy_boundary_source(DOCS_ROOT) == (commands=20, plugins=39)
    @test check_release_fixture_ledger(DOCS_ROOT) == 12
end
