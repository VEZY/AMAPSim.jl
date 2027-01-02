@testitem "Alternating leaf division and geocarpic or hanging pod sets" begin
    using TOML
    import MultiScaleTreeGraph as MTG
    import PlantGeom
    src=joinpath(pkgdir(AMAPSim),"examples","profiles","cacao.toml")
    doc=TOML.parsefile(src)
    t=only(doc["templates"])
    delete!(t,"provenance")
    organs=t["organs"]
    leaf=organs["Leaf"]
    leaf["surface"]["trunk_leaf_life"]=0.
    leaf["division"]=Dict("model"=>"AMAPSim.DividedBlade@2","leaflet_pairs"=>2,
        "rachis_share"=>0.35,"terminal_leaflet"=>false,"leaflet_aspect"=>0.6,
        "simple_nodes"=>1,"leaflet_spread_deg"=>75.,"leaflet_drop_deg"=>28.)
    organs["Cluster"]=Dict("cluster"=>Dict("model"=>"AMAPSim.PodSet@1",
        "first_cluster_rank"=>1,"last_cluster_rank"=>2,"bearer_age"=>1,
        "first_bloom"=>4.,"bloom_lag"=>0.3,"bloom_duration"=>0.5,"stalk_time"=>1.,
        "stalk_cm"=>30.,"burial_cm"=>4.5,"filling_time"=>2.,"fruit_count"=>2,
        "pod_length_cm"=>3.5,"pod_width_cm"=>1.4,"seed_count"=>2))
    io=IOBuffer()
    TOML.print(io,doc)
    p=read_profile(seekstart(io);source=src)
    @test_throws ArgumentError with_parameter(p,"organs.Cluster.cluster.first_cluster_rank",3)
    @test_throws ArgumentError with_parameter(p,"organs.Cluster.cluster.burial_cm",0.6)
    @test_throws DomainError with_parameter(p,"organs.Leaf.division.rachis_share",0.)
    draw(tree,key)=[n for n in MTG.traverse(tree,identity) if MTG.symbol(n)===key && PlantGeom.has_geometry(n)]
    a=generate_plant(p;stage=0,seed=2026)
    advance_to!(a,3.8)
    @test isempty(draw(profile_geometry(a),:Flower))
    advance_to!(a,4.2)
    @test length(draw(profile_geometry(a),:Flower))==4
    advance_to!(a,5.)
    sc=profile_geometry(a)
    @test isempty(draw(sc,:Fruit)) && length(draw(sc,:Peg))==4
    advance_to!(a,10.)
    ev=event_table(a)
    sc=profile_geometry(a)
    @test isequal(event_table(a),ev)
    @test isequal(event_table(generate_plant(src;seed=2026,stage=10)),ev)
    @test isempty(draw(a.frame.scene,:Fruit))
    @test Set(n[:LeafletCount] for n in draw(sc,:Leaf))==Set((1,4))
    pods=draw(sc,:Fruit)
    @test length(pods)==4
    @test all(n->n[:VisualBase][3]≈-4.5 && n[:VisualTip][3]≈-4.5 && n[:Expansion]==1.,pods)
    @test all(n->n[:VisualBase]==parent(n)[:VisualTip] && n[:SourceID]==parent(n)[:SourceID],pods)
    @test_throws ArgumentError with_parameter(p,"organs.Cluster.cluster.burial_spread_cm",4.)
    varied=with_parameter(p,"organs.Cluster.cluster.burial_spread_cm",1.5)
    v=generate_plant(varied;stage=10,seed=2026)
    depths()=[-n[:VisualBase][3] for n in draw(profile_geometry(v),:Fruit)]
    z=depths()
    @test allunique(z) && all(x->3<=x<=6,z) && length(z)==4
    @test isequal(depths(),z) && isequal(event_table(v),ev)
    rows=filter(x->x.part===:Fruit,profile_parts(a;scene=sc))
    @test length(rows)==4 && all(x->x.source_symbol===:Internode,rows)
    nofit=with_parameter(p,"organs.Cluster.cluster.stalk_cm",2.)
    short=profile_geometry(generate_plant(nofit;stage=10,seed=2026))
    @test length(draw(short,:Peg))==4 && isempty(draw(short,:Fruit))
    aerial=with_parameter(nofit,"organs.Cluster.cluster.burial_cm",0.)
    odd=with_parameter(aerial,"organs.Leaf.division.terminal_leaflet",true)
    alt=profile_geometry(generate_plant(odd;stage=10,seed=2026))
    @test length(draw(alt,:Fruit))==4 && isempty(draw(alt,:Peg))
    @test all(n->n[:VisualTip][3]<n[:VisualBase][3],draw(alt,:Fruit))
    @test Set(n[:LeafletCount] for n in draw(alt,:Leaf))==Set((1,5))
end
