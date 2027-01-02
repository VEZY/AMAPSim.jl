@testitem "Pinna profiles, projected angles and interval loads" begin
    using TOML, LinearAlgebra
    import PlantGeom
    import MultiScaleTreeGraph as MTG
    G=AMAPSim.PinnateGeometry
    function grow(pr)
        p=generate_plant(pr;stage=0,seed=2026)
        advance_to!(p,1.5)
        p
    end
    for name in ("oil","pb121")
        file=joinpath(pkgdir(AMAPSim),"examples","profiles",name*".toml")
        doc=TOML.parsefile(file)
        leaf=only(doc["templates"])["organs"]["Leaf"]
        n=leaf["shape"]["sites"]
        readmodel()=read_profile(IOBuffer(sprint(io->TOML.print(io,doc)));source=file)
        a=grow(readmodel())
        function meshes(p)
            t=profile_geometry(p;bending=:prescribed)
            Dict((MTG.symbol(x),x[:SourceID])=>collect(G.GB.coordinates(PlantGeom.refmesh_to_mesh(x)))
                 for x in MTG.traverse(t,identity) if MTG.symbol(x) in (:Rachis,:Leaflets,:Petiole))
        end
        d=leaf["pinna_profile"]=Dict{String,Any}(
            "model"=>"AMAPSim.PinnaProfile@1", "positions"=>[0.,.70,1.],
            "length_factors"=>ones(3),"axial_factors"=>ones(3),"plane_factors"=>ones(3),
            "plane_offsets_deg"=>zeros(3),"drop_factors"=>ones(3),"site_weights"=>[1.],
            "lateral_mass"=>"fixed")
        b=grow(readmodel())
        baseline=meshes(a)
        @test meshes(b)==baseline
        @test readmodel().models.pinna_profile.axial_measure===:spatial
        for (k,v) in (("positions",[.1,.5,1.]),("positions",[0.,0.,1.]),("positions",[0.,1.]),
                      ("length_factors",[1.,0.,1.]),("site_weights",[1.1]),("site_weights",[true]),
                      ("plane_factors",[1.,NaN,1.]),("drop_factors",[1.,1.,-1.]),
                      ("plane_offsets_deg",[1.,91.,1.]),("axial_factors",[1.,2.]),
                      ("axial_measure","unknown"),("lateral_mass","planform"))
            prev=get(d,k,"spatial")
            d[k]=v
            @test_throws ArgumentError readmodel()
            d[k]=prev
        end
        f=last(G.state(a).fronds)
        d["length_factors"]=[1.,1.,1.3]
        d["drop_factors"]=[1.,1.,0.]
        d["axial_factors"]=[1.,1.,.75]
        d["plane_offsets_deg"]=[0.,0.,15.]
        d["plane_factors"]=[1.,1.,.8]
        d["site_weights"]=[i==f.site ? .5 : 0. for i in 1:n]
        pr=readmodel()
        @test read_profile(IOBuffer(sprint(io->write_profile(io,pr)));source=file).models==pr.models
        p=grow(pr)
        @test isequal(event_table(a),event_table(p))
        @test G.state(a)==G.state(p)
        actual=meshes(p)
        @test [k for k in keys(actual) if actual[k]!=baseline[k]]==[(:Leaflets,f.id)]
        m=pr.models.pinna_profile
        v=G.pinna_adjustment(m,.85,f.site)
        @test v.length≈1.075 && v.drop≈.75 && v.axial≈.9375
        @test v.spread≈.95 && rad2deg(v.plane)≈3.75
        @test G.pinna_adjustment(m,.7,f.site).length==1.
        c=first(G.crown_parameters(pr.models))
        if !isnothing(c)
            ratios=G.pinna_load_ratios(m,f,c,[1e-7,.3,.65,.85,1.])
            @test all(==(1.),ratios[1:3])
            @test 1<last(ratios)<=1.15
        end
        d["axial_measure"]="projected"
        @test meshes(grow(readmodel()))!=actual
    end
    for A in deg2rad.([0.,15.,42.,90.,122.]), B in deg2rad.([-64.,0.,33.])
        phi=G.spatial_pinna_angle(A,B)
        @test atan(sin(phi)*cos(B),cos(phi))≈A
    end
    @test_throws ArgumentError G.spatial_pinna_angle(.4,π/2)
end
