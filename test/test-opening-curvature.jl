@testitem "Pinnate opening redistributes turning on a fixed arc" begin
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
    leaf["curvature"] = Dict("model"=>"AMAPSim.OpeningCurvature@1",
        "initial_shape"=>0., "curvature_exponent"=>2.)
    @test_throws ArgumentError readmodel()
    c["model"] = "AMAPSim.PinnateCohorts@2"
    c["rank_at_full_opening"] = true
    c["tip_declinations_deg"] = fill(117.,length(c["join_profile"]))
    c["curvature_shape"] = 2.
    for ref in ("AMAPSim.OpeningCurvature@1","AMAPSim.RachisRestShape@1")
        @test ref in available_models(:Leaf)
    end
    pr = readmodel()
    @test read_profile(IOBuffer(sprint(io->write_profile(io,pr)));source=file).models==pr.models
    path = "organs.Leaf.curvature."
    @test_throws DomainError with_parameter(pr,path*"initial_shape",-1.)
    @test_throws DomainError with_parameter(pr,path*"curvature_exponent",0.)
    @test_throws ArgumentError with_parameter(pr,"organs.Leaf.rachis.mode","gravity")
    p = plant(pr)
    @test_throws ArgumentError profile_geometry(p;bending=:planar)
    owners=[n for n in MTG.traverse(profile_geometry(p),identity) if MTG.symbol(n)==:Leaf]
    @test !isempty(owners)
    @test all(n->n[:CurvatureShape]==G.curvature_shape(first(G.crown_parameters(pr.models)),n[:Opening]),owners)
    x = pop!(leaf,"curvature")
    base = plant(readmodel())
    @test isequal(event_table(base),event_table(p))
    @test G.state(base).fronds==G.state(p).fronds
    a = first(G.crown_parameters(pr.models))
    b = first(G.crown_parameters(base.profile.models))
    o = pr.models.expansion.opening_initial
    @test G.curvature_shape(a,o)==0.
    @test G.curvature_shape(a,(1+o)/2)≈.5
    @test G.curvature_shape(a,1.)==b.curvature_shape
    @test G.curvature_shape(merge(a,(;opening_initial=1.)),1.)==b.curvature_shape
    for k in (-.99,0.,.5,2.,35.)
        @test G.turn_fraction(0.,k)==0 && G.turn_fraction(1.,k)==1
        @test issorted([G.turn_fraction(u,k) for u in 0.:.01:1.])
    end
    function coords(plant)
        mtg=profile_geometry(plant)
        Dict((MTG.symbol(n),n[:SourceID])=>collect(G.GB.coordinates(PlantGeom.refmesh_to_mesh(n)))
             for n in MTG.traverse(mtg,identity) if MTG.symbol(n) in (:Leaflets,:Petiole,:Rachis,:Stem))
    end
    baseline=coords(base)
    @test coords(with_parameter(p,path*"initial_shape",2.))==baseline
    updated=coords(p)
    part=filter(f->0<f.opening<1,G.state(p).fronds)
    @test !isempty(part)
    ids=Set(f.id for f in part)
    changed=Set(key for key in keys(baseline) if baseline[key]!=updated[key])
    @test any(k->first(k)==:Rachis,changed)
    @test any(k->first(k)==:Leaflets,changed)
    @test all(k->last(k) in ids && first(k) in (:Rachis,:Leaflets),changed)
    for f in part
        fixed=G.prescribed_angles(pr.models.shape,f,b,36)
        mobile=G.prescribed_angles(pr.models.shape,f,a,36)
        @test fixed[1]==mobile[1]==f.tip_angle
        @test fixed[end]==mobile[end]
        @test mobile[19]<fixed[19]
        t=G.path(f.origin,G.radial(f.azimuth),mobile,f.rachis)
        @test sum(norm,diff(t))≈f.rachis
    end
    leaf["rest_shape"]=Dict("model"=>"AMAPSim.RachisRestShape@1","rest_drop_deg"=>10.)
    @test_throws ArgumentError readmodel()
    leaf["rachis"]["mode"]="gravity"
    fixed_rest=readmodel()
    leaf["curvature"]=x
    mechanical=readmodel()
    @test_throws DomainError with_parameter(mechanical,"organs.Leaf.rest_shape.rest_drop_deg",91.)
    @test profile_geometry(plant(mechanical);bending=:prescribed)[:Bending] === :prescribed
    @test_throws ArgumentError profile_geometry(plant(mechanical);bending=:planar)
    cf=first(G.crown_parameters(fixed_rest.models))
    cm=first(G.crown_parameters(mechanical.models))
    h=G.rest_profile(cm,.5)
    @test iszero(h(0.)) && h(1.)≈-deg2rad(5.)
    @test h(.5)>G.rest_profile(cf,.5)(.5)
    @test G.rest_profile(cf,1.)(.5)==G.rest_profile(cm,1.)(.5)
    if isdefined(PlantGeom,:bend_axis) && hasmethod(PlantGeom.bend_axis,Tuple{Vector{G.V}},(:rest_elevation,))
        f=first(part);m=mechanical.models
        bend(t)=G.spatial(f,m.shape,m.rachis,:gravity;cohort=t)
        q=bend(cm)
        @test q.points != bend(cf).points
        t=profile_geometry(plant(mechanical))
        @test all(n->n[:RestDropDeg]≈10*n[:Opening],filter(n->MTG.symbol(n)==:Leaf,MTG.traverse(t,identity)))
        # Long opening can overlap later ranks. Rest shape must not change
        # estimates of leaflet mass centres used as frozen lever arms.
        late=merge(f,(;rank=3))
        pts=G.spatial_inputs(late,m.shape,m.rachis).points
        centres(c)=G.leaflet_centres(m.shape,m.rachis,late,pts;cohort=c)
        @test centres(cm)==centres(cf)
        @test bend(merge(cm,(;rest_drop_deg=0.))).points==bend(b).points
        @test first(q.points)≈zero(first(q.points)) atol=1e-8
        @test sum(norm,diff(q.points))≈f.rachis rtol=1e-6
    end
end
