@testitem "Uniform crowns separate field counts from expanding spears" begin
    using TOML
    import MultiScaleTreeGraph as MTG
    file = joinpath(pkgdir(AMAPSim),"examples","profiles","pb121.toml")
    doc = TOML.parsefile(file)
    leaf = only(doc["templates"])["organs"]["Leaf"]
    readmodel() = read_profile(IOBuffer(sprint(io->TOML.print(io,doc)));source=file)
    G = AMAPSim.PinnateGeometry
    tree(pr) = generate_plant(pr;stage=10,seed=2026)
    old = tree(readmodel())
    @test "AMAPSim.UniformCrown@2" in available_models(:Leaf)
    c = leaf["cohort"]
    c["model"] = "AMAPSim.UniformCrown@2"
    c["rank_at_full_opening"] = false
    @test G.state(old)==G.state(tree(readmodel()))
    c["rank_at_full_opening"] = true
    pr = readmodel()
    @test read_profile(IOBuffer(sprint(io->write_profile(io,pr)));source=file).models==pr.models
    p=tree(pr)
    @test isequal(event_table(old),event_table(p))
    z=G.state(p)
    @test all(f->(f.rank==0)==(f.opening<1),z.fronds)
    @test count(f->f.rank==0,z.fronds)==3
    @test first(z.fronds).rank==95
    @test [f.site for f in z.fronds]==[f.site for f in G.state(old).fronds]
    leaf["shape"]["crown_size"]=30
    leaf["pruning"]=Dict("model"=>"AMAPSim.FrondPruning@1",
        "prune_at"=>[77,95],"keep_open"=>[19,30])
    profile=readmodel()
    a=generate_plant(profile;stage=0,seed=2026)
    advance_to!(a,10-18*(10/98.35))
    @test G.state(a).retained==19
    @test first(G.state(a).fronds).rank==77
    function visible(p)
        [x for x in MTG.traverse(profile_geometry(p;bending=:prescribed),identity) if MTG.symbol(x)==:Leaf]
    end
    v=visible(a)
    @test count(x->x[:Rank]==0,v)==3
    @test sort([x[:Rank] for x in v if x[:Rank]>0])==collect(1:19)
    advance_to!(a,10.)
    @test G.state(a)==G.state(tree(profile))
    @test length(visible(a))==33
    @test isempty(intersect(Set(1:58),Set(x[:Insertion] for x in visible(a))))
end
