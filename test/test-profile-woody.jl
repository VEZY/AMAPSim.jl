@testitem "Woody plant views preserve FPA development, branch connections and leaf masks" begin
    import MultiScaleTreeGraph as MTG
    import PlantGeom
    dir = joinpath(pkgdir(AMAPSim), "examples", "profiles")
    drawables(t, s) = sort!([n for n in MTG.traverse(t,identity) if
        MTG.symbol(n) === s && PlantGeom.has_geometry(n)]; by=MTG.node_id)
    all_finite(n) = all(v -> all(isfinite,v),
        PlantGeom.GeometryBasics.coordinates(PlantGeom.refmesh_to_mesh(n)))
    @test "AMAPSim.BranchPosture@1" in available_models(:Axis)
    @test describe_model(:VeinedBlade).slot == "surface"
    for (name,stage,production) in (("coffee",3,"Opposite leaf pairs"), ("cacao",10,"Lamina"))
        path = joinpath(dir, name*".toml")
        @test validate_profile(path)
        profile = read_profile(path)
        @test all(r -> r.origin != "unspecified", inspect_profile(profile).parameters)
        @test_throws DomainError with_parameter(profile,"organs.Axis.branch.trunk_taper",1.01)
        @test_throws ArgumentError with_parameter(profile,"organs.Leaf.surface.outline",:irregular)
        p = generate_plant(profile; stage, seed=2026)
        ref = generate_plant(joinpath(dir,name*".fpa"); stage,seed=2026,
            product_symbols=Dict(production => :Leaf))
        before = snapshot_table(p)
        tree = profile_geometry(p)
        leaves = drawables(tree,:Leaf)
        wood = drawables(tree,:Internode)
        tips = Dict(MTG.node_id(n)=>n[:VisualTip] for n in wood)
        @test !isempty(leaves) && !isempty(wood)
        @test all(all_finite, vcat(wood, leaves))
        @test all(n -> n[:SourceID] == MTG.node_id(n), vcat(wood,leaves))
        @test all(n -> n[:VisualBase] == tips[n[:BearerInternodeID]],leaves)
        for part in (:Petiole, :Midrib)
            parts = drawables(tree,part)
            @test length(parts) == length(leaves)
            @test all(n -> n[:SourceID] == MTG.node_id(MTG.parent(n)), parts)
            @test all(all_finite,parts)
            @test isempty(drawables(p.frame.scene,part))
        end
        @test isequal(event_table(ref),event_table(p))
        @test isequal(before,snapshot_table(p))
        trunk = filter(n -> n[:PhysiologicalAge] == 1,wood)
        @test first(trunk)[:VisualDiameterCm] > last(trunk)[:VisualDiameterCm]
        if name == "coffee"
            @test first(trunk)[:SecondaryGrowthApplied]
            @test first(trunk)[:VisualDiameterCm] > first(trunk)[:PrimaryGrowthDiameter]
            bare = with_parameter(p,"organs.Axis.branch.pipe_factor",0.)
            @test first(drawables(profile_geometry(bare),:Internode))[:VisualDiameterCm] ≈
                first(trunk)[:PrimaryGrowthDiameter]
            @test bare.result === p.result
        else
            fork = last(trunk)[:VisualTip]
            @test fork[3] ≈ 116. * cosd(profile.models.branch.trunk_sway_deg) atol=0.01
            @test maximum(n -> hypot(n[:VisualTip][1],n[:VisualTip][2]), trunk) > 0.5
            straight = with_parameter(p,"organs.Axis.branch.trunk_sway_deg",0.)
            stem = filter(n -> n[:PhysiologicalAge] == 1,drawables(profile_geometry(straight),:Internode))
            @test last(stem)[:VisualTip][3] ≈ 116. atol=0.01
            @test straight.result === p.result
            @test count(n -> n[:VisualBase] == fork,wood) == 4
            @test any(n -> n[:Material] === :shoot,leaves)
            @test count(n -> MTG.symbol(n) === :Leaf,collect(MTG.traverse(p.result.topology.scene,identity))) > length(leaves)
        end
        @test isempty(drawables(profile_geometry(p; detailed=false), :Petiole))
    end
end
