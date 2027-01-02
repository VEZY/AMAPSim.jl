using Test
include(joinpath(@__DIR__,"..","scripts","silhouette.jl"))
let G = CalibrationSilhouette.GB, project = CalibrationSilhouette.silhouette
    @testset "Projected triangle union" begin
        square(z) = G.Mesh([G.Point3d(x,y,z) for (x,y) in ((0,0),(2,0),(2,1),(0,1))],
                           [G.TriangleFace{Int}(1,2,3),G.TriangleFace{Int}(4,3,1)])
        options = (;origin=G.Vec3d(0,0,0),horizontal=G.Vec3d(1,0,0),
                    vertical=G.Vec3d(0,1,0),xlim=(-1.,3.),ylim=(-1.,2.),pixels_per_unit=20)
        a = project([square(0.)];options...)
        b = project([square(0.),square(2.)];options...)
        @test a.area == b.area == 2.
        @test a.mask == b.mask
        @test size(a.mask)==(80,60)
        @test_throws ArgumentError project([square(0.)];options...,xlim=(0.,1.))
        @test_throws ArgumentError project([square(0.)];options...,vertical=options.horizontal)
        @test_throws ArgumentError project([];options...)
        @test_throws ArgumentError project([square(0.)];options...,pixels_per_unit=0)
    end
end
