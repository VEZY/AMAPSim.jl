using Test
include("../scripts/path_shape.jl")
using .PathShape
@testset "3D fragments on measured support" begin
    p=[(0,0,0),(0,0,.4),(0,0,1),(1,0,1)]
    a=path_shape(p;span=.5)
    @test a.arc≈2 && a.chord≈sqrt(2)
    @test a.inclination≈45 && a.initial≈90 && a.terminal≈0
    @test a.drop≈90 && a.turn≈90
    @test a.straight_rise≈2 && a.remainder≈-1
    @test path_shape(p;span=.5,up=(4,0,0)).drop≈-90
    q=path_shape([(0,0,0),(1,0,1),(3,0,3)];span=.3)
    @test abs(q.remainder)<1.e-12 && abs(q.drop)<1.e-12
    b=path_shape([(0,0,0),(1,0,0),(1,1,0)];span=.4)
    @test b.drop==0 && b.turn≈90
    @test_throws ArgumentError path_shape(p;span=1.1)
    @test_throws ArgumentError path_shape(p;span=0.)
    @test_throws ArgumentError path_shape(p;span=.25,up=(0,0,0))
    @test_throws ArgumentError path_shape([p;p[end:end]];span=.25)
    @test_throws ArgumentError path_shape([p;[(0,1,NaN)]];span=.25)
end
