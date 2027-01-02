module TestCalibrationLamina
using Test, AMAPSim
include(joinpath(@__DIR__, "..", "scripts", "lamina.jl"))
using .CalibrationLamina
const G = CalibrationLamina.GB
@testset "One-sided green area across a drying front" begin
    # A triangular blade has only 1/16 of its area in its final quarter.
    xy = [G.Point3d(x,y,0) for (x,y) in ((0.,-1.),(0.,1.),(1.,-.5),(1.,.5),(2.,0.),(2.,0.))]
    for inds in (((1,2,3),(3,2,4),(3,4,5),(5,4,6)), ((1,2,4),(1,4,3),(3,4,6),(3,6,5)))
        mesh = G.Mesh(xy,[G.TriangleFace{Int}(f...) for f in inds])
        for p in (0.,.25,.5,.75,1.)
            a = blade_areas(mesh,p;samples_per_section=2)
            @test a.total ≈ 2.
            @test a.dry ≈ 2p^2
            @test a.green ≈ 2(1-p^2)
        end
        @test_throws DomainError blade_areas(mesh,1.1;samples_per_section=2)
        @test_throws ArgumentError blade_areas(mesh,.5;samples_per_section=4)
        @test_throws ArgumentError blade_areas(mesh,.5;samples_per_section=3)
    end
end
end
