using Test, TOML
include(joinpath(@__DIR__, "..", "scripts", "photometry.jl"))

@testset "Projected organ measurements" begin
    doc = TOML.parse("""
        kind = "photo"
        image = "test.png"
        plant = "tree"
        stage = "bud break"
        source = "synthetic fixture"
        radius_px = 1
        [[trace]]
        id = "branch"
        axis_tip = [10, 10]
        path = [[10, 50], [40, 50], [40, 90]]
        """)
    result() = only(Photometry.measure(doc, 120, 100))
    m = result()
    @test m["path_px"] == [70, 66, 74]
    @test !haskey(m, "path_cm")
    @test m["path_over_axis"] ≈ [70/40, 66/42, 74/38]
    @test m["insertion_deg"][1] ≈ 90
    @test m["insertion_deg"][2] < 90 < m["insertion_deg"][3]

    doc["scale"] = Dict("a" => [1, 1], "b" => [101, 1], "length_cm" => 10, "coplanar" => true)
    @test result()["path_cm"] ≈ [7.0, 660/102, 740/98]
    mktempdir() do tmp
        image = joinpath(tmp, doc["image"])
        annot = joinpath(tmp, "test.toml")
        M = Photometry.CairoMakie
        M.save(image, fill(M.RGBf(0.7, 0.8, 0.9), 100, 120))
        open(io -> TOML.print(io, doc), annot, "w")
        files = Photometry.runfile(annot)
        @test isfile(files.figure)
        @test TOML.parsefile(files.table)["trace"] == files.rows
        doc["image_sha256"] = "stale"
        open(io -> TOML.print(io, doc), annot, "w")
        @test_throws ArgumentError Photometry.runfile(annot)
    end
    doc["scale"]["coplanar"] = false
    @test_throws ArgumentError result()
    delete!(doc, "scale")

    t = only(doc["trace"])
    t["path"][2] = [40, 80]
    @test result()["insertion_deg"][1] ≈ 135
    t["path"][2] = [10, 70]
    @test result()["insertion_deg"][3] == 180
    t["axis_tip"] = [10, 48]
    @test_throws ArgumentError result()
    t["axis_tip"] = [10, 101]
    @test_throws ArgumentError result()
    t["axis_tip"] = [10, 10]
    push!(doc["trace"], t)
    @test_throws ArgumentError result()
end
