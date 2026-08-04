using AMAPSim
using CairoMakie
using Test

CairoMakie.activate!()

@testset "AMAPSim Makie extension" begin
    @test Base.get_extension(AMAPSim, :AMAPSimMakieExt) !== nothing

    topology = build_initial_topology(
        internode_length=1.5,
        internode_width=0.2,
    )
    figure, axis, plot = visualize(
        topology;
        geometry_options=(internode_sides=5,),
        color=:forestgreen,
    )

    @test figure isa CairoMakie.Figure
    @test axis isa CairoMakie.LScene
    @test !isnothing(plot)
    @test topology.internode[:geometry].n_sides == 5
end
