@testitem "Independent posture clocks and persistent deviations in pinnate profiles" begin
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
    c["model"]="AMAPSim.PinnateCohorts@2"
    c["rank_at_full_opening"]=true
    c["tip_declinations_deg"]=fill(117.,length(c["join_profile"]))
    c["curvature_shape"]=2.
    leaf["rachis"]["mode"]="gravity"
    leaf["inclination"]=Dict("model"=>"AMAPSim.ExpandingInclination@1",
        "initial_fraction"=>0., "inclination_exponent"=>1.)
    leaf["rest_shape"]=Dict("model"=>"AMAPSim.RachisRestShape@2",
        "initial_drop_deg"=>1., "rest_drop_deg"=>10., "rest_exponent"=>1.)
    baseline=plant(readmodel())
    @test "AMAPSim.FrondPosture@1" in available_models(:Leaf)
    leaf["frond_posture"]=Dict("model"=>"AMAPSim.FrondPosture@1",
        "inclination_span"=>1., "rest_span"=>1., "junction_shift_deg"=>0.,
        "rest_shift_deg"=>0., "posture_weights"=>[1.,.5,0.])
    ref=readmodel()
    @test G.state(plant(ref)).fronds==G.state(baseline).fronds
    path="organs.Leaf.frond_posture."
    set(pr,k,v)=with_parameter(pr,path*k,v)
    @test_throws DomainError set(ref,"rest_span",0.)
    @test_throws DomainError set(ref,"inclination_span",-1.)
    @test_throws ArgumentError set(ref,"posture_weights",Float64[])
    @test_throws ArgumentError set(ref,"posture_weights",[1.1])
    @test_throws ArgumentError set(ref,"rest_shift_deg",85.)
    slow=set(ref,"inclination_span",2.)
    early=set(ref,"rest_span",.6)
    offset=set(set(ref,"junction_shift_deg",3.),"rest_shift_deg",-5.)
    @test read_profile(IOBuffer(sprint(io->write_profile(io,offset)));source=file).models==offset.models
    f0=G.state(baseline).fronds
    series=map((slow,early,offset)) do pr
        a=plant(pr)
        b=generate_plant(pr;stage=0,seed=2026)
        advance_to!(b,.65)
        advance_to!(b,1.)
        @test isequal(event_table(a),event_table(b))
        @test isequal(event_table(a),event_table(baseline))
        f=G.state(a).fronds
        @test f==G.state(b).fronds
        @test [(x.site,x.rank,x.opening,x.growth,x.rachis) for x in f] ==
              [(x.site,x.rank,x.opening,x.growth,x.rachis) for x in f0]
        f
    end
    fs,fe,fo=series
    j=findfirst(f->f.opening<1 && f.opening>ref.models.expansion.opening_initial,f0)
    @test !isnothing(j)
    @test fs[j].tip_angle<f0[j].tip_angle==fe[j].tip_angle
    @test fe[j].rest_opening>f0[j].rest_opening==fs[j].rest_opening
    for (f,b) in zip(fo,f0)
        if f.rank>0
            w=f.rank==1 ? 1. : f.rank==2 ? .5 : 0.
            @test rad2deg(f.tip_angle-b.tip_angle)≈3w atol=1e-10
            @test f.rest_shift≈-5w
        end
    end
    if isdefined(PlantGeom,:bend_axis) && hasmethod(PlantGeom.bend_axis,Tuple{Vector{G.V}},(:rest_elevation,))
        leaves(p)=[x for x in MTG.traverse(profile_geometry(plant(p)),identity) if MTG.symbol(x)==:Leaf]
        @test any(x->x[:RestProgress]>x[:InclinationProgress],leaves(early))
        @test any(x->x[:RestDropDeg]≈5.,leaves(offset))
    end
    delete!(leaf,"rest_shape")
    @test readmodel().models.frond_posture.rest_span==1
    @test_throws ArgumentError set(readmodel(),"rest_span",1.3)
    delete!(leaf,"inclination")
    @test_throws ArgumentError readmodel()
end
