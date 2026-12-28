@testitem "Rank transitions, divided foliage and racemes follow FPA sites" begin
    using TOML
    import MultiScaleTreeGraph as MTG
    import PlantGeom
    src=joinpath(pkgdir(AMAPSim),"examples","profiles","cacao.toml")
    doc=TOML.parsefile(src)
    t=only(doc["templates"])
    delete!(t,"provenance")
    organs=t["organs"]
    leaf=organs["Leaf"]
    leaf["shape"]["blade_variation"]=0.
    leaf["surface"]["trunk_leaf_life"]=0.
    leaf["transition"]=Dict("model"=>"AMAPSim.RankTransition@1","ranks"=>[2,4],
        "length_scales"=>[0.5,1.],"width_scales"=>[2.,1.],"petiole_scales"=>[0.4,1.])
    leaf["division"]=Dict("model"=>"AMAPSim.DividedBlade@1","leaflet_pairs"=>2,
        "terminal_share"=>0.35,"leaflet_aspect"=>0.6,"leaflet_spread_deg"=>75.,
        "leaflet_drop_deg"=>28.)
    organs["Cluster"]=Dict("cluster"=>Dict("model"=>"AMAPSim.RankedCluster@1",
        "first_cluster_rank"=>5,"rank_interval"=>9,"fruit_count"=>4,"fruit_diameter_cm"=>3.,
        "fruit_aspect"=>1.,"stalk_cm"=>12.,"cluster_delay"=>0.2,"filling_time"=>1.,"fruit_lag"=>0.2))
    io=IOBuffer()
    TOML.print(io,doc)
    p=read_profile(seekstart(io);source=src)
    @test !p.models.transition.rooted
    @test_throws ArgumentError with_parameter(p,"organs.Leaf.transition.ranks",[2,2])
    @test_throws ArgumentError with_parameter(p,"organs.Leaf.transition.ranks",[0,2])
    @test_throws ArgumentError with_parameter(p,"organs.Leaf.transition.width_scales",[1.])
    @test_throws DomainError with_parameter(p,"organs.Leaf.division.terminal_share",1.)
    @test_throws DomainError with_parameter(p,"organs.Cluster.cluster.rank_interval",0)
    draw(tree,key)=[n for n in MTG.traverse(tree,identity) if MTG.symbol(n)===key && PlantGeom.has_geometry(n)]
    sample=generate_plant(p;seed=2026)
    advance_to!(sample,0.5)
    @test isempty(draw(profile_geometry(sample),:Cluster))
    advance_to!(sample,10.)
    events=event_table(sample)
    reference=generate_plant(src;seed=2026,stage=10)
    @test isequal(event_table(reference),events)
    tree=profile_geometry(sample)
    clusters=draw(tree,:Cluster)
    @test sort([n[:ClusterRank] for n in clusters])==[5,14,23]
    @test length(draw(tree,:Fruit))==12
    @test all(n->n[:SourceID]==MTG.node_id(parent(n)) &&
        n[:VisualBase]==parent(n)[:VisualTip],clusters)
    @test all(n->n[:SourceID]==parent(n)[:SourceID] && n[:Expansion]≈1.,draw(tree,:Fruit))
    @test isempty(draw(sample.frame.scene,:Fruit))
    leaves=draw(tree,:Leaf)
    @test all(n->n[:LeafletCount]==5 && n[:SourceID]==MTG.node_id(n),leaves)
    wood=Dict(MTG.node_id(n)=>n for n in draw(tree,:Internode))
    stem=filter(n->wood[n[:BearerInternodeID]][:PhysiologicalAge]==1,leaves)
    sort!(stem;by=n->n[:TransitionRank])
    shape=p.models.shape
    @test [n[:LeafBladeLength] for n in stem[1:5]] ≈ [0.5,0.5,0.75,1.,1.]*shape.blade_length_cm
    @test stem[3][:EstimatedLeafAreaCm2] ≈ 0.75*1.5*shape.blade_length_cm*shape.blade_width_cm*shape.area_fraction
    @test stem[3][:PetioleLength] ≈ 0.7*shape.petiole_cm
    rooted=profile_geometry(with_parameter(sample,"organs.Leaf.transition.rooted",true))
    side=[n for n in draw(rooted,:Leaf) if wood[n[:BearerInternodeID]][:PhysiologicalAge]>1]
    @test !isempty(side)
    @test all(n->n[:TransitionRank]==30,side)
    @test isequal(event_table(sample),events)
end
