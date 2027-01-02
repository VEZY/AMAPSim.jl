@testitem "Pinnate petiole length budget and rank-specific bending" begin
    using TOML, LinearAlgebra
    import MultiScaleTreeGraph as MTG
    import PlantGeom
    G = AMAPSim.PinnateGeometry
    file = joinpath(pkgdir(AMAPSim),"examples","profiles","oil.toml")
    doc = TOML.parsefile(file)
    leaf = only(doc["templates"])["organs"]["Leaf"]
    readmodel() = read_profile(IOBuffer(sprint(io->TOML.print(io,doc)));source=file)
    function plant(pr)
        p = generate_plant(pr;stage=0,seed=2026)
        advance_to!(p,1.)
        p
    end
    c = leaf["cohort"]
    c["model"] = "AMAPSim.PinnateCohorts@2"
    c["rank_at_full_opening"] = true
    c["tip_declinations_deg"] = fill(117.,length(c["join_profile"]))
    c["curvature_shape"] = 2.
    for ref in ("AMAPSim.SheathedPetiole@1","AMAPSim.RachisStiffness@1")
        @test ref in available_models(:Leaf)
    end
    x = [.45,.65,1.]
    leaf["petiole"] = Dict("model"=>"AMAPSim.PetioleExposure@1","exposed_fractions"=>x)
    base = plant(readmodel())
    pet = leaf["petiole"] = Dict("model"=>"AMAPSim.SheathedPetiole@1",
        "length_fractions"=>x,"enclosed_fractions"=>zeros(3))
    neutral = plant(readmodel())
    @test G.state(base).fronds==G.state(neutral).fronds
    function coords(p)
        tree=profile_geometry(p)
        Dict((MTG.symbol(n),n[:SourceID])=>collect(G.GB.coordinates(PlantGeom.refmesh_to_mesh(n)))
             for n in MTG.traverse(tree,identity) if MTG.symbol(n) in (:Leaflets,:Petiole,:Rachis,:Stem))
    end
    @test coords(base)==coords(neutral)
    for z in ([.4,0.],[1.,0.,0.],[-.2,0.,0.])
        pet["enclosed_fractions"]=z
        @test_throws ArgumentError readmodel()
    end
    y = pet["enclosed_fractions"] = [.5,.4,0.]
    for z in ([0.,.65,1.],[.6,.5,1.],[.6,.7,1.1])
        pet["length_fractions"]=z
        @test_throws ArgumentError readmodel()
    end
    pet["length_fractions"]=x
    guided=plant(readmodel())
    @test isequal(event_table(base),event_table(guided))
    fs=G.state(guided).fronds
    @test all(k->any(f->f.rank==k,fs),0:3)
    for (f,b) in zip(fs,G.state(base).fronds)
        a=G.radial(f.azimuth)
        path=G.petiole_path(f,a,9)
        free=G.petiole_path(f,a,9;free_only=true)
        @test f.petiole==b.petiole
        @test f.enclosed≈y[clamp(f.rank,1,3)]*f.petiole
        u=G.petiole_positions(f,length(path))
        @test u[1]==0. && u[end]==1.
        @test diff(u).*f.petiole≈norm.(diff(path))
        @test first(path)==b.origin
        @test first(free)≈b.origin+f.enclosed*G.UP
        @test last(free)==last(path)
        @test sum(norm,diff(path))≈b.petiole
        @test sum(norm,diff(free))≈b.petiole-f.enclosed
        @test normalize(last(diff(path)))≈normalize(last(diff(G.petiole_path(b,a,9))))
    end
    leaf["stiffness"]=Dict("model"=>"AMAPSim.RachisStiffness@1","elastic_factors"=>[1.,2.,1.])
    @test_throws ArgumentError readmodel()
    leaf["rachis"]["mode"]="gravity"
    pr=readmodel()
    @test read_profile(IOBuffer(sprint(io->write_profile(io,pr)));source=file).models==pr.models
    leaf["stiffness"]["elastic_factors"]=[1.,0.]
    @test_throws ArgumentError readmodel()
    stiff=plant(pr)
    @test profile_geometry(stiff;bending=:prescribed)[:Bending] === :prescribed
    @test_throws ArgumentError profile_geometry(stiff;bending=:planar)
    @test isequal(event_table(stiff),event_table(base))
    for f in G.state(stiff).fronds
        @test f.elastic_factor==(f.rank==1 ? 2. : 1.)
    end
    if isdefined(PlantGeom,:bend_axis)
        pop!(leaf,"stiffness")
        ordinary=plant(readmodel())
        X,Y=coords(ordinary),coords(stiff)
        ids=Set(f.id for f in fs if f.rank==1)
        changed=[k for k in keys(X) if X[k]!=Y[k]]
        @test any(k->first(k)==:Rachis,changed)
        @test all(k->last(k) in ids && first(k) in (:Rachis,:Leaflets),changed)
        for n in MTG.traverse(profile_geometry(stiff),identity)
            MTG.symbol(n)==:Leaf || continue
            @test n[:ElasticModulusPa]==pr.models.rachis.elastic_modulus_pa*(n[:SourceID] in ids ? 2 : 1)
            @test n[:FreePetioleM]>0 && n[:EnclosedPetioleM]>=0
        end
    end
end
