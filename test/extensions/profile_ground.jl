@testset "Projected shadow and ground" begin
    ext = Base.get_extension(AMAPSim, :AMAPSimMakieExt)
    m = CairoMakie.Makie
    bg = m.RGBf(1, 1, 1)
    @test isnothing(ext._ground_mesh([], [], bg))

    # Project both windings onto the same mask. Overlap must not darken it.
    points = [(0., 0., 1.), (1., 0., 1.), (0., 1., 1.)]
    ground = ext._ground_mesh(points, [(1, 2, 3)], bg)
    duplicate = ext._ground_mesh(points, [(3, 2, 1), (1, 2, 3)], bg)
    @test ground.colors == duplicate.colors
    @test all(v -> iszero(v[3]), ground.vertices)
    shadow = ground.vertices[map(c -> c.r < 0.8, ground.colors)]
    @test !isempty(shadow)
    @test minimum(first, shadow) ≈ 0.34 atol=0.025
    @test minimum(v -> v[2], shadow) ≈ -0.24 atol=0.025

    profile = joinpath(pkgdir(AMAPSim), "examples", "profiles", "maize.toml")
    plant = generate_plant(profile; stage=10, seed=2026)
    before = snapshot_table(plant)
    fig0, axis0, plot0 = plantviz(plant; axis=(show_axis=false,))
    fig, axis, plot = plantviz(plant; ground=true, axis=(show_axis=false,))
    @test length(axis.scene.plots) == length(axis0.scene.plots) + 1
    @test plot[:vertices][] == plot0[:vertices][]
    @test isequal(snapshot_table(plant), before)
    @test m.boundingbox(axis.scene) == m.boundingbox(axis0.scene)
    plane = only(last(axis.scene.plots).plots)
    @test !plane[:inspectable][]
    @test minimum(c -> c.r, plane[:color][]) < 0.9
end
