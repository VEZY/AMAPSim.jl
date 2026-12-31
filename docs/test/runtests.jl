using Test
using Base64
import JSON
import TOML

const DOCS_ROOT = normpath(joinpath(@__DIR__, ".."))
include(joinpath(DOCS_ROOT, "make.jl"))

# A failed optional extension can otherwise leave a green documentation build.
import WGLMakie
@testset "Workshop available in the documentation environment" begin
    @test Base.get_extension(AMAPSim, :AMAPSimReferenceAxisExt) !== nothing
end

if get(ENV, "AMAPSIM_CHECK_WASM", "") == "true"
    @testset "Read a coffee tree" begin
        check = joinpath(@__DIR__, "reading.mjs")
        @test success(`node $check`)
        calibration = joinpath(@__DIR__, "rubi.mjs")
        @test success(`node $calibration`)
    end
    include(joinpath(DOCS_ROOT, "wasm", "reference.jl"))
    include(joinpath(DOCS_ROOT, "wasm", "historical_reference.jl"))
    @testset "Browser growth matches LP64 for $(spec.name)" for spec in HistoricalReference.PROFILES
        mktempdir() do directory
            reference = joinpath(directory, spec.name*".bin")
            expected = spec.name == "rauh" ? 864 : 700
            @test HistoricalReference.generate(reference,spec) == expected
            assets = joinpath(DOCS_ROOT, "build", "assets", "historical")
            check = joinpath(DOCS_ROOT, "wasm", "check_historical.mjs")
            @test success(`node $check $assets $(spec.name) $reference`)
        end
    end
    @testset "Browser field trees match native AMAPSim" begin
        mktempdir() do directory
            reference = joinpath(directory, "reference.json")
            @test BranchingReference.generate(reference) == 134
            binary = joinpath(DOCS_ROOT, "build", "assets", "branching", "tree.wasm")
            check = joinpath(DOCS_ROOT, "wasm", "check.mjs")
            meshes = joinpath(dirname(binary), "organs.json")
            # Keep the failing input, axis, rank and coordinate visible in CI.
            @test success(pipeline(`node $check $binary $reference $meshes`;
                                   stdout=stdout, stderr=stderr))
        end
    end
end

@testset "Bonito documentation static export" begin
    home_path = joinpath(DOCS_ROOT, "build", "index.html")
    @test isfile(home_path)
    home_html = read(home_path, String)
    @test occursin("class=\"VPHome\"", home_html)
    @test !occursin("amapsim-architecture.svg", home_html)
    # Bonito embeds excerpts on every page. An HTML script in an excerpt
    # can close the search script before the end of the JSON array.
    search = match(r"window\.__DOCS_SEARCH__\s*=\s*(.*?)</script>"s, home_html)
    @test !isnothing(search)
    index = JSON.parse(chopsuffix(strip(only(search.captures)), ";"))
    @test any(item -> item.url == "54-coffee-calibration.html", index)
    @testset "Rubi calibration" begin
        page = read(joinpath(DOCS_ROOT, "build", "54-coffee-calibration.html"), String)
        @test occursin("RubiLeaves", page)
        @test occursin("RubiGrouped", page)
        @test occursin("0.99519", page)
        for id in ("rubi-leaf", "rubi-pipe", "rubi-branch", "rubi-retention", "rubi-history", "rubi-trunk", "rubi-mass")
            @test occursin("id=\"$id\"", page)
        end
        dir = joinpath(DOCS_ROOT, "build", "assets", "rubi")
        for asset in ("plots.css", "explore.mjs")
            @test occursin("assets/rubi/$asset", page)
            @test isfile(joinpath(dir, asset))
        end
        script = read(joinpath(dir, "s3.mjs"), String)
        data = JSON.parse(chop(chopprefix(strip(script), "export default "); tail=1))
        @test !occursin("P3_Ru_", script)
        @test sum(b.n for b in data.branches) == data.retained == 237
        @test data.retained + data.excluded == 278
        @test all(b -> b.n >= 5, data.base)
        @test all(b -> b.n == data.trees, data.apex)
        @test sum(b.mean for b in data.base[1:7]) ≈ 15.67
        @test data.scores.section.rmse ≈ 0.550 atol=0.0005
        @test data.scores.floor.rmse ≈ 0.552 atol=0.0005
        @test length(data.history.by_rank) == 17
        @test data.history.better == 82
        @test data.history.brier < data.history.uniform
        @test last(data.history.cohorts).standing == 538.5
        @test last(data.history.cohorts).emitted ≈ 615.94 atol=0.005
        @test data.history.scores.historical.power.rmse ≈ 0.555 atol=0.0005
        @test data.wood.profile < data.wood.uniform < data.wood.default < data.wood.gallery
    end
    @testset "Coffee shade replay" begin
        page = read(joinpath(DOCS_ROOT, "build", "53-coffee-growth-and-geometry.html"), String)
        @test occursin("id=\"coffee-light\"", page)
        @test occursin("assets/coffee-light/viewer.js", page)
        folder = joinpath(DOCS_ROOT, "build", "assets", "coffee-light")
        script = read(joinpath(folder, "data.js"), String)
        data = JSON.parse(chop(strip(last(split(script, "document.currentScript.coffee = "))); tail=1))
        @test length(data.blade) == 87
        for location in ("west", "east", "alone"), mode in ("both", "length", "turn", "neither")
            frames = data[location][mode]
            @test [f.age for f in frames] == [1.125, 1.25, 1.375, 1.5]
            @test all(frames) do f
                length(f.trees) == (location == "alone" ? 1 : 2) &&
                    all(tree -> !isempty(tree) && all(r -> length(r) in (6,9), tree), f.trees) &&
                    length(f.par) == 4 && all(>=(0), f.par) && f.age - f.sampled == 1/16 &&
                    0 <= f.vigor <= 1 && 0 < f.length <= f.potential
            end
            for f in frames
                relative = min(1.0, 1.5 * sum(f.par) / (200 + sum(f.par)))
                @test f.vigor ≈ relative atol=1e-4
                fraction = mode in ("both", "length") ? 0.25 + 0.75 * relative : 1.0
                @test f.length ≈ f.potential * fraction atol=1e-4
            end
        end
        @test last(data.east.both).tip[1] < -1
        @test last(data.west.both).tip[1] > 1
        @test sum(f.length for f in data.east.both) ≈ 13.81 atol=0.05
        @test sum(f.length for f in data.alone.both) ≈ 16 atol=1e-4
    end
    if !isempty(get(ENV, "AMAPSIM_DOCS_VERSION", ""))
        @test occursin("class=\"VPVersion\"", home_html)
        @test occursin("../versions.js", home_html)
    end
    @testset "Gallery growth series and offline fallbacks" begin
        assets = joinpath(DOCS_ROOT, "build", "assets", "motion")
        # A coffee blade gets a coarser mesh in the late 3D replay, but it
        # still corresponds to exactly one leaf in the original projection.
        coffee = joinpath(DOCS_ROOT, "src", "coffee-assets")
        record = TOML.parsefile(joinpath(coffee, "coffee-example-record.toml"))["final_geometry"]
        # The retained square previews crop the base of the portrait SVGs.
        for page in ("51-coffee-example", "53-coffee-growth-and-geometry")
            html = read(joinpath(DOCS_ROOT, "build", "$page.html"), String)
            @test occursin("coffee-assets/coffee-final-perspective.svg", html)
            @test !occursin(r"coffee-assets/coffee-[\w-]+\.png", html)
        end
        for (name,opening,opening_count,limit,lastcount) in (
                ("coffee",3,924,6,6337), ("rauh",4,2129,4,2129), ("merisier",6,2334,6,2334),
                ("CheryTree",4,354,6,1903), ("Coco",2,1319,4,3940), ("fagus",6,245,10,1220),
                ("eucapf2",16,215,40,2218), ("pinmar",4,560,4,560), ("pinoir",3,153,8,2893))
            payload = strip(read(joinpath(assets, "$name.js"), String))
            series = JSON.parse(chopsuffix(chopprefix(payload, "document.currentScript.plant="), ";"))
            @test series["opening"] == opening
            firststage = name in ("rauh","merisier") ? opening : 1
            @test [f["stage"] for f in series["frames"]] == collect(firststage:limit)
            for frame in series["frames"]
                @test isfinite(frame["scale"]) && frame["scale"] > 0
                total = leaves = 0
                guides = Set{NTuple{12,UInt8}}()
                for group in frame["groups"]
                    @test length(group["faces"]) % 3 == 0
                    @test all(i -> 0 <= i < group["size"], group["faces"])
                    bytes = base64decode(group["xyz"])
                    template = get(series["templates"], group["kind"], nothing)
                    if !isnothing(template)
                        @test length(template) == 3 * group["size"]
                    end
                    stride = isnothing(template) ? 6 * (group["size"] + 2) : 16
                    @test length(bytes) % stride == 0
                    total += length(bytes) ÷ stride
                    if group["kind"] == "leaf"
                        leaves += length(bytes) ÷ stride
                        for i in 1:stride:length(bytes)
                            push!(guides, Tuple(bytes[i:i+11]))
                        end
                    end
                end
                @test total > 0
                if name == "coffee"
                    t = frame["stage"]
                    if t == record["horizon"]
                        @test (total, leaves) == (record["organ_count"], record["leaf_count"])
                    end
                    if t in (1, 2, 3, 5)
                        file = t == 5 ? "coffee-comparison-front.svg" : "coffee-horizon-$t.svg"
                        image = read(joinpath(coffee, file), String)
                        @test count("<line ", image) == total - leaves
                        @test count("<polygon ", image) == leaves
                    end
                end
                if frame["stage"] == opening
                    @test total == opening_count
                    @test !isempty(guides)
                    if name == "Coco"
                        @test length(guides) == 233 # 1,165 sections move in groups of five
                    end
                end
                if frame["stage"] == limit
                    @test total == lastcount
                end
            end
        end
    end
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
