using Test
include(joinpath(@__DIR__,"../scripts/samples.jl"))
using .CalibrationSamples: plant_distribution, check_partitions
@testset "Plant weights and whole-plant partitions" begin
    d=plant_distribution([[0.],[8.,10.,12.]])
    @test d.plants==2 && d.organs==4
    @test d.center==5. && d.quantiles==[0.,0.,12.]
    @test d.dispersion^2 ≈ d.within^2+d.between^2
    @test plant_distribution([[0.],[8.,10.,12.,8.,10.,12.]]).center==d.center
    @test plant_distribution([[4,4],[4]]; probabilities=(0,1)).quantiles==[4.,4.]
    @test_throws ArgumentError plant_distribution([[1.],Float64[]])
    @test_throws ArgumentError plant_distribution([[Inf]])
    @test_throws ArgumentError plant_distribution([[1]];probabilities=(-.1,))
    @test check_partitions(["a","a"],["b"],["c"])==3
    @test_throws ArgumentError check_partitions([1],[1,2])
    @test_throws ArgumentError check_partitions([1],Int[])
end
