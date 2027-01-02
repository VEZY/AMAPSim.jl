import PlantGeom
import MultiScaleTreeGraph

@testset "AMAPSim delegates ground previews to PlantGeom" begin
    profile = joinpath(pkgdir(AMAPSim), "examples", "profiles", "maize.toml")
    plant = generate_plant(profile; stage=10, seed=2026)
    before = snapshot_table(plant)
    _, _, plain = plantviz(plant; ground=false)
    @test !isempty(plain[:faces][])
    @test_throws ArgumentError plantviz(plant; ground=:invalid)

    # Older PlantGeom releases still support the ordinary preview.
    if hasproperty(plain, :ground)
        @test plain[:ground][] === false
        for mode in (:auto, true)
            _, _, preview = plantviz(plant; ground=mode)
            @test preview[:ground][] === :auto
        end

        topology = build_initial_topology(internode_length=1.5, internode_width=0.2)
        build_geometry!(topology)
        scene = PlantGeom.prepare_scene(topology.scene; domain=(-1., -1., 1., 1.))
        PlantGeom.add_ground!(scene; nx=2, ny=2, z=-0.25, type="Soil")
        mtg = MultiScaleTreeGraph
        tiles() = [mtg.node_id(n) for n in mtg.traverse(scene.mtg, identity)
                   if mtg.symbol(n) === :Soil && PlantGeom.has_geometry(n)]
        ids = tiles()
        @test length(ids) == 4
        _, direct_axis, direct = PlantGeom.plantviz(scene.mtg; ground=:auto)
        _, axis, preview = plantviz(topology; reconstruct_geometry=false, ground=:auto)
        @test preview[:ground][] === :auto
        @test preview[:mtg][] === scene.mtg
        @test preview[:faces][] == direct[:faces][]
        @test preview[:render_face2node][] == direct[:render_face2node][]
        @test length(preview[:render_faces][]) > length(preview[:faces][])
        @test length(preview.plots) == 1
        @test length(axis.scene.plots) == length(direct_axis.scene.plots)
        @test tiles() == ids
    end
    @test isequal(snapshot_table(plant), before)
end
