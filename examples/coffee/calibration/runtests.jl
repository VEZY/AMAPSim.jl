using Test
include("grouped_tests.jl")
include("leaf_area.jl")
include("replay.jl")

@testset "Rubi S3 public calibration" begin
    stages = readlines(joinpath(@__DIR__, "rubi.csv"))[2:end]
    @test length(stages) == 6
    row = split(only(filter(x -> startswith(x, "S3,"), stages)), ',')
    t = RubiLeaves.RUBI_S3_TARGETS
    @test parse.(Float64, row[2:end]) == [
        t.days_after_planting, t.trunk_metamers.mean, t.primary_branches.mean,
        t.primary_metamers.mean, t.secondary_branches.mean, t.secondary_metamers.mean,
        t.leaves.mean, t.leaf_area_m2.mean,
    ]
    @test_throws ArgumentError RubiLeaves.fit(target_m2=0)
    @test_throws ArgumentError RubiLeaves.fit(target_m2=NaN)
    fit = RubiLeaves.fit()
    @test fit.trees == 20
    @test fit.blades == 12_290
    @test fit.scale ≈ 0.99519 atol=5e-6
    @test fit.before_m2 ≈ 1.57403 atol=5e-6
    @test fit.after_m2 ≈ t.leaf_area_m2.mean
    @test RubiLeaves.fit(target_m2=1.4).scale < fit.scale
end

@testset "Field replay guards" begin
    @test_throws ErrorException RubiReplay.compare([0.60], [0.55])
    @test_throws ErrorException RubiReplay.compare(Dict("n" => 1), Dict("n" => 2))
    @test_throws ErrorException RubiReplay.compare([1, 2], [1])
    @test_throws ErrorException RubiReplay.summary("not a module")
    mktempdir() do work
        invalid = mkdir(joinpath(work, "incomplete"))
        write(joinpath(invalid, "sites3.csv"), "wrong data")
        file = RubiReplay.Tar.create(invalid, joinpath(work, "incomplete.tar"))
        @test_throws ErrorException RubiReplay.replay(file; scratch=work)
        @test_throws ArgumentError RubiReplay.pack("missing.zip", file; scratch=work)
        @test_throws ArgumentError RubiReplay.replay(output=file)
        @test sort(readdir(work)) == ["incomplete", "incomplete.tar"]
    end
end

if haskey(ENV, "RUBI_SOURCE")
    @testset "Authorized Rubi S3 replay" begin
        result = RubiReplay.replay(ENV["RUBI_SOURCE"])
        @test result.trees == 10 && result.branches == 237
        @test result.emitted ≈ 615.94 atol=0.005
        @test result.standing == 538.5
        @test result.historical_rmse_mm ≈ 0.555 atol=0.0005
    end
end
