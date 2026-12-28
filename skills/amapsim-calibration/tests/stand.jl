module TestCalibrationStand
using Test, AMAPSim
include(joinpath(@__DIR__, "..", "scripts", "stand.jl"))
using .CalibrationStand
const G = CalibrationStand.GB

@testset "Seeded periodic layout" begin
    trial(n;kw...)=stand(n;rows=3,density_m2=217.,spacing_cm=17.5,kw...)
    @test_throws UndefKeywordError stand(54)
    s = trial(54)
    a = trial(54;seed=1)
    b = trial(54;seed=2)
    @test s.positions_cm == a.positions_cm != b.positions_cm
    @test s.azimuths_rad == a.azimuths_rad != b.azimuths_rad
    @test all(θ -> 0 ≤ θ < 2π, s.azimuths_rad)
    pitch = 10_000 / (217 * 17.5)
    cells = Set(((i-0.5)*pitch,(j-0.5)*17.5) for i in 1:18, j in 1:3)
    @test Set(s.positions_cm) == Set(b.positions_cm) == cells
    @test s.size_cm == (18*pitch,52.5)
    @test prod(s.size_cm) ≈ 54*10_000/217
    @test size(s.mask) == (190,210)
    @test cover(s) == 0
    @test_throws ArgumentError trial(0)
    @test_throws ArgumentError trial(2;rows=0)
    @test_throws ArgumentError trial(5;rows=3)
    @test_throws ArgumentError trial(3;density_m2=-1.)
    @test_throws ArgumentError trial(3;spacing_cm=Inf)
    @test_throws ArgumentError trial(3;ppcm=NaN)
    @test_throws ArgumentError trial(3;ppcm=0.001)
end

function rectangle(x,y,w=2,h=2,z=0)
    G.Mesh([G.Point3d(u,v,z) for (u,v) in ((x,y),(x+w,y),(x+w,y+h),(x,y+h))],
           [G.TriangleFace{Int}(1,2,3),G.TriangleFace{Int}(4,3,1)])
end
function aligned(n=1)
    s = stand(n;rows=1,density_m2=100,spacing_cm=10,ppcm=4)
    fill!(s.azimuths_rad,0)
    s
end

@testset "Seams, overlapping heights and empty projections" begin
    s = aligned()
    add!(s,1,[rectangle(4,4),rectangle(4,4,2,2,17)])
    @test cover(s) == 4/100
    @test count(s.mask) == 64
    @test all(s.mask[[1,end],[1,end]])
    @test !any(s.mask[5:36,:])
    @test !any(s.mask[:,5:36])
    @test add!(aligned(),1,[rectangle(-26,-6)]).mask == s.mask
    @test cover(add!(aligned(),1,[rectangle(-12,-12,25,25)])) == 1
    @test cover(add!(aligned(),1,[rectangle(0,0,0,2)])) == 0
    @test cover(add!(aligned(),1,[])) == 0
    @test_throws ArgumentError add!(s,1,[])
    @test_throws BoundsError add!(s,2,[])
    r = aligned()
    @test_throws ArgumentError add!(r,1,[rectangle(0,0),rectangle(NaN,1)])
    @test !r.added[1] && cover(r)==0
    @test cover(add!(r,1,[rectangle(0,0)])) == 4/100
end

@testset "Union of plants and rotation" begin
    s = aligned(2)
    dx,dy = s.positions_cm[1] .- s.positions_cm[2]
    add!(s,2,[rectangle(dx,dy)])
    @test cover(s) == 4/200
    add!(s,1,[rectangle(0,0)])
    @test cover(s) == 4/200
    @test all(s.added)
    r = aligned(2)
    add!(r,1,[rectangle(0,0)])
    @test r.mask == s.mask
    add!(r,2,[rectangle(0,0)])
    @test cover(r) == 8/200
    t = aligned()
    t.azimuths_rad[1] = π/2
    add!(t,1,[rectangle(0,1,2,1)])
    @test t.mask == add!(aligned(),1,[rectangle(-2,0,1,2)]).mask
end

@testset "A profile scene in centimetres" begin
    src = joinpath(pkgdir(AMAPSim),"examples","profiles","maize.toml")
    plant = generate_plant(src;seed=2026)
    advance_to!(plant,6.0)
    scene = profile_geometry(plant;detailed=false)
    s = stand(1;rows=1,density_m2=0.25,spacing_cm=200,ppcm=2)
    add!(s,1,scene)
    @test 0 < cover(s) < 1
    @test all(s.added)
end
end
