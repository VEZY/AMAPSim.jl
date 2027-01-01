@testitem "Leaflets can open sequentially on an expanding pinnate leaf" begin
    using TOML
    import MultiScaleTreeGraph as MTG
    G=AMAPSim.PinnateGeometry
    @test "AMAPSim.PinnaDeployment@1" in available_models(:Leaf)
    for name in ("oil","pb121")
        file=joinpath(pkgdir(AMAPSim),"examples","profiles",name*".toml")
        doc=TOML.parsefile(file)
        leaf=only(doc["templates"])["organs"]["Leaf"]
        profile()=read_profile(IOBuffer(sprint(io->TOML.print(io,doc)));source=file)
        function runplant(p)
            t=generate_plant(p;stage=0,seed=2026)
            advance_to!(t,1.)
            t
        end
        reference=runplant(profile())
        leaf["deployment"]=Dict("model"=>"AMAPSim.PinnaDeployment@1",
                                "lag_fraction"=>0.65,"direction"=>"tip_first")
        pr=profile()
        path="organs.Leaf.deployment."
        @test_throws DomainError with_parameter(pr,path*"lag_fraction",1.)
        @test_throws DomainError with_parameter(pr,path*"lag_fraction",-0.1)
        @test_throws ArgumentError with_parameter(pr,path*"direction","middle")
        tip=runplant(pr)
        base=with_parameter(tip,path*"direction","base_first")
        neutral=with_parameter(tip,path*"lag_fraction",0.)
        local_open(p,o,x)=G.pinna_opening(o,x,last(G.crown_parameters(p.profile.models)))
        @test local_open(tip,.5,.9)>local_open(tip,.5,.1)
        @test local_open(base,.5,.9)<local_open(base,.5,.1)
        @test local_open(tip,.5,.5)≈.5
        for x in range(0.,1.;length=11)
            @test all(o->local_open(neutral,o,x)==o,(0.,.21,.66,1.))
            @test local_open(tip,0.,x)==0 && local_open(base,1.,x)==1.
            @test issorted([local_open(tip,o,x) for o in 0.:.01:1.])
        end
        function matrices(p)
            geom=profile_geometry(p;bending=:prescribed)
            Dict((MTG.symbol(x),x[:SourceID])=>collect(G.GB.coordinates(G.PlantGeom.refmesh_to_mesh(x)))
                for x in MTG.traverse(geom,identity) if MTG.symbol(x) in (:Rachis,:Leaflets,:Petiole))
        end
        expected=matrices(reference)
        @test matrices(neutral)==expected
        leaf["inclination"]=Dict("model"=>"AMAPSim.ExpandingInclination@1",
                                  "initial_fraction"=>0.,"inclination_exponent"=>2.)
        steep=runplant(profile())
        incl=steep.profile.models.inclination
        @test G.inclination_fraction(incl,.2,.2)==0.
        @test G.inclination_fraction(incl,.6,.2)≈.25
        @test G.inclination_fraction(incl,1.,1.)==1.
        @test_throws DomainError with_parameter(steep,"organs.Leaf.inclination.initial_fraction",1.01)
        @test_throws DomainError with_parameter(steep,"organs.Leaf.inclination.inclination_exponent",0.)
        @test isequal(event_table(steep),event_table(tip))
        @test matrices(with_parameter(steep,"organs.Leaf.inclination.initial_fraction",1.))==matrices(tip)
        pairs=collect(zip(G.state(steep).fronds,G.state(tip).fronds))
        @test all(a.rank==b.rank && a.petiole==b.petiole && a.rachis==b.rachis && a.growth==b.growth for (a,b) in pairs)
        @test any(a.tip_angle < b.tip_angle for (a,b) in pairs if a.opening<1)
        @test all(a==b for (a,b) in pairs if a.opening==1)
        for trial in (tip,base)
            @test isequal(event_table(trial),event_table(reference))
            @test G.state(trial).fronds==G.state(reference).fronds
            actual=matrices(trial)
            @test keys(actual)==keys(expected)
            part=Set(f.id for f in G.state(trial).fronds if 0<f.opening<1)
            @test !isempty(part)
            changed=Set(key for key in keys(expected) if expected[key]!=actual[key])
            @test !isempty(changed)
            @test all(k->k[1]===:Leaflets && k[2] in part,changed)
        end
    end
end
