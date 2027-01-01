@testitem "Pinnate preview, full-load gravity and spear rest shape" begin
    using TOML
    import PlantGeom
    import MultiScaleTreeGraph as MTG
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
    leaf["curvature"]=Dict("model"=>"AMAPSim.OpeningCurvature@1","initial_shape"=>0.,"curvature_exponent"=>2.)
    drawing=plant(readmodel())
    leaf["rachis"]["mode"]="gravity"
    leaf["rest_shape"]=Dict("model"=>"AMAPSim.RachisRestShape@2","rest_drop_deg"=>10.,
        "initial_drop_deg"=>18.,"rest_exponent"=>2.)
    pr=readmodel()
    p=plant(pr)
    @test read_profile(IOBuffer(sprint(io->write_profile(io,pr)));source=file).models==pr.models
    @test_throws DomainError with_parameter(pr,"organs.Leaf.rest_shape.rest_exponent",0.)
    @test_throws DomainError with_parameter(pr,"organs.Leaf.rest_shape.initial_drop_deg",91.)
    @test_throws ArgumentError with_parameter(pr,"organs.Leaf.rachis.mode","prescribed")
    m=pr.models
    cc,taper=G.crown_parameters(m)
    o=m.expansion.opening_initial
    @test G.rest_drop(cc,o)==18.
    @test G.rest_drop(cc,1.)==10.
    @test G.rest_drop(cc,(1+o)/2)≈16.
    @test G.rest_drop(merge(cc,(;opening_initial=1.)),1.)==10.
    @test G.rest_profile(cc,o)(1.)≈-deg2rad(18.)
    function mesh(tree)
        [collect(G.GB.coordinates(PlantGeom.refmesh_to_mesh(n))) for n in MTG.traverse(tree,identity)
            if MTG.symbol(n) in (:Rachis,:Leaflets,:Petiole)]
    end
    t=profile_geometry(p;bending=:prescribed)
    @test t[:Bending]===:prescribed
    @test mesh(t)==mesh(profile_geometry(drawing))
    @test isequal(event_table(drawing),event_table(p))
    if isdefined(PlantGeom,:axis_interval_volumes)
        q=profile_geometry(p)
        @test q[:GravitySolver]===:equilibrium
        @test mesh(q)!=mesh(t)
        @test profile_geometry(drawing;bending=:gravity)[:GravitySolver]===:equilibrium
        f=last(G.state(p).fronds)
        a=G.spatial(f,m.shape,m.rachis,:gravity,taper;cohort=cc)
        @test a.equilibrium.residual<=1e-9
        for n in MTG.traverse(q,identity)
            MTG.symbol(n)==:Leaf || continue
            @test n[:RestDropDeg]≈G.rest_drop(cc,n[:Opening])
        end
        mech=leaf["mechanics"]=Dict("model"=>"AMAPSim.RachisMechanics@2",
            "solver"=>"equilibrium","torsion_model"=>"polar","lever_source"=>"profile")
        @test mesh(q)==mesh(profile_geometry(plant(readmodel())))
        mech["solver"]="incremental"
        old=profile_geometry(plant(readmodel()))
        @test old[:GravitySolver]===:incremental
        @test mesh(q)!=mesh(old)
    end
end
