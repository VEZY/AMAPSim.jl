@testitem "Pinnate cohorts and clusters follow the emitted fronds" begin
    import PlantGeom
    import MultiScaleTreeGraph as MTG
    file = joinpath(pkgdir(AMAPSim),"examples","profiles","oil.toml")
    profile = read_profile(file)
    @test "AMAPSim.PinnateCohorts@1" in available_models(:Leaf)
    @test "AMAPSim.AxillaryCluster@1" in available_models(:Infructescence)
    @test_throws ArgumentError with_parameter(profile,"organs.Leaf.cohort.height_profile",[1.])
    @test_throws ArgumentError with_parameter(profile,"organs.Leaf.cohort.group_offset",0.5)
    @test_throws ArgumentError with_parameter(profile,"organs.Leaf.cohort.pinna_width",[0.3,0.2,0.])
    @test_throws ArgumentError with_parameter(profile,"organs.Infructescence.bunch.last_rank",46)
    @test_throws ArgumentError with_parameter(profile,"organs.Leaf.cohort.upper_frequency",[0.4])
    p = generate_plant(profile; seed=2026)
    nodes(t,k) = [n for n in MTG.traverse(t,identity) if MTG.symbol(n) === k]
    @test isempty(nodes(profile_geometry(p),:Leaf))
    advance_to!(p, 3)
    young = profile_geometry(p; leaflet_segments=2)
    @test isempty(nodes(young,:Infructescence))
    @test 0 < length(nodes(young,:Leaf)) <= 45
    advance_to!(p, 10)
    events, snapshot = event_table(p), snapshot_table(p)
    @test only(summary_table(p)).leaf_count == 145
    scene = profile_geometry(p)
    owners = nodes(scene,:Leaf)
    @test length(owners) == length(nodes(scene,:Rachis)) == length(nodes(scene,:Leaflets)) == 45
    @test sort([n[:Rank] for n in owners]) == 1:45
    @test extrema(n[:LeafletPairs] for n in owners) == (141,143)
    @test length(nodes(scene,:PetioleBase)) == 1
    clusters = nodes(scene,:Infructescence)
    @test length(clusters) == length(nodes(scene,:Fruit)) == 4
    @test all(n -> n[:SourceID] == MTG.parent(n)[:BearerID], clusters)
    @test all(n -> n[:SourceID] == MTG.parent(n)[:SourceID], nodes(scene,:Leaflets))
    hidden = with_parameter(p,"organs.Infructescence.bunch.bunch_onset",11.)
    @test isempty(nodes(profile_geometry(hidden; leaflet_segments=2),:Fruit))
    function finite(tree)
        all(MTG.traverse(tree,identity)) do n
            !PlantGeom.has_geometry(n) || all(x -> all(isfinite,x),
                PlantGeom.GeometryBasics.coordinates(PlantGeom.refmesh_to_mesh(n)))
        end
    end
    @test finite(scene)
    for mode in (:planar,:vpalm,:balanced)
        mode != :planar && !isdefined(PlantGeom,:bend_axis) && continue
        alternate = profile_geometry(p; bending=mode, leaflet_segments=2)
        @test finite(alternate)
        @test [n[:SourceID] for n in nodes(alternate,:Leaf)] == [n[:SourceID] for n in owners]
    end
    @test isequal(event_table(p),events)
    @test isequal(snapshot_table(p),snapshot)
end

@testitem "Uniform crowns separate leaflet length and width taper" begin
    using TOML
    file = joinpath(pkgdir(AMAPSim),"examples","profiles","pb121.toml")
    doc = TOML.parsefile(file)
    original = read_profile(file)
    @test "AMAPSim.UniformCrown@1" in available_models(:Leaf)
    template = only(doc["templates"])
    delete!(template["organs"]["Leaf"], "cohort")
    for key in ("end_width_ratio", "end_length_ratio")
        delete!(template["provenance"], key)
    end
    legacy = read_profile(IOBuffer(sprint(io -> TOML.print(io,doc))); source=file)
    plant(profile) = generate_plant(profile; stage=4, seed=2026)
    parts(p) = profile_parts(p; scene=profile_geometry(p; bending=:prescribed))
    p = plant(original)
    ref = parts(p)
    @test ref == parts(plant(legacy))
    for key in ("end_width_ratio", "end_length_ratio")
        path = "organs.Leaf.cohort." * key
        @test_throws DomainError with_parameter(original, path, -0.01)
        @test_throws DomainError with_parameter(original, path, 1.01)
        q = plant(with_parameter(original, path, 0.9))
        @test isequal(event_table(p),event_table(q))
        rows = parts(q)
        @test sum(r.area_m2 for r in rows if r.part === :Leaflets) >
              sum(r.area_m2 for r in ref if r.part === :Leaflets)
        @test filter(r -> r.part !== :Leaflets, rows) == filter(r -> r.part !== :Leaflets, ref)
    end
end
