@testitem "A sympodial leader follows actual axillary productions" begin
    using TOML
    import MultiScaleTreeGraph as MTG
    file=joinpath(pkgdir(AMAPSim),"examples","profiles","sympodium","tomato.toml")
    p=read_profile(file)
    @test_throws ArgumentError with_parameter(p,"organs.Axis.leader.relay_production",3)
    @test_throws ArgumentError with_parameter(p,"organs.Leaf.transition.rooted",true)
    doc=TOML.parsefile(file)
    delete!(only(doc["templates"])["organs"]["Axis"],"leader")
    io=IOBuffer()
    TOML.print(io,doc)
    @test_throws ArgumentError read_profile(seekstart(io);source=file)
    sample=generate_plant(p;seed=2026)
    parts(tree,s)=[n for n in MTG.traverse(tree,identity) if MTG.symbol(n)===s]
    advance_to!(sample,5.51)
    early=profile_geometry(sample)
    @test isempty(parts(early,:Cluster))
    @test count(n->!isnothing(n[:RelayAxisID]),parts(early,:Internode))==1
    advance_to!(sample,5.9)
    @test length(parts(profile_geometry(sample),:Cluster))==1
    for (time,count) in ((10.,16),(20.,32))
        advance_to!(sample,time)
        trace=event_table(sample)
        scene=profile_geometry(sample)
        stems=sort(filter(n->!isnothing(n[:LeaderRank]),parts(scene,:Internode));by=n->n[:LeaderRank])
        @test [n[:LeaderRank] for n in stems]==collect(1:count)
        @test [n[:LeaderUnit] for n in stems]==[i<=9 ? 1 : 2+div(i-10,3) for i in 1:count]
        @test sort([n[:TransitionRank] for n in parts(scene,:Leaf)])==collect(1:count)
        clusters=parts(scene,:Cluster)
        @test sort([n[:ClusterRank] for n in clusters])==collect(9:3:count)
        axes=Dict(MTG.node_id(n)=>n for n in parts(scene,:Axis) if n[:Nature]==0)
        @test length(axes)==length(clusters)+1
        for c in clusters
            stem=stems[c[:ClusterRank]]
            relay=axes[c[:RelayAxisID]]
            @test c[:SourceID]==MTG.node_id(stem)==relay[:BearerInternodeID]
            @test c[:VisualBase]==stem[:VisualTip]
            @test stem[:RelayBirthTime]==relay[:BirthTime]
        end
        @test all(n->isnothing(n[:LeaderRank]),parts(sample.result.topology.scene,:Internode))
        @test Base.count(n->!isnothing(n[:LeaderRank]),parts(sample.frame.scene,:Internode))==length(stems)
        @test isempty(parts(sample.frame.scene,:Cluster))
        @test isequal(trace,event_table(sample))
        @test isequal(trace,event_table(generate_plant(p;seed=2026,stage=Int(time))))
    end
end
