using Test
include("../scripts/height_area.jl")
using .HeightArea
@testset "One-sided area in disjoint height bands" begin
    @test fraction_above(2.,2.,2.,2.)==1.
    @test fraction_above(2.,2.,2.,2.01)==0.
    @test fraction_above(0.,0.,2.,1.)≈.25
    @test fraction_above(0.,2.,2.,1.)≈.75
    @test fraction_above(0.,1.,2.,1.)≈.5
    @test_throws ArgumentError fraction_above(NaN,1.,2.,1.)
    # An inclined rectangular blade split along either diagonal has a
    # uniform distribution of area over its height.
    for h in 0.:.05:1.
        @test (fraction_above(0.,0.,1.,h)+fraction_above(0.,1.,1.,h))/2≈1-h
        @test fraction_above(.15,.43,.69,h)≈fraction_above(.69,.15,.43,h)
        @test fraction_above(.15,.43,.69,h)≈fraction_above(15.,43.,69.,100h)
    end
end
