@testitem "Rauh drawing symbols distinguish flowers from stems" begin
    using LinearAlgebra
    include(joinpath(pkgdir(AMAPSim), "docs", "growth.jl"))
    path = joinpath(@__DIR__, "fixtures", "native_originals", "mod_Rauh.fpa")
    frames = GrowthGallery.historical(path, :rauh, range(0, 4; length=25))
    @test isempty(first(frames))
    @test count(o -> o.kind === :flower, frames[8]) == 5
    mature = last(frames)
    @test length(mature) == 2129
    @test count(o -> o.kind === :leaf, mature) == 318
    flowers = filter(o -> o.kind === :flower, mature)
    @test length(flowers) == 159
    @test all(flowers) do o
        length(o.points) == 4 * (2 + 5) &&
            isapprox(norm(o.points[1] - o.points[4]), 0.075 * o.bottom; rtol=1e-5)
    end
end
