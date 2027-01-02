@testitem "Pendant clusters and spines keep their own bearer and local clock" begin
    using TOML
    import PlantGeom
    import MultiScaleTreeGraph as M
    file = joinpath(pkgdir(AMAPSim),"examples","profiles","pb121.toml")
    doc = TOML.parsefile(file)
    org = only(doc["templates"])["organs"]
    org["Leaf"]["rachis"]["mode"] = "prescribed"
    org["Leaf"]["cohort"] = Dict("model"=>"AMAPSim.SpinoseCrown@1",
        "end_length_ratio"=>.5, "end_width_ratio"=>.4, "spine_pairs"=>5, "basal_spine_m"=>.07,
        "distal_spine_m"=>.13, "stub_ratio"=>.35, "pinna_drop_deg"=>30.,
        "mature_site"=>30, "retention_rate"=>.6)
    org["Infructescence"] = Dict("bunch"=>Dict("model"=>"AMAPSim.PendantCluster@1",
        "first_rank"=>5, "last_rank"=>13, "first_site"=>10, "bunch_interval"=>3,
        "bunch_duration"=>.55, "stalk_reach_m"=>.65, "cluster_radius_m"=>.23,
        "strand_drop_m"=>.3, "strands"=>4, "fruits_per_strand"=>2,
        "fruit_length_m"=>.1, "fruit_radius_m"=>.04, "fruit_material"=>"husk"))
    profile = read_profile(IOBuffer(sprint(io -> TOML.print(io,doc))); source=file)
    @test "AMAPSim.PendantCluster@1" in available_models(:Infructescence)
    @test "AMAPSim.SpinoseCrown@1" in available_models(:Leaf)
    @test_throws ArgumentError with_parameter(profile,"organs.Leaf.cohort.retention_rate",0.)
    @test_throws DomainError with_parameter(profile,"organs.Infructescence.bunch.strands",0)
    @test_throws ArgumentError with_parameter(profile,"organs.Infructescence.bunch.last_rank",22)
    p = generate_plant(profile;seed=2026)
    nodes(s,t) = [n for n in M.traverse(s,identity) if M.symbol(n) === t]
    advance_to!(p,1.3)
    @test isempty(nodes(profile_geometry(p),:Fruit))
    seen = Dict{Int,Float64}()
    for t in (1.5,1.6,1.7,2.,10.)
        advance_to!(p,t)
        events = event_table(p)
        scene = profile_geometry(p; leaflet_segments=2)
        @test all(n -> n[:SpinePairs]==5 && n[:SourceID]==M.parent(n)[:SourceID],nodes(scene,:Spines))
        @test length(nodes(scene,:Spines)) == length(nodes(scene,:Leaf)) > 0
        parts = profile_parts(p; scene)
        fruit = nodes(scene,:Fruit)
        @test !isempty(fruit)
        @test count(row -> row.part === :Fruit && row.source_symbol === :Internode,parts)==length(fruit)
        for n in fruit
            bunch = M.parent(n)
            leaf = M.parent(bunch)
            @test 5 <= leaf[:Rank] <= 13
            @test mod(leaf[:Insertion]-10,3)==0
            @test n[:SourceID]==bunch[:SourceID]==leaf[:BearerID]
            @test n[:FruitCount]==8
            @test bunch[:VisibleFrom]<t
            @test get(seen,n[:SourceID],0.) <= bunch[:Expansion] <= 1.
            seen[n[:SourceID]]=bunch[:Expansion]
            mesh = PlantGeom.refmesh_to_mesh(n)
            @test length(PlantGeom.GeometryBasics.coordinates(mesh)) == 8*(20*13+2)
        end
        @test isequal(event_table(p),events)
    end
    ref = generate_plant(file;seed=2026,stage=10)
    @test isequal(event_table(ref),event_table(p))
end
