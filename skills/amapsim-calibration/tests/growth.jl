using Test, AMAPSim
include(joinpath(@__DIR__, "..", "scripts", "growth.jl"))
const G = CalibrationGrowth
@testset "Site and sampling delays" begin
    lag = G.onset_lag(58.,89.;first_seen=90.)
    @test lag == (site=31.,expansion=0.,sampling=1.,total=32.)
    @test G.onset_lag(50.,40.;onset=51.,first_seen=54.).expansion == 1.
    @test ismissing(G.onset_lag(50.,40.).sampling)
    @test_throws ArgumentError G.onset_lag(50.,60.;onset=55.)
    @test_throws ArgumentError G.onset_lag(50.,60.;first_seen=55.)
end
@testset "One individual on an explicit clock" begin
    src = joinpath(pkgdir(AMAPSim),"examples","profiles","maize.toml")
    @test_throws ArgumentError G.check_clock([0,2], [1])
    @test_throws ArgumentError G.check_clock([1,1], [1,2])
    @test_throws ArgumentError G.check_clock([1,2], [10,9])
    @test_throws ArgumentError G.check_clock([0,NaN], [1,2])
    @test_throws ArgumentError G.check_clock([-1,1], [1,2])
    rows = G.trajectory(src, [1.0, 4.25, 10.0]; ages=[10, 20, 40]) do i, p
        profile_geometry(p)
        2i
    end
    @test last(rows).leaves == 17
    @test getproperty.(rows, :age) == [10,20,40]
    @test getproperty.(rows, :result) == [2,4,6]
    @test issorted(getproperty.(rows, :events))
    @test only(G.trajectory((i,p)->nothing, src, [1.5])).time == 1.5
    @test_throws ErrorException G.trajectory((i,p)->advance_to!(p, 8), src, [1])
end
