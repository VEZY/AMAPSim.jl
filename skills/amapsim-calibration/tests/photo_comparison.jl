using Test
include(joinpath(@__DIR__,"..","scripts","photo_comparison.jl"))
const PC = PhotoComparison
@testset "Image comparisons" begin
    a=PC.extent([15,20],[45,30],[35,14],[42,24];radius=1)
    @test a.wh.value==3
    @test a.hw.upper≈inv(a.wh.lower)
    @test a.wh.upper==4
    @test_throws ArgumentError PC.extent([10,1],[12,1],[11,1],[11,8];radius=1)
    @test PC.turn([1,1],[2,2],[4,4]).value==0
    @test PC.turn([1,1],[1,8],[8,8];radius=1).lower < 90
    @test PC.turn([1,4],[1,2],[3,2]).value==90
    @test_throws ArgumentError PC.turn([1,1],[1,2],[3,2];radius=1)
    pts=[(0,0,0),(1,3,2)]
    @test PC.projected(pts,PC.camera(0)).wh.value==0.5
    @test PC.projected(pts,PC.camera(90)).wh.value==1.5
    @test PC.projected(pts,PC.camera(0,90)).height==3
    @test PC.inclination([2,10],[1,9])==-45
    bearings=[[(0,0,0),(1,0,1)],[(0,0,0),(0,1,1)]]
    @test PC.register(bearings,[0.,45.]).angle==90
    @test PC.register(bearings,[0.,45.];ordered=false,candidates=0:1).perm==[2,1]
    @test_throws ArgumentError PC.register(bearings,[10.])
    @test_throws ArgumentError PC.register([[(0,0,0),(0,1,0)]],[0.];candidates=[0])
    @test PC.check_split([(group="a",role="fit"),(group="b",role="check"),(group="b",role="check")])==1
    @test_throws ArgumentError PC.check_split([(group="a",role="fit"),(group="a",role="check")])
end
