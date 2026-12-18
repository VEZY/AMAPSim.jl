import PlantGeom

@testset "AMAPSim Makie extension" begin
    @test Base.get_extension(AMAPSim, :AMAPSimMakieExt) !== nothing

    @test plantviz === PlantGeom.plantviz
    topology = build_initial_topology(
        internode_length=1.5,
        internode_width=0.2,
    )
    figure, axis, plot = plantviz(
        topology;
        geometry_options=(internode_sides=5,),
        color=:forestgreen,
    )

    @test figure isa Figure
    @test axis isa LScene
    @test !isnothing(plot)
    @test topology.internode[:geometry].n_sides == 5

    mesh = topology.internode[:geometry]
    reused, _, _ = PlantGeom.plantviz(topology; reconstruct_geometry=false)
    @test reused isa Figure
    @test topology.internode[:geometry] === mesh
    @test which(plantviz, (typeof(topology.scene),)).module !==
          Base.get_extension(AMAPSim, :AMAPSimMakieExt)
    visualize(topology; geometry_options=(internode_sides=7,))
    @test topology.internode[:geometry].n_sides == 7
    visualize(topology.scene; geometry_options=(internode_sides=9,))
    @test topology.internode[:geometry].n_sides == 9

    generated_topology = build_initial_topology(
        internode_length=1.0,
        internode_width=0.1,
    )
    generated = GeneratedPlant(
        nothing,
        generated_topology,
        nothing,
        nothing,
        0,
        UInt64(0),
    )
    generated_figure, generated_axis, generated_plot = plantviz(
        generated;
        geometry_options=(internode_sides=6,),
    )
    @test generated_figure isa Figure
    @test generated_axis isa LScene
    @test !isnothing(generated_plot)
    @test generated_topology.internode[:geometry].n_sides == 6
end
