@testitem "Juvenile allometry follows field sites independently of pruning" begin
    using TOML
    import MultiScaleTreeGraph as MTG
    file = joinpath(pkgdir(AMAPSim),"examples","profiles","oil.toml")
    doc = TOML.parsefile(file)
    leaf = only(doc["templates"])["organs"]["Leaf"]
    read_doc() = read_profile(IOBuffer(sprint(io->TOML.print(io,doc)));source=file)
    G = AMAPSim.PinnateGeometry
    original = read_doc()
    @test G.crown_parameters(original.models)[1] === original.models.cohort
    @test "AMAPSim.JuvenileAllometry@1" in available_models(:Leaf)
    # The unmodified example tabulates only the oldest part of the crown.
    leaf["allometry"] = Dict("model"=>"AMAPSim.JuvenileAllometry@1",
        "prior_sites"=>2,"first_length_m"=>.75,"increment_m"=>.1,
        "last_juvenile_site"=>4,"resume_site"=>10)
    @test_throws ArgumentError read_doc()
    s,c = leaf["shape"],leaf["cohort"]
    n = s["sites"]
    s["rachis_length_m"] = 0.1n
    x = collect(1:n)./n
    c["rachis_profile"] = x
    c["length_profile"] = x
    c["width_profile"] = .1 .+ .9x
    c["density_profile"] = .2 .+ .8x
    c["fresh_masses_kg"] = 5x
    p = read_doc()
    @test only(r.value for r in inspect_profile(p).parameters if endswith(r.path,".prior_sites"))==2
    path = "organs.Leaf.allometry."
    @test_throws DomainError with_parameter(p,path*"prior_sites",-1)
    @test_throws DomainError with_parameter(p,path*"increment_m",-.1)
    @test_throws ArgumentError with_parameter(p,path*"resume_site",n)
    @test_throws ArgumentError with_parameter(p,path*"last_juvenile_site",10)
    @test_throws ArgumentError with_parameter(p,path*"first_length_m",.18)
    @test_throws ArgumentError with_parameter(p,path*"increment_m",.5)
    @test_throws ArgumentError with_parameter(p,"organs.Leaf.cohort.rachis_profile",reverse(x))
    @test_throws ArgumentError with_parameter(p,"organs.Leaf.cohort.rachis_profile",ones(n))
    effective = G.crown_parameters(p.models)[1]
    # A mature plateau can begin at the anchor itself.
    flat = min.(x,x[12])
    plateau = with_parameter(p,"organs.Leaf.cohort.rachis_profile",flat)
    extended = first(G.crown_parameters(plateau.models))
    @test extended.rachis_profile[1:12] == effective.rachis_profile[1:12]
    @test extended.rachis_profile[12:end] == flat[12:end]
    @test extended.fresh_masses_kg == effective.fresh_masses_kg
    @test_throws ArgumentError with_parameter(p,"organs.Leaf.cohort.rachis_profile",min.(x,x[11]))
    L = effective.rachis_profile .* s["rachis_length_m"]
    @test L[1:2]≈[.1,.2]
    @test L[3:6]≈[.75,.85,.95,1.05]
    @test L[7:12]≈collect(range(1.05,1.2;length=7))[2:end]
    @test effective.rachis_profile[12:end] == x[12:end]
    @test effective.fresh_masses_kg ≈ 5effective.rachis_profile
    @test effective.width_profile ≈ .1 .+ .9effective.rachis_profile
    @test effective.length_profile ≈ effective.rachis_profile
    @test effective.density_profile ≈ .2 .+ .8effective.rachis_profile
    @test effective.join_profile==p.models.cohort.join_profile
    @test effective.height_profile==p.models.cohort.height_profile
    @test p.models.cohort.rachis_profile == x
    plant=generate_plant(p;stage=0,seed=2026)
    advance_to!(plant,1.)
    events=event_table(plant)
    old=G.state(plant)
    edit=with_parameter(plant,path*"first_length_m",.8)
    @test isequal(event_table(edit),events)
    @test only(f for f in G.state(edit).fronds if f.site==3).rachis≈.8
    leaf["pruning"]=Dict("model"=>"AMAPSim.FrondPruning@1","prune_at"=>[9],"keep_open"=>[5])
    cut=generate_plant(read_doc();stage=0,seed=2026)
    advance_to!(cut,1.)
    new=G.state(cut)
    @test new.retained<old.retained
    @test isequal(event_table(cut),events)
    @test getproperty.(new.fronds,:rachis)==getproperty.(old.fronds,:rachis)
    active=filter(f->f.rank<=new.retained,new.fronds)
    tree=profile_geometry(cut)
    leaves=filter(v->MTG.symbol(v)==:Leaf,MTG.traverse(tree,identity))
    @test length(leaves)==length(active)
    @test all(v->v[:FieldSite]==v[:Insertion]-2,leaves)
    @test all(v->v[:Insertion]>4,leaves)
    @test all(f->f.rachis≈L[f.site]*f.growth,new.fronds)
end
