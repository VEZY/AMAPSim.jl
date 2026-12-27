@testitem "Ranked culm, axillary ear and terminal panicle" begin
    import MultiScaleTreeGraph as MTG
    import PlantGeom
    using LinearAlgebra, TOML
    file = joinpath(pkgdir(AMAPSim), "examples", "profiles", "maize.toml")
    profile = read_profile(file)
    @test "AMAPSim.RankedCulm@1" in available_models(:Internode)
    @test "AMAPSim.AxillaryEar@1" in available_models(:Ear)
    @test "AMAPSim.TerminalPanicle@1" in available_models(:Panicle)
    @test describe_model(:AxillaryEar).organ == "Ear"
    @test all(x -> x.origin in ("derived", "assumed", "transferred"), inspect_profile(profile).parameters)
    @test_throws DomainError with_parameter(profile,"organs.Ear.ear.core_radius_ratio",1.01)
    @test_throws DomainError with_parameter(profile,"organs.Ear.ear.silk_duration",0.)
    @test_throws ArgumentError with_parameter(profile,"organs.Ear.ear.ear_rank",18)
    @test_throws DomainError with_parameter(profile,"organs.Ear.ear.ear_duration",0.)
    @test_throws ArgumentError with_parameter(profile,"organs.Internode.culm.internode_lengths_m",[0.01])

    nodes(tree, sym) = [n for n in MTG.traverse(tree,identity)
                        if MTG.symbol(n) === sym && PlantGeom.has_geometry(n)]
    coords(n) = PlantGeom.GeometryBasics.coordinates(PlantGeom.refmesh_to_mesh(n))
    function organ(tree, sym)
        return only(nodes(tree, sym))
    end
    p = generate_plant(profile; stage=7, seed=2026)
    juvenile = profile_geometry(p)
    @test isempty(nodes(juvenile,:Ear))
    @test isempty(nodes(juvenile,:Panicle))
    # Earlier nominal onset cannot create a panicle before the terminal site.
    early = with_parameter(p, "organs.Panicle.panicle.panicle_onset", 0.)
    @test isempty(nodes(profile_geometry(early), :Panicle))
    advance_to!(p, 8.5)
    intermediate = profile_geometry(p)
    @test organ(intermediate,:Ear)[:Expansion] ≈ 0.5
    @test isempty(nodes(intermediate,:Silk))
    @test isempty(nodes(intermediate,:Panicle))
    advance_to!(p, 9.84)
    @test isempty(nodes(profile_geometry(p),:Silk))
    advance_to!(p, 9.9)
    first_silks = profile_geometry(p)
    @test organ(first_silks,:Panicle)[:Expansion] ≈ 0.5
    @test 0 < organ(first_silks,:Silk)[:Expansion] < 1
    advance_to!(p, 10)
    events, snapshot = event_table(p), snapshot_table(p)
    tree = profile_geometry(p)
    stems = sort(nodes(tree,:Internode); by=MTG.node_id)
    leaves = sort(nodes(tree,:Leaf); by=n -> n[:BearerAxisInternodeIndex])
    @test length(stems) == length(leaves) == length(nodes(tree,:Midrib)) == 17
    @test length(nodes(tree,:Collar)) == 17
    @test count(n -> n[:Material] === :dry, leaves) == 5
    @test stems[11][:VisualTip][3] ≈ 99.16 atol=0.1
    @test stems[end][:VisualTip][3] ≈ 210.0 atol=0.3
    for (sym,rank) in ((:Ear,11), (:Husk,11), (:Silk,11),
                       (:Panicle,17), (:Spikelet,17), (:Anther,17))
        part = organ(tree, sym)
        @test part[:SourceID] == MTG.node_id(stems[rank])
        @test all(x -> all(isfinite,x),coords(part))
    end
    @test organ(tree,:Ear)[:VisualBase] == stems[11][:VisualTip]
    ear = organ(tree,:Ear)
    @test norm(ear[:CoreBase]-ear[:VisualBase]) ≈ 5.
    @test norm(ear[:CoreTip]-ear[:CoreBase]) ≈ 16.104
    @test ear[:CoreDiameterCm] ≈ 2.088
    @test norm(ear[:VisualTip]-ear[:CoreBase]) ≈ 20.13
    axis = normalize(ear[:CoreTip]-ear[:CoreBase])
    husks = coords(organ(tree,:Husk))
    offsets = [v-ear[:CoreBase] for v in husks]
    @test maximum(norm(cross(v,axis)) for v in offsets) < 1.86
    @test maximum(dot(v,axis) for v in offsets) ≈ 20.13 atol=0.01
    @test minimum(dot(v,axis) for v in offsets) < 0
    @test length(coords(organ(first_silks,:Silk))) < length(coords(organ(tree,:Silk)))
    @test organ(tree,:Silk)[:Expansion] ≈ 1
    silks = coords(organ(tree,:Silk))
    @test minimum(dot(v-ear[:CoreTip],axis) for v in silks) < 0
    @test maximum(dot(v-ear[:VisualTip],axis) for v in silks) > 0
    @test isempty(nodes(profile_geometry(with_parameter(p,"organs.Ear.ear.silk_count",0)),:Silk))
    @test isempty(nodes(profile_geometry(with_parameter(p,"organs.Ear.ear.husk_count",0)),:Husk))
    @test isempty(nodes(profile_geometry(with_parameter(p,"organs.Ear.ear.silk_delay",4.0)),:Silk))
    @test organ(tree,:Panicle)[:VisualBase] == stems[end][:VisualTip]
    @test organ(tree,:Panicle)[:Expansion] ≈ 1.
    @test all(i -> leaves[i][:VisualBase] == stems[i][:VisualTip], eachindex(stems))
    # Recover the midrib from the centre of each transverse section. Bending
    # must preserve developed length and change elevation, not just azimuth.
    midrib(n) = coords(n)[5:9:end]
    paths = midrib.(leaves)
    @test [sum(norm,diff(path)) for path in paths] ≈ 100 .* profile.models.shape.lengths_m rtol=1e-5
    @test all(path -> path[2][3] > path[1][3], paths)
    @test count(path -> path[end][3] < path[end-1][3], paths) >= 12
    @test isequal(event_table(p), events)
    @test isequal(snapshot_table(p), snapshot)
    @test isempty(nodes(profile_geometry(p; detailed=false), :Ear))
    direct = profile_geometry(generate_plant(profile; stage=10,seed=2026))
    @test coords(organ(tree,:Silk)) == coords(organ(direct,:Silk))
    @test coords(organ(tree,:Panicle)) == coords(organ(direct,:Panicle))
    # A model parameter controls attachment independently of development.
    shifted = with_parameter(p,"organs.Ear.ear.ear_rank",12)
    @test organ(profile_geometry(shifted),:Ear)[:SourceID] == MTG.node_id(stems[12])
    @test isequal(snapshot_table(p), snapshot)

    # The culm model can also represent a purely vegetative shoot.
    doc = TOML.parsefile(file)
    t = only(doc["templates"])
    delete!(t,"provenance")
    delete!(t["organs"],"Ear")
    delete!(t["organs"],"Panicle")
    vegetative = read_profile(IOBuffer(sprint(io -> TOML.print(io,doc))); source=file)
    plain = profile_geometry(generate_plant(vegetative; stage=10,seed=2026))
    @test isempty(nodes(plain,:Ear)) && isempty(nodes(plain,:Panicle))
    @test paths == midrib.(sort(nodes(plain,:Leaf); by=n -> n[:BearerAxisInternodeIndex]))
end
